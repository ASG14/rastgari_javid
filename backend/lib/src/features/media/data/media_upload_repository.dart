
import 'package:backend/src/core/database/database_pool.dart';
import 'package:postgres/postgres.dart';

/// Represents an upload-related application error.
class MediaUploadException implements Exception {
  /// Creates an upload exception.
  const MediaUploadException(
    this.message, {
    this.statusCode = 400,
  });

  /// User-facing error message.
  final String message;

  /// HTTP status code.
  final int statusCode;

  @override
  String toString() => message;
}

/// Handles persistent resumable upload sessions.
class MediaUploadRepository {
  /// Creates the repository.
  const MediaUploadRepository();

  /// Creates a new upload session.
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

  /// Retrieves an upload session owned by [userId].
  ///
  /// Returns null when the session does not exist or belongs to
  /// another user. This avoids leaking other users' session IDs.
  Future<Map<String, dynamic>?> getOwnedSession({
    required String sessionKey,
    required int userId,
  }) async {
    final result = await database.execute(
      Sql.named('''
        SELECT
          session_key,
          media_type,
          original_filename,
          declared_mime_type,
          expected_size_bytes,
          received_size_bytes,
          chunk_size_bytes,
          status,
          expires_at,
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

  /// Appends one chunk while holding a PostgreSQL row lock.
  ///
  /// The callback writes the bytes to storage before the database
  /// advances the committed offset.
  Future<Map<String, dynamic>> appendChunk({
    required String sessionKey,
    required int userId,
    required int offset,
    required int chunkLength,
    required Future<void> Function(int committedOffset) writeChunk,
  }) {
    return database.runTx((session) async {
      final result = await session.execute(
        Sql.named('''
          SELECT
            session_key,
            expected_size_bytes,
            received_size_bytes,
            chunk_size_bytes,
            temporary_storage_key,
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
        await session.execute(
          Sql.named('''
            UPDATE public.media_upload_sessions
            SET
              status = 'expired',
              updated_at = CURRENT_TIMESTAMP
            WHERE session_key = @sessionKey
          '''),
          parameters: {'sessionKey': sessionKey},
        );

        throw const MediaUploadException(
          'مهلت این نشست آپلود به پایان رسیده است.',
          statusCode: 410,
        );
      }

      final expectedSize = row['expected_size_bytes'] as int;
      final committedOffset = row['received_size_bytes'] as int;
      final chunkSize = row['chunk_size_bytes'] as int;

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
    });
  }
}
