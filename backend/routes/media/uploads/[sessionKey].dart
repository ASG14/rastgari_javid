
import 'dart:developer' as developer;
import 'dart:typed_data';

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/core/di/app_services.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/media/application/media_upload_service.dart';
import 'package:backend/src/features/media/data/media_upload_repository.dart';
import 'package:dart_frog/dart_frog.dart';

final mediaUploadService = appServices.mediaUploadService;

/// Handles upload status and chunk transfer.
Future<Response> onRequest(
  RequestContext context,
  String sessionKey,
) async {
  final method = context.request.method.value;

  if (method != 'GET' && method != 'PUT') {
    return Response.json(
      statusCode: 405,
      body: {'error': 'این متد پشتیبانی نمی‌شود.'},
    );
  }

  if (!RegExp(r'^[A-Za-z0-9_-]{40,50}$').hasMatch(sessionKey)) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'شناسه نشست آپلود معتبر نیست.'},
    );
  }

  late final int userId;

  try {
    userId = await requireUserId(context);
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Media upload authentication failed.',
      error: error,
      stackTrace: stackTrace,
      name: 'media.upload',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'بررسی هویت کاربر با خطا مواجه شد.'},
    );
  }

  if (method == 'GET') {
    return _getStatus(
      sessionKey: sessionKey,
      userId: userId,
    );
  }

  return _putChunk(
    context: context,
    sessionKey: sessionKey,
    userId: userId,
  );
}

Future<Response> _getStatus({
  required String sessionKey,
  required int userId,
}) async {
  try {
    final session = await mediaUploadService.getSession(
      sessionKey: sessionKey,
      userId: userId,
    );

    return Response.json(
      body: {'data': session},
    );
  } on MediaUploadException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Failed to retrieve upload status.',
      error: error,
      stackTrace: stackTrace,
      name: 'media.upload.status',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'دریافت وضعیت آپلود با خطا مواجه شد.'},
    );
  }
}

Future<Response> _putChunk({
  required RequestContext context,
  required String sessionKey,
  required int userId,
}) async {
  final offsetHeader = context.request.headers['upload-offset'];
  final contentLengthHeader = context.request.headers['content-length'];

  final offset = int.tryParse(offsetHeader ?? '');
  final contentLength = int.tryParse(contentLengthHeader ?? '');

  if (offset == null || offset < 0) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'هدر Upload-Offset معتبر نیست.'},
    );
  }

  if (contentLength == null || contentLength <= 0) {
    return Response.json(
      statusCode: 411,
      body: {'error': 'هدر Content-Length الزامی است.'},
    );
  }

  if (contentLength > MediaUploadService.chunkSize) {
    return Response.json(
      statusCode: 413,
      body: {'error': 'اندازه قطعه از حد مجاز بیشتر است.'},
    );
  }

  final builder = BytesBuilder(copy: false);
  var receivedLength = 0;

  try {
    await for (final part in context.request.bytes()) {
      receivedLength += part.length;

      if (receivedLength > contentLength ||
          receivedLength > MediaUploadService.chunkSize) {
        return Response.json(
          statusCode: 413,
          body: {'error': 'اندازه محتوای ارسالی بیشتر از مقدار مجاز است.'},
        );
      }

      builder.add(part);
    }
  } catch (error, stackTrace) {
    developer.log(
      'Failed to read upload chunk.',
      error: error,
      stackTrace: stackTrace,
      name: 'media.upload.chunk',
    );

    return Response.json(
      statusCode: 400,
      body: {'error': 'دریافت قطعه فایل کامل نشد.'},
    );
  }

  if (receivedLength != contentLength) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'اندازه واقعی قطعه با Content-Length مطابقت ندارد.'},
    );
  }

  final bytes = Uint8List.fromList(builder.takeBytes());

  try {
    final session = await mediaUploadService.appendChunk(
      sessionKey: sessionKey,
      userId: userId,
      offset: offset,
      bytes: bytes,
    );

    return Response.json(
      body: {
        'message': 'قطعه فایل با موفقیت دریافت شد.',
        'data': session,
      },
    );
  } on MediaUploadException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Failed to store upload chunk.',
      error: error,
      stackTrace: stackTrace,
      name: 'media.upload.chunk',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'ذخیره قطعه فایل با خطا مواجه شد.'},
    );
  }
}
