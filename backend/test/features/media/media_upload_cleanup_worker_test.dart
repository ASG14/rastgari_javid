import 'dart:typed_data';

import 'package:backend/src/features/media/application/media_upload_cleanup_worker.dart';
import 'package:backend/src/features/media/data/media_upload_cleanup_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';
import 'package:test/test.dart';

void main() {
  group('MediaUploadCleanupWorker', () {
    late FakeCleanupRepository repository;
    late MemoryMediaStorage storage;
    late MediaUploadCleanupWorker worker;

    setUp(() {
      repository = FakeCleanupRepository();
      storage = MemoryMediaStorage();

      worker = MediaUploadCleanupWorker(
        repository: repository,
        storage: storage,
        workerId: 'cleanup-test-worker',
        retryDelay: const Duration(minutes: 5),
      );
    });

    test('returns false when there is no expired session', () async {
      final result = await worker.runOnce();

      expect(result, isFalse);
      expect(repository.claimCalls, 1);
      expect(storage.deleteCalls, 0);
      expect(repository.completeCalls, 0);
    });

    test('deletes the temporary file and completes cleanup', () async {
      repository.session = _session();

      storage.put('temporary/uploads/12/session.upload', [1, 2, 3]);

      final result = await worker.runOnce();

      expect(result, isTrue);
      expect(storage.deleteCalls, 1);
      expect(
        await storage.exists('temporary/uploads/12/session.upload'),
        isFalse,
      );

      expect(repository.completeCalls, 1);
      expect(repository.failCalls, 0);
      expect(repository.lastCompletedSessionKey, 'session-123');
    });

    test('treats an already missing temporary file as cleaned', () async {
      repository.session = _session();

      final result = await worker.runOnce();

      expect(result, isTrue);
      expect(storage.deleteCalls, 1);
      expect(repository.completeCalls, 1);
      expect(repository.failCalls, 0);
    });

    test('records a failed deletion and schedules a retry', () async {
      repository.session = _session();

      storage.put('temporary/uploads/12/session.upload', [1, 2, 3]);
      storage.failDelete = true;

      final result = await worker.runOnce();

      expect(result, isTrue);
      expect(repository.completeCalls, 0);
      expect(repository.failCalls, 1);
      expect(
        repository.lastFailedSessionKey,
        'session-123',
      );
      expect(
        repository.lastFailure,
        contains('Simulated delete failure'),
      );
      expect(
        repository.lastRetryDelay,
        const Duration(minutes: 5),
      );
    });

    test('does not mark cleanup complete after losing its lease', () async {
      repository.session = _session();
      repository.completeResult = false;

      storage.put('temporary/uploads/12/session.upload', [1, 2, 3]);

      final result = await worker.runOnce();

      expect(result, isTrue);
      expect(repository.completeCalls, 1);
      expect(repository.failCalls, 0);

      expect(
        await storage.exists('temporary/uploads/12/session.upload'),
        isFalse,
      );
    });
  });
}

Map<String, dynamic> _session() {
  return {
    'session_key': 'session-123',
    'temporary_storage_key': 'temporary/uploads/12/session.upload',
    'cleanup_attempts': 1,
  };
}

class FakeCleanupRepository extends MediaUploadCleanupRepository {
  Map<String, dynamic>? session;

  int claimCalls = 0;
  int completeCalls = 0;
  int failCalls = 0;

  bool completeResult = true;

  String? lastCompletedSessionKey;
  String? lastFailedSessionKey;
  String? lastFailure;
  Duration? lastRetryDelay;

  @override
  Future<Map<String, dynamic>?> claimNextExpiredSession({
    required String workerId,
    Duration leaseDuration = const Duration(minutes: 2),
  }) async {
    claimCalls++;

    final current = session;
    if (current == null) return null;

    return Map<String, dynamic>.from(current);
  }

  @override
  Future<bool> completeCleanup({
    required String sessionKey,
    required String workerId,
  }) async {
    completeCalls++;
    lastCompletedSessionKey = sessionKey;

    return completeResult;
  }

  @override
  Future<bool> failCleanup({
    required String sessionKey,
    required String workerId,
    required String error,
    Duration retryDelay = const Duration(minutes: 5),
  }) async {
    failCalls++;
    lastFailedSessionKey = sessionKey;
    lastFailure = error;
    lastRetryDelay = retryDelay;

    return true;
  }
}

class MemoryMediaStorage implements MediaStorage {
  final Map<String, Uint8List> _objects = {};

  bool failDelete = false;
  int deleteCalls = 0;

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

    if (current.length != offset) {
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
    final current = _objects[key];

    if (current == null) {
      throw StateError('Object does not exist: $key');
    }

    final actualEnd = end ?? current.length;

    if (start < 0 || actualEnd < start || actualEnd > current.length) {
      throw RangeError('Invalid read range.');
    }

    if (start < actualEnd) {
      yield Uint8List.fromList(
        current.sublist(start, actualEnd),
      );
    }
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

    if (_objects.containsKey(destinationKey)) {
      _objects[temporaryKey] = bytes;
      throw StateError('Destination already exists.');
    }

    _objects[destinationKey] = bytes;
  }

  @override
  Future<void> delete(String key) async {
    deleteCalls++;

    if (failDelete) {
      throw StateError('Simulated delete failure');
    }

    _objects.remove(key);
  }

  @override
  Future<bool> exists(String key) async {
    return _objects.containsKey(key);
  }
}
