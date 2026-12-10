import 'dart:typed_data';

import 'package:backend/src/features/media/application/media_processing_retry_service.dart';
import 'package:backend/src/features/media/data/media_processing_retry_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

void main() {
  group('MediaProcessingRetryService', () {
    late Uint8List sourceBytes;
    late String sourceChecksum;
    late FakeMediaProcessingRetryRepository repository;
    late MemoryMediaStorage storage;
    late MediaProcessingRetryService service;

    setUp(() {
      sourceBytes = Uint8List.fromList([1, 2, 3, 4, 5]);
      sourceChecksum = sha256.convert(sourceBytes).toString();

      repository = FakeMediaProcessingRetryRepository(
        candidate: _validCandidate(
          sourceBytes: sourceBytes,
          checksum: sourceChecksum,
        ),
      );

      storage = MemoryMediaStorage()..put('uploads/source-100', sourceBytes);

      service = MediaProcessingRetryService(
        repository: repository,
        storage: storage,
      );
    });

    test('requeues a valid failed job', () async {
      final result = await service.retry(jobId: 100);

      expect(result, MediaProcessingRetryResult.requeued);
      expect(repository.retryCalled, isTrue);
      expect(repository.lastRetryJobId, 100);
      expect(
        repository.lastRetrySourceStorageKey,
        'uploads/source-100',
      );
    });

    test('returns notEligible when candidate does not exist', () async {
      repository.candidate = null;

      final result = await service.retry(jobId: 100);

      expect(result, MediaProcessingRetryResult.notEligible);
      expect(repository.retryCalled, isFalse);
    });

    test('returns sourceMissing when source file does not exist', () async {
      storage.remove('uploads/source-100');

      final result = await service.retry(jobId: 100);

      expect(result, MediaProcessingRetryResult.sourceMissing);
      expect(repository.retryCalled, isFalse);
    });

    test('returns sourceSizeMismatch when source size differs', () async {
      storage.put(
        'uploads/source-100',
        Uint8List.fromList([1, 2, 3]),
      );

      final result = await service.retry(jobId: 100);

      expect(result, MediaProcessingRetryResult.sourceSizeMismatch);
      expect(repository.retryCalled, isFalse);
    });

    test(
      'returns sourceChecksumMismatch when source checksum differs',
      () async {
        // Same length, different content.
        storage.put(
          'uploads/source-100',
          Uint8List.fromList([5, 4, 3, 2, 1]),
        );

        final result = await service.retry(jobId: 100);

        expect(result, MediaProcessingRetryResult.sourceChecksumMismatch);
        expect(repository.retryCalled, isFalse);
      },
    );

    test('returns sourceMetadataInvalid when original size is zero', () async {
      repository.candidate = _validCandidate(
        sourceBytes: sourceBytes,
        checksum: sourceChecksum,
      )..['original_size_bytes'] = 0;

      final result = await service.retry(jobId: 100);

      expect(result, MediaProcessingRetryResult.sourceMetadataInvalid);
      expect(repository.retryCalled, isFalse);
    });

    test(
      'returns sourceMetadataInvalid when expected upload size differs',
      () async {
        repository.candidate = _validCandidate(
          sourceBytes: sourceBytes,
          checksum: sourceChecksum,
        )..['expected_size_bytes'] = sourceBytes.length + 1;

        final result = await service.retry(jobId: 100);

        expect(result, MediaProcessingRetryResult.sourceMetadataInvalid);
        expect(repository.retryCalled, isFalse);
      },
    );

    test(
      'returns sourceMetadataInvalid when original checksum is invalid',
      () async {
        repository.candidate = _validCandidate(
          sourceBytes: sourceBytes,
          checksum: 'invalid-checksum',
        );

        final result = await service.retry(jobId: 100);

        expect(result, MediaProcessingRetryResult.sourceMetadataInvalid);
        expect(repository.retryCalled, isFalse);
      },
    );

    test(
      'returns sourceMetadataInvalid when expected checksum differs',
      () async {
        repository.candidate = _validCandidate(
          sourceBytes: sourceBytes,
          checksum: sourceChecksum,
        )..['expected_checksum_sha256'] = 'a' * 64;

        final result = await service.retry(jobId: 100);

        expect(result, MediaProcessingRetryResult.sourceMetadataInvalid);
        expect(repository.retryCalled, isFalse);
      },
    );

    test('returns notEligible when repository rejects requeue', () async {
      repository.retryResult = false;

      final result = await service.retry(jobId: 100);

      expect(result, MediaProcessingRetryResult.notEligible);
      expect(repository.retryCalled, isTrue);
    });

    test('throws ArgumentError for an invalid job ID', () async {
      await expectLater(
        service.retry(jobId: 0),
        throwsArgumentError,
      );

      expect(repository.retryCalled, isFalse);
    });
  });
}

