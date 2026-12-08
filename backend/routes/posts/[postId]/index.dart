
import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/core/di/app_services.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/posts/application/post_media_service.dart';
import 'package:backend/src/features/posts/application/post_service.dart';
import 'package:dart_frog/dart_frog.dart';

final postService = appServices.postService;
final postMediaService = appServices.postMediaService;

Future<Response> onRequest(
  RequestContext context,
  String postId,
) async {
  final parsedPostId = int.tryParse(postId);

  if (parsedPostId == null || parsedPostId < 1) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'شناسه پست معتبر نیست.'},
    );
  }

  switch (context.request.method.value) {
    case 'GET':
      return _getPost(context, parsedPostId);

    case 'PATCH':
      return _updatePost(context, parsedPostId);

    case 'DELETE':
      return _deletePost(context, parsedPostId);

    default:
      return Response.json(
        statusCode: 405,
        body: {'error': 'این متد پشتیبانی نمی‌شود.'},
      );
  }
}

Future<Response> _getPost(
  RequestContext context,
  int postId,
) async {
  try {
    final currentUserId = await optionalUserId(context);

    final post = await postService.getPostById(
      postId: postId,
      currentUserId: currentUserId,
    );

    if (post == null) {
      return Response.json(
        statusCode: 404,
        body: {'error': 'پست موردنظر پیدا نشد یا قابل مشاهده نیست.'},
      );
    }

    final enriched = await postMediaService.attachToPosts([post]);

    return Response.json(
      body: {'data': enriched.first},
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
      'Failed to retrieve post details.',
      error: error,
      stackTrace: stackTrace,
      name: 'posts.detail',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'دریافت اطلاعات پست با خطا مواجه شد.'},
    );
  }
}

Future<Response> _updatePost(
  RequestContext context,
  int postId,
) async {
  try {
    final userId = await _authenticate(context);

    if (userId == null) {
      return Response.json(
        statusCode: 401,
        body: {'error': 'برای ویرایش پست ابتدا وارد حساب کاربری شوید.'},
      );
    }

    final decoded = await _readJson(context);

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

    final post = await postService.updatePost(
      postId: postId,
      userId: userId,
      content: content,
    );

    if (post == null) {
      return Response.json(
        statusCode: 404,
        body: {'error': 'پست موردنظر پیدا نشد یا اجازه ویرایش ندارید.'},
      );
    }

    final enriched = await postMediaService.attachToPosts([post]);

    return Response.json(
      body: {
        'message': 'پست با موفقیت ویرایش شد.',
        'data': enriched.first,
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
      'Failed to update post.',
      error: error,
      stackTrace: stackTrace,
      name: 'posts.update',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'ویرایش پست با خطا مواجه شد.'},
    );
  }
}

Future<Response> _deletePost(
  RequestContext context,
  int postId,
) async {
  try {
    final userId = await _authenticate(context);

    if (userId == null) {
      return Response.json(
        statusCode: 401,
        body: {'error': 'برای حذف پست ابتدا وارد حساب کاربری شوید.'},
      );
    }

    final deleted = await postService.deletePost(
      postId: postId,
      userId: userId,
    );

    if (!deleted) {
      return Response.json(
        statusCode: 404,
        body: {'error': 'پست موردنظر پیدا نشد یا اجازه حذف ندارید.'},
      );
    }

    return Response.json(
      body: {'message': 'پست با موفقیت حذف شد.'},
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
      'Failed to delete post.',
      error: error,
      stackTrace: stackTrace,
      name: 'posts.delete',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'حذف پست با خطا مواجه شد.'},
    );
  }
}

Future<int?> _authenticate(RequestContext context) {
  return requireUserId(context);
}

Future<Object?> _readJson(RequestContext context) async {
  try {
    return await context.request.json();
  } catch (_) {
    return null;
  }
}
