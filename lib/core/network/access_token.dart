import 'api_client.dart';

/// دریافت توکن معتبر برای درخواست‌های نیازمند ورود.
///
/// به‌جای تعریف `_readToken` در هر صفحه، از این تابع استفاده کنید:
/// `final token = await requireAccessToken(widget.authRepository.readAccessToken);`
Future<String> requireAccessToken(
  Future<String?> Function() readToken, {
  String message = 'نشست کاربری معتبر نیست. لطفاً دوباره وارد شوید.',
}) async {
  final token = await readToken();

  if (token == null || token.isEmpty) {
    throw ApiException(message, statusCode: 401);
  }

  return token;
}
