import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/core/di/app_services.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/media/data/media_upload_repository.dart';
import 'package:dart_frog/dart_frog.dart';

final mediaUploadService = appServices.mediaUploadService;

/// Finalizes a completed media upload.
Future<Response> onRequest(
  RequestContext context,
  String sessionKey,
) async {
  if (context.request.method.value != 'POST') {
    return Response.json(
      statusCode: 405,
      body: {'error': 'این متد پشتیبانی نمی‌شود.'},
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
      'Media finalization authentication failed.',
      error: error,
      stackTrace: stackTrace,
      name: 'media.upload.finalize',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'بررسی هویت کاربر با خطا مواجه شد.'},
    );
  }

  try {
    final asset = await mediaUploadService.finalizeSession(
      sessionKey: sessionKey,
      userId: userId,
    );

    return Response.json(
      statusCode: 200,
      body: {
        'message': 'فایل با موفقیت ثبت شد.',
        'data': _toJsonSafe(asset),
      },
    );
  } on MediaUploadException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Media upload finalization failed.',
      error: error,
      stackTrace: stackTrace,
      name: 'media.upload.finalize',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'نهایی‌سازی فایل با خطا مواجه شد.'},
    );
  }
}

/// Converts values returned by PostgreSQL into JSON-compatible values.
dynamic _toJsonSafe(dynamic value) {
  if (value == null || value is String || value is num || value is bool) {
    return value;
  }

  if (value is DateTime) {
    return value.toUtc().toIso8601String();
  }

  if (value is Map) {
    return value.map(
      (key, item) => MapEntry(
        key.toString(),
        _toJsonSafe(item),
      ),
    );
  }

  if (value is Iterable) {
    return value.map(_toJsonSafe).toList();
  }

  return value.toString();
}
