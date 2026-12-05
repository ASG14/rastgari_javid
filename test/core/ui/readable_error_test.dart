import 'package:flutter_test/flutter_test.dart';
import 'package:rastgari_javid/core/network/api_client.dart';
import 'package:rastgari_javid/core/ui/readable_error.dart';

void main() {
  test('ApiException returns its message', () {
    expect(readableErrorMessage(const ApiException('پیام سرور')), 'پیام سرور');
  });

  test('Exception prefix is removed', () {
    expect(readableErrorMessage(Exception('خطا')), 'خطا');
  });

  test('other errors keep their text', () {
    expect(readableErrorMessage(StateError('x')), 'Bad state: x');
  });
}
