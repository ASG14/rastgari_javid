import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/users/application/user_connection_query_service.dart';
import 'package:backend/src/features/users/data/user_connection_query_repository.dart';
import 'package:dart_frog/dart_frog.dart';


final _connectionService = UserConnectionQueryService(
  UserConnectionQueryRepository(),
);

/// Handles GET requests for accounts followed by a user.
Future<Response> onRequest(
  RequestContext context,
  String id,
) async {
  if (context.request.method.value != 'GET') {
    return Response.json(
      statusCode: 405,
      body: {'error': 'این متد پشتیبانی نمی‌شود.'},
    );
  }

  final int userId;

  try {
    userId = await requireUserId(
      context,
      missingTokenMessage: 'برای ادامه ابتدا وارد حساب کاربری شوید.',
      malformedTokenMessage: 'فرمت توکن ورود معتبر نیست.',
    );
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Authentication failed for users route.',
      error: error,
      stackTrace: stackTrace,
      name: 'users.auth',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'بررسی هویت کاربر با خطا مواجه شد.'},
    );
  }

  final targetUserId = int.tryParse(id);

  if (targetUserId == null || targetUserId < 1) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'شناسه کاربر مقصد معتبر نیست.'},
    );
  }

  final queryParameters = context.request.uri.queryParameters;
  final limit = int.tryParse(queryParameters['limit'] ?? '20');
  final offset = int.tryParse(queryParameters['offset'] ?? '0');

  if (limit == null || offset == null) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'پارامترهای صفحه‌بندی معتبر نیستند.'},
    );
  }

  try {
    final viewerUserId = userId;

    final result = await _connectionService.getConnections(
      viewerUserId: viewerUserId,
      targetUserId: targetUserId,
      followers: false,
      limit: limit,
      offset: offset,
    );

    return Response.json(
      body: {
        'message': 'فهرست دنبال‌شوندگان دریافت شد.',
        'data': result,
      },
    );
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } on UserConnectionQueryException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Get user following failed.',
      error: error,
      stackTrace: stackTrace,
      name: 'users.following',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'دریافت فهرست دنبال‌شوندگان با خطا مواجه شد.'},
    );
  }
}
