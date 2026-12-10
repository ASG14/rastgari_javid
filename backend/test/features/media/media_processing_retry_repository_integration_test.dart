import 'dart:io';

import 'package:backend/src/core/database/database_pool.dart';
import 'package:backend/src/features/media/data/media_processing_retry_repository.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

const _checksum =
    '0000000000000000000000000000000000000000000000000000000000000000';

void main() {
  final databaseName = Platform.environment['RJ_DB_NAME'] ?? '';

  group('MediaProcessingRetryRepository integration', () {
    late _Fixture fixture;

    const repository = MediaProcessingRetryRepository();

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

    test('returns a candidate only after cleanup is completed', () async {
      final candidate = await repository.getRetryCandidate(
        jobId: fixture.jobId,
      );

      expect(candidate, isNotNull);
      expect(_intValue(candidate!['job_id']), fixture.jobId);
      expect(_intValue(candidate['media_asset_id']), fixture.assetId);
      expect(
        candidate['source_storage_key'],
        fixture.temporaryStorageKey,
      );
      expect(_intValue(candidate['expected_size_bytes']), 100);
      expect(
        candidate['original_checksum_sha256'],
        _checksum,
      );

      await database.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET cleanup_completed_at = NULL
          WHERE id = @jobId
        '''),
        parameters: {'jobId': fixture.jobId},
      );

      final ineligible = await repository.getRetryCandidate(
        jobId: fixture.jobId,
      );

      expect(ineligible, isNull);
    });

    test('requeues a failed job and resets its asset atomically', () async {
      final result = await repository.retryFailedJob(
        jobId: fixture.jobId,
        sourceStorageKey: fixture.temporaryStorageKey,
      );

      expect(result, isTrue);

      final job = await _readJob(fixture.jobId);
      final asset = await _readAsset(fixture.assetId);

      expect(job['status'], 'pending');
      expect(_intValue(job['attempts']), 0);
      expect(job['available_at'], isNotNull);
      expect(job['locked_by'], isNull);
      expect(job['locked_until'], isNull);
      expect(job['last_error'], isNull);

      expect(job['cleanup_completed_at'], isNull);
      expect(job['cleanup_locked_by'], isNull);
      expect(job['cleanup_locked_until'], isNull);
      expect(_intValue(job['cleanup_attempts']), 0);
      expect(job['cleanup_last_error'], isNull);

      expect(asset['processing_status'], 'pending');
    });

    test('does not retry when the source storage key does not match', () async {
      final result = await repository.retryFailedJob(
        jobId: fixture.jobId,
        sourceStorageKey: 'media/wrong/source',
      );

      expect(result, isFalse);

      final job = await _readJob(fixture.jobId);
      final asset = await _readAsset(fixture.assetId);

      expect(job['status'], 'failed');
      expect(asset['processing_status'], 'failed');
      expect(job['cleanup_completed_at'], isNotNull);
    });

    test('does not retry while cleanup is locked', () async {
      await database.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET
            cleanup_locked_by = 'active-cleanup-worker',
            cleanup_locked_until =
              CURRENT_TIMESTAMP + INTERVAL '2 minutes'
          WHERE id = @jobId
        '''),
        parameters: {'jobId': fixture.jobId},
      );

      final candidate = await repository.getRetryCandidate(
        jobId: fixture.jobId,
      );

      expect(candidate, isNull);

      final result = await repository.retryFailedJob(
        jobId: fixture.jobId,
        sourceStorageKey: fixture.temporaryStorageKey,
      );

      expect(result, isFalse);

      final job = await _readJob(fixture.jobId);

      expect(job['status'], 'failed');
      expect(
        job['cleanup_locked_by'],
        'active-cleanup-worker',
      );
    });

    test('does not retry a job that is not permanently failed', () async {
      await database.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET status = 'pending'
          WHERE id = @jobId
        '''),
        parameters: {'jobId': fixture.jobId},
      );

      final candidate = await repository.getRetryCandidate(
        jobId: fixture.jobId,
      );

      expect(candidate, isNull);

      final result = await repository.retryFailedJob(
        jobId: fixture.jobId,
        sourceStorageKey: fixture.temporaryStorageKey,
      );

      expect(result, isFalse);
    });
  });
}

class _Fixture {
  const _Fixture({
    required this.userId,
    required this.assetId,
    required this.jobId,
    required this.sessionKey,
    required this.temporaryStorageKey,
  });

  final int userId;
  final int assetId;
  final int jobId;
  final String sessionKey;
  final String temporaryStorageKey;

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
        DELETE FROM public.media_upload_sessions
        WHERE session_key = @sessionKey
      '''),
      parameters: {'sessionKey': sessionKey},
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

  final username = 'rjretry$suffix';
  final sessionKey = 'retry$suffix';
  final temporaryStorageKey = 'media/integration/retry/$suffix/source';

  final userResult = await database.execute(
    Sql.named('''
      INSERT INTO public.users (
        username,
        display_name
      )
      VALUES (
        @username,
        'Media Retry Integration Test'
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
        original_size_bytes,
        original_checksum_sha256,
        checksum_sha256,
        visibility
      )
      VALUES (
        @userId,
        'image',
        'failed',
        @storageKey,
        'image/webp',
        100,
        100,
        @checksum,
        @checksum,
        'private'
      )
      RETURNING id
    '''),
    parameters: {
      'userId': userId,
      'storageKey': 'media/integration/retry/$suffix/master',
      'checksum': _checksum,
    },
  );

  final assetId = _intValue(assetResult.first.toColumnMap()['id']);

  await database.execute(
    Sql.named('''
      INSERT INTO public.media_upload_sessions (
        session_key,
        uploaded_by_user_id,
        media_type,
        declared_mime_type,
        expected_size_bytes,
        received_size_bytes,
        chunk_size_bytes,
        temporary_storage_key,
        expected_checksum_sha256,
        status,
        completed_media_asset_id,
        expires_at
      )
      VALUES (
        @sessionKey,
        @userId,
        'image',
        'image/jpeg',
        100,
        100,
        1024,
        @temporaryStorageKey,
        @checksum,
        'completed',
        @assetId,
        CURRENT_TIMESTAMP - INTERVAL '1 day'
      )
    '''),
    parameters: {
      'sessionKey': sessionKey,
      'userId': userId,
      'temporaryStorageKey': temporaryStorageKey,
      'checksum': _checksum,
      'assetId': assetId,
    },
  );

  final jobResult = await database.execute(
    Sql.named('''
      INSERT INTO public.media_processing_jobs (
        media_asset_id,
        status,
        attempts,
        max_attempts,
        cleanup_completed_at,
        cleanup_attempts
      )
      VALUES (
        @assetId,
        'failed',
        5,
        5,
        CURRENT_TIMESTAMP,
        2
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
    sessionKey: sessionKey,
    temporaryStorageKey: temporaryStorageKey,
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

Future<Map<String, dynamic>> _readAsset(int assetId) async {
  final result = await database.execute(
    Sql.named('''
      SELECT *
      FROM public.media_assets
      WHERE id = @assetId
    '''),
    parameters: {'assetId': assetId},
  );

  return result.first.toColumnMap();
}

int _intValue(Object? value) => (value as num).toInt();
