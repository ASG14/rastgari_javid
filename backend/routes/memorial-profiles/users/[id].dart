import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/memorial_profiles/application/memorial_profile_service.dart';
import 'package:backend/src/features/memorial_profiles/data/memorial_profile_repository.dart';
import 'package:backend/src/features/users/application/user_public_profile_service.dart';
import 'package:backend/src/features/users/data/user_public_profile_repository.dart';
import 'package:dart_frog/dart_frog.dart';

final _memorialProfileService = MemorialProfileService(
  MemorialProfileRepository(),
);

final _publicProfileService = UserPublicProfileService(
  UserPublicProfileRepository(),
);

Future<Response> onRequest(
  RequestContext context,
  String id,
) async {
  if (context.request.method != HttpMethod.get) {
    return Response.json(
      statusCode: 405,
      body: {'error': 'این متد پشتیبانی نمی‌شود.'},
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
    final viewerUserId = await requireUserId(
      context,
      missingTokenMessage: 'برای مشاهده اطلاعات ابتدا وارد حساب شوید.',
      malformedTokenMessage: 'فرمت توکن ورود معتبر نیست.',
    );

    // همان قوانین حریم خصوصی و مسدودسازی پروفایل عمومی اعمال می‌شود.
    final publicProfile = await _publicProfileService.getPublicProfile(
      viewerUserId: viewerUserId,
      targetUserId: targetUserId,
    );

    final profile = publicProfile['profile'];

    if (profile is! Map || profile['can_view_posts'] != true) {
      return Response.json(
        statusCode: 403,
        body: {
          'error':
              'برای مشاهده محتوای این حساب باید دنبال‌کننده پذیرفته‌شده باشید.',
        },
      );
    }

    final memorialProfiles = await _memorialProfileService.getUserProfiles(
      userId: targetUserId,
    );

    return Response.json(
      body: {
        'data': memorialProfiles,
      },
    );
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } on UserPublicProfileException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Failed to retrieve user memorial profiles',
      error: error,
      stackTrace: stackTrace,
      name: 'memorial_profiles.public_user',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'دریافت عزیزان آسمانی کاربر با خطا مواجه شد.'},
    );
  }
}
