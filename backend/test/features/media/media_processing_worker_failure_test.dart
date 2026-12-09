import 'dart:typed_data';

import 'package:backend/src/features/media/application/media_processing_worker.dart';
import 'package:backend/src/features/media/data/media_processing_job_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';
import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:test/test.dart';

void main() {
  const workerId = 'test-worker';
  const leaseDuration = Duration(minutes: 10);

  group('MediaProcessingWorker image processing', () {
    test('rejects an image with an invalid original checksum', () async {
      final sourceBytes = _createPng();
      final storage = MemoryMediaStorage()
        ..put('temporary/image.png', sourceBytes);

      final repository = FakeMediaProcessingJobRepository(
        job: _imageJob(
          sourceBytes,
          checksum: List.filled(64, '0').join(),
        ),
      );

      final worker = MediaProcessingWorker(
        repository: repository,
        storage: storage,
        workerId: workerId,
        leaseDuration: leaseDuration,
      );

      final processed = await worker.runOnce();

      expect(processed, isTrue);
      expect(repository.failCount, 1);
      expect(repository.completeCount, 0);
      expect(repository.lastError, contains('checksum'));
      expect(await storage.exists('temporary/image.png'), isTrue);
      expect(await storage.exists('assets/image.webp'), isFalse);
    });

    test('does not complete or delete source when lease is lost', () async {
      final sourceBytes = _createPng();
      final storage = MemoryMediaStorage()
        ..put('temporary/image.png', sourceBytes);

      final repository = FakeMediaProcessingJobRepository(
        job: _imageJob(
          sourceBytes,
          checksum: sha256.convert(sourceBytes).toString(),
        ),
        leaseResult: false,
      );

      final worker = MediaProcessingWorker(
        repository: repository,
        storage: storage,
        workerId: workerId,
        leaseDuration: leaseDuration,
      );

      final processed = await worker.runOnce();

      expect(processed, isTrue);
      expect(repository.failCount, 1);
      expect(repository.completeCount, 0);
      expect(repository.lastError, contains('lease'));
      expect(await storage.exists('temporary/image.png'), isTrue);

      // A partial destination may remain after a failed write.
      // The retry must overwrite it rather than trusting its contents.
      expect(await storage.exists('assets/image.webp'), isTrue);
    });

    test(
      'processes an image and persists master and thumbnail variants',
      () async {
        final sourceBytes = _createPng();
        final storage = MemoryMediaStorage()
          ..put('temporary/image.png', sourceBytes);

        final repository = FakeMediaProcessingJobRepository(
          job: _imageJob(
            sourceBytes,
            checksum: sha256.convert(sourceBytes).toString(),
          ),
        );

        final worker = MediaProcessingWorker(
          repository: repository,
          storage: storage,
          workerId: workerId,
          leaseDuration: leaseDuration,
        );

        final processed = await worker.runOnce();

        expect(processed, isTrue);
        expect(repository.failCount, 0);
        expect(repository.completeCount, 1);

        expect(repository.finalMimeType, 'image/webp');
        expect(repository.finalWidth, 40);
        expect(repository.finalHeight, 20);

        expect(
          repository.completedVariants.map((variant) => variant.variantKey),
          containsAll(['master', 'thumbnail']),
        );

        final master = repository.completedVariants.singleWhere(
          (variant) => variant.variantKey == 'master',
        );

        final thumbnail = repository.completedVariants.singleWhere(
          (variant) => variant.variantKey == 'thumbnail',
        );

        expect(master.mimeType, 'image/webp');
        expect(master.width, 40);
        expect(master.height, 20);
        expect(master.checksumSha256, isNotNull);

        expect(thumbnail.mimeType, 'image/webp');
        expect(thumbnail.width, 40);
        expect(thumbnail.height, 20);
        expect(thumbnail.checksumSha256, isNotNull);

        expect(await storage.exists('assets/image.webp'), isTrue);
        expect(
          await storage.exists('assets/image.webp-thumbnail.webp'),
          isTrue,
        );

        expect(await storage.exists('temporary/image.png'), isFalse);

        final masterBytes = await _readBytes(
          storage,
          'assets/image.webp',
        );

        final decodedMaster = img.decodeImage(masterBytes);

        expect(decodedMaster, isNotNull);
        expect(decodedMaster!.width, 40);
        expect(decodedMaster.height, 20);
      },
    );
  });
}

