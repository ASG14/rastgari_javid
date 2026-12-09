import 'dart:typed_data';

import 'package:backend/src/features/media/application/media_processing_worker.dart';
import 'package:backend/src/features/media/data/media_processing_job_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

void main() {
  group('MediaProcessingWorker reliability', () {
    test('does not complete a job when the source file is missing', () async {
      final repository = FakeMediaProcessingJobRepository();
      final storage = MemoryMediaStorage();
      final worker = _createWorker(repository, storage);

      await worker.runOnce();

      expect(repository.completeCalls, 0);
      expect(repository.failCalls, 1);
      expect(repository.lastError, contains('Source file size'));
      expect(repository.claimCalls, 1);
    });

    test('does not complete a job when source size is incorrect', () async {
      final bytes = Uint8List.fromList([1, 2, 3, 4]);

      final repository = FakeMediaProcessingJobRepository(
        job: _videoJob(sizeBytes: 10),
      );
      final storage = MemoryMediaStorage()..put('temporary/source.mp4', bytes);

      final worker = _createWorker(repository, storage);

      await worker.runOnce();

      expect(repository.completeCalls, 0);
      expect(repository.failCalls, 1);
      expect(
        await storage.exists('temporary/source.mp4'),
        isTrue,
      );
      expect(
        await storage.exists('media/final.mp4'),
        isFalse,
      );
    });

    test(
      'preserves source when completeJob rejects the completion',
      () async {
        final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);

        final repository = FakeMediaProcessingJobRepository(
          completeResult: false,
        );
        final storage = MemoryMediaStorage()
          ..put('temporary/source.mp4', bytes);

        final worker = _createWorker(repository, storage);

        await worker.runOnce();

        expect(repository.completeCalls, 1);
        expect(repository.failCalls, 1);
        expect(
          await storage.exists('temporary/source.mp4'),
          isTrue,
        );
        expect(
          await storage.exists('media/final.mp4'),
          isTrue,
        );
      },
    );

    test(
      'does not fail a completed job when source cleanup fails',
      () async {
        final bytes = Uint8List.fromList([8, 7, 6, 5, 4]);

        final repository = FakeMediaProcessingJobRepository();
        final storage = MemoryMediaStorage(
          failDeleteKeys: {'temporary/source.mp4'},
        )..put('temporary/source.mp4', bytes);

        final worker = _createWorker(repository, storage);

        await worker.runOnce();

        expect(repository.completeCalls, 1);
        expect(repository.failCalls, 0);
        expect(
          repository.lastCompletedChecksum,
          sha256.convert(bytes).toString(),
        );
        expect(repository.lastCompletedSize, bytes.length);

        expect(
          await storage.exists('temporary/source.mp4'),
          isTrue,
        );
        expect(
          await storage.exists('media/final.mp4'),
          isTrue,
        );
      },
    );

    test(
      'does not complete a job after losing its lease before finalization',
      () async {
        final bytes = Uint8List.fromList([10, 20, 30, 40]);

        final repository = FakeMediaProcessingJobRepository(
          leaseResults: [true, false],
        );
        final storage = MemoryMediaStorage()
          ..put('temporary/source.mp4', bytes);

        final worker = _createWorker(repository, storage);

        await worker.runOnce();

        expect(repository.completeCalls, 0);
        expect(repository.failCalls, 1);
        expect(
          await storage.exists('temporary/source.mp4'),
          isTrue,
        );
      },
    );
  });
}

MediaProcessingWorker _createWorker(
  FakeMediaProcessingJobRepository repository,
  MemoryMediaStorage storage,
) {
  return MediaProcessingWorker(
    repository: repository,
    storage: storage,
    workerId: 'reliability-test-worker',
  );
}

Map<String, dynamic> _videoJob({int sizeBytes = 5}) {
  return {
    'job_id': 501,
    'media_asset_id': 901,
    'source_storage_key': 'temporary/source.mp4',
    'storage_key': 'media/final.mp4',
    'media_type': 'video',
    'mime_type': 'video/mp4',
    'size_bytes': sizeBytes,
    'original_checksum_sha256': null,
    'width': null,
    'height': null,
  };
}

class FakeMediaProcessingJobRepository extends MediaProcessingJobRepository {
  FakeMediaProcessingJobRepository({
    Map<String, dynamic>? job,
    this.completeResult = true,
    List<bool>? leaseResults,
  }) : job = job ?? _videoJob(),
       _leaseResults = List<bool>.from(leaseResults ?? [true, true]);

  final Map<String, dynamic> job;
  final bool completeResult;
  final List<bool> _leaseResults;

  int claimCalls = 0;
  int renewCalls = 0;
  int completeCalls = 0;
  int failCalls = 0;

  String? lastError;
  String? lastCompletedChecksum;
  int? lastCompletedSize;

  @override
  Future<Map<String, dynamic>?> claimNextJob({
    required String workerId,
    Duration leaseDuration = const Duration(minutes: 10),
  }) async {
    claimCalls++;
    return Map<String, dynamic>.from(job);
  }

  @override
  Future<bool> renewJobLease({
    required int jobId,
    required String workerId,
    Duration leaseDuration = const Duration(minutes: 10),
  }) async {
    renewCalls++;

    if (_leaseResults.isEmpty) return true;

    return _leaseResults.removeAt(0);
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
    completeCalls++;
    lastCompletedChecksum = finalChecksum;
    lastCompletedSize = finalSizeBytes;

    return completeResult;
  }

  @override
  Future<bool> failJob({
    required int jobId,
    required String workerId,
    required String error,
    Duration retryDelay = const Duration(minutes: 2),
  }) async {
    failCalls++;
    lastError = error;

    return true;
  }
}

class MemoryMediaStorage implements MediaStorage {
  MemoryMediaStorage({
    Set<String> failDeleteKeys = const {},
  }) : _failDeleteKeys = failDeleteKeys;

  final Map<String, Uint8List> _objects = {};
  final Set<String> _failDeleteKeys;

  void put(String key, List<int> bytes) {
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

    if (offset != current.length) {
      throw StateError('Invalid append offset for $key');
    }

    final builder = BytesBuilder(copy: false)
      ..add(current)
      ..add(bytes);

    _objects[key] = builder.takeBytes();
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

    if (start == actualEnd) return;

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
    if (_failDeleteKeys.contains(key)) {
      throw StateError('Simulated delete failure: $key');
    }

    _objects.remove(key);
  }

  @override
  Future<bool> exists(String key) async {
    return _objects.containsKey(key);
  }
}
