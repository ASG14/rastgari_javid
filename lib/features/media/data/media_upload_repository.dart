import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/api_config.dart';

class MediaUploadRepository {
  MediaUploadRepository({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  static const int chunkSize = 4 * 1024 * 1024;
  static const Duration processingTimeout = Duration(minutes: 3);
  static const Duration pollingInterval = Duration(seconds: 2);

  Future<int> uploadFile({
    required PlatformFile file,
    required String token,
    void Function(int uploadedBytes, int totalBytes)? onProgress,
  }) async {
    if (token.isEmpty) {
      throw const MediaUploadException('نشست کاربری معتبر نیست.');
    }

    // file_picker 12 و 13:
    // readStream حذف شده و باید از readAsByteStream استفاده شود.
    final Stream<Uint8List> stream;

    try {
      stream = file.readAsByteStream();
    } catch (_) {
      throw MediaUploadException(
        'امکان خواندن فایل ${file.name} فراهم نشد. دوباره فایل را انتخاب کن.',
      );
    }

    // در نسخه 13، size حذف شده است.
    // lengthSync در صورت نبود مقدار، از length استفاده می‌کند.
    final fileSize = file.lengthSync() ?? await file.length();

    if (fileSize == null || fileSize <= 0) {
      throw MediaUploadException(
        'اندازه فایل ${file.name} قابل تشخیص نیست یا فایل خالی است.',
      );
    }

    final mediaType = _mediaType(file.name);
    final mimeType = _mimeType(file.name);

    final session = await _createSession(
      token: token,
      filename: file.name,
      mediaType: mediaType,
      mimeType: mimeType,
      fileSize: fileSize,
    );

    final sessionKey = session['session_key'];

    if (sessionKey is! String || sessionKey.isEmpty) {
      throw const MediaUploadException('سرور شناسه نشست آپلود را برنگرداند.');
    }

    final serverChunkSize = session['chunk_size_bytes'];
    final effectiveChunkSize = serverChunkSize is num
        ? serverChunkSize.toInt()
        : chunkSize;

    if (effectiveChunkSize <= 0 || effectiveChunkSize > chunkSize) {
      throw const MediaUploadException(
        'اندازه قطعه ارسالی از طرف سرور معتبر نیست.',
      );
    }

    var uploadedBytes = 0;

    await for (final chunk in _chunkStream(stream, effectiveChunkSize)) {
      await _sendChunk(
        token: token,
        sessionKey: sessionKey,
        offset: uploadedBytes,
        chunk: chunk,
      );

      uploadedBytes += chunk.length;
      onProgress?.call(uploadedBytes, fileSize);
    }

    if (uploadedBytes != fileSize) {
      throw MediaUploadException(
        'اندازه فایل ${file.name} با مقدار مورد انتظار مطابقت ندارد.',
      );
    }

    final asset = await _finalizeSession(token: token, sessionKey: sessionKey);

    final rawAssetId = asset['id'];

    if (rawAssetId is! num || rawAssetId < 1) {
      throw const MediaUploadException(
        'شناسه رسانه پس از نهایی‌سازی معتبر نیست.',
      );
    }

    final assetId = rawAssetId.toInt();

    await _waitUntilReady(token: token, assetId: assetId);

    return assetId;
  }

  Future<Map<String, dynamic>> _createSession({
    required String token,
    required String filename,
    required String mediaType,
    required String mimeType,
    required int fileSize,
  }) async {
    final response = await _client.post(
      _uri('/media/uploads'),
      headers: _jsonHeaders(token),
      body: jsonEncode({
        'media_type': mediaType,
        'mime_type': mimeType,
        'expected_size_bytes': fileSize,
        'filename': filename,
      }),
    );

    final decoded = _decodeResponse(response);

    if (response.statusCode != 201) {
      throw MediaUploadException(
        _errorMessage(decoded, 'ایجاد نشست آپلود ناموفق بود.'),
        statusCode: response.statusCode,
      );
    }

    final data = decoded['data'];

    if (data is! Map) {
      throw const MediaUploadException('پاسخ ایجاد نشست آپلود معتبر نیست.');
    }

    return Map<String, dynamic>.from(data);
  }

  Future<void> _sendChunk({
    required String token,
    required String sessionKey,
    required int offset,
    required Uint8List chunk,
  }) async {
    final response = await _client.put(
      _uri('/media/uploads/$sessionKey'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/octet-stream',
        'Accept': 'application/json',
        'Upload-Offset': offset.toString(),
        'Content-Length': chunk.length.toString(),
      },
      body: chunk,
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = _tryDecode(response.bodyBytes);

      throw MediaUploadException(
        _errorMessage(decoded, 'ارسال بخشی از فایل ناموفق بود.'),
        statusCode: response.statusCode,
      );
    }
  }

  Future<Map<String, dynamic>> _finalizeSession({
    required String token,
    required String sessionKey,
  }) async {
    final response = await _client.post(
      _uri('/media/uploads/$sessionKey/complete'),
      headers: _jsonHeaders(token),
    );

    final decoded = _decodeResponse(response);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MediaUploadException(
        _errorMessage(decoded, 'نهایی‌سازی فایل ناموفق بود.'),
        statusCode: response.statusCode,
      );
    }

    final data = decoded['data'];

    if (data is! Map) {
      throw const MediaUploadException('پاسخ نهایی‌سازی رسانه معتبر نیست.');
    }

    return Map<String, dynamic>.from(data);
  }

  Future<void> _waitUntilReady({
    required String token,
    required int assetId,
  }) async {
    final deadline = DateTime.now().add(processingTimeout);

    while (DateTime.now().isBefore(deadline)) {
      final response = await _client.head(
        _uri('/media/$assetId'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        return;
      }

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const MediaUploadException(
          'دسترسی به رسانه تأیید نشد. دوباره وارد حساب کاربری شو.',
        );
      }

      if (response.statusCode != 404 &&
          response.statusCode != 409 &&
          response.statusCode < 500) {
        throw MediaUploadException(
          'بررسی وضعیت آماده‌شدن رسانه ناموفق بود. '
          'کد پاسخ: ${response.statusCode}',
          statusCode: response.statusCode,
        );
      }

      await Future<void>.delayed(pollingInterval);
    }

    throw const MediaUploadException(
      'پردازش رسانه بیش از زمان مجاز طول کشید. '
      'Worker بک‌اند را بررسی کن و دوباره تلاش کن.',
    );
  }

  Stream<Uint8List> _chunkStream(
    Stream<List<int>> source,
    int targetSize,
  ) async* {
    final builder = BytesBuilder(copy: false);
    var bufferedBytes = 0;

    await for (final part in source) {
      var offset = 0;

      while (offset < part.length) {
        final remaining = targetSize - bufferedBytes;
        final available = part.length - offset;
        final take = min(remaining, available);

        builder.add(part.sublist(offset, offset + take));

        bufferedBytes += take;
        offset += take;

        if (bufferedBytes == targetSize) {
          yield builder.takeBytes();
          bufferedBytes = 0;
        }
      }
    }

    if (bufferedBytes > 0) {
      yield builder.takeBytes();
    }
  }

  String _mediaType(String filename) {
    final extension = _extension(filename);

    if (_imageExtensions.contains(extension)) {
      return 'image';
    }

    if (_videoExtensions.contains(extension)) {
      return 'video';
    }

    throw MediaUploadException('فرمت فایل $filename پشتیبانی نمی‌شود.');
  }

  String _mimeType(String filename) {
    final extension = _extension(filename);

    const mimeTypes = <String, String>{
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'webp': 'image/webp',
      'gif': 'image/gif',
      'avif': 'image/avif',
      'bmp': 'image/bmp',
      'mp4': 'video/mp4',
      'm4v': 'video/mp4',
      'mov': 'video/quicktime',
      'webm': 'video/webm',
      'ogv': 'video/ogg',
    };

    final mimeType = mimeTypes[extension];

    if (mimeType == null) {
      throw MediaUploadException('نوع فایل $filename پشتیبانی نمی‌شود.');
    }

    return mimeType;
  }

  String _extension(String filename) {
    final index = filename.lastIndexOf('.');

    if (index < 0 || index == filename.length - 1) {
      return '';
    }

    return filename.substring(index + 1).toLowerCase();
  }

  Uri _uri(String path) {
    return Uri.parse('${ApiConfig.baseUrl}$path');
  }

  Map<String, String> _jsonHeaders(String token) {
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
    };
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    final decoded = _tryDecode(response.bodyBytes);

    if (decoded is! Map<String, dynamic>) {
      throw ApiMediaResponseException(
        'پاسخ سرور در قالب مورد انتظار نیست.',
        statusCode: response.statusCode,
      );
    }

    return decoded;
  }

  dynamic _tryDecode(List<int> bytes) {
    try {
      return jsonDecode(utf8.decode(bytes));
    } catch (_) {
      return null;
    }
  }

  String _errorMessage(Map<String, dynamic>? response, String fallback) {
    final error = response?['error'];

    return error is String && error.isNotEmpty ? error : fallback;
  }

  static const Set<String> _imageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'avif',
    'bmp',
  };

  static const Set<String> _videoExtensions = {
    'mp4',
    'm4v',
    'mov',
    'webm',
    'ogv',
  };

  void close() {
    _client.close();
  }
}

class MediaUploadException implements Exception {
  const MediaUploadException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiMediaResponseException extends MediaUploadException {
  const ApiMediaResponseException(super.message, {super.statusCode});
}
