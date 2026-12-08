
import 'package:backend/src/core/database/database_pool.dart';
import 'package:postgres/postgres.dart';

/// Represents an upload-related application error.
class MediaUploadException implements Exception {
  const MediaUploadException(
    this.message, {
    this.statusCode = 400,
  });

  final String message;
  final int statusCode;

  @override
  String toString() => message;
}

/// Handles persistent resumable upload sessions.
class MediaUploadRepository {
  const MediaUploadRepository();

  Future<Map<String, dynamic>> createSession({
    required String sessionKey,
    required int userId,
    required String mediaType,
    required String? originalFilename,
    required String mimeType,
    required int expectedSize,
    required int chunkSize,
    required String temporaryStorageKey,
    required String? checksum,
    required DateTime expiresAt,
  }) async {
    final result = await database.execute(
      Sql.named('''
        INSERT INTO public.media_upload_sessions (
          session_key,
          uploaded_by_user_id,
          media_type,
          original_filename,
          declared_mime_type,
          expected_size_bytes,
          chunk_size_bytes,
          temporary_storage_key,
          expected_checksum_sha256,
          expires_at
        )
        VALUES (
          @sessionKey,
          @userId,
          @mediaType,
          @filename,
          @mimeType,
          @expectedSize,
          @chunkSize,
          @temporaryKey,
          @checksum,
          @expiresAt
        )
        RETURNING
          session_key,
          media_type,
          original_filename,
          declared_mime_type,
          expected_size_bytes,
          received_size_bytes,
          chunk_size_bytes,
          status,
          expires_at,
          created_at
      '''),
      parameters: {
        'sessionKey': sessionKey,
        'userId': userId,
        'mediaType': mediaType,
        'filename': originalFilename,
        'mimeType': mimeType,
        'expectedSize': expectedSize,
        'chunkSize': chunkSize,
        'temporaryKey': temporaryStorageKey,
        'checksum': checksum,
        'expiresAt': expiresAt,
      },
    );

    return result.first.toColumnMap();
  }

  Future<Map<String, dynamic>?> getOwnedSession({
    required String sessionKey,
    required int userId,
  }) async {
    final result = await database.execute(
      Sql.named('''
        SELECT
          session_key,
          uploaded_by_user_id,
          media_type,
          original_filename,
          declared_mime_type,
          expected_size_bytes,
          received_size_bytes,
          chunk_size_bytes,
          temporary_storage_key,
          expected_checksum_sha256,
          status,
          expires_at,
          completed_media_asset_id,
          created_at,
          updated_at
        FROM public.media_upload_sessions
        WHERE session_key = @sessionKey
          AND uploaded_by_user_id = @userId
        LIMIT 1
      '''),
      parameters: {
        'sessionKey': sessionKey,
        'userId': userId,
      },
    );

    if (result.isEmpty) return null;

    return result.first.toColumnMap();
  }

