
import 'dart:typed_data';

/// Provider-independent contract for storing media objects.
abstract interface class MediaStorage {
  /// Creates a new empty object.
  Future<void> create(String key);

  /// Appends bytes only when [offset] matches the current object length.
  Future<void> append({
    required String key,
    required int offset,
    required List<int> bytes,
  });

  /// Returns the current object length, or null if it does not exist.
  Future<int?> length(String key);

  /// Truncates an object to exactly [length] bytes.
  ///
  /// Used to recover uncommitted bytes after an interrupted upload.
  Future<void> truncate({
    required String key,
    required int length,
  });

  /// Reads a byte range.
  ///
  /// [start] is inclusive and [end] is exclusive.
  Stream<Uint8List> read(
    String key, {
    int start = 0,
    int? end,
  });

  /// Moves a temporary object to its permanent destination.
  Future<void> promote({
    required String temporaryKey,
    required String destinationKey,
  });

  /// Deletes an object.
  Future<void> delete(String key);

  /// Checks whether an object exists.
  Future<bool> exists(String key);
}
