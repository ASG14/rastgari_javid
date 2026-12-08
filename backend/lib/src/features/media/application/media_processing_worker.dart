
import 'dart:async';

import 'package:crypto/crypto.dart';
import 'package:backend/src/features/media/data/media_processing_job_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';

/// Processes media jobs from the persistent PostgreSQL queue.
///
/// The current implementation safely copies the uploaded source object
/// to its canonical storage key and verifies its SHA-256 checksum.
/// Format-specific transformations can be added behind this worker later.
class MediaProcessingWorker {
  MediaProcessingWorker({
    required MediaProcessingJobRepository repository,
    required MediaStorage storage,
    required String workerId,
    this.pollInterval = const Duration(seconds: 3),
    this.leaseDuration = const Duration(minutes: 10),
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
  }

  final MediaProcessingJobRepository _repository;
  final MediaStorage _storage;

  final String workerId;
  final Duration pollInterval;
  final Duration leaseDuration;

  bool _stopping = false;

  /// Requests a graceful stop after the current job finishes.
  void stop() {
    _stopping = true;
  }

  /// Runs one queue iteration.
  ///
  /// Returns true when a job was claimed, otherwise false.
  Future<bool> runOnce() async {
    final job = await _repository.claimNextJob(
      workerId: workerId,
      leaseDuration: leaseDuration,
    );

    if (job == null) return false;

    final jobId = (job['job_id'] as num).toInt();

    try {
      await _processJob(job);
    } catch (error) {
      await _repository.failJob(
        jobId: jobId,
        workerId: workerId,
        error: error.toString(),
      );
    }

    return true;
  }

  /// Continuously polls the queue until [stop] is called.
  Future<void> runForever() async {
    while (!_stopping) {
      final processed = await runOnce();

      if (!processed && !_stopping) {
        await Future<void>.delayed(pollInterval);
      }
    }
  }

  Future<void> _processJob(Map<String, dynamic> job) async {
    final jobId = (job['job_id'] as num).toInt();

    final sourceKey = job['source_storage_key'] as String?;
    final destinationKey = job['storage_key'] as String?;

    if (sourceKey == null || sourceKey.isEmpty) {
      throw StateError(
        'The upload source storage key is missing for job $jobId.',
      );
    }

    if (destinationKey == null || destinationKey.isEmpty) {
      throw StateError(
        'The destination storage key is missing for job $jobId.',
      );
    }

    if (sourceKey == destinationKey) {
      throw StateError(
        'Source and destination storage keys must be different.',
      );
    }

    final expectedSize = (job['size_bytes'] as num).toInt();

    if (expectedSize <= 0) {
      throw StateError(
        'The expected source file size is invalid for job $jobId.',
      );
    }

    final sourceLength = await _storage.length(sourceKey);

    if (sourceLength == null || sourceLength != expectedSize) {
      throw StateError(
        'Source file size does not match the expected size for job $jobId.',
      );
    }

    // Calculate the source checksum without loading the entire file
    // into memory.
    final sourceDigest = await sha256.bind(
      _storage.read(sourceKey),
    ).first;

    final sourceChecksum = sourceDigest.toString();

    final expectedChecksum =
        job['original_checksum_sha256'] as String?;

    if (expectedChecksum != null &&
        expectedChecksum.toLowerCase() != sourceChecksum) {
      throw StateError(
        'Source file checksum verification failed for job $jobId.',
      );
    }

    // A previous attempt may have left a partial destination file.
    // Start from zero so the retry is deterministic.
    final destinationExists = await _storage.exists(destinationKey);

    if (destinationExists) {
      await _storage.truncate(
        key: destinationKey,
        length: 0,
      );
    } else {
      await _storage.create(destinationKey);
    }

    var writtenBytes = 0;

    await for (final chunk in _storage.read(sourceKey)) {
      final leaseIsActive = await _repository.renewJobLease(
        jobId: jobId,
        workerId: workerId,
        leaseDuration: leaseDuration,
      );

      if (!leaseIsActive) {
        throw StateError(
          'Processing lease was lost for job $jobId.',
        );
      }

      await _storage.append(
        key: destinationKey,
        offset: writtenBytes,
        bytes: chunk,
      );

      writtenBytes += chunk.length;
    }

    if (writtenBytes != expectedSize) {
      throw StateError(
        'Copied file size does not match the expected size '
        'for job $jobId.',
      );
    }

    final destinationLength = await _storage.length(destinationKey);

    if (destinationLength != expectedSize) {
      throw StateError(
        'Destination file size verification failed for job $jobId.',
      );
    }

    final destinationDigest = await sha256.bind(
      _storage.read(destinationKey),
    ).first;

    final destinationChecksum = destinationDigest.toString();

    if (destinationChecksum != sourceChecksum) {
      throw StateError(
        'Destination checksum verification failed for job $jobId.',
      );
    }

    final completed = await _repository.completeJob(
      jobId: jobId,
      workerId: workerId,
      finalSizeBytes: destinationLength!,
      finalChecksum: destinationChecksum,
    );

    if (!completed) {
      // Another worker may have reclaimed the job.
      // Keep the source file so that the new owner can retry safely.
      throw StateError(
        'Job $jobId is no longer owned by this worker.',
      );
    }

    // The database now confirms that the canonical object is ready.
    // Only now is it safe to delete the temporary source.
    await _storage.delete(sourceKey);
  }
}
