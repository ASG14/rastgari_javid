import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/core/di/app_services.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/media/application/media_read_service.dart';
import 'package:backend/src/features/media/data/media_read_repository.dart';
import 'package:dart_frog/dart_frog.dart';

final mediaReadService = MediaReadService(
  repository: const MediaReadRepository(),
  storage: appServices.mediaStorage,
);

/// Delivers an authorized media asset or one of its variants.
Future<Response> onRequest(
  RequestContext context,
  String assetId,
) async {
  final method = context.request.method.value;

  if (method != 'GET' && method != 'HEAD') {
    return Response.json(
      statusCode: 405,
      headers: {'Allow': 'GET, HEAD'},
      body: {'error': 'این متد پشتیبانی نمی‌شود.'},
    );
  }

  final parsedAssetId = int.tryParse(assetId);

  if (parsedAssetId == null || parsedAssetId < 1) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'شناسه رسانه معتبر نیست.'},
    );
  }

  late final int? currentUserId;

  try {
    currentUserId = await optionalUserId(context);
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Media delivery authentication failed.',
      error: error,
      stackTrace: stackTrace,
      name: 'media.read.auth',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'بررسی هویت کاربر با خطا مواجه شد.'},
    );
  }

  final variantKey = context.request.uri.queryParameters['variant'] ?? 'master';

  try {
    final media = await mediaReadService.getReadableMedia(
      mediaAssetId: parsedAssetId,
      currentUserId: currentUserId,
      variantKey: variantKey,
    );

    final size = (media['size_bytes'] as num).toInt();
    final storageKey = media['storage_key'] as String;

    final safeMimeType = _safeMimeType(
      mediaType: media['media_type'] as String,
      declaredMimeType: media['mime_type'] as String,
    );

    final rangeHeader = context.request.headers['range'];
    final range = _parseRange(rangeHeader, size);

    if (rangeHeader != null && range == null) {
      return Response(
        statusCode: 416,
        headers: {
          'Accept-Ranges': 'bytes',
          'Content-Range': 'bytes */$size',
          'Cache-Control': 'private, no-store',
          'X-Content-Type-Options': 'nosniff',
        },
      );
    }

    final start = range?.start ?? 0;
    final end = range?.endExclusive ?? size;
    final contentLength = end - start;
    final isPartial = range != null;

    final headers = <String, String>{
      'Content-Type': safeMimeType,
      'Content-Length': contentLength.toString(),
      'Accept-Ranges': 'bytes',
      'Cache-Control': 'private, no-store',
      'X-Content-Type-Options': 'nosniff',
      'Content-Disposition': _isInlineSafe(safeMimeType)
          ? 'inline'
          : 'attachment',
      'Cross-Origin-Resource-Policy': 'same-site',
    };

    if (isPartial) {
      headers['Content-Range'] = 'bytes $start-${end - 1}/$size';
    }

    return Response.stream(
      statusCode: isPartial ? 206 : 200,
      headers: headers,
      body: method == 'HEAD'
          ? const Stream<List<int>>.empty()
          : mediaReadService.read(
              storageKey: storageKey,
              start: start,
              end: end,
            ),
    );
  } on MediaReadException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Failed to deliver media asset $parsedAssetId.',
      error: error,
      stackTrace: stackTrace,
      name: 'media.read',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'دریافت رسانه با خطا مواجه شد.'},
    );
  }
}

/// Parses a single HTTP byte range.
/// Multiple ranges are intentionally unsupported.
_ByteRange? _parseRange(String? header, int totalSize) {
  if (header == null) return null;

  final match = RegExp(
    r'^bytes=(\d*)-(\d*)$',
    caseSensitive: false,
  ).firstMatch(header.trim());

  if (match == null) return null;

  final startText = match.group(1)!;
  final endText = match.group(2)!;

  if (startText.isEmpty && endText.isEmpty) {
    return null;
  }

  if (startText.isEmpty) {
    final suffixLength = int.tryParse(endText);

    if (suffixLength == null || suffixLength <= 0) {
      return null;
    }

    final start = suffixLength >= totalSize ? 0 : totalSize - suffixLength;

    return _ByteRange(
      start: start,
      endExclusive: totalSize,
    );
  }

  final start = int.tryParse(startText);

  if (start == null || start < 0 || start >= totalSize) {
    return null;
  }

  final endInclusive = endText.isEmpty ? totalSize - 1 : int.tryParse(endText);

  if (endInclusive == null || endInclusive < start) {
    return null;
  }

  final boundedEnd = endInclusive >= totalSize ? totalSize - 1 : endInclusive;

  return _ByteRange(
    start: start,
    endExclusive: boundedEnd + 1,
  );
}

/// Restricts browser-interpretable MIME types to known media formats.
String _safeMimeType({
  required String mediaType,
  required String declaredMimeType,
}) {
  final normalized = declaredMimeType.toLowerCase().trim();

  const allowed = <String, Set<String>>{
    'image': {
      'image/jpeg',
      'image/png',
      'image/webp',
      'image/gif',
      'image/avif',
      'image/bmp',
      'image/tiff',
    },
    'video': {
      'video/mp4',
      'video/webm',
      'video/quicktime',
      'video/ogg',
    },
    'audio': {
      'audio/mpeg',
      'audio/mp4',
      'audio/aac',
      'audio/ogg',
      'audio/wav',
      'audio/webm',
      'audio/flac',
      'audio/x-wav',
    },
  };

  if (allowed[mediaType]?.contains(normalized) == true) {
    return normalized;
  }

  return 'application/octet-stream';
}

bool _isInlineSafe(String mimeType) {
  return mimeType.startsWith('image/') ||
      mimeType.startsWith('video/') ||
      mimeType.startsWith('audio/');
}

class _ByteRange {
  const _ByteRange({
    required this.start,
    required this.endExclusive,
  });

  final int start;
  final int endExclusive;
}
