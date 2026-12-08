import 'package:backend/src/core/database/database_pool.dart';
import 'package:postgres/postgres.dart';

/// Metadata for a generated media variant.
class MediaVariantRecord {
  const MediaVariantRecord({
    required this.variantKey,
    required this.storageKey,
    required this.mimeType,
    required this.sizeBytes,
    this.width,
    this.height,
    this.checksumSha256,
  });

  final String variantKey;
  final String storageKey;
  final String mimeType;
  final int sizeBytes;
  final int? width;
  final int? height;
  final String? checksumSha256;
}

/// Handles the database queue used by asynchronous media processors.
class MediaProcessingJobRepository {
  /// Claims the next available media job for the specified worker.
  ///
  /// Jobs with expired leases can be reclaimed by another worker.
  /// Returns null when no eligible job is available.
  Future<Map<String, dynamic>?> claimNextJob({
    required String workerId,
    Duration leaseDuration = const Duration(minutes: 10),
  }) async {
    _validateWorkerId(workerId);
    _validateLeaseDuration(leaseDuration);

    return database.runTx((session) async {
      await session.execute(
        Sql.named('''
          WITH exhausted_jobs AS (
            UPDATE public.media_processing_jobs
            SET
              status = 'failed',
              locked_by = NULL,
              locked_until = NULL,
              last_error = COALESCE(
                last_error,
                'Processing lease expired after maximum attempts.'
              ),
              updated_at = CURRENT_TIMESTAMP
            WHERE status = 'processing'
              AND locked_until <= CURRENT_TIMESTAMP
              AND attempts >= max_attempts
            RETURNING media_asset_id
          )
          UPDATE public.media_assets AS assets
          SET
            processing_status = 'failed',
            updated_at = CURRENT_TIMESTAMP
          FROM exhausted_jobs
          WHERE assets.id = exhausted_jobs.media_asset_id
        '''),
      );

      final result = await session.execute(
        Sql.named('''
          WITH candidate AS (
            SELECT id
            FROM public.media_processing_jobs
            WHERE
              (
                status = 'pending'
                AND available_at <= CURRENT_TIMESTAMP
              )
              OR
              (
                status = 'processing'
                AND locked_until <= CURRENT_TIMESTAMP
                AND attempts < max_attempts
              )
            ORDER BY available_at ASC, created_at ASC, id ASC
            LIMIT 1
            FOR UPDATE SKIP LOCKED
          ),
          claimed AS (
            UPDATE public.media_processing_jobs AS jobs
            SET
              status = 'processing',
              attempts = jobs.attempts + 1,
              locked_by = @workerId,
              locked_until = CURRENT_TIMESTAMP
                + (@leaseSeconds * INTERVAL '1 second'),
              updated_at = CURRENT_TIMESTAMP
            FROM candidate
            WHERE jobs.id = candidate.id
            RETURNING
              jobs.id,
              jobs.media_asset_id,
              jobs.attempts,
              jobs.max_attempts,
              jobs.locked_until
          ),
          updated_asset AS (
            UPDATE public.media_assets AS assets
            SET
              processing_status = 'processing',
              updated_at = CURRENT_TIMESTAMP
            FROM claimed
            WHERE assets.id = claimed.media_asset_id
            RETURNING assets.id
          )
          SELECT
            claimed.id AS job_id,
            claimed.media_asset_id,
            claimed.attempts,
            claimed.max_attempts,
            claimed.locked_until,
            assets.uploaded_by_user_id,
            assets.media_type,
            assets.storage_key,
            assets.mime_type,
            assets.size_bytes,
            assets.checksum_sha256,
            assets.original_size_bytes,
            assets.original_checksum_sha256,
            assets.width,
            assets.height,
            assets.duration_ms,
            uploads.temporary_storage_key AS source_storage_key
          FROM claimed
          JOIN public.media_assets AS assets
            ON assets.id = claimed.media_asset_id
          JOIN updated_asset
            ON updated_asset.id = assets.id
          LEFT JOIN LATERAL (
            SELECT upload_sessions.temporary_storage_key
            FROM public.media_upload_sessions AS upload_sessions
            WHERE upload_sessions.completed_media_asset_id = assets.id
            ORDER BY upload_sessions.updated_at DESC
            LIMIT 1
          ) AS uploads ON TRUE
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

  /// Renews the active lease owned by [workerId].
  Future<bool> renewJobLease({
    required int jobId,
    required String workerId,
    Duration leaseDuration = const Duration(minutes: 10),
  }) async {
    _validateWorkerId(workerId);
    _validateLeaseDuration(leaseDuration);

    final result = await database.execute(
      Sql.named('''
        UPDATE public.media_processing_jobs
        SET
          locked_until = CURRENT_TIMESTAMP
            + (@leaseSeconds * INTERVAL '1 second'),
          updated_at = CURRENT_TIMESTAMP
        WHERE id = @jobId
          AND status = 'processing'
          AND locked_by = @workerId
          AND locked_until > CURRENT_TIMESTAMP
        RETURNING id
      '''),
      parameters: {
        'jobId': jobId,
        'workerId': workerId,
        'leaseSeconds': leaseDuration.inSeconds,
      },
    );

    return result.isNotEmpty;
  }

  /// Marks a job as completed and persists its generated variants.
  ///
  /// All database changes happen atomically.
  Future<bool> completeJob({
    required int jobId,
    required String workerId,
    required int finalSizeBytes,
    required String finalChecksum,
    required String finalMimeType,
    required List<MediaVariantRecord> variants,
    int? width,
    int? height,
  }) {
    _validateWorkerId(workerId);

    if (finalSizeBytes <= 0) {
      throw ArgumentError.value(
        finalSizeBytes,
        'finalSizeBytes',
        'Final file size must be greater than zero.',
      );
    }

    if (!_isValidChecksum(finalChecksum)) {
      throw ArgumentError.value(
        finalChecksum,
        'finalChecksum',
        'Final checksum must be a SHA-256 hexadecimal string.',
      );
    }

    if (finalMimeType.trim().isEmpty) {
      throw ArgumentError.value(
        finalMimeType,
        'finalMimeType',
      );
    }

    if ((width != null && width <= 0) || (height != null && height <= 0)) {
      throw ArgumentError(
        'Image dimensions must be greater than zero.',
      );
    }

    if (variants.isEmpty) {
      throw ArgumentError(
        'At least the master variant must be provided.',
      );
    }

    final variantKeys = <String>{};
    final storageKeys = <String>{};

    for (final variant in variants) {
      if (variant.variantKey.trim().isEmpty || variant.variantKey.length > 40) {
        throw ArgumentError.value(
          variant.variantKey,
          'variantKey',
        );
      }

      if (!variantKeys.add(variant.variantKey)) {
        throw ArgumentError(
          'Duplicate media variant key: ${variant.variantKey}',
        );
      }

      if (variant.storageKey.trim().isEmpty ||
          !storageKeys.add(variant.storageKey)) {
        throw ArgumentError(
          'Invalid or duplicate media variant storage key.',
        );
      }

      if (variant.sizeBytes <= 0) {
        throw ArgumentError.value(
          variant.sizeBytes,
          'variant.sizeBytes',
        );
      }

      if (variant.mimeType.trim().isEmpty) {
        throw ArgumentError.value(
          variant.mimeType,
          'variant.mimeType',
        );
      }

      if ((variant.width != null && variant.width! <= 0) ||
          (variant.height != null && variant.height! <= 0)) {
        throw ArgumentError(
          'Variant dimensions must be greater than zero.',
        );
      }

      if (variant.checksumSha256 != null &&
          !_isValidChecksum(variant.checksumSha256!)) {
        throw ArgumentError(
          'Variant checksum is invalid.',
        );
      }
    }

    if (!variantKeys.contains('master')) {
      throw ArgumentError(
        'The master variant is required.',
      );
    }

    return database.runTx((session) async {
      final result = await session.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET
            status = 'completed',
            completed_at = CURRENT_TIMESTAMP,
            locked_by = NULL,
            locked_until = NULL,
            last_error = NULL,
            updated_at = CURRENT_TIMESTAMP
          WHERE id = @jobId
            AND status = 'processing'
            AND locked_by = @workerId
            AND locked_until > CURRENT_TIMESTAMP
          RETURNING media_asset_id
        '''),
        parameters: {
          'jobId': jobId,
          'workerId': workerId,
        },
      );

      if (result.isEmpty) return false;

      final mediaAssetId = (result.first.toColumnMap()['media_asset_id'] as num)
          .toInt();

      final assetResult = await session.execute(
        Sql.named('''
          UPDATE public.media_assets
          SET
            processing_status = 'ready',
            size_bytes = @sizeBytes,
            checksum_sha256 = @checksum,
            mime_type = @mimeType,
            width = @width,
            height = @height,
            updated_at = CURRENT_TIMESTAMP
          WHERE id = @mediaAssetId
            AND processing_status = 'processing'
          RETURNING id
        '''),
        parameters: {
          'mediaAssetId': mediaAssetId,
          'sizeBytes': finalSizeBytes,
          'checksum': finalChecksum.toLowerCase(),
          'mimeType': finalMimeType,
          'width': width,
          'height': height,
        },
      );

      if (assetResult.isEmpty) {
        throw StateError(
          'The media asset could not be marked as ready.',
        );
      }

      for (final variant in variants) {
        await session.execute(
          Sql.named('''
            INSERT INTO public.media_variants (
              media_asset_id,
              variant_key,
              storage_key,
              mime_type,
              size_bytes,
              width,
              height,
              checksum_sha256
            )
            VALUES (
              @mediaAssetId,
              @variantKey,
              @storageKey,
              @mimeType,
              @sizeBytes,
              @width,
              @height,
              @checksum
            )
            ON CONFLICT (media_asset_id, variant_key)
            DO UPDATE SET
              storage_key = EXCLUDED.storage_key,
              mime_type = EXCLUDED.mime_type,
              size_bytes = EXCLUDED.size_bytes,
              width = EXCLUDED.width,
              height = EXCLUDED.height,
              checksum_sha256 = EXCLUDED.checksum_sha256
          '''),
          parameters: {
            'mediaAssetId': mediaAssetId,
            'variantKey': variant.variantKey,
            'storageKey': variant.storageKey,
            'mimeType': variant.mimeType,
            'sizeBytes': variant.sizeBytes,
            'width': variant.width,
            'height': variant.height,
            'checksum': variant.checksumSha256?.toLowerCase(),
          },
        );
      }

      return true;
    });
  }

