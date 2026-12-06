import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/notifications/application/notification_service.dart';
import 'package:backend/src/features/notifications/data/notification_repository.dart';
import 'package:dart_frog/dart_frog.dart';

final notificationService = NotificationService(NotificationRepository());

Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.patch) {
    return Response.json(
      statusCode: 405,
      body: {'error': 'این متد پشتیبانی نمی‌شود.'},
    );
  }

  final int userId;

  try {
    userId = await requireUserId(
      context,
      missingTokenMessage:
          'برای تغییر وضعیت اعلان‌ها باید وارد حساب کاربری شوید.',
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
      'Failed to authenticate mark-all-notifications-as-read request.',
      error: error,
      stackTrace: stackTrace,
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'خطایی در احراز هویت رخ داد.'},
    );
  }

  try {
    final updatedCount = await notificationService.markAllAsRead(
      userId: userId,
    );

    return Response.json(
      body: {
        'message': 'همه اعلان‌ها به‌عنوان خوانده‌شده علامت‌گذاری شدند.',
        'data': {
          'updated_count': updatedCount,
        },
      },
    );
  } catch (error, stackTrace) {
    developer.log(
      'Failed to mark all notifications as read.',
      error: error,
      stackTrace: stackTrace,
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'تغییر وضعیت اعلان‌ها با خطا مواجه شد.'},
    );
  }
}
