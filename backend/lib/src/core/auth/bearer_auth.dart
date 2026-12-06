import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/auth/data/auth_repository.dart';
import 'package:dart_frog/dart_frog.dart';

/// سرویس احراز هویت مشترک برای همه‌ی مسیرها.
///
/// به‌جای ساختن AuthService در هر فایل مسیر، از همین نمونه استفاده کنید.
final sharedAuthService = AuthService(AuthRepository());

const _defaultMissingTokenMessage =
    'برای انجام این عملیات ابتدا وارد حساب کاربری شوید.';
const _defaultMalformedTokenMessage = 'فرمت توکن ورود معتبر نیست.';
const _defaultInvalidUserMessage = 'اطلاعات حساب کاربری معتبر نیست.';

/// توکن Bearer را از هدر Authorization برمی‌گرداند.
///
/// اگر هدر وجود نداشته باشد null برمی‌گرداند و اگر فرمت آن غلط باشد AuthException پرتاب می‌کند.
String? bearerTokenOf(Request request, {String? malformedMessage}) {
  final authorization = request.headers['authorization'];

  if (authorization == null || authorization.trim().isEmpty) {
    return null;
  }

  final parts = authorization.trim().split(RegExp(r'\s+'));

  if (parts.length != 2 ||
      parts[0].toLowerCase() != 'bearer' ||
      parts[1].isEmpty) {
    throw AuthException(
      malformedMessage ?? _defaultMalformedTokenMessage,
      statusCode: 401,
    );
  }

  return parts[1];
}

/// اطلاعات کامل کاربر واردشده را برمی‌گرداند (همان خروجی سرویس احراز هویت).
///
/// اگر کاربر وارد نشده باشد یا توکن معتبر نباشد، AuthException (۴۰۱) پرتاب می‌شود.
/// پیام‌ها را می‌توان برای هر مسیر اختصاصی کرد تا پاسخ‌های قبلی همان مسیر حفظ شوند.
Future<Map<String, dynamic>> requireCurrentUser(
  RequestContext context, {
  String? missingTokenMessage,
  String? malformedTokenMessage,
  String? invalidUserMessage,
}) async {
  final token = bearerTokenOf(
    context.request,
    malformedMessage: malformedTokenMessage,
  );

  if (token == null) {
    throw AuthException(
      missingTokenMessage ?? _defaultMissingTokenMessage,
      statusCode: 401,
    );
  }

  final user = await sharedAuthService.getCurrentUser(token);

  // اعتبارسنجی شناسه؛ اگر نامعتبر باشد AuthException پرتاب می‌شود.
  userIdFromUser(user, invalidMessage: invalidUserMessage);

  return user;
}

/// شناسه‌ی کاربر واردشده را برمی‌گرداند.
///
/// اگر کاربر وارد نشده باشد یا توکن معتبر نباشد، AuthException (۴۰۱) پرتاب می‌شود.
Future<int> requireUserId(
  RequestContext context, {
  String? missingTokenMessage,
  String? malformedTokenMessage,
  String? invalidUserMessage,
}) async {
  final user = await requireCurrentUser(
    context,
    missingTokenMessage: missingTokenMessage,
    malformedTokenMessage: malformedTokenMessage,
    invalidUserMessage: invalidUserMessage,
  );

  return userIdFromUser(user, invalidMessage: invalidUserMessage);
}

/// شناسه‌ی کاربر در صورت ورود برمی‌گرداند؛ برای مسیرهای عمومی که نمای ویژه‌ی کاربر دارند.
///
/// اگر هدری نباشد null برمی‌گرداند. اگر هدر باشد ولی معتبر نباشد، AuthException پرتاب می‌شود.
Future<int?> optionalUserId(RequestContext context) async {
  final token = bearerTokenOf(context.request);

  if (token == null) return null;

  final user = await sharedAuthService.getCurrentUser(token);

  return userIdFromUser(user);
}

/// شناسه‌ی عددی کاربر را از خروجی سرویس احراز هویت استخراج و اعتبارسنجی می‌کند.
int userIdFromUser(
  Map<String, dynamic> user, {
  String? invalidMessage,
}) {
  final userId = int.tryParse(user['id']?.toString() ?? '');

  if (userId == null || userId < 1) {
    throw AuthException(
      invalidMessage ?? _defaultInvalidUserMessage,
      statusCode: 401,
    );
  }

  return userId;
}
