
import 'dart:developer' as developer;

import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/auth/data/auth_repository.dart';
import 'package:backend/src/features/users/application/user_relationship_service.dart';
import 'package:backend/src/features/users/data/user_relationship_repository.dart';
import 'package:dart_frog/dart_frog.dart';

final _authService = AuthService(AuthRepository());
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

  final authorization = context.request.headers['authorization'];

  if (authorization == null || authorization.isEmpty) {
    return Response.json(
      statusCode: 401,
      body: {'error': 'برای ادامه ابتدا وارد حساب کاربری شوید.'},
    );
  }

  final parts = authorization.split(RegExp(r'\s+'));

  if (parts.length != 2 ||
      parts[0].toLowerCase() != 'bearer' ||
      parts[1].isEmpty) {
    return Response.json(
      statusCode: 401,
      body: {'error': 'فرمت توکن ورود معتبر نیست.'},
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
    final currentUser = await _authService.getCurrentUser(parts[1]);

    final actorUserId = int.tryParse(
      currentUser['id']?.toString() ?? '',
    );

    if (actorUserId == null || actorUserId < 1) {
      return Response.json(
        statusCode: 401,
        body: {'error': 'اطلاعات حساب کاربری معتبر نیست.'},
      );
    }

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
