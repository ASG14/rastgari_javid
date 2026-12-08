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
        'data': asset,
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
