import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/users/application/user_relationship_service.dart';
import 'package:backend/src/features/users/data/user_relationship_repository.dart';
import 'package:dart_frog/dart_frog.dart';

final _relationshipService = UserRelationshipService(
  UserRelationshipRepository(),
);

Future<Response> onRequest(
  RequestContext context,
  String id,
) async {
  final method = context.request.method.value;

  print(
    '========== FOLLOW ROUTE HIT: $method | USER ID: $id ==========',
  );

  if (method != 'POST' && method != 'DELETE') {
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

  try {
    final actorUserId = userId;

    final result = method == 'POST'
        ? await _relationshipService.followUser(
            actorUserId: actorUserId,
            targetUserId: targetUserId,
          )
        : await _relationshipService.unfollowUser(
            actorUserId: actorUserId,
            targetUserId: targetUserId,
          );

    print('========== FOLLOW ROUTE SUCCESS ==========');
    print('ACTOR USER ID: $actorUserId');
    print('TARGET USER ID: $targetUserId');
    print('RESULT: $result');
    print('==========================================');

    return Response.json(body: result);
  } on AuthException catch (error) {
    print('========== FOLLOW AUTH ERROR ==========');
    print('ERROR: $error');
    print('=======================================');

    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } on UserRelationshipException catch (error) {
    print('========== FOLLOW RELATIONSHIP ERROR ==========');
    print('ERROR: $error');
    print('STATUS CODE: ${error.statusCode}');
    print('===============================================');

    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    print('========== FOLLOW BACKEND ERROR ==========');
    print('ERROR: $error');
    print('STACK TRACE: $stackTrace');
    print('==========================================');

    developer.log(
      'User follow relationship request failed',
      error: error,
      stackTrace: stackTrace,
      name: 'users.follow',
    );

    return Response.json(
      statusCode: 500,
      body: {
        'error': method == 'POST'
            ? 'در انجام عملیات دنبال کردن کاربر خطایی رخ داد.'
            : 'در لغو دنبال‌کردن کاربر خطایی رخ داد.',
      },
    );
  }
}
