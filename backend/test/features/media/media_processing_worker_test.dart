import 'dart:typed_data';

import 'package:backend/src/features/media/application/media_processing_worker.dart';
import 'package:backend/src/features/media/data/media_processing_job_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';
import 'package:crypto/crypto.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

class MockMediaProcessingJobRepository extends Mock
    implements MediaProcessingJobRepository {}

class FakeMediaVariantRecord extends Fake implements MediaVariantRecord {}

class MemoryMediaStorage implements MediaStorage {
  final Map<String, Uint8List> _objects = {};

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
      throw StateError('Invalid append offset.');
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
      throw RangeError('Invalid truncate length.');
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

    final rangeEnd = end ?? bytes.length;

    if (start < 0 || rangeEnd < start || rangeEnd > bytes.length) {
      throw RangeError('Invalid read range.');
    }

    if (rangeEnd > start) {
      yield Uint8List.fromList(
        bytes.sublist(start, rangeEnd),
      );
    }
  }

  @override
  Future<void> promote({
    required String temporaryKey,
    required String destinationKey,
  }) async {
    final source = _objects.remove(temporaryKey);

    if (source == null) {
      throw StateError('Source object does not exist.');
    }

    if (_objects.containsKey(destinationKey)) {
      _objects[temporaryKey] = source;
      throw StateError('Destination object already exists.');
    }

    _objects[destinationKey] = source;
  }

  @override
  Future<void> delete(String key) async {
    _objects.remove(key);
  }

  @override
  Future<bool> exists(String key) async {
    return _objects.containsKey(key);
  }

  void put(String key, List<int> bytes) {
    _objects[key] = Uint8List.fromList(bytes);
  }

  Uint8List? get(String key) => _objects[key];
}

