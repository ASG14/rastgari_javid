import 'dart:io';

import 'package:backend/src/features/media/infrastructure/local_media_storage.dart';
import 'package:test/test.dart';

Future<List<int>> _readBytes(
  LocalMediaStorage storage,
  String key, {
  int start = 0,
  int? end,
}) async {
  return storage
      .read(key, start: start, end: end)
      .expand((chunk) => chunk)
      .toList();
}

void main() {
  late Directory temporaryDirectory;
  late LocalMediaStorage storage;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'rastgari-media-test-',
    );

    storage = LocalMediaStorage(rootPath: temporaryDirectory.path);
  });

  tearDown(() {
    if (temporaryDirectory.existsSync()) {
      temporaryDirectory.deleteSync(recursive: true);
    }
  });

  group('LocalMediaStorage', () {
    test('creates an empty object in nested directories', () async {
      await storage.create('uploads/user-1/image.bin');

      expect(await storage.exists('uploads/user-1/image.bin'), isTrue);
      expect(await storage.length('uploads/user-1/image.bin'), 0);
    });

    test('does not create an object that already exists', () async {
      await storage.create('uploads/image.bin');

      await expectLater(
        storage.create('uploads/image.bin'),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('appends bytes when the offset matches', () async {
      await storage.create('uploads/image.bin');

      await storage.append(
        key: 'uploads/image.bin',
        offset: 0,
        bytes: [1, 2, 3],
      );

      await storage.append(
        key: 'uploads/image.bin',
        offset: 3,
        bytes: [4, 5],
      );

      expect(await storage.length('uploads/image.bin'), 5);
      expect(
        await _readBytes(storage, 'uploads/image.bin'),
        [1, 2, 3, 4, 5],
      );
    });

    test('rejects an incorrect append offset', () async {
      await storage.create('uploads/image.bin');

      await storage.append(
        key: 'uploads/image.bin',
        offset: 0,
        bytes: [1, 2, 3],
      );

      await expectLater(
        storage.append(
          key: 'uploads/image.bin',
          offset: 1,
          bytes: [4],
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects an empty chunk', () async {
      await storage.create('uploads/image.bin');

      await expectLater(
        storage.append(
          key: 'uploads/image.bin',
          offset: 0,
          bytes: [],
        ),
        throwsArgumentError,
      );
    });

    test('truncates an object to the requested length', () async {
      await storage.create('uploads/image.bin');

      await storage.append(
        key: 'uploads/image.bin',
        offset: 0,
        bytes: [1, 2, 3, 4, 5],
      );

      await storage.truncate(
        key: 'uploads/image.bin',
        length: 3,
      );

      expect(await storage.length('uploads/image.bin'), 3);
      expect(
        await _readBytes(storage, 'uploads/image.bin'),
        [1, 2, 3],
      );
    });

    test('does not allow truncate to extend an object', () async {
      await storage.create('uploads/image.bin');

      await storage.append(
        key: 'uploads/image.bin',
        offset: 0,
        bytes: [1, 2, 3],
      );

      await expectLater(
        storage.truncate(
          key: 'uploads/image.bin',
          length: 5,
        ),
        throwsRangeError,
      );
    });

    test('reads a requested byte range', () async {
      await storage.create('uploads/image.bin');

      await storage.append(
        key: 'uploads/image.bin',
        offset: 0,
        bytes: [10, 20, 30, 40, 50],
      );

      final bytes = await _readBytes(
        storage,
        'uploads/image.bin',
        start: 1,
        end: 4,
      );

      expect(bytes, [20, 30, 40]);
    });

    test('promotes a temporary object to its destination', () async {
      await storage.create('tmp/session-1');

      await storage.append(
        key: 'tmp/session-1',
        offset: 0,
        bytes: [1, 2, 3],
      );

      await storage.promote(
        temporaryKey: 'tmp/session-1',
        destinationKey: 'media/user-1/image.bin',
      );

      expect(await storage.exists('tmp/session-1'), isFalse);
      expect(
        await storage.exists('media/user-1/image.bin'),
        isTrue,
      );
      expect(
        await _readBytes(storage, 'media/user-1/image.bin'),
        [1, 2, 3],
      );
    });

    test('rejects promotion when destination already exists', () async {
      await storage.create('tmp/source');
      await storage.create('media/destination');

      await expectLater(
        storage.promote(
          temporaryKey: 'tmp/source',
          destinationKey: 'media/destination',
        ),
        throwsA(isA<FileSystemException>()),
      );

      expect(await storage.exists('tmp/source'), isTrue);
    });

    test('deletes an existing object', () async {
      await storage.create('media/image.bin');

      await storage.delete('media/image.bin');

      expect(await storage.exists('media/image.bin'), isFalse);
      expect(await storage.length('media/image.bin'), isNull);
    });

    test('deleting a missing object does not fail', () async {
      await storage.delete('media/missing.bin');

      expect(await storage.exists('media/missing.bin'), isFalse);
    });

    test('returns null for the length of a missing object', () async {
      expect(await storage.length('media/missing.bin'), isNull);
    });

    test('rejects path traversal keys', () {
      expect(
        () => storage.exists('../outside.bin'),
        throwsArgumentError,
      );

      expect(
        () => storage.exists('media/../../outside.bin'),
        throwsArgumentError,
      );
    });

    test('rejects absolute and invalid keys', () {
      expect(
        () => storage.exists('/absolute/file.bin'),
        throwsArgumentError,
      );

      expect(
        () => storage.exists(r'media\file.bin'),
        throwsArgumentError,
      );

      expect(
        () => storage.exists('media//file.bin'),
        throwsArgumentError,
      );
    });
  });
}
