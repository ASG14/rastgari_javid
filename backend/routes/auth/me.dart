import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:dart_frog/dart_frog.dart';

Future<Response> onRequest(RequestContext context) async {
  if (context.request.method.value != 'GET') {
    return Response.json(
      statusCode: 405,
      body: {'error': 'این متد پشتیبانی نمی‌شود.'},
    );
  }

  try {
    final user = await requireCurrentUser(
      context,
      missingTokenMessage: 'توکن ورود ارسال نشده است.',
      malformedTokenMessage: 'فرمت توکن ورود معتبر نیست.',
    );

    return Response.json(
      body: {
        'message': 'اطلاعات کاربر دریافت شد.',
        'data': user,
      },
    );
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Getting current user failed',
      error: error,
      stackTrace: stackTrace,
      name: 'auth.me',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'دریافت اطلاعات کاربر با خطا مواجه شد.'},
    );
  }
}
