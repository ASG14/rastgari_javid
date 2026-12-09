import 'dart:typed_data';

import 'package:backend/src/features/media/application/media_read_service.dart';
import 'package:backend/src/features/media/data/media_read_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

class MockMediaReadRepository extends Mock implements MediaReadRepository {}

class MockMediaStorage extends Mock implements MediaStorage {}

void main() {
  late MockMediaReadRepository repository;
  late MockMediaStorage storage;
  late MediaReadService service;

  const storageKey = 'media/master/asset-10.webp';

  Map<String, dynamic> mediaFixture({
    String variantKey = 'master',
    String key = storageKey,
    int sizeBytes = 5,
  }) {
    return {
      'media_asset_id': 10,
      'media_type': 'image',
      'variant_key': variantKey,
      'storage_key': key,
      'mime_type': 'image/webp',
      'size_bytes': sizeBytes,
      'width': 800,
      'height': 600,
      'checksum_sha256': 'a' * 64,
    };
  }

  setUp(() {
    repository = MockMediaReadRepository();
    storage = MockMediaStorage();

    service = MediaReadService(
      repository: repository,
      storage: storage,
    );

    when(
      () => repository.getReadableMedia(
        mediaAssetId: any(named: 'mediaAssetId'),
        currentUserId: any(named: 'currentUserId'),
        variantKey: any(named: 'variantKey'),
      ),
    ).thenAnswer((_) async => mediaFixture());

    when(() => storage.length(storageKey)).thenAnswer((_) async => 5);
  });

  group('getReadableMedia', () {
    test(
      'returns metadata when media is accessible and storage is valid',
      () async {
        final result = await service.getReadableMedia(
          mediaAssetId: 10,
          currentUserId: 7,
        );

        expect(result['media_asset_id'], 10);
        expect(result['media_type'], 'image');
        expect(result['variant_key'], 'master');
        expect(result['storage_key'], storageKey);
        expect(result['mime_type'], 'image/webp');
        expect(result['size_bytes'], 5);
        expect(result['width'], 800);
        expect(result['height'], 600);

        verify(
          () => repository.getReadableMedia(
            mediaAssetId: 10,
            currentUserId: 7,
            variantKey: 'master',
          ),
        ).called(1);
      },
    );

    test('requests the specified variant', () async {
      when(
        () => repository.getReadableMedia(
          mediaAssetId: 10,
          currentUserId: 7,
          variantKey: 'thumbnail',
        ),
      ).thenAnswer(
        (_) async => mediaFixture(
          variantKey: 'thumbnail',
          key: 'media/thumbnail/asset-10.webp',
        ),
      );

      when(
        () => storage.length('media/thumbnail/asset-10.webp'),
      ).thenAnswer((_) async => 5);

      final result = await service.getReadableMedia(
        mediaAssetId: 10,
        currentUserId: 7,
        variantKey: 'thumbnail',
      );

      expect(result['variant_key'], 'thumbnail');
      expect(
        result['storage_key'],
        'media/thumbnail/asset-10.webp',
      );
    });

    test('throws 404 when repository returns null', () async {
      when(
        () => repository.getReadableMedia(
          mediaAssetId: 10,
          currentUserId: 7,
          variantKey: 'master',
        ),
      ).thenAnswer((_) async => null);

      expect(
        () => service.getReadableMedia(
          mediaAssetId: 10,
          currentUserId: 7,
        ),
        throwsA(
          isA<MediaReadException>().having(
            (error) => error.statusCode,
            'statusCode',
            404,
          ),
        ),
      );
    });

    test('throws 404 when storage object does not exist', () async {
      when(() => storage.length(storageKey)).thenAnswer((_) async => null);

      expect(
        () => service.getReadableMedia(
          mediaAssetId: 10,
          currentUserId: 7,
        ),
        throwsA(
          isA<MediaReadException>().having(
            (error) => error.statusCode,
            'statusCode',
            404,
          ),
        ),
      );
    });

    test('throws 500 when stored size differs from metadata', () async {
      when(() => storage.length(storageKey)).thenAnswer((_) async => 12);

      expect(
        () => service.getReadableMedia(
          mediaAssetId: 10,
          currentUserId: 7,
        ),
        throwsA(
          isA<MediaReadException>().having(
            (error) => error.statusCode,
            'statusCode',
            500,
          ),
        ),
      );
    });

    test('throws 400 for an invalid asset id', () {
      expect(
        () => service.getReadableMedia(
          mediaAssetId: 0,
          currentUserId: 7,
        ),
        throwsA(
          isA<MediaReadException>().having(
            (error) => error.statusCode,
            'statusCode',
            400,
          ),
        ),
      );
    });

    test('throws 401 for an invalid user id', () {
      expect(
        () => service.getReadableMedia(
          mediaAssetId: 10,
          currentUserId: 0,
        ),
        throwsA(
          isA<MediaReadException>().having(
            (error) => error.statusCode,
            'statusCode',
            401,
          ),
        ),
      );
    });

    test('throws 400 for an invalid variant key', () {
      expect(
        () => service.getReadableMedia(
          mediaAssetId: 10,
          currentUserId: 7,
          variantKey: '../master',
        ),
        throwsA(
          isA<MediaReadException>().having(
            (error) => error.statusCode,
            'statusCode',
            400,
          ),
        ),
      );
    });

    test('allows anonymous viewer to be checked by repository', () async {
      await service.getReadableMedia(
        mediaAssetId: 10,
        currentUserId: null,
      );

      verify(
        () => repository.getReadableMedia(
          mediaAssetId: 10,
          currentUserId: null,
          variantKey: 'master',
        ),
      ).called(1);
    });
  });

  group('read', () {
    test('delegates the requested byte range to storage', () async {
      final bytes = Uint8List.fromList([1, 2, 3]);

      when(
        () => storage.read(
          storageKey,
          start: 2,
          end: 5,
        ),
      ).thenAnswer((_) => Stream.value(bytes));

      final result = await service
          .read(
            storageKey: storageKey,
            start: 2,
            end: 5,
          )
          .toList();

      expect(result, [bytes]);

      verify(
        () => storage.read(
          storageKey,
          start: 2,
          end: 5,
        ),
      ).called(1);
    });
  });
}
