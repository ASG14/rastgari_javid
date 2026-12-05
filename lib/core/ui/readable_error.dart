import '../network/api_client.dart';

/// تبدیل خطا به متن قابل نمایش برای کاربر.
///
/// جایگزین `_readableError` تکراری در صفحات مختلف است.
String readableErrorMessage(Object error) {
  if (error is ApiException) return error.message;

  const prefix = 'Exception: ';
  final text = error.toString();

  if (text.startsWith(prefix)) {
    return text.substring(prefix.length);
  }

  return text;
}
