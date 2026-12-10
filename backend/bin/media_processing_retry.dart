import 'dart:io';

import 'package:backend/src/core/database/database_pool.dart';
import 'package:backend/src/features/media/application/media_processing_retry_service.dart';
import 'package:backend/src/features/media/data/media_processing_retry_repository.dart';
import 'package:backend/src/features/media/infrastructure/local_media_storage.dart';

Future<void> main(List<String> arguments) async {
  try {
    if (arguments.length != 1) {
      stderr.writeln(
        'Usage: dart run bin/media_processing_retry.dart <jobId>',
      );
      exitCode = 64;
      return;
    }

    final jobId = int.tryParse(arguments.single);

    if (jobId == null || jobId < 1) {
      stderr.writeln('Invalid job ID. It must be a positive integer.');
      exitCode = 64;
      return;
    }

    final service = MediaProcessingRetryService(
      repository: const MediaProcessingRetryRepository(),
      storage: LocalMediaStorage(),
    );

    stdout.writeln('Checking failed media job $jobId...');

    final result = await service.retry(jobId: jobId);

    switch (result) {
      case MediaProcessingRetryResult.requeued:
        stdout.writeln('Job $jobId was successfully requeued.');

      case MediaProcessingRetryResult.notEligible:
        stderr.writeln(
          'Job $jobId is not eligible for retry. '
          'It may not be failed, cleanup may be incomplete, '
          'or its upload session may be unavailable.',
        );
        exitCode = 2;

      case MediaProcessingRetryResult.sourceMissing:
        stderr.writeln(
          'Retry rejected: the original uploaded file is missing.',
        );
        exitCode = 3;

      case MediaProcessingRetryResult.sourceSizeMismatch:
        stderr.writeln(
          'Retry rejected: the original file size does not match '
          'the database metadata.',
        );
        exitCode = 3;

      case MediaProcessingRetryResult.sourceChecksumMismatch:
        stderr.writeln(
          'Retry rejected: the original file checksum does not match '
          'the database metadata.',
        );
        exitCode = 3;

      case MediaProcessingRetryResult.sourceMetadataInvalid:
        stderr.writeln(
          'Retry rejected: the original upload metadata is invalid.',
        );
        exitCode = 3;
    }
  } catch (error, stackTrace) {
    stderr
      ..writeln('Media processing retry failed.')
      ..writeln(error)
      ..writeln(stackTrace);

    exitCode = 1;
  } finally {
    await database.close();
  }
}