  Future<Map<String, dynamic>> appendChunk({
    required String sessionKey,
    required int userId,
    required int offset,
    required int chunkLength,
    required Future<void> Function(int committedOffset) writeChunk,
  }) {
    return database
        .runTx((session) async {
          final result = await session.execute(
            Sql.named('''
              SELECT
                session_key,
                expected_size_bytes,
                received_size_bytes,
                chunk_size_bytes,
                status,
                expires_at
              FROM public.media_upload_sessions
              WHERE session_key = @sessionKey
                AND uploaded_by_user_id = @userId
              FOR UPDATE
            '''),
            parameters: {
              'sessionKey': sessionKey,
              'userId': userId,
            },
          );

          if (result.isEmpty) {
            throw const MediaUploadException(
              'نشست آپلود پیدا نشد.',
              statusCode: 404,
            );
          }

          final row = result.first.toColumnMap();
          final status = row['status'] as String;

          if (status != 'created' && status != 'uploading') {
            throw const MediaUploadException(
              'این نشست در وضعیت دریافت فایل نیست.',
              statusCode: 409,
            );
          }

          final expiresAt = DateTime.parse(
            row['expires_at'].toString(),
          ).toUtc();

          if (expiresAt.isBefore(DateTime.now().toUtc())) {
            // Return a sentinel so the transaction can commit
            // the expired state instead of rolling it back.
            await session.execute(
              Sql.named('''
                UPDATE public.media_upload_sessions
                SET
                  status = 'expired',
                  updated_at = CURRENT_TIMESTAMP
                WHERE session_key = @sessionKey
              '''),
              parameters: {
                'sessionKey': sessionKey,
              },
            );

            return {'_expired': true};
          }

          final expectedSize =
              (row['expected_size_bytes'] as num).toInt();

          final committedOffset =
              (row['received_size_bytes'] as num).toInt();

          final chunkSize =
              (row['chunk_size_bytes'] as num).toInt();

          if (offset != committedOffset) {
            throw MediaUploadException(
              'موقعیت ارسال معتبر نیست. '
              'موقعیت مورد انتظار: $committedOffset',
              statusCode: 409,
            );
          }

          if (chunkLength <= 0 || chunkLength > chunkSize) {
            throw const MediaUploadException(
              'اندازه قطعه ارسالی معتبر نیست.',
              statusCode: 413,
            );
          }

          final remaining = expectedSize - committedOffset;

          if (remaining <= 0) {
            throw const MediaUploadException(
              'تمام فایل دریافت شده است.',
              statusCode: 409,
            );
          }

          final requiredChunkLength = remaining < chunkSize
              ? remaining
              : chunkSize;

          if (chunkLength != requiredChunkLength) {
            throw MediaUploadException(
              'اندازه قطعه باید دقیقاً '
              '$requiredChunkLength بایت باشد.',
              statusCode: 400,
            );
          }

          await writeChunk(committedOffset);

          final newOffset = committedOffset + chunkLength;

          final updateResult = await session.execute(
            Sql.named('''
              UPDATE public.media_upload_sessions
              SET
                received_size_bytes = @received,
                status = CASE
                  WHEN @received = expected_size_bytes
                    THEN 'uploaded'
                  ELSE 'uploading'
                END,
                updated_at = CURRENT_TIMESTAMP
              WHERE session_key = @sessionKey
              RETURNING
                session_key,
                expected_size_bytes,
                received_size_bytes,
                chunk_size_bytes,
                status,
                expires_at
            '''),
            parameters: {
              'received': newOffset,
              'sessionKey': sessionKey,
            },
          );

          return updateResult.first.toColumnMap();
        })
        .then((result) {
          if (result['_expired'] == true) {
            throw const MediaUploadException(
              'مهلت این نشست آپلود به پایان رسیده است.',
              statusCode: 410,
            );
          }

          return result;
        });
  }

