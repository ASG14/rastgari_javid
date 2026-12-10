import 'package:backend/src/core/database/database_pool.dart';
import 'package:postgres/postgres.dart';

/// Provides a read-only snapshot of the media infrastructure health.
class MediaProcessingHealthRepository {
  const MediaProcessingHealthRepository();

  Future<Map<String, int>> getSnapshot() async {
    final result = await database.execute(
      Sql.named('''
        SELECT
          (
            SELECT COUNT(*)
            FROM public.media_processing_jobs
            WHERE status = 'pending'
          ) AS pending_jobs,

          (
            SELECT COUNT(*)
            FROM public.media_processing_jobs
            WHERE status = 'pending'
              AND available_at <= CURRENT_TIMESTAMP
          ) AS due_pending_jobs,

          (
            SELECT COUNT(*)
            FROM public.media_processing_jobs
            WHERE status = 'processing'
          ) AS processing_jobs,

          (
            SELECT COUNT(*)
            FROM public.media_processing_jobs
            WHERE status = 'processing'
              AND locked_until <= CURRENT_TIMESTAMP
          ) AS expired_processing_leases,

          (
            SELECT COUNT(*)
            FROM public.media_processing_jobs
            WHERE status = 'failed'
          ) AS failed_jobs,

          (
            SELECT COUNT(*)
            FROM public.media_processing_jobs
            WHERE status = 'failed'
              AND cleanup_completed_at IS NULL
          ) AS processing_cleanup_pending,

          (
            SELECT COUNT(*)
            FROM public.media_processing_jobs
            WHERE status = 'failed'
              AND cleanup_completed_at IS NULL
              AND cleanup_available_at <= CURRENT_TIMESTAMP
              AND (
                cleanup_locked_until IS NULL
                OR cleanup_locked_until <= CURRENT_TIMESTAMP
              )
          ) AS processing_cleanup_due,

          (
            SELECT COUNT(*)
            FROM public.media_processing_jobs
            WHERE status = 'failed'
              AND cleanup_completed_at IS NULL
              AND cleanup_locked_until > CURRENT_TIMESTAMP
          ) AS processing_cleanup_leased,

          (
            SELECT COALESCE(
              FLOOR(
                EXTRACT(
                  EPOCH FROM (
                    CURRENT_TIMESTAMP - MIN(created_at)
                  )
                )
              ),
              0
            )
            FROM public.media_processing_jobs
            WHERE status = 'pending'
          ) AS oldest_pending_age_seconds,

          (
            SELECT COUNT(*)
            FROM public.media_upload_sessions
            WHERE status IN (
              'created',
              'uploading',
              'uploaded',
              'expired'
            )
              AND expires_at <= CURRENT_TIMESTAMP
              AND cleanup_completed_at IS NULL
          ) AS upload_cleanup_pending,

          (
            SELECT COUNT(*)
            FROM public.media_upload_sessions
            WHERE status IN (
              'created',
              'uploading',
              'uploaded',
              'expired'
            )
              AND expires_at <= CURRENT_TIMESTAMP
              AND cleanup_completed_at IS NULL
              AND cleanup_available_at <= CURRENT_TIMESTAMP
              AND (
                cleanup_locked_until IS NULL
                OR cleanup_locked_until <= CURRENT_TIMESTAMP
              )
          ) AS upload_cleanup_due,

          (
            SELECT COUNT(*)
            FROM public.media_upload_sessions
            WHERE status IN (
              'created',
              'uploading',
              'uploaded',
              'expired'
            )
              AND expires_at <= CURRENT_TIMESTAMP
              AND cleanup_completed_at IS NULL
              AND cleanup_locked_until > CURRENT_TIMESTAMP
          ) AS upload_cleanup_leased
      '''),
    );

    if (result.isEmpty) {
      throw StateError(
        'Could not retrieve media infrastructure health snapshot.',
      );
    }

    final row = result.first.toColumnMap();

    return {
      for (final entry in row.entries)
        entry.key: _toInt(
          entry.value,
          column: entry.key,
        ),
    };
  }

  int _toInt(
    Object? value, {
    required String column,
  }) {
    if (value == null) {
      throw StateError(
        'Unexpected null database value for column "$column".',
      );
    }

    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    if (value is BigInt) {
      return value.toInt();
    }

    if (value is String) {
      final parsedInt = int.tryParse(value);

      if (parsedInt != null) {
        return parsedInt;
      }

      final parsedDouble = double.tryParse(value);

      if (parsedDouble != null && parsedDouble.isFinite) {
        return parsedDouble.toInt();
      }
    }

    throw StateError(
      'Unexpected database value for column "$column": '
      '$value (${value.runtimeType}).',
    );
  }
}
