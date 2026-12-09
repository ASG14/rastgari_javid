import 'dart:typed_data';

import 'package:backend/src/features/media/application/media_upload_service.dart';
import 'package:backend/src/features/media/data/media_upload_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

void main() {
  group('MediaUploadService', () {
    late FakeMediaUploadRepository repository;
    late MemoryMediaStorage storage;
    late MediaUploadService service;

    setUp(() {
      repository = FakeMediaUploadRepository();
      storage = MemoryMediaStorage();

      service = MediaUploadService(
        repository: repository,
        storage: storage,
      );
    });

    test('creates an upload session and a temporary storage object', () async {
      final session = await service.createSession(
        userId: 12,
        mediaType: 'image',
        mimeType: 'image/jpeg',
        expectedSize: 1024,
        originalFilename: r'C:\fakepath\photo.jpg',
      );

      expect(session['status'], 'created');
      expect(session['media_type'], 'image');
      expect(session['mime_type'], 'image/jpeg');
      expect(session['expected_size_bytes'], 1024);
      expect(session['original_filename'], 'photo.jpg');

      expect(repository.lastCreatedUserId, 12);
      expect(repository.lastCreatedFilename, 'photo.jpg');
      expect(repository.lastCreatedTemporaryKey, isNotNull);

      expect(
        await storage.exists(repository.lastCreatedTemporaryKey!),
        isTrue,
      );
    });

    test('rejects a MIME type that does not match the media type', () {
      expect(
        () => service.createSession(
          userId: 12,
          mediaType: 'image',
          mimeType: 'text/html',
          expectedSize: 1024,
        ),
        throwsA(
          isA<MediaUploadException>().having(
            (error) => error.statusCode,
            'statusCode',
            400,
          ),
        ),
      );
    });

    test('rejects an upload with an invalid checksum', () {
      expect(
        () => service.createSession(
          userId: 12,
          mediaType: 'image',
          mimeType: 'image/jpeg',
          expectedSize: 1024,
          checksum: 'invalid-checksum',
        ),
        throwsA(isA<MediaUploadException>()),
      );
    });

    test('appends a chunk at the committed offset', () async {
      const sessionKey = 'test-upload-session';
      const temporaryKey = 'temporary/uploads/12/test.upload';

      repository.session = {
        'session_key': sessionKey,
        'uploaded_by_user_id': 12,
        'media_type': 'image',
        'original_filename': 'photo.jpg',
        'declared_mime_type': 'image/jpeg',
        'expected_size_bytes': 5,
        'received_size_bytes': 0,
        'chunk_size_bytes': MediaUploadService.chunkSize,
        'temporary_storage_key': temporaryKey,
        'expected_checksum_sha256': null,
        'status': 'created',
        'expires_at': DateTime.now().toUtc().add(
          const Duration(hours: 1),
        ),
      };

      storage.put(temporaryKey, []);

      final result = await service.appendChunk(
        sessionKey: sessionKey,
        userId: 12,
        offset: 0,
        bytes: [1, 2, 3, 4, 5],
      );

      expect(result['received_size_bytes'], 5);
      expect(result['status'], 'uploaded');

      expect(
        await storage.read(temporaryKey).expand((chunk) => chunk).toList(),
        [1, 2, 3, 4, 5],
      );
    });

    test('rejects a chunk larger than the configured chunk size', () {
      expect(
        () => service.appendChunk(
          sessionKey: 'test-upload-session',
          userId: 12,
          offset: 0,
          bytes: List<int>.filled(
            MediaUploadService.chunkSize + 1,
            1,
          ),
        ),
        throwsA(isA<MediaUploadException>()),
      );
    });

    test('finalizes an uploaded file using its calculated checksum', () async {
      const sessionKey = 'test-upload-session';
      const temporaryKey = 'temporary/uploads/12/test.upload';

      final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);
      final checksum = sha256.convert(bytes).toString();

      repository.session = {
        'session_key': sessionKey,
        'uploaded_by_user_id': 12,
        'media_type': 'image',
        'original_filename': 'photo.jpg',
        'declared_mime_type': 'image/jpeg',
        'expected_size_bytes': bytes.length,
        'received_size_bytes': bytes.length,
        'chunk_size_bytes': MediaUploadService.chunkSize,
        'temporary_storage_key': temporaryKey,
        'expected_checksum_sha256': checksum,
        'status': 'uploaded',
        'expires_at': DateTime.now().toUtc().add(
          const Duration(hours: 1),
        ),
      };

      storage.put(temporaryKey, bytes);

      final result = await service.finalizeSession(
        sessionKey: sessionKey,
        userId: 12,
      );

      expect(result['id'], 501);
      expect(repository.lastFinalizedChecksum, checksum);
      expect(
        repository.lastFinalizedStorageKey,
        'media/12/$sessionKey/master',
      );

      // The upload service must not delete the source.
      // The processing worker owns that responsibility.
      expect(await storage.exists(temporaryKey), isTrue);
    });

    test('rejects finalization when the expected checksum differs', () async {
      const sessionKey = 'test-upload-session';
      const temporaryKey = 'temporary/uploads/12/test.upload';

      final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);

      repository.session = {
        'session_key': sessionKey,
        'uploaded_by_user_id': 12,
        'media_type': 'image',
        'original_filename': 'photo.jpg',
        'declared_mime_type': 'image/jpeg',
        'expected_size_bytes': bytes.length,
        'received_size_bytes': bytes.length,
        'chunk_size_bytes': MediaUploadService.chunkSize,
        'temporary_storage_key': temporaryKey,
        'expected_checksum_sha256': '0' * 64,
        'status': 'uploaded',
        'expires_at': DateTime.now().toUtc().add(
          const Duration(hours: 1),
        ),
      };

      storage.put(temporaryKey, bytes);

      await expectLater(
        service.finalizeSession(
          sessionKey: sessionKey,
          userId: 12,
        ),
        throwsA(
          isA<MediaUploadException>().having(
            (error) => error.statusCode,
            'statusCode',
            422,
          ),
        ),
      );

      expect(repository.finalizeCalls, 0);
      expect(await storage.exists(temporaryKey), isTrue);
    });

    test(
      'reuses an already completed upload without recalculating checksum',
      () async {
        const sessionKey = 'test-upload-session';
        const temporaryKey = 'temporary/uploads/12/test.upload';

        repository.session = {
          'session_key': sessionKey,
          'uploaded_by_user_id': 12,
          'media_type': 'image',
          'original_filename': 'photo.jpg',
          'declared_mime_type': 'image/jpeg',
          'expected_size_bytes': 5,
          'received_size_bytes': 5,
          'chunk_size_bytes': MediaUploadService.chunkSize,
          'temporary_storage_key': temporaryKey,
          'expected_checksum_sha256': null,
          'status': 'completed',
          'expires_at': DateTime.now().toUtc().add(
            const Duration(hours: 1),
          ),
        };

        final result = await service.finalizeSession(
          sessionKey: sessionKey,
          userId: 12,
        );

        expect(result['id'], 501);
        expect(repository.finalizeCalls, 1);
        expect(repository.lastFinalizedChecksum, isNull);
      },
    );
  });
}

