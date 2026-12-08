import 'package:backend/src/features/media/data/media_read_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';

/// Represents a media delivery error.
class MediaReadException implements Exception {
  const MediaReadException(
    this.message, {
    this.statusCode = 404,
  });

  final String message;
  final int statusCode;

  @override
  String toString() => message;
}

/// Provides authorized access to processed media objects.
class MediaReadService {
  MediaReadService({
    required MediaReadRepository repository,
    required MediaStorage storage,
  }) : _repository = repository,
       _storage = storage;

  final MediaReadRepository _repository;
  final MediaStorage _storage;

  static final RegExp _variantPattern = RegExp(
    r'^[a-z][a-z0-9_-]{0,39}$',
  );

  /// Returns metadata for a media object the viewer may access.
  Future<Map<String, dynamic>> getReadableMedia({
    required int mediaAssetId,
    required int? currentUserId,
    String variantKey = 'master',
  }) async {
    if (mediaAssetId < 1) {
      throw const MediaReadException(
        'شناسه رسانه معتبر نیست.',
        statusCode: 400,
      );
    }

    if (currentUserId != null && currentUserId < 1) {
      throw const MediaReadException(
        'شناسه کاربر معتبر نیست.',
        statusCode: 401,
      );
    }

    if (!_variantPattern.hasMatch(variantKey)) {
      throw const MediaReadException(
        'نوع نسخه رسانه معتبر نیست.',
        statusCode: 400,
      );
    }

    final media = await _repository.getReadableMedia(
      mediaAssetId: mediaAssetId,
      currentUserId: currentUserId,
      variantKey: variantKey,
    );

    if (media == null) {
      throw const MediaReadException(
        'رسانه پیدا نشد یا اجازه دسترسی به آن را ندارید.',
        statusCode: 404,
      );
    }

    final storageKey = media['storage_key'] as String;
    final actualLength = await _storage.length(storageKey);

    if (actualLength == null) {
      throw const MediaReadException(
        'فایل رسانه در فضای ذخیره‌سازی پیدا نشد.',
        statusCode: 404,
      );
    }

    final expectedLength = (media['size_bytes'] as num).toInt();

    if (actualLength != expectedLength) {
      throw const MediaReadException(
        'فایل ذخیره‌شده با اطلاعات ثبت‌شده مطابقت ندارد.',
        statusCode: 500,
      );
    }

    return {
      'media_asset_id': media['media_asset_id'],
      'media_type': media['media_type'],
      'variant_key': media['variant_key'],
      'storage_key': storageKey,
      'mime_type': media['mime_type'],
      'size_bytes': expectedLength,
      'width': media['width'],
      'height': media['height'],
      'checksum_sha256': media['checksum_sha256'],
    };
  }

  /// Streams a byte range from an authorized media object.
  Stream<List<int>> read({
    required String storageKey,
    required int start,
    required int end,
  }) {
    return _storage.read(
      storageKey,
      start: start,
      end: end,
    );
  }
}
