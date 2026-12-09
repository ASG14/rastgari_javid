import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/media/application/media_delivery_handler.dart';
import 'package:backend/src/features/media/application/media_read_service.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

class MockMediaReadService extends Mock implements MediaReadService {}

void main() {
  late MockMediaReadService mediaReadService;
  late MediaDeliveryHandler handler;
  late Future<int?> Function(Request request) userIdResolver;
  late Map<String, dynamic> media;

  const storageKey = 'media/master/asset-10.webp';

  setUp(() {
    mediaReadService = MockMediaReadService();

    userIdResolver = (_) async => 12;

    media = {
      'media_asset_id': 10,
      'media_type': 'image',
      'variant_key': 'master',
      'storage_key': storageKey,
      'mime_type': 'image/webp',
      'size_bytes': 5,
      'width': 800,
      'height': 600,
      'checksum_sha256': 'a' * 64,
    };

    handler = MediaDeliveryHandler(
      mediaReadService: mediaReadService,
      resolveUserId: (request) => userIdResolver(request),
    );

    when(
      () => mediaReadService.getReadableMedia(
        mediaAssetId: any(named: 'mediaAssetId'),
        currentUserId: any(named: 'currentUserId'),
        variantKey: any(named: 'variantKey'),
      ),
    ).thenAnswer((_) async => media);

    when(
      () => mediaReadService.read(
        storageKey: any(named: 'storageKey'),
        start: any(named: 'start'),
        end: any(named: 'end'),
      ),
    ).thenAnswer((_) => Stream.value([1, 2, 3, 4, 5]));
  });

  Request makeRequest(
    String method, {
    String path = '/media/10',
    Map<String, String> headers = const {},
  }) {
    return Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: headers,
    );
  }

  String? header(Response response, String name) {
    for (final entry in response.headers.entries) {
      if (entry.key.toLowerCase() == name.toLowerCase()) {
        return entry.value;
      }
    }

    return null;
  }

  group('MediaDeliveryHandler', () {
    test('rejects unsupported HTTP methods', () async {
      final response = await handler.handle(
        request: makeRequest('POST'),
        assetId: '10',
      );

      expect(response.statusCode, 405);
      expect(header(response, 'allow'), 'GET, HEAD');

      verifyNever(
        () => mediaReadService.getReadableMedia(
          mediaAssetId: any(named: 'mediaAssetId'),
          currentUserId: any(named: 'currentUserId'),
          variantKey: any(named: 'variantKey'),
        ),
      );
    });

    test('rejects an invalid asset id', () async {
      final response = await handler.handle(
        request: makeRequest('GET'),
        assetId: 'invalid',
      );

      expect(response.statusCode, 400);
    });

    test('rejects a zero asset id', () async {
      final response = await handler.handle(
        request: makeRequest('GET'),
        assetId: '0',
      );

      expect(response.statusCode, 400);
    });

    test('delivers a complete media response', () async {
      final response = await handler.handle(
        request: makeRequest('GET'),
        assetId: '10',
      );

      expect(response.statusCode, 200);
      expect(header(response, 'content-type'), 'image/webp');
      expect(header(response, 'content-length'), '5');
      expect(header(response, 'accept-ranges'), 'bytes');
      expect(header(response, 'cache-control'), 'private, no-store');
      expect(header(response, 'x-content-type-options'), 'nosniff');
      expect(header(response, 'content-disposition'), 'inline');
      expect(
        header(response, 'cross-origin-resource-policy'),
        'same-site',
      );

      verify(
        () => mediaReadService.getReadableMedia(
          mediaAssetId: 10,
          currentUserId: 12,
          variantKey: 'master',
        ),
      ).called(1);
    });

    test('supports HEAD without reading the media bytes', () async {
      final response = await handler.handle(
        request: makeRequest('HEAD'),
        assetId: '10',
      );

      expect(response.statusCode, 200);
      expect(header(response, 'content-length'), '5');

      verifyNever(
        () => mediaReadService.read(
          storageKey: any(named: 'storageKey'),
          start: any(named: 'start'),
          end: any(named: 'end'),
        ),
      );
    });

    test('returns a partial response for a valid byte range', () async {
      final response = await handler.handle(
        request: makeRequest(
          'GET',
          headers: {'range': 'bytes=1-3'},
        ),
        assetId: '10',
      );

      expect(response.statusCode, 206);
      expect(header(response, 'content-length'), '3');
      expect(header(response, 'content-range'), 'bytes 1-3/5');

      verify(
        () => mediaReadService.read(
          storageKey: storageKey,
          start: 1,
          end: 4,
        ),
      ).called(1);
    });

    test('returns 416 for an invalid byte range', () async {
      final response = await handler.handle(
        request: makeRequest(
          'GET',
          headers: {'range': 'bytes=100-200'},
        ),
        assetId: '10',
      );

      expect(response.statusCode, 416);
      expect(header(response, 'content-range'), 'bytes */5');
      expect(header(response, 'accept-ranges'), 'bytes');

      verifyNever(
        () => mediaReadService.read(
          storageKey: any(named: 'storageKey'),
          start: any(named: 'start'),
          end: any(named: 'end'),
        ),
      );
    });

    test('returns authentication errors from the resolver', () async {
      userIdResolver = (_) async {
        throw AuthException(
          'توکن ورود معتبر نیست.',
          statusCode: 401,
        );
      };

      final response = await handler.handle(
        request: makeRequest('GET'),
        assetId: '10',
      );

      expect(response.statusCode, 401);

      verifyNever(
        () => mediaReadService.getReadableMedia(
          mediaAssetId: any(named: 'mediaAssetId'),
          currentUserId: any(named: 'currentUserId'),
          variantKey: any(named: 'variantKey'),
        ),
      );
    });

    test('passes the requested variant to the read service', () async {
      final response = await handler.handle(
        request: makeRequest(
          'GET',
          path: '/media/10?variant=thumbnail',
        ),
        assetId: '10',
      );

      expect(response.statusCode, 200);

      verify(
        () => mediaReadService.getReadableMedia(
          mediaAssetId: 10,
          currentUserId: 12,
          variantKey: 'thumbnail',
        ),
      ).called(1);
    });

    test('uses attachment for an unsafe MIME type', () async {
      media['mime_type'] = 'text/html';

      final response = await handler.handle(
        request: makeRequest('GET'),
        assetId: '10',
      );

      expect(response.statusCode, 200);
      expect(
        header(response, 'content-type'),
        'application/octet-stream',
      );
      expect(header(response, 'content-disposition'), 'attachment');
    });

    test('preserves MediaReadException status code', () async {
      when(
        () => mediaReadService.getReadableMedia(
          mediaAssetId: 10,
          currentUserId: 12,
          variantKey: 'master',
        ),
      ).thenThrow(
        const MediaReadException(
          'رسانه پیدا نشد.',
          statusCode: 404,
        ),
      );

      final response = await handler.handle(
        request: makeRequest('GET'),
        assetId: '10',
      );

      expect(response.statusCode, 404);
    });
  });
}
