import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/users/application/user_block_service.dart';
import 'package:backend/src/features/users/data/user_block_repository.dart';
import 'package:dart_frog/dart_frog.dart';

final _blockService = UserBlockService(UserBlockRepository());

Future<Response> onRequest(
  RequestContext context,
  String id,
) async {
  final method = context.request.method.value;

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
        ? await _blockService.blockUser(
            blockerUserId: actorUserId,
            blockedUserId: targetUserId,
          )
        : await _blockService.unblockUser(
            blockerUserId: actorUserId,
            blockedUserId: targetUserId,
          );

    return Response.json(body: result);
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } on UserBlockException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'User block operation failed',
      error: error,
      stackTrace: stackTrace,
      name: 'users.block',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'در انجام عملیات مسدودسازی کاربر خطایی رخ داد.'},
    );
  }
}
