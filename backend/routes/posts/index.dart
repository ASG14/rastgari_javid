import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/core/di/app_services.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/posts/application/post_media_service.dart';
import 'package:backend/src/features/posts/application/post_service.dart';
import 'package:dart_frog/dart_frog.dart';

final postService = appServices.postService;
final postMediaService = appServices.postMediaService;

Future<Response> onRequest(RequestContext context) async {
  final method = context.request.method.value;

  if (method == 'GET') {
    return _getPosts(context);
  }

  if (method == 'POST') {
    return _createPost(context);
  }

  return Response.json(
    statusCode: 405,
    body: {'error': 'این متد پشتیبانی نمی‌شود.'},
  );
}

Future<Response> _getPosts(RequestContext context) async {
  try {
    final currentUserId = await optionalUserId(context);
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

    final cursor = queryParameters['cursor'];
    final scope = queryParameters['scope'] ?? 'all';

    if (scope != 'all' && scope != 'following') {
      return Response.json(
        statusCode: 400,
        body: {'error': 'پارامتر scope باید all یا following باشد.'},
      );
    }

    final followingOnly = scope == 'following';

    if (followingOnly && currentUserId == null) {
      return Response.json(
        statusCode: 401,
        body: {
          'error': 'برای مشاهده تجربیات دوستان ابتدا وارد حساب کاربری شوید.',
        },
      );
    }

    final page = await postService.getPublicPosts(
      currentUserId: currentUserId,
      limit: limit,
      cursor: cursor,
      followingOnly: followingOnly,
    );

    final posts = (page['data'] as List).cast<Map<String, dynamic>>();
    final enrichedPosts = await postMediaService.attachToPosts(posts);

    return Response.json(
      body: {
        ...page,
        'data': enrichedPosts,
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
  } on Object catch (error, stackTrace) {
    developer.log(
      'Failed to fetch posts',
      error: error,
      stackTrace: stackTrace,
      name: 'posts',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'دریافت پست‌ها با خطا مواجه شد.'},
    );
  }
}

Future<Response> _createPost(RequestContext context) async {
  final int userId;

  try {
    userId = await requireUserId(
      context,
      missingTokenMessage: 'برای انتشار پست ابتدا وارد حساب کاربری شوید.',
    );
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } on Object catch (error, stackTrace) {
    developer.log(
      'Post author authentication failed',
      error: error,
      stackTrace: stackTrace,
      name: 'posts.create',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'بررسی هویت کاربر با خطا مواجه شد.'},
    );
  }

  late final Object? decoded;

  try {
    decoded = await context.request.json();
  } on FormatException {
    return Response.json(
      statusCode: 400,
      body: {'error': 'بدنه درخواست باید JSON معتبر باشد.'},
    );
  } on Object catch (error, stackTrace) {
    developer.log(
      'Failed to decode post request',
      error: error,
      stackTrace: stackTrace,
      name: 'posts.create',
    );

    return Response.json(
      statusCode: 400,
      body: {'error': 'خواندن بدنه درخواست با خطا مواجه شد.'},
    );
  }

  if (decoded is! Map<String, dynamic>) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'ساختار درخواست نامعتبر است.'},
    );
  }

  final content = decoded['content'];

  if (content is! String) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'متن پست الزامی است.'},
    );
  }

  final rawMedia = decoded['media'];

  if (rawMedia != null && rawMedia is! List) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'ساختار فهرست رسانه‌ها معتبر نیست.'},
    );
  }

  try {
    final newPost = await postMediaService.createPublicPost(
      userId: userId,
      content: content,
      media: rawMedia as List<dynamic>?,
    );

    return Response.json(
      statusCode: 201,
      body: {
        'message': 'پست با موفقیت منتشر شد.',
        'data': newPost,
      },
    );
  } on PostMediaException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } on Object catch (error, stackTrace) {
    developer.log(
      'Failed to create post',
      error: error,
      stackTrace: stackTrace,
      name: 'posts.create',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'انتشار پست با خطا مواجه شد.'},
    );
  }
}
