import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/users/application/user_relationship_service.dart';
import 'package:backend/src/features/users/data/user_relationship_repository.dart';
import 'package:dart_frog/dart_frog.dart';


final _relationshipService = UserRelationshipService(
  UserRelationshipRepository(),
);

/// Handles DELETE requests for cancelling outgoing follow requests.
Future<Response> onRequest(
  RequestContext context,
  String requestId,
) async {
  if (context.request.method.value != 'DELETE') {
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

  final parsedRequestId = int.tryParse(requestId);

  if (parsedRequestId == null || parsedRequestId < 1) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'شناسه درخواست معتبر نیست.'},
    );
  }

  try {
    final requesterUserId = userId;

    final result = await _relationshipService.cancelFollowRequest(
      requesterUserId: requesterUserId,
      requestId: parsedRequestId,
    );

    return Response.json(body: result);
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } on UserRelationshipException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Cancel follow request failed.',
      error: error,
      stackTrace: stackTrace,
      name: 'users.follow_requests.cancel',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'لغو درخواست دنبال کردن با خطا مواجه شد.'},
    );
  }
}
