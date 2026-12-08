import 'dart:async';
import 'dart:developer' as developer;
import 'dart:typed_data';

import 'package:backend/src/features/media/application/image_media_processor.dart';
import 'package:backend/src/features/media/data/media_processing_job_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';
import 'package:crypto/crypto.dart';

/// Processes media jobs from the persistent PostgreSQL queue.
class MediaProcessingWorker {
  MediaProcessingWorker({
    required MediaProcessingJobRepository repository,
    required MediaStorage storage,
    required String workerId,
    ImageMediaProcessor imageProcessor = const ImageMediaProcessor(),
    this.pollInterval = const Duration(seconds: 3),
    this.leaseDuration = const Duration(minutes: 10),
  }) : _repository = repository,
       _storage = storage,
       _imageProcessor = imageProcessor,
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
  final ImageMediaProcessor _imageProcessor;

  final String workerId;
  final Duration pollInterval;
  final Duration leaseDuration;

  static const int _storageChunkSize = 4 * 1024 * 1024;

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
    } catch (error, stackTrace) {
      developer.log(
        'Media processing failed for job $jobId.',
        error: error,
        stackTrace: stackTrace,
        name: 'media.worker',
        level: 1000,
      );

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
        'Source file size does not match the expected size '
        'for job $jobId.',
      );
    }

    final mediaType = job['media_type'] as String;
    final originalMimeType = job['mime_type'] as String;

    late final int finalSizeBytes;
    late final String finalChecksum;
    late final String finalMimeType;

    int? finalWidth;
    int? finalHeight;

    final variants = <MediaVariantRecord>[];

    if (mediaType == 'image') {
      final processed = await _processImage(
        job: job,
        sourceKey: sourceKey,
        expectedSize: expectedSize,
        originalMimeType: originalMimeType,
      );

      final masterBytes = processed.canonicalBytes;

      if (masterBytes.isEmpty) {
        throw StateError(
          'The processed master file is empty for job $jobId.',
        );
      }

      final masterChecksum = sha256.convert(masterBytes).toString();

      await _writeBytes(
        jobId: jobId,
        key: destinationKey,
        bytes: masterBytes,
      );

      finalSizeBytes = masterBytes.length;
      finalChecksum = masterChecksum;
      finalMimeType = processed.mimeType;
      finalWidth = processed.width;
      finalHeight = processed.height;

      variants.add(
        MediaVariantRecord(
          variantKey: 'master',
          storageKey: destinationKey,
          mimeType: processed.mimeType,
          sizeBytes: masterBytes.length,
          width: processed.width,
          height: processed.height,
          checksumSha256: masterChecksum,
        ),
      );

      for (final variant in processed.variants) {
        final variantStorageKey = '$destinationKey-${variant.key}.webp';

        final variantChecksum = sha256.convert(variant.bytes).toString();

        await _writeBytes(
          jobId: jobId,
          key: variantStorageKey,
          bytes: variant.bytes,
        );

        variants.add(
          MediaVariantRecord(
            variantKey: variant.key,
            storageKey: variantStorageKey,
            mimeType: variant.mimeType,
            sizeBytes: variant.bytes.length,
            width: variant.width,
            height: variant.height,
            checksumSha256: variantChecksum,
          ),
        );
      }
    } else {
      final copied = await _copyUnprocessedMedia(
        jobId: jobId,
        sourceKey: sourceKey,
        destinationKey: destinationKey,
        expectedSize: expectedSize,
        expectedChecksum: job['original_checksum_sha256'] as String?,
      );

      finalSizeBytes = copied.sizeBytes;
      finalChecksum = copied.checksum;
      finalMimeType = originalMimeType;
      finalWidth = _nullableInt(job['width']);
      finalHeight = _nullableInt(job['height']);

      variants.add(
        MediaVariantRecord(
          variantKey: 'master',
          storageKey: destinationKey,
          mimeType: originalMimeType,
          sizeBytes: copied.sizeBytes,
          width: finalWidth,
          height: finalHeight,
          checksumSha256: copied.checksum,
        ),
      );
    }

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

    final destinationLength = await _storage.length(destinationKey);

    if (destinationLength != finalSizeBytes) {
      throw StateError(
        'Destination file size verification failed for job $jobId.',
      );
    }

    final destinationDigest = await sha256
        .bind(
          _storage.read(destinationKey),
        )
        .first;

    if (destinationDigest.toString() != finalChecksum) {
      throw StateError(
        'Destination checksum verification failed for job $jobId.',
      );
    }

    final completed = await _repository.completeJob(
      jobId: jobId,
      workerId: workerId,
      finalSizeBytes: finalSizeBytes,
      finalChecksum: finalChecksum,
      finalMimeType: finalMimeType,
      width: finalWidth,
      height: finalHeight,
      variants: variants,
    );

    if (!completed) {
      throw StateError(
        'Job $jobId is no longer owned by this worker.',
      );
    }

    // The database now confirms that the master and all variants
    // are ready. It is now safe to remove the uploaded source.
    try {
      await _storage.delete(sourceKey);
    } catch (error, stackTrace) {
      developer.log(
        'The source file could not be deleted after completing '
        'job $jobId. Manual cleanup may be required.',
        error: error,
        stackTrace: stackTrace,
        name: 'media.worker',
        level: 900,
      );
    }
  }

  Future<ProcessedMedia> _processImage({
    required Map<String, dynamic> job,
    required String sourceKey,
    required int expectedSize,
    required String originalMimeType,
  }) async {
    final sourceBytes = await _readAllBytes(
      sourceKey,
      expectedSize: expectedSize,
    );

    final sourceChecksum = sha256.convert(sourceBytes).toString();

    final expectedChecksum = job['original_checksum_sha256'] as String?;

    if (expectedChecksum != null &&
        expectedChecksum.toLowerCase() != sourceChecksum) {
      throw StateError(
        'Source file checksum verification failed.',
      );
    }

    return _imageProcessor.process(
      sourceBytes: sourceBytes,
      originalMimeType: originalMimeType,
    );
  }

  /// Copies audio and video without loading the entire file into memory.
  Future<_CopiedMedia> _copyUnprocessedMedia({
    required int jobId,
    required String sourceKey,
    required String destinationKey,
    required int expectedSize,
    required String? expectedChecksum,
  }) async {
    final sourceDigest = await sha256
        .bind(
          _storage.read(sourceKey),
        )
        .first;

    final sourceChecksum = sourceDigest.toString();

    if (expectedChecksum != null &&
        expectedChecksum.toLowerCase() != sourceChecksum) {
      throw StateError(
        'Source file checksum verification failed.',
      );
    }

    if (await _storage.exists(destinationKey)) {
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
          'Processing lease was lost while copying job $jobId.',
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
        'Copied file size does not match the expected size.',
      );
    }

    final destinationDigest = await sha256
        .bind(
          _storage.read(destinationKey),
        )
        .first;

    final destinationChecksum = destinationDigest.toString();

    if (destinationChecksum != sourceChecksum) {
      throw StateError(
        'Destination checksum verification failed.',
      );
    }

    return _CopiedMedia(
      sizeBytes: writtenBytes,
      checksum: destinationChecksum,
    );
  }

  Future<Uint8List> _readAllBytes(
    String key, {
    required int expectedSize,
  }) async {
    final builder = BytesBuilder(copy: false);

    await for (final chunk in _storage.read(key)) {
      builder.add(chunk);
    }

    final bytes = builder.takeBytes();

    if (bytes.length != expectedSize) {
      throw StateError(
        'The source file size changed while it was being read.',
      );
    }

    return bytes;
  }

  Future<void> _writeBytes({
    required int jobId,
    required String key,
    required Uint8List bytes,
  }) async {
    if (bytes.isEmpty) {
      throw ArgumentError(
        'Cannot write an empty media object.',
      );
    }

    if (await _storage.exists(key)) {
      await _storage.truncate(
        key: key,
        length: 0,
      );
    } else {
      await _storage.create(key);
    }

    var offset = 0;

    while (offset < bytes.length) {
      final leaseIsActive = await _repository.renewJobLease(
        jobId: jobId,
        workerId: workerId,
        leaseDuration: leaseDuration,
      );

      if (!leaseIsActive) {
        throw StateError(
          'Processing lease was lost while writing job $jobId.',
        );
      }

      final end = (offset + _storageChunkSize).clamp(0, bytes.length).toInt();

      await _storage.append(
        key: key,
        offset: offset,
        bytes: bytes.sublist(offset, end),
      );

      offset = end;
    }

    final actualLength = await _storage.length(key);

    if (actualLength != bytes.length) {
      throw StateError(
        'Written media object size verification failed.',
      );
    }
  }

  int? _nullableInt(dynamic value) {
    if (value == null) return null;

    return (value as num).toInt();
  }
}

class _CopiedMedia {
  const _CopiedMedia({
    required this.sizeBytes,
    required this.checksum,
  });

  final int sizeBytes;
  final String checksum;
}
