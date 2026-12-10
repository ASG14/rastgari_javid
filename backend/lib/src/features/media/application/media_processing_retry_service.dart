import 'package:backend/src/features/media/data/media_processing_retry_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';
import 'package:crypto/crypto.dart';

/// Application service for safely retrying permanently failed media jobs.
class MediaProcessingRetryService {
  MediaProcessingRetryService({
    required MediaProcessingRetryRepository repository,
    required MediaStorage storage,
  }) : _repository = repository,
       _storage = storage;

  final MediaProcessingRetryRepository _repository;
  final MediaStorage _storage;

  Future<MediaProcessingRetryResult> retry({
    required int jobId,
  }) async {
    if (jobId < 1) {
      throw ArgumentError.value(
        jobId,
        'jobId',
        'Job ID must be greater than zero.',
      );
    }

    final candidate = await _repository.getRetryCandidate(
      jobId: jobId,
    );

    if (candidate == null) {
      return MediaProcessingRetryResult.notEligible;
    }

    final sourceKey = candidate['source_storage_key'] as String?;
    final originalSize = _nullableInt(candidate['original_size_bytes']);
    final expectedUploadSize = _nullableInt(
      candidate['expected_size_bytes'],
    );

    final originalChecksum = candidate['original_checksum_sha256'] as String?;
    final expectedUploadChecksum =
        candidate['expected_checksum_sha256'] as String?;

    if (sourceKey == null || sourceKey.trim().isEmpty) {
      return MediaProcessingRetryResult.sourceMetadataInvalid;
    }

    if (originalSize == null ||
        originalSize <= 0 ||
        expectedUploadSize == null ||
        expectedUploadSize != originalSize) {
      return MediaProcessingRetryResult.sourceMetadataInvalid;
    }

    if (originalChecksum == null || !_isValidChecksum(originalChecksum)) {
      return MediaProcessingRetryResult.sourceMetadataInvalid;
    }

    if (expectedUploadChecksum != null &&
        !_isValidChecksum(expectedUploadChecksum)) {
      return MediaProcessingRetryResult.sourceMetadataInvalid;
    }

    if (expectedUploadChecksum != null &&
        expectedUploadChecksum.toLowerCase() !=
            originalChecksum.toLowerCase()) {
      return MediaProcessingRetryResult.sourceMetadataInvalid;
    }

    final actualLength = await _storage.length(sourceKey);

    if (actualLength == null) {
      return MediaProcessingRetryResult.sourceMissing;
    }

    if (actualLength != originalSize) {
      return MediaProcessingRetryResult.sourceSizeMismatch;
    }

    final digest = await sha256.bind(_storage.read(sourceKey)).first;
    final actualChecksum = digest.toString();

    if (actualChecksum != originalChecksum.toLowerCase()) {
      return MediaProcessingRetryResult.sourceChecksumMismatch;
    }

    final requeued = await _repository.retryFailedJob(
      jobId: jobId,
      sourceStorageKey: sourceKey,
    );

    if (!requeued) {
      return MediaProcessingRetryResult.notEligible;
    }

    return MediaProcessingRetryResult.requeued;
  }

  int? _nullableInt(Object? value) {
    if (value == null) return null;

    return (value as num).toInt();
  }

  bool _isValidChecksum(String checksum) {
    return RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(checksum);
  }
}

enum MediaProcessingRetryResult {
  requeued,
  notEligible,
  sourceMissing,
  sourceSizeMismatch,
  sourceChecksumMismatch,
  sourceMetadataInvalid,
}
