import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/users/application/follow_request_query_service.dart';
import 'package:backend/src/features/users/data/follow_request_query_repository.dart';
import 'package:dart_frog/dart_frog.dart';


final _queryService = FollowRequestQueryService(
  FollowRequestQueryRepository(),
);

/// Handles GET requests for outgoing follow requests.
Future<Response> onRequest(RequestContext context) async {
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
      'Follow request authentication failed.',
      error: error,
      stackTrace: stackTrace,
      name: 'users.follow_requests.auth',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'بررسی هویت کاربر با خطا مواجه شد.'},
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
    final result = await _queryService.getRequests(
      userId: userId,
      incoming: false,
      limit: limit,
      offset: offset,
    );

    return Response.json(
      body: {
        'message': 'فهرست درخواست‌های خروجی دریافت شد.',
        'data': result,
      },
    );
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } on FollowRequestQueryException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Get outgoing follow requests failed.',
      error: error,
      stackTrace: stackTrace,
      name: 'users.follow_requests.outgoing',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'دریافت درخواست‌های خروجی با خطا مواجه شد.'},
    );
  }
}