Map<String, dynamic> _imageJob(
  Uint8List sourceBytes, {
  required String checksum,
}) {
  return {
    'job_id': 101,
    'source_storage_key': 'temporary/image.png',
    'storage_key': 'assets/image.webp',
    'size_bytes': sourceBytes.length,
    'media_type': 'image',
    'mime_type': 'image/png',
    'original_checksum_sha256': checksum,
    'width': 40,
    'height': 20,
  };
}

Uint8List _createPng() {
  final image = img.Image(
    width: 40,
    height: 20,
  );

  for (final pixel in image) {
    pixel
      ..r = 120
      ..g = 80
      ..b = 200;
  }

  return Uint8List.fromList(img.encodePng(image));
}

Future<Uint8List> _readBytes(
  MemoryMediaStorage storage,
  String key,
) async {
  final builder = BytesBuilder(copy: false);

  await for (final chunk in storage.read(key)) {
    builder.add(chunk);
  }

  return builder.takeBytes();
}

class FakeMediaProcessingJobRepository extends MediaProcessingJobRepository {
  FakeMediaProcessingJobRepository({
    required this.job,
    this.leaseResult = true,
  });

  final Map<String, dynamic> job;
  final bool leaseResult;

  int failCount = 0;
  int completeCount = 0;

  String? lastError;
  String? finalMimeType;
  int? finalWidth;
  int? finalHeight;

  List<MediaVariantRecord> completedVariants = [];

  @override
  Future<Map<String, dynamic>?> claimNextJob({
    required String workerId,
    Duration leaseDuration = const Duration(minutes: 10),
  }) async {
    return job;
  }

  @override
  Future<bool> renewJobLease({
    required int jobId,
    required String workerId,
    Duration leaseDuration = const Duration(minutes: 10),
  }) async {
    return leaseResult;
  }

  @override
  Future<bool> completeJob({
    required int jobId,
    required String workerId,
    required int finalSizeBytes,
    required String finalChecksum,
    required String finalMimeType,
    required List<MediaVariantRecord> variants,
    int? width,
    int? height,
  }) async {
    completeCount++;
    this.finalMimeType = finalMimeType;
    finalWidth = width;
    finalHeight = height;
    completedVariants = List<MediaVariantRecord>.from(variants);

    return true;
  }

  @override
  Future<bool> failJob({
    required int jobId,
    required String workerId,
    required String error,
    Duration retryDelay = const Duration(minutes: 2),
  }) async {
    failCount++;
    lastError = error;

    return true;
  }
}

class MemoryMediaStorage implements MediaStorage {
  final Map<String, Uint8List> _objects = {};

  void put(String key, Uint8List bytes) {
    _objects[key] = Uint8List.fromList(bytes);
  }

  @override
  Future<void> create(String key) async {
    if (_objects.containsKey(key)) {
      throw StateError('Object already exists: $key');
    }

    _objects[key] = Uint8List(0);
  }

  @override
  Future<void> append({
    required String key,
    required int offset,
    required List<int> bytes,
  }) async {
    final current = _objects[key];

    if (current == null) {
      throw StateError('Object does not exist: $key');
    }

    if (current.length != offset) {
      throw StateError('Invalid append offset for $key');
    }

    _objects[key] = Uint8List.fromList([
      ...current,
      ...bytes,
    ]);
  }

  @override
  Future<int?> length(String key) async {
    return _objects[key]?.length;
  }

  @override
  Future<void> truncate({
    required String key,
    required int length,
  }) async {
    final current = _objects[key];

    if (current == null) {
      throw StateError('Object does not exist: $key');
    }

    if (length < 0 || length > current.length) {
      throw ArgumentError.value(length, 'length');
    }

    _objects[key] = Uint8List.fromList(
      current.sublist(0, length),
    );
  }

  @override
  Stream<Uint8List> read(
    String key, {
    int start = 0,
    int? end,
  }) async* {
    final bytes = _objects[key];

    if (bytes == null) {
      throw StateError('Object does not exist: $key');
    }

    final actualEnd = end ?? bytes.length;

    if (start < 0 || actualEnd < start || actualEnd > bytes.length) {
      throw RangeError('Invalid read range for $key');
    }

    yield Uint8List.fromList(
      bytes.sublist(start, actualEnd),
    );
  }

  @override
  Future<void> promote({
    required String temporaryKey,
    required String destinationKey,
  }) async {
    final bytes = _objects.remove(temporaryKey);

    if (bytes == null) {
      throw StateError('Object does not exist: $temporaryKey');
    }

    _objects[destinationKey] = bytes;
  }

  @override
  Future<void> delete(String key) async {
    _objects.remove(key);
  }

  @override
  Future<bool> exists(String key) async {
    return _objects.containsKey(key);
  }
}
