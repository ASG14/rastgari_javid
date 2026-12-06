import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/notifications/application/notification_service.dart';
import 'package:backend/src/features/notifications/data/notification_repository.dart';
import 'package:dart_frog/dart_frog.dart';

final notificationService = NotificationService(NotificationRepository());

Future<Response> onRequest(
  RequestContext context,
  String notificationId,
) async {
  if (context.request.method != HttpMethod.patch) {
    return Response.json(
      statusCode: 405,
      body: {'error': 'این متد پشتیبانی نمی‌شود.'},
    );
  }

  final parsedNotificationId = int.tryParse(notificationId);

  if (parsedNotificationId == null || parsedNotificationId < 1) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'شناسه اعلان معتبر نیست.'},
    );
  }

  final int userId;

  try {
    userId = await requireUserId(
      context,
      missingTokenMessage:
          'برای تغییر وضعیت اعلان باید وارد حساب کاربری شوید.',
      malformedTokenMessage: 'توکن احراز هویت معتبر نیست.',
      invalidUserMessage: 'اطلاعات کاربر معتبر نیست.',
    );
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Failed to authenticate mark-notification-as-read request.',
      error: error,
      stackTrace: stackTrace,
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'خطایی در احراز هویت رخ داد.'},
    );
  }

  try {
    final markedAsRead = await notificationService.markAsRead(
      notificationId: parsedNotificationId,
      userId: userId,
    );

    if (!markedAsRead) {
      return Response.json(
        statusCode: 404,
        body: {'error': 'اعلان موردنظر پیدا نشد.'},
      );
    }

    return Response.json(
      body: {
        'message': 'اعلان به‌عنوان خوانده‌شده علامت‌گذاری شد.',
        'data': {
          'id': parsedNotificationId,
          'is_read': true,
        },
      },
    );
  } catch (error, stackTrace) {
    developer.log(
      'Failed to mark notification as read.',
      error: error,
      stackTrace: stackTrace,
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'تغییر وضعیت اعلان با خطا مواجه شد.'},
    );
  }
}
