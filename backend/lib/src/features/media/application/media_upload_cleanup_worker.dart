import 'dart:async';
import 'dart:developer' as developer;

import 'package:backend/src/features/media/data/media_upload_cleanup_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';

/// Deletes temporary files belonging to expired upload sessions.
class MediaUploadCleanupWorker {
  MediaUploadCleanupWorker({
    required MediaUploadCleanupRepository repository,
    required MediaStorage storage,
    required String workerId,
    this.pollInterval = const Duration(seconds: 10),
    this.leaseDuration = const Duration(minutes: 2),
    this.retryDelay = const Duration(minutes: 5),
  }) : _repository = repository,
       _storage = storage,
       workerId = workerId.trim() {
    if (this.workerId.isEmpty || this.workerId.length > 120) {
      throw ArgumentError.value(
        workerId,
        'workerId',
        'Worker ID must contain between 1 and 120 characters.',
      );
    }

    if (pollInterval.isNegative || pollInterval == Duration.zero) {
      throw ArgumentError.value(
        pollInterval,
        'pollInterval',
        'Poll interval must be greater than zero.',
      );
    }

    if (leaseDuration.inSeconds < 1) {
      throw ArgumentError.value(
        leaseDuration,
        'leaseDuration',
        'Lease duration must be at least one second.',
      );
    }

    if (retryDelay.isNegative) {
      throw ArgumentError.value(
        retryDelay,
        'retryDelay',
        'Retry delay cannot be negative.',
      );
    }
  }

  final MediaUploadCleanupRepository _repository;
  final MediaStorage _storage;

  final String workerId;
  final Duration pollInterval;
  final Duration leaseDuration;
  final Duration retryDelay;

  bool _stopping = false;

  /// Requests a graceful stop after the current cleanup operation.
  void stop() {
    _stopping = true;
  }

  /// Processes one expired upload session.
  ///
  /// Returns true when a session was claimed.
  Future<bool> runOnce() async {
    final session = await _repository.claimNextExpiredSession(
      workerId: workerId,
      leaseDuration: leaseDuration,
    );

    if (session == null) return false;

    final sessionKey = session['session_key'] as String;
    final temporaryStorageKey = session['temporary_storage_key'] as String;

    try {
      // MediaStorage.delete is idempotent: deleting an already missing
      // temporary object is considered successful.
      await _storage.delete(temporaryStorageKey);

      final completed = await _repository.completeCleanup(
        sessionKey: sessionKey,
        workerId: workerId,
      );

      if (!completed) {
        developer.log(
          'Cleanup lease was lost before completion for session '
          '$sessionKey. The file has already been deleted; another '
          'attempt can safely complete the database state.',
          name: 'media.upload.cleanup',
          level: 900,
        );
      }
    } catch (error, stackTrace) {
      developer.log(
        'Temporary upload cleanup failed for session $sessionKey.',
        error: error,
        stackTrace: stackTrace,
        name: 'media.upload.cleanup',
        level: 900,
      );

      try {
        final scheduled = await _repository.failCleanup(
          sessionKey: sessionKey,
          workerId: workerId,
          error: error.toString(),
          retryDelay: retryDelay,
        );

        if (!scheduled) {
          developer.log(
            'Could not schedule cleanup retry because the lease '
            'is no longer owned by worker $workerId.',
            name: 'media.upload.cleanup',
            level: 900,
          );
        }
      } catch (recordError, recordStackTrace) {
        developer.log(
          'Could not persist cleanup failure for session $sessionKey.',
          error: recordError,
          stackTrace: recordStackTrace,
          name: 'media.upload.cleanup',
          level: 1000,
        );
      }
    }

    return true;
  }

  /// Continuously polls until [stop] is called.
  Future<void> runForever() async {
    while (!_stopping) {
      final processed = await runOnce();

      if (!processed && !_stopping) {
        await Future<void>.delayed(pollInterval);
      }
    }
  }
}
