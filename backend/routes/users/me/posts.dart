
import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/core/di/app_services.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/posts/application/post_media_service.dart';
import 'package:backend/src/features/posts/application/post_service.dart';
import 'package:dart_frog/dart_frog.dart';

final _postService = appServices.postService;
final _postMediaService = appServices.postMediaService;

Future<Response> onRequest(RequestContext context) async {
  if (context.request.method.value != 'GET') {
    return Response.json(
      statusCode: 405,
      body: {'error': 'این متد پشتیبانی نمی‌شود.'},
    );
  }

  try {
    final userId = await requireUserId(
      context,
      missingTokenMessage: 'برای ادامه ابتدا وارد حساب کاربری شوید.',
      malformedTokenMessage: 'فرمت توکن ورود معتبر نیست.',
    );

    final queryParameters = context.request.uri.queryParameters;

    final limitValue = queryParameters['limit'];
    final limit = limitValue == null ? 20 : int.tryParse(limitValue);

    if (limit == null || limit < 1 || limit > 50) {
      return Response.json(
        statusCode: 400,
        body: {
          'error': 'پارامتر limit باید عددی بین ۱ تا ۵۰ باشد.',
        },
      );
    }

    final page = await _postService.getOwnPosts(
      userId: userId,
      limit: limit,
      cursor: queryParameters['cursor'],
    );

    final posts = (page['data'] as List<dynamic>)
        .cast<Map<String, dynamic>>();

    page['data'] = await _postMediaService.attachToPosts(posts);

    return Response.json(
      body: {
        'message': 'پست‌های کاربر دریافت شدند.',
        ...page,
      },
    );
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } on PostException catch (error) {
    return Response.json(
      statusCode: 400,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Failed to fetch current user posts',
      error: error,
      stackTrace: stackTrace,
      name: 'users.me.posts',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'دریافت پست‌های کاربر با خطا مواجه شد.'},
    );
  }
}
