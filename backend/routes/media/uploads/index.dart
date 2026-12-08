
import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/core/di/app_services.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/media/application/media_upload_service.dart';
import 'package:backend/src/features/media/data/media_upload_repository.dart';
import 'package:dart_frog/dart_frog.dart';

final mediaUploadService = appServices.mediaUploadService;

/// Handles media upload session creation.
Future<Response> onRequest(RequestContext context) async {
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
      'Media upload authentication failed.',
      error: error,
      stackTrace: stackTrace,
      name: 'media.upload.create',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'بررسی هویت کاربر با خطا مواجه شد.'},
    );
  }

  late final Object? decoded;

  try {
    decoded = await context.request.json();
  } catch (_) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'بدنه درخواست باید JSON معتبر باشد.'},
    );
  }

  if (decoded is! Map<String, dynamic>) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'ساختار درخواست نامعتبر است.'},
    );
  }

  final mediaType = decoded['media_type'];
  final mimeType = decoded['mime_type'];
  final expectedSize = decoded['expected_size_bytes'];
  final filename = decoded['filename'];
  final checksum = decoded['checksum_sha256'];

  if (mediaType is! String ||
      mimeType is! String ||
      expectedSize is! int ||
      (filename != null && filename is! String) ||
      (checksum != null && checksum is! String)) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'اطلاعات فایل ارسالی معتبر نیست.'},
    );
  }

  try {
    final session = await mediaUploadService.createSession(
      userId: userId,
      mediaType: mediaType,
      mimeType: mimeType,
      expectedSize: expectedSize,
      originalFilename: filename as String?,
      checksum: checksum as String?,
    );

    return Response.json(
      statusCode: 201,
      body: {
        'message': 'نشست آپلود ایجاد شد.',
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
      'Failed to create media upload session.',
      error: error,
      stackTrace: stackTrace,
      name: 'media.upload.create',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'ایجاد نشست آپلود با خطا مواجه شد.'},
    );
  }
}
