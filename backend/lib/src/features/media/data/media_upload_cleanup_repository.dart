import 'package:backend/src/core/database/database_pool.dart';
import 'package:postgres/postgres.dart';

/// Coordinates distributed cleanup of expired media upload sessions.
class MediaUploadCleanupRepository {
  const MediaUploadCleanupRepository();

  Future<Map<String, dynamic>?> claimNextExpiredSession({
    required String workerId,
    Duration leaseDuration = const Duration(minutes: 2),
  }) async {
    _validateWorkerId(workerId);
    _validateLeaseDuration(leaseDuration);

    final result = await database.execute(
      Sql.named('''
        WITH candidate AS (
          SELECT session_key
          FROM public.media_upload_sessions
          WHERE expires_at <= CURRENT_TIMESTAMP
            AND status IN (
              'created',
              'uploading',
              'uploaded',
              'expired'
            )
            AND cleanup_completed_at IS NULL
            AND cleanup_available_at <= CURRENT_TIMESTAMP
            AND (
              cleanup_locked_until IS NULL
              OR cleanup_locked_until <= CURRENT_TIMESTAMP
            )
          ORDER BY
            cleanup_available_at ASC,
            expires_at ASC,
            created_at ASC
          LIMIT 1
          FOR UPDATE SKIP LOCKED
        ),
        claimed AS (
          UPDATE public.media_upload_sessions AS sessions
          SET
            cleanup_locked_by = @workerId,
            cleanup_locked_until = CURRENT_TIMESTAMP
              + (@leaseSeconds * INTERVAL '1 second'),
            cleanup_attempts = cleanup_attempts + 1,
            updated_at = CURRENT_TIMESTAMP
          FROM candidate
          WHERE sessions.session_key = candidate.session_key
          RETURNING
            sessions.session_key,
            sessions.temporary_storage_key,
            sessions.cleanup_attempts,
            sessions.cleanup_locked_until
        )
        SELECT *
        FROM claimed
        LIMIT 1
      '''),
      parameters: {
        'workerId': workerId,
        'leaseSeconds': leaseDuration.inSeconds,
      },
    );

    if (result.isEmpty) return null;

    return result.first.toColumnMap();
  }

  /// Marks cleanup as completed only while the worker still owns the lease.
  Future<bool> completeCleanup({
    required String sessionKey,
    required String workerId,
  }) async {
    _validateWorkerId(workerId);

    final result = await database.execute(
      Sql.named('''
        UPDATE public.media_upload_sessions
        SET
          cleanup_completed_at = CURRENT_TIMESTAMP,
          cleanup_locked_by = NULL,
          cleanup_locked_until = NULL,
          cleanup_last_error = NULL,
          updated_at = CURRENT_TIMESTAMP
        WHERE session_key = @sessionKey
          AND cleanup_locked_by = @workerId
          AND cleanup_locked_until > CURRENT_TIMESTAMP
          AND cleanup_completed_at IS NULL
        RETURNING session_key
      '''),
      parameters: {
        'sessionKey': sessionKey,
        'workerId': workerId,
      },
    );

    return result.isNotEmpty;
  }

  /// Releases a failed cleanup claim and schedules another attempt.
  Future<bool> failCleanup({
    required String sessionKey,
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
        UPDATE public.media_upload_sessions
        SET
          cleanup_locked_by = NULL,
          cleanup_locked_until = NULL,
          cleanup_available_at = CURRENT_TIMESTAMP
            + (@retrySeconds * INTERVAL '1 second'),
          cleanup_last_error = @error,
          updated_at = CURRENT_TIMESTAMP
        WHERE session_key = @sessionKey
          AND cleanup_locked_by = @workerId
          AND cleanup_completed_at IS NULL
        RETURNING session_key
      '''),
      parameters: {
        'sessionKey': sessionKey,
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
