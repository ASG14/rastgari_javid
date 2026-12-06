import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:test/test.dart';

Request _request({String? authorization}) {
  return Request(
    'GET',
    Uri.parse('http://localhost/test'),
    headers: {
      if (authorization != null) 'authorization': authorization,
    },
  );
}

Matcher _authError({int? statusCode, String? message}) {
  var matcher = isA<AuthException>();

  if (statusCode != null) {
    matcher = matcher.having((e) => e.statusCode, 'statusCode', statusCode);
  }

  if (message != null) {
    matcher = matcher.having((e) => e.message, 'message', message);
  }

  return matcher;
}

void main() {
  group('bearerTokenOf', () {
    test('returns null when there is no authorization header', () {
      expect(bearerTokenOf(_request()), isNull);
    });

    test('returns the token from a valid bearer header', () {
      expect(
        bearerTokenOf(_request(authorization: 'Bearer abc.def')),
        'abc.def',
      );
    });

    test('accepts a lowercase bearer scheme', () {
      expect(bearerTokenOf(_request(authorization: 'bearer xyz')), 'xyz');
    });

    test('throws AuthException for a non-bearer scheme', () {
      expect(
        () => bearerTokenOf(_request(authorization: 'Basic abc')),
        throwsA(_authError(statusCode: 401)),
      );
    });

    test('throws AuthException when the token part is missing', () {
      expect(
        () => bearerTokenOf(_request(authorization: 'Bearer')),
        throwsA(_authError(statusCode: 401)),
      );
    });

    test('uses the custom malformed-token message when provided', () {
      expect(
        () => bearerTokenOf(
          _request(authorization: 'Basic abc'),
          malformedMessage: 'پیام اختصاصی',
        ),
        throwsA(_authError(message: 'پیام اختصاصی')),
      );
    });
  });

  group('optionalUserIdFor', () {
    test('returns null when there is no authorization header', () async {
      expect(await optionalUserIdFor(_request()), isNull);
    });
  });

  group('requireCurrentUserFor', () {
    test('throws the custom missing-token message when no header', () async {
      await expectLater(
        requireCurrentUserFor(
          _request(),
          missingTokenMessage: 'پیام نبود توکن',
        ),
        throwsA(_authError(statusCode: 401, message: 'پیام نبود توکن')),
      );
    });
  });

  group('userIdFromUser', () {
    test('reads an integer id', () {
      expect(userIdFromUser({'id': 5}), 5);
    });

    test('reads a numeric string id', () {
      expect(userIdFromUser({'id': '7'}), 7);
    });

    test('rejects a zero id', () {
      expect(
        () => userIdFromUser({'id': 0}),
        throwsA(_authError(statusCode: 401)),
      );
    });

    test('rejects a non-numeric id', () {
      expect(
        () => userIdFromUser({'id': 'abc'}),
        throwsA(_authError(statusCode: 401)),
      );
    });

    test('rejects a missing id', () {
      expect(
        () => userIdFromUser({}),
        throwsA(_authError(statusCode: 401)),
      );
    });

    test('uses the custom invalid-user message', () {
      expect(
        () => userIdFromUser({}, invalidMessage: 'پیام کاربر نامعتبر'),
        throwsA(_authError(message: 'پیام کاربر نامعتبر')),
      );
    });
  });
}