  /// Records a processing failure and schedules a retry when possible.
  Future<bool> failJob({
    required int jobId,
    required String workerId,
    required String error,
    Duration retryDelay = const Duration(minutes: 2),
  }) {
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

    return database.runTx((session) async {
      final lockedResult = await session.execute(
        Sql.named('''
          SELECT
            id,
            media_asset_id,
            attempts,
            max_attempts
          FROM public.media_processing_jobs
          WHERE id = @jobId
            AND status = 'processing'
            AND locked_by = @workerId
            AND locked_until > CURRENT_TIMESTAMP
          FOR UPDATE
        '''),
        parameters: {
          'jobId': jobId,
          'workerId': workerId,
        },
      );

      if (lockedResult.isEmpty) return false;

      final job = lockedResult.first.toColumnMap();

      final attempts = (job['attempts'] as num).toInt();
      final maxAttempts = (job['max_attempts'] as num).toInt();
      final mediaAssetId = (job['media_asset_id'] as num).toInt();

      final isTerminalFailure = attempts >= maxAttempts;

      await session.execute(
        Sql.named('''
          UPDATE public.media_processing_jobs
          SET
            status = @status,
            available_at = CURRENT_TIMESTAMP
              + (@retryDelaySeconds * INTERVAL '1 second'),
            locked_by = NULL,
            locked_until = NULL,
            last_error = @lastError,
            updated_at = CURRENT_TIMESTAMP
          WHERE id = @jobId
        '''),
        parameters: {
          'jobId': jobId,
          'status': isTerminalFailure ? 'failed' : 'pending',
          'retryDelaySeconds': retryDelay.inSeconds,
          'lastError': normalizedError,
        },
      );

      if (isTerminalFailure) {
        await session.execute(
          Sql.named('''
            UPDATE public.media_assets
            SET
              processing_status = 'failed',
              updated_at = CURRENT_TIMESTAMP
            WHERE id = @mediaAssetId
          '''),
          parameters: {
            'mediaAssetId': mediaAssetId,
          },
        );
      }

      return true;
    });
  }

  bool _isValidChecksum(String checksum) {
    return RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(checksum);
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
