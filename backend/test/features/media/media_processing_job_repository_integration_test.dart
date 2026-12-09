import 'dart:io';

import 'package:backend/src/features/media/data/media_processing_job_repository.dart';
import 'package:backend/src/core/database/database_pool.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

const _checksum =
    '0000000000000000000000000000000000000000000000000000000000000000';
void main() {
  final databaseName = Platform.environment['RJ_DB_NAME'] ?? '';

  group('MediaProcessingJobRepository integration', () {
    late _Fixture fixture;
    final repository = MediaProcessingJobRepository();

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

    test('claims a pending job and marks its asset as processing', () async {
      final claimed = await repository.claimNextJob(
        workerId: 'integration-worker-a',
      );

      expect(claimed, isNotNull);
      expect(_intValue(claimed!['job_id']), fixture.jobId);
      expect(_intValue(claimed['media_asset_id']), fixture.assetId);
      expect(_intValue(claimed['attempts']), 1);
      expect(claimed['source_storage_key'], fixture.temporaryStorageKey);

      final job = await _readJob(fixture.jobId);
      final asset = await _readAsset(fixture.assetId);

      expect(job['status'], 'processing');
      expect(job['locked_by'], 'integration-worker-a');
      expect(asset['processing_status'], 'processing');
    });

    test('only one worker can claim the same pending job', () async {
      final results = await Future.wait([
        repository.claimNextJob(workerId: 'integration-worker-a'),
        repository.claimNextJob(workerId: 'integration-worker-b'),
      ]);

      final successfulClaims = results.whereType<Map<String, dynamic>>();

      expect(successfulClaims, hasLength(1));

      final job = await _readJob(fixture.jobId);
      expect(job['status'], 'processing');
      expect(
        ['integration-worker-a', 'integration-worker-b'],
        contains(job['locked_by']),
      );
      expect(_intValue(job['attempts']), 1);
    });

    test('renews a lease only for its current owner', () async {
      final claimed = await repository.claimNextJob(
        workerId: 'integration-worker-a',
      );

      expect(claimed, isNotNull);

      final wrongOwnerResult = await repository.renewJobLease(
        jobId: fixture.jobId,
        workerId: 'integration-worker-b',
      );

      expect(wrongOwnerResult, isFalse);

      final ownerResult = await repository.renewJobLease(
        jobId: fixture.jobId,
        workerId: 'integration-worker-a',
      );

      expect(ownerResult, isTrue);

      await database.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET locked_until = CURRENT_TIMESTAMP - INTERVAL '1 second'
          WHERE id = @jobId
        '''),
        parameters: {'jobId': fixture.jobId},
      );

      final expiredLeaseResult = await repository.renewJobLease(
        jobId: fixture.jobId,
        workerId: 'integration-worker-a',
      );

      expect(expiredLeaseResult, isFalse);
    });

    test('reclaims an expired lease and increments attempts', () async {
      await database.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET
            status = 'processing',
            attempts = 1,
            locked_by = 'old-worker',
            locked_until = CURRENT_TIMESTAMP - INTERVAL '1 second'
          WHERE id = @jobId
        '''),
        parameters: {'jobId': fixture.jobId},
      );

      await database.execute(
        Sql.named('''
          UPDATE public.media_assets
          SET processing_status = 'processing'
          WHERE id = @assetId
        '''),
        parameters: {'assetId': fixture.assetId},
      );

      final claimed = await repository.claimNextJob(
        workerId: 'replacement-worker',
      );

      expect(claimed, isNotNull);
      expect(_intValue(claimed!['attempts']), 2);

      final job = await _readJob(fixture.jobId);

      expect(job['status'], 'processing');
      expect(job['locked_by'], 'replacement-worker');
      expect(_intValue(job['attempts']), 2);
    });

    test(
      'completes a job and persists master and thumbnail variants',
      () async {
        await repository.claimNextJob(
          workerId: 'integration-worker-a',
        );

        final completed = await repository.completeJob(
          jobId: fixture.jobId,
          workerId: 'integration-worker-a',
          finalSizeBytes: 1200,
          finalChecksum: _checksum,
          finalMimeType: 'image/webp',
          width: 800,
          height: 600,
          variants: const [
            MediaVariantRecord(
              variantKey: 'master',
              storageKey: 'integration/master.webp',
              mimeType: 'image/webp',
              sizeBytes: 1200,
              width: 800,
              height: 600,
              checksumSha256: _checksum,
            ),
            MediaVariantRecord(
              variantKey: 'thumbnail',
              storageKey: 'integration/thumbnail.webp',
              mimeType: 'image/webp',
              sizeBytes: 250,
              width: 320,
              height: 240,
              checksumSha256: _checksum,
            ),
          ],
        );

        expect(completed, isTrue);

        final job = await _readJob(fixture.jobId);
        final asset = await _readAsset(fixture.assetId);
        final variants = await database.execute(
          Sql.named('''
          SELECT variant_key, storage_key
          FROM public.media_variants
          WHERE media_asset_id = @assetId
          ORDER BY variant_key
        '''),
          parameters: {'assetId': fixture.assetId},
        );

        expect(job['status'], 'completed');
        expect(job['locked_by'], isNull);
        expect(job['locked_until'], isNull);
        expect(job['completed_at'], isNotNull);

        expect(asset['processing_status'], 'ready');
        expect(_intValue(asset['size_bytes']), 1200);
        expect(asset['mime_type'], 'image/webp');
        expect(_intValue(asset['width']), 800);
        expect(_intValue(asset['height']), 600);

        expect(variants, hasLength(2));
        expect(
          variants.map((row) => row.toColumnMap()['variant_key']).toSet(),
          {'master', 'thumbnail'},
        );
      },
    );

    test(
      'returns false when a different worker tries to complete a job',
      () async {
        await repository.claimNextJob(
          workerId: 'integration-worker-a',
        );

        final completed = await repository.completeJob(
          jobId: fixture.jobId,
          workerId: 'integration-worker-b',
          finalSizeBytes: 1200,
          finalChecksum: _checksum,
          finalMimeType: 'image/webp',
          variants: const [
            MediaVariantRecord(
              variantKey: 'master',
              storageKey: 'integration/wrong-owner.webp',
              mimeType: 'image/webp',
              sizeBytes: 1200,
            ),
          ],
        );

        expect(completed, isFalse);

        final job = await _readJob(fixture.jobId);
        final asset = await _readAsset(fixture.assetId);

        expect(job['status'], 'processing');
        expect(job['locked_by'], 'integration-worker-a');
        expect(asset['processing_status'], 'processing');
      },
    );

    test('schedules a retry after a non-terminal failure', () async {
      await repository.claimNextJob(
        workerId: 'integration-worker-a',
      );

      final failed = await repository.failJob(
        jobId: fixture.jobId,
        workerId: 'integration-worker-a',
        error: 'Temporary processing failure',
        retryDelay: Duration.zero,
      );

      expect(failed, isTrue);

      final job = await _readJob(fixture.jobId);
      final asset = await _readAsset(fixture.assetId);

      expect(job['status'], 'pending');
      expect(job['locked_by'], isNull);
      expect(job['locked_until'], isNull);
      expect(job['last_error'], 'Temporary processing failure');
      expect(asset['processing_status'], 'processing');
    });

    test('marks the job and asset failed after the final attempt', () async {
      await database.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET max_attempts = 1
          WHERE id = @jobId
        '''),
        parameters: {'jobId': fixture.jobId},
      );

      await repository.claimNextJob(
        workerId: 'integration-worker-a',
      );

      final failed = await repository.failJob(
        jobId: fixture.jobId,
        workerId: 'integration-worker-a',
        error: 'Permanent processing failure',
        retryDelay: Duration.zero,
      );

      expect(failed, isTrue);

      final job = await _readJob(fixture.jobId);
      final asset = await _readAsset(fixture.assetId);

      expect(job['status'], 'failed');
      expect(job['locked_by'], isNull);
      expect(job['locked_until'], isNull);
      expect(job['last_error'], 'Permanent processing failure');
      expect(asset['processing_status'], 'failed');
    });

    test(
      'rolls back job and asset updates if variant insertion fails',
      () async {
        final otherFixture = await _createFixture();

        try {
          await database.execute(
            Sql.named('''
            INSERT INTO public.media_variants (
              media_asset_id,
              variant_key,
              storage_key,
              mime_type,
              size_bytes
            )
            VALUES (
              @assetId,
              'master',
              'integration/shared-storage-key.webp',
              'image/webp',
              100
            )
          '''),
            parameters: {'assetId': otherFixture.assetId},
          );

          await repository.claimNextJob(
            workerId: 'integration-worker-a',
          );

          await expectLater(
            repository.completeJob(
              jobId: fixture.jobId,
              workerId: 'integration-worker-a',
              finalSizeBytes: 1200,
              finalChecksum: _checksum,
              finalMimeType: 'image/webp',
              variants: const [
                MediaVariantRecord(
                  variantKey: 'master',
                  storageKey: 'integration/shared-storage-key.webp',
                  mimeType: 'image/webp',
                  sizeBytes: 1200,
                ),
              ],
            ),
            throwsA(anything),
          );

          final job = await _readJob(fixture.jobId);
          final asset = await _readAsset(fixture.assetId);

          expect(job['status'], 'processing');
          expect(job['locked_by'], 'integration-worker-a');
          expect(asset['processing_status'], 'processing');

          final variantCount = await _count(
            '''
          SELECT COUNT(*) AS total
          FROM public.media_variants
          WHERE media_asset_id = @assetId
        ''',
            {'assetId': fixture.assetId},
          );

          expect(variantCount, 0);
        } finally {
          await otherFixture.dispose();
        }
      },
    );

    test('marks an exhausted expired lease as failed', () async {
      await database.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET
            status = 'processing',
            attempts = max_attempts,
            locked_by = 'expired-worker',
            locked_until = CURRENT_TIMESTAMP - INTERVAL '1 second'
          WHERE id = @jobId
        '''),
        parameters: {'jobId': fixture.jobId},
      );

      await database.execute(
        Sql.named('''
          UPDATE public.media_assets
          SET processing_status = 'processing'
          WHERE id = @assetId
        '''),
        parameters: {'assetId': fixture.assetId},
      );

      final claimed = await repository.claimNextJob(
        workerId: 'replacement-worker',
      );

      expect(claimed, isNull);

      final job = await _readJob(fixture.jobId);
      final asset = await _readAsset(fixture.assetId);

      expect(job['status'], 'failed');
      expect(job['locked_by'], isNull);
      expect(job['locked_until'], isNull);
      expect(job['last_error'], isNotNull);
      expect(asset['processing_status'], 'failed');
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
        WHERE media_asset_id = @assetId
      '''),
      parameters: {'assetId': assetId},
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
        DELETE FROM public.media_upload_sessions
        WHERE session_key = @sessionKey
      '''),
      parameters: {'sessionKey': sessionKey},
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
  final username = 'rjtest$suffix';
  final sessionKey = 'integration-$suffix';
  final temporaryStorageKey = 'temporary/integration-$suffix';
  final permanentStorageKey = 'assets/integration-$suffix';

  final userResult = await database.execute(
    Sql.named('''
      INSERT INTO public.users (
        username,
        display_name
      )
      VALUES (
        @username,
        'Media Integration Test'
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
        original_checksum_sha256
      )
      VALUES (
        @userId,
        'image',
        'pending',
        @storageKey,
        'image/jpeg',
        5,
        5,
        @checksum
      )
      RETURNING id
    '''),
    parameters: {
      'userId': userId,
      'storageKey': permanentStorageKey,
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
        status,
        completed_media_asset_id,
        expires_at
      )
      VALUES (
        @sessionKey,
        @userId,
        'image',
        'image/jpeg',
        5,
        5,
        1024,
        @temporaryStorageKey,
        'completed',
        @assetId,
        CURRENT_TIMESTAMP + INTERVAL '1 day'
      )
    '''),
    parameters: {
      'sessionKey': sessionKey,
      'userId': userId,
      'temporaryStorageKey': temporaryStorageKey,
      'assetId': assetId,
    },
  );

  final jobResult = await database.execute(
    Sql.named('''
      INSERT INTO public.media_processing_jobs (
        media_asset_id
      )
      VALUES (@assetId)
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

Future<int> _count(
  String query,
  Map<String, Object?> parameters,
) async {
  final result = await database.execute(
    Sql.named(query),
    parameters: parameters,
  );

  return _intValue(result.first.toColumnMap()['total']);
}

int _intValue(Object? value) => (value as num).toInt();