void main() {
  setUpAll(() {
    registerFallbackValue(FakeMediaVariantRecord());
  });

  group('MediaProcessingWorker', () {
    late MockMediaProcessingJobRepository repository;
    late MemoryMediaStorage storage;
    late MediaProcessingWorker worker;

    const workerId = 'test-worker';
    const leaseDuration = Duration(minutes: 10);

    setUp(() {
      repository = MockMediaProcessingJobRepository();
      storage = MemoryMediaStorage();

      worker = MediaProcessingWorker(
        repository: repository,
        storage: storage,
        workerId: workerId,
      );
    });

    test('returns false when there is no available job', () async {
      when(
        () => repository.claimNextJob(
          workerId: workerId,
          leaseDuration: leaseDuration,
        ),
      ).thenAnswer((_) async => null);

      final result = await worker.runOnce();

      expect(result, isFalse);

      verify(
        () => repository.claimNextJob(
          workerId: workerId,
          leaseDuration: leaseDuration,
        ),
      ).called(1);

      verifyNever(
        () => repository.failJob(
          jobId: any(named: 'jobId'),
          workerId: any(named: 'workerId'),
          error: any(named: 'error'),
        ),
      );
    });

    test('fails a job when its source storage key is missing', () async {
      when(
        () => repository.claimNextJob(
          workerId: workerId,
          leaseDuration: leaseDuration,
        ),
      ).thenAnswer(
        (_) async => {
          'job_id': 12,
          'source_storage_key': null,
          'storage_key': 'media/12/master.mp4',
          'size_bytes': 100,
          'media_type': 'video',
          'mime_type': 'video/mp4',
        },
      );

      when(
        () => repository.failJob(
          jobId: 12,
          workerId: workerId,
          error: any(named: 'error'),
        ),
      ).thenAnswer((_) async => true);

      final result = await worker.runOnce();

      expect(result, isTrue);

      verify(
        () => repository.failJob(
          jobId: 12,
          workerId: workerId,
          error: any(named: 'error'),
        ),
      ).called(1);

      verifyNever(
        () => repository.completeJob(
          jobId: any(named: 'jobId'),
          workerId: any(named: 'workerId'),
          finalSizeBytes: any(named: 'finalSizeBytes'),
          finalChecksum: any(named: 'finalChecksum'),
          finalMimeType: any(named: 'finalMimeType'),
          variants: any(named: 'variants'),
          width: any(named: 'width'),
          height: any(named: 'height'),
        ),
      );
    });

    test(
      'copies video, completes the job, and deletes the source',
      () async {
        final sourceBytes = Uint8List.fromList(
          'test-video-content'.codeUnits,
        );

        final checksum = sha256.convert(sourceBytes).toString();

        storage.put('uploads/source-12', sourceBytes);

        when(
          () => repository.claimNextJob(
            workerId: workerId,
            leaseDuration: leaseDuration,
          ),
        ).thenAnswer(
          (_) async => {
            'job_id': 12,
            'media_asset_id': 50,
            'source_storage_key': 'uploads/source-12',
            'storage_key': 'media/50/master.mp4',
            'size_bytes': sourceBytes.length,
            'media_type': 'video',
            'mime_type': 'video/mp4',
            'original_checksum_sha256': checksum,
            'width': null,
            'height': null,
          },
        );

        when(
          () => repository.renewJobLease(
            jobId: 12,
            workerId: workerId,
            leaseDuration: leaseDuration,
          ),
        ).thenAnswer((_) async => true);

        when(
          () => repository.completeJob(
            jobId: 12,
            workerId: workerId,
            finalSizeBytes: any(named: 'finalSizeBytes'),
            finalChecksum: any(named: 'finalChecksum'),
            finalMimeType: any(named: 'finalMimeType'),
            variants: any(named: 'variants'),
            width: any(named: 'width'),
            height: any(named: 'height'),
          ),
        ).thenAnswer((_) async => true);

        final result = await worker.runOnce();

        expect(result, isTrue);

        expect(
          storage.get('media/50/master.mp4'),
          equals(sourceBytes),
        );

        expect(
          await storage.exists('uploads/source-12'),
          isFalse,
        );

        verify(
          () => repository.completeJob(
            jobId: 12,
            workerId: workerId,
            finalSizeBytes: sourceBytes.length,
            finalChecksum: checksum,
            finalMimeType: 'video/mp4',
            variants: any(named: 'variants'),
            width: null,
            height: null,
          ),
        ).called(1);

        verify(
          () => repository.renewJobLease(
            jobId: 12,
            workerId: workerId,
            leaseDuration: leaseDuration,
          ),
        ).called(2);

        verifyNever(
          () => repository.failJob(
            jobId: any(named: 'jobId'),
            workerId: any(named: 'workerId'),
            error: any(named: 'error'),
          ),
        );
      },
    );

    test(
      'does not delete source when completing the job fails',
      () async {
        final sourceBytes = Uint8List.fromList(
          'test-video-content'.codeUnits,
        );

        final checksum = sha256.convert(sourceBytes).toString();

        storage.put('uploads/source-13', sourceBytes);

        when(
          () => repository.claimNextJob(
            workerId: workerId,
            leaseDuration: leaseDuration,
          ),
        ).thenAnswer(
          (_) async => {
            'job_id': 13,
            'media_asset_id': 51,
            'source_storage_key': 'uploads/source-13',
            'storage_key': 'media/51/master.mp4',
            'size_bytes': sourceBytes.length,
            'media_type': 'video',
            'mime_type': 'video/mp4',
            'original_checksum_sha256': checksum,
            'width': null,
            'height': null,
          },
        );

        when(
          () => repository.renewJobLease(
            jobId: 13,
            workerId: workerId,
            leaseDuration: leaseDuration,
          ),
        ).thenAnswer((_) async => true);

        when(
          () => repository.completeJob(
            jobId: 13,
            workerId: workerId,
            finalSizeBytes: any(named: 'finalSizeBytes'),
            finalChecksum: any(named: 'finalChecksum'),
            finalMimeType: any(named: 'finalMimeType'),
            variants: any(named: 'variants'),
            width: any(named: 'width'),
            height: any(named: 'height'),
          ),
        ).thenAnswer((_) async => false);

        when(
          () => repository.failJob(
            jobId: 13,
            workerId: workerId,
            error: any(named: 'error'),
          ),
        ).thenAnswer((_) async => false);

        final result = await worker.runOnce();

        expect(result, isTrue);

        expect(
          await storage.exists('uploads/source-13'),
          isTrue,
        );

        verify(
          () => repository.failJob(
            jobId: 13,
            workerId: workerId,
            error: any(named: 'error'),
          ),
        ).called(1);
      },
    );
  });
}
