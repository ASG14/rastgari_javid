import 'dart:io';

import 'package:backend/src/core/database/database_pool.dart';
import 'package:backend/src/features/media/data/media_processing_cleanup_repository.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

void main() {
  final databaseName = Platform.environment['RJ_DB_NAME'] ?? '';

  group('MediaProcessingCleanupRepository integration', () {
    late _Fixture fixture;

    const repository = MediaProcessingCleanupRepository();

    setUpAll(() async {
      if (!databaseName.toLowerCase().endsWith('_test')) {
        throw StateError(
          'Integration tests require a dedicated database whose name '
          'ends with "_test". Current database: "$databaseName".',
        );
      }

      await database.execute(Sql.named('SELECT 1'));
    });

    setUp(() async {
      fixture = await _createFixture();
    });

    tearDown(() async {
      await fixture.dispose();
    });

    test('claims only permanently failed jobs', () async {
      await database.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET status = 'pending'
          WHERE id = @jobId
        '''),
        parameters: {'jobId': fixture.jobId},
      );

      final result = await repository.claimNextFailedJob(
        workerId: 'cleanup-integration-worker',
      );

      expect(result, isNull);

      await database.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET status = 'failed'
          WHERE id = @jobId
        '''),
        parameters: {'jobId': fixture.jobId},
      );

      final claimed = await repository.claimNextFailedJob(
        workerId: 'cleanup-integration-worker',
      );

      expect(claimed, isNotNull);
      expect(_intValue(claimed!['job_id']), fixture.jobId);
      expect(_intValue(claimed['media_asset_id']), fixture.assetId);
      expect(claimed['storage_key'], fixture.storageKey);

      final job = await _readJob(fixture.jobId);

      expect(
        job['cleanup_locked_by'],
        'cleanup-integration-worker',
      );
      expect(_intValue(claimed['cleanup_attempts']), 1);
    });

    test('only one worker can claim the same failed job', () async {
      final results = await Future.wait([
        repository.claimNextFailedJob(
          workerId: 'cleanup-worker-a',
        ),
        repository.claimNextFailedJob(
          workerId: 'cleanup-worker-b',
        ),
      ]);

      final successfulClaims = results.whereType<Map<String, dynamic>>();

      expect(successfulClaims, hasLength(1));

      final job = await _readJob(fixture.jobId);

      expect(
        [
          'cleanup-worker-a',
          'cleanup-worker-b',
        ],
        contains(job['cleanup_locked_by']),
      );

      expect(_intValue(job['cleanup_attempts']), 1);
    });

    test('completes cleanup only for the current lease owner', () async {
      await repository.claimNextFailedJob(
        workerId: 'cleanup-worker-a',
      );

      final wrongOwnerResult = await repository.completeCleanup(
        jobId: fixture.jobId,
        workerId: 'cleanup-worker-b',
      );

      expect(wrongOwnerResult, isFalse);

      final ownerResult = await repository.completeCleanup(
        jobId: fixture.jobId,
        workerId: 'cleanup-worker-a',
      );

      expect(ownerResult, isTrue);

      final job = await _readJob(fixture.jobId);

      expect(job['cleanup_completed_at'], isNotNull);
      expect(job['cleanup_locked_by'], isNull);
      expect(job['cleanup_locked_until'], isNull);
      expect(job['cleanup_last_error'], isNull);

      final nextClaim = await repository.claimNextFailedJob(
        workerId: 'cleanup-worker-b',
      );

      expect(nextClaim, isNull);
    });

    test('records failure and schedules another cleanup attempt', () async {
      await repository.claimNextFailedJob(
        workerId: 'cleanup-worker-a',
      );

      final result = await repository.failCleanup(
        jobId: fixture.jobId,
        workerId: 'cleanup-worker-a',
        error: 'Simulated storage failure',
        retryDelay: const Duration(minutes: 1),
      );

      expect(result, isTrue);

      final job = await _readJob(fixture.jobId);

      expect(job['cleanup_locked_by'], isNull);
      expect(job['cleanup_locked_until'], isNull);
      expect(
        job['cleanup_last_error'],
        'Simulated storage failure',
      );

      expect(job['cleanup_available_at'], isNotNull);
      expect(_intValue(job['cleanup_attempts']), 1);

      final immediateClaim = await repository.claimNextFailedJob(
        workerId: 'cleanup-worker-b',
      );

      expect(immediateClaim, isNull);
    });

    test('reclaims an expired cleanup lease', () async {
      final firstClaim = await repository.claimNextFailedJob(
        workerId: 'old-cleanup-worker',
        leaseDuration: const Duration(minutes: 1),
      );

      expect(firstClaim, isNotNull);
      expect(_intValue(firstClaim!['job_id']), fixture.jobId);
      expect(_intValue(firstClaim['cleanup_attempts']), 1);

      await database.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET cleanup_locked_until =
            CURRENT_TIMESTAMP - INTERVAL '1 second'
          WHERE id = @jobId
        '''),
        parameters: {'jobId': fixture.jobId},
      );

      final claimed = await repository.claimNextFailedJob(
        workerId: 'replacement-cleanup-worker',
      );

      expect(claimed, isNotNull);

      final job = await _readJob(fixture.jobId);

      expect(
        job['cleanup_locked_by'],
        'replacement-cleanup-worker',
      );
      expect(_intValue(claimed!['cleanup_attempts']), 2);
    });

    test('does not complete cleanup after its lease expires', () async {
      await repository.claimNextFailedJob(
        workerId: 'cleanup-worker-a',
      );

      await database.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET cleanup_locked_until =
            CURRENT_TIMESTAMP - INTERVAL '1 second'
          WHERE id = @jobId
        '''),
        parameters: {'jobId': fixture.jobId},
      );

      final result = await repository.completeCleanup(
        jobId: fixture.jobId,
        workerId: 'cleanup-worker-a',
      );

      expect(result, isFalse);

      final job = await _readJob(fixture.jobId);

      expect(job['cleanup_completed_at'], isNull);
    });

    test('does not record cleanup failure after its lease expires', () async {
      await repository.claimNextFailedJob(
        workerId: 'expired-cleanup-worker',
      );

      await database.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET cleanup_locked_until =
            CURRENT_TIMESTAMP - INTERVAL '1 second'
          WHERE id = @jobId
        '''),
        parameters: {'jobId': fixture.jobId},
      );

      final result = await repository.failCleanup(
        jobId: fixture.jobId,
        workerId: 'expired-cleanup-worker',
        error: 'Late cleanup failure',
      );

      expect(result, isFalse);

      final job = await _readJob(fixture.jobId);

      expect(
        job['cleanup_locked_by'],
        'expired-cleanup-worker',
      );
      expect(job['cleanup_last_error'], isNull);
      expect(job['cleanup_completed_at'], isNull);
    });
  });
}

class _Fixture {
  const _Fixture({
    required this.userId,
    required this.assetId,
    required this.jobId,
    required this.storageKey,
  });

  final int userId;
  final int assetId;
  final int jobId;
  final String storageKey;

  Future<void> dispose() async {
    await database.execute(
      Sql.named('''
        DELETE FROM public.media_processing_jobs
        WHERE id = @jobId
      '''),
      parameters: {'jobId': jobId},
    );

    await database.execute(
      Sql.named('''
        DELETE FROM public.media_variants
        WHERE media_asset_id = @assetId
      '''),
      parameters: {'assetId': assetId},
    );

    await database.execute(
      Sql.named('''
        DELETE FROM public.media_assets
        WHERE id = @assetId
      '''),
      parameters: {'assetId': assetId},
    );

    await database.execute(
      Sql.named('''
        DELETE FROM public.users
        WHERE id = @userId
      '''),
      parameters: {'userId': userId},
    );
  }
}

Future<_Fixture> _createFixture() async {
  final suffix = DateTime.now().microsecondsSinceEpoch.toString();
  final username = 'rjcleanup$suffix';
  final storageKey = 'media/integration/$suffix/master';

  final userResult = await database.execute(
    Sql.named('''
      INSERT INTO public.users (
        username,
        display_name
      )
      VALUES (
        @username,
        'Media Cleanup Integration Test'
      )
      RETURNING id
    '''),
    parameters: {'username': username},
  );

  final userId = _intValue(userResult.first.toColumnMap()['id']);

  final assetResult = await database.execute(
    Sql.named('''
      INSERT INTO public.media_assets (
        uploaded_by_user_id,
        media_type,
        processing_status,
        storage_key,
        mime_type,
        size_bytes,
        original_size_bytes
      )
      VALUES (
        @userId,
        'image',
        'failed',
        @storageKey,
        'image/webp',
        100,
        150
      )
      RETURNING id
    '''),
    parameters: {
      'userId': userId,
      'storageKey': storageKey,
    },
  );

  final assetId = _intValue(assetResult.first.toColumnMap()['id']);

  final jobResult = await database.execute(
    Sql.named('''
      INSERT INTO public.media_processing_jobs (
        media_asset_id,
        status,
        attempts,
        max_attempts
      )
      VALUES (
        @assetId,
        'failed',
        5,
        5
      )
      RETURNING id
    '''),
    parameters: {'assetId': assetId},
  );

  final jobId = _intValue(jobResult.first.toColumnMap()['id']);

  return _Fixture(
    userId: userId,
    assetId: assetId,
    jobId: jobId,
    storageKey: storageKey,
  );
}

Future<Map<String, dynamic>> _readJob(int jobId) async {
  final result = await database.execute(
    Sql.named('''
      SELECT *
      FROM public.media_processing_jobs
      WHERE id = @jobId
    '''),
    parameters: {'jobId': jobId},
  );

  return result.first.toColumnMap();
}

int _intValue(Object? value) => (value as num).toInt();
