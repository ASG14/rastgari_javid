
import 'package:backend/src/core/database/database_pool.dart';
import 'package:postgres/postgres.dart';

/// Coordinates cleanup of files belonging to permanently failed jobs.
class MediaProcessingCleanupRepository {
  const MediaProcessingCleanupRepository();

  Future<Map<String, dynamic>?> claimNextFailedJob({
    required String workerId,
    Duration leaseDuration = const Duration(minutes: 2),
  }) async {
    _validateWorkerId(workerId);
    _validateLeaseDuration(leaseDuration);

    return database.runTx((session) async {
      final result = await session.execute(
        Sql.named('''
          WITH candidate AS (
            SELECT jobs.id
            FROM public.media_processing_jobs AS jobs
            WHERE jobs.status = 'failed'
              AND jobs.cleanup_completed_at IS NULL
              AND jobs.cleanup_available_at <= CURRENT_TIMESTAMP
              AND (
                jobs.cleanup_locked_until IS NULL
                OR jobs.cleanup_locked_until <= CURRENT_TIMESTAMP
              )
            ORDER BY
              jobs.cleanup_available_at ASC,
              jobs.updated_at ASC,
              jobs.id ASC
            LIMIT 1
            FOR UPDATE OF jobs SKIP LOCKED
          ),
          claimed AS (
            UPDATE public.media_processing_jobs AS jobs
            SET
              cleanup_locked_by = @workerId,
              cleanup_locked_until = CURRENT_TIMESTAMP
                + (@leaseSeconds * INTERVAL '1 second'),
              cleanup_attempts = jobs.cleanup_attempts + 1,
              updated_at = CURRENT_TIMESTAMP
            FROM candidate
            WHERE jobs.id = candidate.id
            RETURNING
              jobs.id,
              jobs.media_asset_id,
              jobs.cleanup_attempts,
              jobs.cleanup_locked_until
          )
          SELECT
            claimed.id AS job_id,
            claimed.media_asset_id,
            claimed.cleanup_attempts,
            claimed.cleanup_locked_until,
            assets.storage_key
          FROM claimed
          JOIN public.media_assets AS assets
            ON assets.id = claimed.media_asset_id
          LIMIT 1
        '''),
        parameters: {
          'workerId': workerId,
          'leaseSeconds': leaseDuration.inSeconds,
        },
      );

      if (result.isEmpty) return null;

      return result.first.toColumnMap();
    });
  }

  Future<bool> completeCleanup({
    required int jobId,
    required String workerId,
  }) async {
    _validateWorkerId(workerId);

    final result = await database.execute(
      Sql.named('''
        UPDATE public.media_processing_jobs
        SET
          cleanup_completed_at = CURRENT_TIMESTAMP,
          cleanup_locked_by = NULL,
          cleanup_locked_until = NULL,
          cleanup_last_error = NULL,
          updated_at = CURRENT_TIMESTAMP
        WHERE id = @jobId
          AND status = 'failed'
          AND cleanup_locked_by = @workerId
          AND cleanup_locked_until > CURRENT_TIMESTAMP
          AND cleanup_completed_at IS NULL
        RETURNING id
      '''),
      parameters: {
        'jobId': jobId,
        'workerId': workerId,
      },
    );

    return result.isNotEmpty;
  }

  Future<bool> failCleanup({
    required int jobId,
    required String workerId,
    required String error,
    Duration retryDelay = const Duration(minutes: 5),
  }) async {
    _validateWorkerId(workerId);

    if (retryDelay.isNegative) {
      throw ArgumentError.value(
        retryDelay,
        'retryDelay',
        'Retry delay cannot be negative.',
      );
    }

    final normalizedError = error.length <= 4000
        ? error
        : error.substring(0, 4000);

    final result = await database.execute(
      Sql.named('''
        UPDATE public.media_processing_jobs
        SET
          cleanup_locked_by = NULL,
          cleanup_locked_until = NULL,
          cleanup_available_at = CURRENT_TIMESTAMP
            + (@retrySeconds * INTERVAL '1 second'),
          cleanup_last_error = @error,
          updated_at = CURRENT_TIMESTAMP
        WHERE id = @jobId
          AND status = 'failed'
          AND cleanup_locked_by = @workerId
          AND cleanup_locked_until > CURRENT_TIMESTAMP
          AND cleanup_completed_at IS NULL
        RETURNING id
      '''),
      parameters: {
        'jobId': jobId,
        'workerId': workerId,
        'retrySeconds': retryDelay.inSeconds,
        'error': normalizedError,
      },
    );

    return result.isNotEmpty;
  }

  void _validateWorkerId(String workerId) {
    if (workerId.trim().isEmpty || workerId.length > 120) {
      throw ArgumentError.value(
        workerId,
        'workerId',
        'Worker ID must contain between 1 and 120 characters.',
      );
    }
  }

  void _validateLeaseDuration(Duration duration) {
    if (duration.inSeconds < 1) {
      throw ArgumentError.value(
        duration,
        'leaseDuration',
        'Lease duration must be at least one second.',
      );
    }
  }
}
