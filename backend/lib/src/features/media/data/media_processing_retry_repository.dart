import 'package:backend/src/core/database/database_pool.dart';
import 'package:postgres/postgres.dart';

/// Coordinates safe manual retries of permanently failed media jobs.
class MediaProcessingRetryRepository {
  const MediaProcessingRetryRepository();

  /// Returns the source metadata when a failed job is eligible for retry.
  ///
  /// A job is eligible only after its previous generated files have been
  /// completely cleaned up and its original upload session still exists.
  Future<Map<String, dynamic>?> getRetryCandidate({
    required int jobId,
  }) async {
    _validateJobId(jobId);

    final result = await database.execute(
      Sql.named('''
        SELECT
          jobs.id AS job_id,
          assets.id AS media_asset_id,
          assets.storage_key,
          assets.original_size_bytes,
          assets.original_checksum_sha256,
          uploads.temporary_storage_key AS source_storage_key,
          uploads.expected_size_bytes,
          uploads.expected_checksum_sha256
        FROM public.media_processing_jobs AS jobs
        JOIN public.media_assets AS assets
          ON assets.id = jobs.media_asset_id
        JOIN public.media_upload_sessions AS uploads
          ON uploads.completed_media_asset_id = assets.id
         AND uploads.status = 'completed'
        WHERE jobs.id = @jobId
          AND jobs.status = 'failed'
          AND jobs.cleanup_completed_at IS NOT NULL
          AND jobs.cleanup_locked_by IS NULL
          AND jobs.cleanup_locked_until IS NULL
          AND assets.processing_status = 'failed'
          AND assets.deleted_at IS NULL
        LIMIT 1
      '''),
      parameters: {'jobId': jobId},
    );

    if (result.isEmpty) return null;

    return result.first.toColumnMap();
  }

  /// Requeues an eligible job and resets its processing and cleanup state.
  ///
  /// The original upload session must still reference [sourceStorageKey].
  /// All database changes happen atomically.
  Future<bool> retryFailedJob({
    required int jobId,
    required String sourceStorageKey,
  }) async {
    _validateJobId(jobId);

    if (sourceStorageKey.trim().isEmpty) {
      throw ArgumentError.value(
        sourceStorageKey,
        'sourceStorageKey',
        'Source storage key cannot be empty.',
      );
    }

    return database.runTx((session) async {
      final eligible = await session.execute(
        Sql.named('''
          SELECT
            jobs.id,
            assets.id AS media_asset_id
          FROM public.media_processing_jobs AS jobs
          JOIN public.media_assets AS assets
            ON assets.id = jobs.media_asset_id
          JOIN public.media_upload_sessions AS uploads
            ON uploads.completed_media_asset_id = assets.id
           AND uploads.status = 'completed'
           AND uploads.temporary_storage_key = @sourceStorageKey
          WHERE jobs.id = @jobId
            AND jobs.status = 'failed'
            AND jobs.cleanup_completed_at IS NOT NULL
            AND jobs.cleanup_locked_by IS NULL
            AND jobs.cleanup_locked_until IS NULL
            AND assets.processing_status = 'failed'
            AND assets.deleted_at IS NULL
          LIMIT 1
          FOR UPDATE OF jobs, assets, uploads
        '''),
        parameters: {
          'jobId': jobId,
          'sourceStorageKey': sourceStorageKey,
        },
      );

      if (eligible.isEmpty) return false;

      final mediaAssetId =
          (eligible.first.toColumnMap()['media_asset_id'] as num).toInt();

      final updatedJob = await session.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET
            status = 'pending',
            attempts = 0,
            available_at = CURRENT_TIMESTAMP,
            locked_by = NULL,
            locked_until = NULL,
            last_error = NULL,
            cleanup_locked_by = NULL,
            cleanup_locked_until = NULL,
            cleanup_attempts = 0,
            cleanup_available_at = CURRENT_TIMESTAMP,
            cleanup_last_error = NULL,
            cleanup_completed_at = NULL,
            completed_at = NULL,
            updated_at = CURRENT_TIMESTAMP
          WHERE id = @jobId
            AND status = 'failed'
            AND cleanup_completed_at IS NOT NULL
          RETURNING id
        '''),
        parameters: {'jobId': jobId},
      );

      if (updatedJob.isEmpty) {
        throw StateError(
          'The failed media job could not be requeued.',
        );
      }

      final updatedAsset = await session.execute(
        Sql.named('''
          UPDATE public.media_assets
          SET
            processing_status = 'pending',
            updated_at = CURRENT_TIMESTAMP
          WHERE id = @mediaAssetId
            AND processing_status = 'failed'
            AND deleted_at IS NULL
          RETURNING id
        '''),
        parameters: {'mediaAssetId': mediaAssetId},
      );

      if (updatedAsset.isEmpty) {
        throw StateError(
          'The media asset could not be reset for processing.',
        );
      }

      return true;
    });
  }

  void _validateJobId(int jobId) {
    if (jobId < 1) {
      throw ArgumentError.value(
        jobId,
        'jobId',
        'Job ID must be greater than zero.',
      );
    }
  }
}
