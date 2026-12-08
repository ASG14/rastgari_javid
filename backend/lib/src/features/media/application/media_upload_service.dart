import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:backend/src/features/media/data/media_upload_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';

/// Application service for resumable media uploads.
class MediaUploadService {
  MediaUploadService({
    required MediaUploadRepository repository,
    required MediaStorage storage,
  }) : _repository = repository,
       _storage = storage;

  final MediaUploadRepository _repository;
  final MediaStorage _storage;

  static const int chunkSize = 4 * 1024 * 1024;

  static const int maxImageSize = 20 * 1024 * 1024;
  static const int maxAudioSize = 250 * 1024 * 1024;
  static const int maxVideoSize = 1024 * 1024 * 1024;

  static const Duration sessionLifetime = Duration(hours: 24);

  static const Set<String> supportedMediaTypes = {
    'image',
    'video',
    'audio',
  };

  Future<Map<String, dynamic>> createSession({
    required int userId,
    required String mediaType,
    required String mimeType,
    required int expectedSize,
    String? originalFilename,
    String? checksum,
  }) async {
    if (userId < 1) {
      throw const MediaUploadException(
        'شناسه کاربر معتبر نیست.',
        statusCode: 401,
      );
    }

    if (!supportedMediaTypes.contains(mediaType)) {
      throw const MediaUploadException(
        'نوع رسانه پشتیبانی نمی‌شود.',
      );
    }

    if (!_isValidMimeType(mimeType) ||
        !_mimeMatchesMediaType(mimeType, mediaType)) {
      throw const MediaUploadException(
        'نوع محتوای فایل معتبر نیست.',
      );
    }

    if (expectedSize <= 0 || expectedSize > _maximumSize(mediaType)) {
      throw MediaUploadException(
        'اندازه فایل باید بیشتر از صفر و حداکثر '
        '${_maximumSize(mediaType)} بایت باشد.',
        statusCode: 413,
      );
    }

    final normalizedChecksum = checksum?.trim().toLowerCase();

    if (normalizedChecksum != null &&
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(normalizedChecksum)) {
      throw const MediaUploadException(
        'Checksum فایل معتبر نیست.',
      );
    }

    final filename = _normalizeFilename(originalFilename);
    final sessionKey = _generateSessionKey();

    final temporaryKey = 'temporary/uploads/$userId/$sessionKey.upload';

    final expiresAt = DateTime.now().toUtc().add(sessionLifetime);

    await _storage.create(temporaryKey);

    try {
      final session = await _repository.createSession(
        sessionKey: sessionKey,
        userId: userId,
        mediaType: mediaType,
        originalFilename: filename,
        mimeType: mimeType,
        expectedSize: expectedSize,
        chunkSize: chunkSize,
        temporaryStorageKey: temporaryKey,
        checksum: normalizedChecksum,
        expiresAt: expiresAt,
      );

      return _publicSession(session);
    } catch (_) {
      await _storage.delete(temporaryKey);
      rethrow;
    }
  }

  Future<Map<String, dynamic>> getSession({
    required String sessionKey,
    required int userId,
  }) async {
    final session = await _repository.getOwnedSession(
      sessionKey: sessionKey,
      userId: userId,
    );

    if (session == null) {
      throw const MediaUploadException(
        'نشست آپلود پیدا نشد.',
        statusCode: 404,
      );
    }

    return _publicSession(session);
  }

  Future<Map<String, dynamic>> appendChunk({
    required String sessionKey,
    required int userId,
    required int offset,
    required List<int> bytes,
  }) async {
    if (bytes.isEmpty || bytes.length > chunkSize) {
      throw const MediaUploadException(
        'اندازه قطعه ارسالی معتبر نیست.',
        statusCode: 413,
      );
    }

    final result = await _repository.appendChunk(
      sessionKey: sessionKey,
      userId: userId,
      offset: offset,
      chunkLength: bytes.length,
      writeChunk: (committedOffset) async {
        final session = await _repository.getOwnedSession(
          sessionKey: sessionKey,
          userId: userId,
        );

        if (session == null) {
          throw const MediaUploadException(
            'نشست آپلود پیدا نشد.',
            statusCode: 404,
          );
        }

        final temporaryKey = 'temporary/uploads/$userId/$sessionKey.upload';

        final actualLength = await _storage.length(temporaryKey);

        if (actualLength == null) {
          throw const MediaUploadException(
            'فایل موقت آپلود پیدا نشد.',
            statusCode: 500,
          );
        }

        if (actualLength < committedOffset) {
          throw const MediaUploadException(
            'وضعیت فایل ذخیره‌شده با دیتابیس هماهنگ نیست.',
            statusCode: 500,
          );
        }

        if (actualLength > committedOffset) {
          await _storage.truncate(
            key: temporaryKey,
            length: committedOffset,
          );
        }

        await _storage.append(
          key: temporaryKey,
          offset: committedOffset,
          bytes: bytes,
        );
      },
    );

    return _publicSession(result);
  }

