import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/auth/data/auth_repository.dart';
import 'package:dart_frog/dart_frog.dart';

/// سرویس احراز هویت مشترک برای همه‌ی مسیرها.
///
/// به‌جای ساختن AuthService در هر فایل مسیر، از همین نمونه استفاده کنید.
final sharedAuthService = AuthService(AuthRepository());

/// توکن Bearer را از هدر Authorization برمی‌گرداند.
///
/// اگر هدر وجود نداشته باشد null برمی‌گرداند و اگر فرمت آن غلط باشد AuthException پرتاب می‌کند.
String? bearerTokenOf(Request request) {
  final authorization = request.headers['authorization'];

  if (authorization == null || authorization.trim().isEmpty) {
    return null;
  }

  final parts = authorization.trim().split(RegExp(r'\s+'));

  if (parts.length != 2 ||
      parts[0].toLowerCase() != 'bearer' ||
      parts[1].isEmpty) {
    throw AuthException('فرمت توکن ورود معتبر نیست.', statusCode: 401);
  }

  return parts[1];
}

/// شناسه‌ی کاربر واردشده را برمی‌گرداند. اگر کاربر وارد نشده باشد AuthException (401) پرتاب می‌کند.
Future<int> requireUserId(RequestContext context) async {
  final token = bearerTokenOf(context.request);

  if (token == null) {
    throw AuthException(
      'برای انجام این عملیات ابتدا وارد حساب کاربری شوید.',
      statusCode: 401,
    );
  }

  final user = await sharedAuthService.getCurrentUser(token);
  final userId = int.tryParse(user['id']?.toString() ?? '');

  if (userId == null || userId < 1) {
    throw AuthException('اطلاعات حساب کاربری معتبر نیست.', statusCode: 401);
  }

  return userId;
}

/// شناسه‌ی کاربر در صورت ورود برمی‌گرداند؛ برای مسیرهای عمومی که نمای ویژه‌ی کاربر دارند.
///
/// اگر هدری نباشد null برمی‌گرداند. اگر هدر باشد ولی معتبر نباشد، AuthException پرتاب می‌شود.
Future<int?> optionalUserId(RequestContext context) async {
  final token = bearerTokenOf(context.request);

  if (token == null) return null;

  final user = await sharedAuthService.getCurrentUser(token);
  final userId = int.tryParse(user['id']?.toString() ?? '');

  if (userId == null || userId < 1) {
    throw AuthException('اطلاعات حساب کاربری معتبر نیست.', statusCode: 401);
  }

  return userId;
}