Map<String, dynamic> _validCandidate({
  required Uint8List sourceBytes,
  required String checksum,
}) {
  return {
    'source_storage_key': 'uploads/source-100',
    'original_size_bytes': sourceBytes.length,
    'expected_size_bytes': sourceBytes.length,
    'original_checksum_sha256': checksum,
    'expected_checksum_sha256': checksum,
  };
}

class FakeMediaProcessingRetryRepository
    extends MediaProcessingRetryRepository {
  FakeMediaProcessingRetryRepository({this.candidate});

  Map<String, dynamic>? candidate;

  bool retryResult = true;
  bool retryCalled = false;

  int? lastRetryJobId;
  String? lastRetrySourceStorageKey;

  @override
  Future<Map<String, dynamic>?> getRetryCandidate({
    required int jobId,
  }) async {
    return candidate;
  }

  @override
  Future<bool> retryFailedJob({
    required int jobId,
    required String sourceStorageKey,
  }) async {
    retryCalled = true;
    lastRetryJobId = jobId;
    lastRetrySourceStorageKey = sourceStorageKey;

    return retryResult;
  }
}

class MemoryMediaStorage implements MediaStorage {
  final Map<String, Uint8List> _files = {};

  void put(String key, Uint8List bytes) {
    _files[key] = Uint8List.fromList(bytes);
  }

  void remove(String key) {
    _files.remove(key);
  }

  @override
  Future<void> create(String key) async {
    _files[key] = Uint8List(0);
  }

  @override
  Future<void> append({
    required String key,
    required int offset,
    required List<int> bytes,
  }) async {
    final existing = _files[key] ?? Uint8List(0);

    if (offset != existing.length) {
      throw StateError('Invalid append offset.');
    }

    _files[key] = Uint8List.fromList([
      ...existing,
      ...bytes,
    ]);
  }

  @override
  Future<int?> length(String key) async {
    return _files[key]?.length;
  }

  @override
  Future<void> truncate({
    required String key,
    required int length,
  }) async {
    final existing = _files[key];

    if (existing == null) {
      return;
    }

    if (length < 0 || length > existing.length) {
      throw RangeError('Invalid truncate length.');
    }

    _files[key] = Uint8List.fromList(
      existing.sublist(0, length),
    );
  }

  @override
  Stream<Uint8List> read(
    String key, {
    int start = 0,
    int? end,
  }) async* {
    final bytes = _files[key];

    if (bytes == null) {
      throw StateError('File does not exist.');
    }

    final actualEnd = end ?? bytes.length;

    if (start < 0 || actualEnd < start || actualEnd > bytes.length) {
      throw RangeError('Invalid read range.');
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
    final bytes = _files.remove(temporaryKey);

    if (bytes != null) {
      _files[destinationKey] = bytes;
    }
  }

  @override
  Future<void> delete(String key) async {
    _files.remove(key);
  }

  @override
  Future<bool> exists(String key) async {
    return _files.containsKey(key);
  }
}
