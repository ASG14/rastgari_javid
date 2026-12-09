
// File-level exception:
// Asynchronous filesystem operations are intentional.
// ignore_for_file: avoid_slow_async_io

import 'dart:io';
import 'dart:typed_data';

import 'package:backend/src/features/media/domain/media_storage.dart';

/// Local filesystem implementation of [MediaStorage].
///
/// Configure the storage root using RJ_MEDIA_STORAGE_PATH.
/// Windows default: D:\Projects\Apps\RastgariJavidData\media-store
/// Other platforms default: var/media relative to the backend working directory.
class LocalMediaStorage implements MediaStorage {
  /// Creates a local media storage provider.
  LocalMediaStorage({String? rootPath})
    : _root = Directory(
        rootPath ??
            Platform.environment['RJ_MEDIA_STORAGE_PATH'] ??
            _defaultRootPath,
      ).absolute;

  static String get _defaultRootPath {
    if (Platform.isWindows) {
      return r'D:\Projects\Apps\RastgariJavidData\media-store';
    }

    return 'var/media';
  }

  final Directory _root;

  Future<void> _ensureRoot() async {
    await _root.create(recursive: true);
  }

  File _fileFor(String key) {
    _validateKey(key);

    return File(
      <String>[
        _root.path,
        ...key.split('/'),
      ].join(Platform.pathSeparator),
    );
  }

  void _validateKey(String key) {
    final separator = String.fromCharCode(92);

    if (key.isEmpty ||
        key.startsWith('/') ||
        key.contains(separator) ||
        key
            .split('/')
            .any(
              (segment) =>
                  segment.isEmpty ||
                  segment == '.' ||
                  segment == '..' ||
                  !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(segment),
            )) {
      throw ArgumentError.value(
        key,
        'key',
        'Invalid media storage key.',
      );
    }
  }

  Future<void> _ensureParent(File file) async {
    await file.parent.create(recursive: true);
  }

  @override
  Future<void> create(String key) async {
    await _ensureRoot();

    final file = _fileFor(key);
    await _ensureParent(file);
    await file.create(exclusive: true);
  }

  @override
  Future<void> append({
    required String key,
    required int offset,
    required List<int> bytes,
  }) async {
    if (offset < 0 || bytes.isEmpty) {
      throw ArgumentError(
        'Offset must be non-negative and chunk must not be empty.',
      );
    }

    final file = _fileFor(key);

    if (!await file.exists()) {
      throw FileSystemException(
        'Upload object does not exist.',
        file.path,
      );
    }

    final currentLength = await file.length();

    if (currentLength != offset) {
      throw StateError(
        'Upload offset mismatch: '
        'expected $currentLength, received $offset.',
      );
    }

    final handle = await file.open(mode: FileMode.append);

    try {
      await handle.writeFrom(bytes);
      await handle.flush();
    } finally {
      await handle.close();
    }
  }

  @override
  Future<int?> length(String key) async {
    final file = _fileFor(key);

    if (!await file.exists()) {
      return null;
    }

    return file.length();
  }

  @override
  Future<void> truncate({
    required String key,
    required int length,
  }) async {
    if (length < 0) {
      throw ArgumentError.value(length, 'length');
    }

    final file = _fileFor(key);

    if (!await file.exists()) {
      throw FileSystemException(
        'Upload object does not exist.',
        file.path,
      );
    }

    final currentLength = await file.length();

    if (length > currentLength) {
      throw RangeError(
        'Cannot extend an object using truncate.',
      );
    }

    final handle = await file.open(mode: FileMode.append);

    try {
      await handle.truncate(length);
      await handle.flush();
    } finally {
      await handle.close();
    }
  }

  @override
  Stream<Uint8List> read(
    String key, {
    int start = 0,
    int? end,
  }) async* {
    if (start < 0 || (end != null && end < start)) {
      throw ArgumentError('Invalid media byte range.');
    }

    final file = _fileFor(key);

    if (!await file.exists()) {
      throw FileSystemException(
        'Media object does not exist.',
        file.path,
      );
    }

    final fileLength = await file.length();

    if (start > fileLength || (end != null && end > fileLength)) {
      throw RangeError(
        'Requested media byte range is outside the object.',
      );
    }

    await for (final chunk in file.openRead(start, end)) {
      yield Uint8List.fromList(chunk);
    }
  }

  @override
  Future<void> promote({
    required String temporaryKey,
    required String destinationKey,
  }) async {
    final source = _fileFor(temporaryKey);
    final destination = _fileFor(destinationKey);

    if (!await source.exists()) {
      throw FileSystemException(
        'Temporary media object does not exist.',
        source.path,
      );
    }

    if (await destination.exists()) {
      throw FileSystemException(
        'Destination media object already exists.',
        destination.path,
      );
    }

    await _ensureParent(destination);
    await source.rename(destination.path);
  }

  @override
  Future<void> delete(String key) async {
    final file = _fileFor(key);

    if (await file.exists()) {
      await file.delete();
    }
  }

  @override
  Future<bool> exists(String key) {
    return _fileFor(key).exists();
  }
}
