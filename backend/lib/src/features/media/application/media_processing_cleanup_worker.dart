import 'dart:developer' as developer;

import 'package:backend/src/features/media/data/media_processing_cleanup_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';

/// Removes generated files belonging to permanently failed media jobs.
class MediaProcessingCleanupWorker {
  MediaProcessingCleanupWorker({
    required MediaProcessingCleanupRepository repository,
    required MediaStorage storage,
    required String workerId,
    this.pollInterval = const Duration(seconds: 10),
    this.leaseDuration = const Duration(minutes: 2),
    this.retryDelay = const Duration(minutes: 5),
  }) : _repository = repository,
       _storage = storage,
       workerId = workerId.trim() {
    if (this.workerId.isEmpty || this.workerId.length > 120) {
      throw ArgumentError.value(workerId, 'workerId');
    }

    if (pollInterval <= Duration.zero) {
      throw ArgumentError.value(pollInterval, 'pollInterval');
    }

    if (leaseDuration.inSeconds < 1) {
      throw ArgumentError.value(leaseDuration, 'leaseDuration');
    }

    if (retryDelay.isNegative) {
      throw ArgumentError.value(retryDelay, 'retryDelay');
    }
  }

  final MediaProcessingCleanupRepository _repository;
  final MediaStorage _storage;

  final String workerId;
  final Duration pollInterval;
  final Duration leaseDuration;
  final Duration retryDelay;

  bool _stopping = false;

  void stop() {
    _stopping = true;
  }

  Future<bool> runOnce() async {
    final job = await _repository.claimNextFailedJob(
      workerId: workerId,
      leaseDuration: leaseDuration,
    );

    if (job == null) return false;

    final jobId = (job['job_id'] as num).toInt();
    final storageKey = job['storage_key'] as String;

    try {
      // Current image processor creates only master and thumbnail.
      // Deleting a missing object is safe and idempotent.
      await _storage.delete(storageKey);
      await _storage.delete('$storageKey-thumbnail.webp');

      final completed = await _repository.completeCleanup(
        jobId: jobId,
        workerId: workerId,
      );

      if (!completed) {
        developer.log(
          'Cleanup lease was lost before completion for job $jobId.',
          name: 'media.processing.cleanup',
          level: 900,
        );
      }
    } catch (error, stackTrace) {
      developer.log(
        'Failed to clean generated files for job $jobId.',
        error: error,
        stackTrace: stackTrace,
        name: 'media.processing.cleanup',
        level: 900,
      );

      try {
        final scheduled = await _repository.failCleanup(
          jobId: jobId,
          workerId: workerId,
          error: error.toString(),
          retryDelay: retryDelay,
        );

        if (!scheduled) {
          developer.log(
            'Could not schedule cleanup retry for job $jobId.',
            name: 'media.processing.cleanup',
            level: 900,
          );
        }
      } catch (recordError, recordStackTrace) {
        developer.log(
          'Could not persist cleanup failure for job $jobId.',
          error: recordError,
          stackTrace: recordStackTrace,
          name: 'media.processing.cleanup',
          level: 1000,
        );
      }
    }

    return true;
  }

  Future<void> runForever() async {
    while (!_stopping) {
      final processed = await runOnce();

      if (!processed && !_stopping) {
        await Future<void>.delayed(pollInterval);
      }
    }
  }
}