  /// Verifies and finalizes a completely uploaded file.
  Future<Map<String, dynamic>> finalizeSession({
    required String sessionKey,
    required int userId,
  }) async {
    final session = await _repository.getOwnedSession(
      sessionKey: sessionKey,
      userId: userId,
    );

    if (session == null) {
      throw const MediaUploadException(
        'نشست آپلود پیدا نشد.',
        statusCode: 404,
      );
    }

    // The repository handles completed sessions idempotently.
    if (session['status'] == 'completed') {
      return _repository.finalizeSession(
        sessionKey: sessionKey,
        userId: userId,
        permanentStorageKey: '',
        checksum: '',
        promoteObject: (_) async {},
      );
    }

    if (session['status'] != 'uploaded') {
      throw const MediaUploadException(
        'فایل هنوز به‌طور کامل دریافت نشده است.',
        statusCode: 409,
      );
    }

    final expectedSize = (session['expected_size_bytes'] as num).toInt();

    final temporaryKey = session['temporary_storage_key'] as String;

    final actualLength = await _storage.length(temporaryKey);

    if (actualLength == null || actualLength != expectedSize) {
      throw const MediaUploadException(
        'اندازه فایل ذخیره‌شده با اندازه مورد انتظار مطابقت ندارد.',
        statusCode: 422,
      );
    }

    final calculatedChecksum = await sha256
        .bind(_storage.read(temporaryKey))
        .first;

    final checksum = calculatedChecksum.toString();

    final expectedChecksum = session['expected_checksum_sha256'] as String?;

    if (expectedChecksum != null &&
        expectedChecksum.toLowerCase() != checksum) {
      throw const MediaUploadException(
        'Checksum فایل با مقدار اعلام‌شده مطابقت ندارد.',
        statusCode: 422,
      );
    }

    final permanentKey = 'original/$userId/$sessionKey';

    var promoted = false;

    try {
      final result = await _repository.finalizeSession(
        sessionKey: sessionKey,
        userId: userId,
        permanentStorageKey: permanentKey,
        checksum: checksum,
        promoteObject: (key) async {
          await _storage.promote(
            temporaryKey: key,
            destinationKey: permanentKey,
          );
          promoted = true;
        },
      );

      return result;
    } catch (_) {
      // Compensate if the database transaction failed after
      // the physical file was moved.
      if (promoted &&
          await _storage.exists(permanentKey) &&
          !await _storage.exists(temporaryKey)) {
        await _storage.promote(
          temporaryKey: permanentKey,
          destinationKey: temporaryKey,
        );
      }
      rethrow;
    }
  }

  int _maximumSize(String mediaType) {
    switch (mediaType) {
      case 'image':
        return maxImageSize;
      case 'audio':
        return maxAudioSize;
      case 'video':
        return maxVideoSize;
      default:
        return 0;
    }
  }

  bool _isValidMimeType(String mimeType) {
    return RegExp(
      r'^[A-Za-z0-9!#$&^_.+-]+/[A-Za-z0-9!#$&^_.+-]+$',
    ).hasMatch(mimeType);
  }

  bool _mimeMatchesMediaType(
    String mimeType,
    String mediaType,
  ) {
    return mimeType.toLowerCase().startsWith('$mediaType/');
  }

  String? _normalizeFilename(String? filename) {
    if (filename == null) return null;

    final normalized = filename
        .split(RegExp(r'[/\\]'))
        .last
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '')
        .trim();

    if (normalized.isEmpty) return null;

    return normalized.length > 255 ? normalized.substring(0, 255) : normalized;
  }

  String _generateSessionKey() {
    final random = Random.secure();

    final bytes = List<int>.generate(
      32,
      (_) => random.nextInt(256),
    );

    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  Map<String, dynamic> _publicSession(
    Map<String, dynamic> session,
  ) {
    return {
      'session_key': session['session_key'],
      'media_type': session['media_type'],
      'original_filename': session['original_filename'],
      'mime_type': session['declared_mime_type'],
      'expected_size_bytes': session['expected_size_bytes'],
      'received_size_bytes': session['received_size_bytes'],
      'chunk_size_bytes': session['chunk_size_bytes'],
      'status': session['status'],
      'expires_at': session['expires_at']?.toString(),
    };
  }
}
