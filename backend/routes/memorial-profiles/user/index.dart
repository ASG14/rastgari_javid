import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/memorial_profiles/application/memorial_profile_service.dart';
import 'package:backend/src/features/memorial_profiles/data/memorial_profile_repository.dart';
import 'package:dart_frog/dart_frog.dart';

final service = MemorialProfileService(MemorialProfileRepository());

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
      missingTokenMessage: 'ابتدا وارد حساب کاربری شوید.',
      malformedTokenMessage: 'فرمت توکن ورود معتبر نیست.',
    );

    final profiles = await service.getUserProfiles(userId: userId);

    return Response.json(
      body: {'data': profiles},
    );
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Failed to retrieve user memorial profiles',
      error: error,
      stackTrace: stackTrace,
      name: 'memorial_profiles.user',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'دریافت پروفایل‌های کاربر با خطا مواجه شد.'},
    );
  }
}