class FakeMediaUploadRepository extends MediaUploadRepository {
  Map<String, dynamic>? session;

  int? lastCreatedUserId;
  String? lastCreatedFilename;
  String? lastCreatedTemporaryKey;

  String? lastFinalizedChecksum;
  String? lastFinalizedStorageKey;
  int finalizeCalls = 0;

  @override
  Future<Map<String, dynamic>> createSession({
    required String sessionKey,
    required int userId,
    required String mediaType,
    required String? originalFilename,
    required String mimeType,
    required int expectedSize,
    required int chunkSize,
    required String temporaryStorageKey,
    required String? checksum,
    required DateTime expiresAt,
  }) async {
    lastCreatedUserId = userId;
    lastCreatedFilename = originalFilename;
    lastCreatedTemporaryKey = temporaryStorageKey;

    session = {
      'session_key': sessionKey,
      'uploaded_by_user_id': userId,
      'media_type': mediaType,
      'original_filename': originalFilename,
      'declared_mime_type': mimeType,
      'expected_size_bytes': expectedSize,
      'received_size_bytes': 0,
      'chunk_size_bytes': chunkSize,
      'temporary_storage_key': temporaryStorageKey,
      'expected_checksum_sha256': checksum,
      'status': 'created',
      'expires_at': expiresAt,
    };

    return Map<String, dynamic>.from(session!);
  }

  @override
  Future<Map<String, dynamic>?> getOwnedSession({
    required String sessionKey,
    required int userId,
  }) async {
    final current = session;

    if (current == null ||
        current['session_key'] != sessionKey ||
        current['uploaded_by_user_id'] != userId) {
      return null;
    }

    return Map<String, dynamic>.from(current);
  }

  @override
  Future<Map<String, dynamic>> appendChunk({
    required String sessionKey,
    required int userId,
    required int offset,
    required int chunkLength,
    required Future<void> Function(int committedOffset) writeChunk,
  }) async {
    final current = session;

    if (current == null ||
        current['session_key'] != sessionKey ||
        current['uploaded_by_user_id'] != userId) {
      throw const MediaUploadException(
        'نشست آپلود پیدا نشد.',
        statusCode: 404,
      );
    }

    final committedOffset = (current['received_size_bytes'] as num).toInt();

    if (offset != committedOffset) {
      throw const MediaUploadException(
        'موقعیت ارسال معتبر نیست.',
        statusCode: 409,
      );
    }

    await writeChunk(committedOffset);

    final newOffset = committedOffset + chunkLength;
    final expectedSize = (current['expected_size_bytes'] as num).toInt();

    current['received_size_bytes'] = newOffset;
    current['status'] = newOffset == expectedSize ? 'uploaded' : 'uploading';

    return Map<String, dynamic>.from(current);
  }

  @override
  Future<Map<String, dynamic>> finalizeSession({
    required String sessionKey,
    required int userId,
    required String permanentStorageKey,
    required String? checksum,
  }) async {
    finalizeCalls++;
    lastFinalizedChecksum = checksum;
    lastFinalizedStorageKey = permanentStorageKey;

    return {
      'id': 501,
      'media_type': 'image',
      'mime_type': 'image/webp',
      'size_bytes': 5,
      'processing_status': 'pending',
      'storage_key': permanentStorageKey,
      'already_completed': session?['status'] == 'completed',
    };
  }
}

class MemoryMediaStorage implements MediaStorage {
  final Map<String, Uint8List> _objects = {};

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
    final current = _objects[key];

    if (current == null) {
      throw StateError('Object does not exist: $key');
    }

    final actualEnd = end ?? current.length;

    if (start < 0 || actualEnd < start || actualEnd > current.length) {
      throw RangeError('Invalid read range.');
    }

    if (start == actualEnd) return;

    yield Uint8List.fromList(
      current.sublist(start, actualEnd),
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

    if (_objects.containsKey(destinationKey)) {
      throw StateError('Destination already exists: $destinationKey');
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
