import 'dart:typed_data';

import 'package:backend/src/features/media/application/media_processing_cleanup_worker.dart';
import 'package:backend/src/features/media/data/media_processing_cleanup_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';
import 'package:test/test.dart';

void main() {
  group('MediaProcessingCleanupWorker', () {
    late _FakeRepository repository;
    late _FakeStorage storage;
    late MediaProcessingCleanupWorker worker;

    setUp(() {
      repository = _FakeRepository();
      storage = _FakeStorage();

      worker = MediaProcessingCleanupWorker(
        repository: repository,
        storage: storage,
        workerId: 'cleanup-test-worker',
      );
    });

    test('returns false when no failed job is available', () async {
      repository.nextJob = null;

      final result = await worker.runOnce();

      expect(result, isFalse);
      expect(storage.deletedKeys, isEmpty);
      expect(repository.completeCalls, 0);
    });

    test('deletes master and thumbnail and completes cleanup', () async {
      repository.nextJob = {
        'job_id': 42,
        'storage_key': 'media/12/session/master',
      };

      final result = await worker.runOnce();

      expect(result, isTrue);

      expect(
        storage.deletedKeys,
        [
          'media/12/session/master',
          'media/12/session/master-thumbnail.webp',
        ],
      );

      expect(repository.completeCalls, 1);
      expect(repository.lastCompletedJobId, 42);
      expect(repository.lastCompletedWorkerId, 'cleanup-test-worker');
      expect(repository.failCalls, 0);
    });

    test('records cleanup failure when storage deletion fails', () async {
      repository.nextJob = {
        'job_id': 43,
        'storage_key': 'media/12/session/master',
      };

      storage.failOnKey = 'media/12/session/master-thumbnail.webp';

      final result = await worker.runOnce();

      expect(result, isTrue);
      expect(repository.completeCalls, 0);
      expect(repository.failCalls, 1);
      expect(repository.lastFailedJobId, 43);
      expect(repository.lastError, isNotEmpty);

      expect(
        repository.lastRetryDelay,
        const Duration(minutes: 5),
      );
    });

    test('does not report completion when cleanup lease is lost', () async {
      repository.nextJob = {
        'job_id': 44,
        'storage_key': 'media/12/session/master',
      };

      repository.completeResult = false;

      final result = await worker.runOnce();

      expect(result, isTrue);
      expect(repository.completeCalls, 1);
      expect(repository.failCalls, 0);
    });
  });
}

class _FakeRepository extends MediaProcessingCleanupRepository {
  Map<String, dynamic>? nextJob;

  bool completeResult = true;

  int completeCalls = 0;
  int failCalls = 0;

  int? lastCompletedJobId;
  int? lastFailedJobId;

  String? lastCompletedWorkerId;
  String? lastError;

  Duration? lastRetryDelay;

  @override
  Future<Map<String, dynamic>?> claimNextFailedJob({
    required String workerId,
    Duration leaseDuration = const Duration(minutes: 2),
  }) async {
    return nextJob;
  }

  @override
  Future<bool> completeCleanup({
    required int jobId,
    required String workerId,
  }) async {
    completeCalls++;
    lastCompletedJobId = jobId;
    lastCompletedWorkerId = workerId;

    return completeResult;
  }

  @override
  Future<bool> failCleanup({
    required int jobId,
    required String workerId,
    required String error,
    Duration retryDelay = const Duration(minutes: 5),
  }) async {
    failCalls++;
    lastFailedJobId = jobId;
    lastError = error;
    lastRetryDelay = retryDelay;

    return true;
  }
}

class _FakeStorage implements MediaStorage {
  final List<String> deletedKeys = [];

  String? failOnKey;

  @override
  Future<void> delete(String key) async {
    if (key == failOnKey) {
      throw StateError('Simulated storage deletion failure.');
    }

    deletedKeys.add(key);
  }

  @override
  Future<void> create(String key) async {
    throw UnimplementedError();
  }

  @override
  Future<void> append({
    required String key,
    required int offset,
    required List<int> bytes,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<int?> length(String key) async {
    return null;
  }

  @override
  Future<void> truncate({
    required String key,
    required int length,
  }) async {
    throw UnimplementedError();
  }

  @override
  Stream<Uint8List> read(
    String key, {
    int start = 0,
    int? end,
  }) {
    return const Stream.empty();
  }

  @override
  Future<void> promote({
    required String temporaryKey,
    required String destinationKey,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<bool> exists(String key) async {
    return false;
  }
}