  /// Creates the media asset and processing job.
  ///
  /// The uploaded source file remains in temporary storage.
  /// This method only performs database operations.
  ///
  /// Repeated finalization requests return the existing asset.
  Future<Map<String, dynamic>> finalizeSession({
    required String sessionKey,
    required int userId,
    required String permanentStorageKey,
    required String? checksum,
  }) {
    return database
        .runTx((session) async {
          final selected = await session.execute(
            Sql.named('''
              SELECT
                session_key,
                media_type,
                declared_mime_type,
                expected_size_bytes,
                received_size_bytes,
                temporary_storage_key,
                expected_checksum_sha256,
                status,
                expires_at,
                completed_media_asset_id
              FROM public.media_upload_sessions
              WHERE session_key = @sessionKey
                AND uploaded_by_user_id = @userId
              FOR UPDATE
            '''),
            parameters: {
              'sessionKey': sessionKey,
              'userId': userId,
            },
          );

          if (selected.isEmpty) {
            throw const MediaUploadException(
              'نشست آپلود پیدا نشد.',
              statusCode: 404,
            );
          }

          final upload = selected.first.toColumnMap();
          final status = upload['status'] as String;

          // Idempotency: return the asset created by the first request.
          // This check intentionally happens before checksum validation.
          if (status == 'completed') {
            final assetId =
                (upload['completed_media_asset_id'] as num).toInt();

            final existing = await session.execute(
              Sql.named('''
                SELECT
                  id,
                  media_type,
                  mime_type,
                  size_bytes,
                  processing_status,
                  storage_key,
                  created_at
                FROM public.media_assets
                WHERE id = @assetId
                  AND uploaded_by_user_id = @userId
                  AND deleted_at IS NULL
                LIMIT 1
              '''),
              parameters: {
                'assetId': assetId,
                'userId': userId,
              },
            );

            if (existing.isEmpty) {
              throw StateError(
                'Completed upload has no corresponding media asset.',
              );
            }

            return {
              ...existing.first.toColumnMap(),
              'already_completed': true,
            };
          }

          final expiresAt = DateTime.parse(
            upload['expires_at'].toString(),
          ).toUtc();

          if (expiresAt.isBefore(DateTime.now().toUtc())) {
            await session.execute(
              Sql.named('''
                UPDATE public.media_upload_sessions
                SET
                  status = 'expired',
                  updated_at = CURRENT_TIMESTAMP
                WHERE session_key = @sessionKey
              '''),
              parameters: {
                'sessionKey': sessionKey,
              },
            );

            return {'_expired': true};
          }

          if (status != 'uploaded') {
            throw const MediaUploadException(
              'فایل هنوز به‌طور کامل دریافت نشده است.',
              statusCode: 409,
            );
          }

          final expectedSize =
              (upload['expected_size_bytes'] as num).toInt();

          final receivedSize =
              (upload['received_size_bytes'] as num).toInt();

          if (expectedSize != receivedSize) {
            throw const MediaUploadException(
              'اندازه فایل دریافت‌شده معتبر نیست.',
              statusCode: 409,
            );
          }

          if (checksum == null ||
              !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(checksum)) {
            throw const MediaUploadException(
              'Checksum فایل معتبر نیست.',
              statusCode: 422,
            );
          }

          final expectedChecksum =
              upload['expected_checksum_sha256'] as String?;

          if (expectedChecksum != null &&
              expectedChecksum.toLowerCase() !=
                  checksum.toLowerCase()) {
            throw const MediaUploadException(
              'Checksum فایل با مقدار اعلام‌شده مطابقت ندارد.',
              statusCode: 422,
            );
          }

          // IMPORTANT:
          // Do not move or rename the physical source file here.
          // The worker will read temporary_storage_key and produce
          // the canonical output at permanentStorageKey.
          final insertedAsset = await session.execute(
            Sql.named('''
              INSERT INTO public.media_assets (
                uploaded_by_user_id,
                media_type,
                processing_status,
                storage_key,
                mime_type,
                size_bytes,
                checksum_sha256,
                storage_provider,
                original_size_bytes,
                original_checksum_sha256,
                visibility
              )
              VALUES (
                @userId,
                @mediaType,
                'pending',
                @storageKey,
                @mimeType,
                @sizeBytes,
                @checksum,
                'local',
                @sizeBytes,
                @checksum,
                'private'
              )
              RETURNING
                id,
                media_type,
                mime_type,
                size_bytes,
                processing_status,
                storage_key,
                created_at
            '''),
            parameters: {
              'userId': userId,
              'mediaType': upload['media_type'],
              'storageKey': permanentStorageKey,
              'mimeType': upload['declared_mime_type'],
              'sizeBytes': expectedSize,
              'checksum': checksum,
            },
          );

          final asset = insertedAsset.first.toColumnMap();
          final assetId = (asset['id'] as num).toInt();

          await session.execute(
            Sql.named('''
              INSERT INTO public.media_processing_jobs (
                media_asset_id
              )
              VALUES (@assetId)
            '''),
            parameters: {
              'assetId': assetId,
            },
          );

          await session.execute(
            Sql.named('''
              UPDATE public.media_upload_sessions
              SET
                status = 'completed',
                completed_media_asset_id = @assetId,
                updated_at = CURRENT_TIMESTAMP
              WHERE session_key = @sessionKey
            '''),
            parameters: {
              'assetId': assetId,
              'sessionKey': sessionKey,
            },
          );

          return {
            ...asset,
            'already_completed': false,
          };
        })
        .then((result) {
          if (result['_expired'] == true) {
            throw const MediaUploadException(
              'مهلت این نشست آپلود به پایان رسیده است.',
              statusCode: 410,
            );
          }

          return result;
        });
  }
}
