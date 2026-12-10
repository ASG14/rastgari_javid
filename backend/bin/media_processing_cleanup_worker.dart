import 'dart:developer' as developer;
import 'dart:io';

import 'package:backend/src/features/media/application/media_processing_cleanup_worker.dart';
import 'package:backend/src/features/media/data/media_processing_cleanup_repository.dart';
import 'package:backend/src/features/media/infrastructure/local_media_storage.dart';

Future<void> main() async {
  final configuredWorkerId = Platform
      .environment['RJ_MEDIA_PROCESSING_CLEANUP_WORKER_ID']
      ?.trim();

  final workerId = configuredWorkerId != null && configuredWorkerId.isNotEmpty
      ? configuredWorkerId
      : 'media-processing-cleanup-$pid';

  final worker = MediaProcessingCleanupWorker(
    repository: const MediaProcessingCleanupRepository(),
    storage: LocalMediaStorage(),
    workerId: workerId,
  );

  developer.log(
    'Media processing cleanup worker started.',
    name: 'media.processing.cleanup',
  );

  void handleShutdown(ProcessSignal signal) {
    developer.log(
      'Cleanup worker received $signal and is stopping.',
      name: 'media.processing.cleanup',
    );

    worker.stop();
  }

  ProcessSignal.sigint.watch().listen(handleShutdown);

  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(handleShutdown);
  }

  try {
    await worker.runForever();
  } catch (error, stackTrace) {
    developer.log(
      'Media processing cleanup worker stopped unexpectedly.',
      error: error,
      stackTrace: stackTrace,
      name: 'media.processing.cleanup',
      level: 1000,
    );

    exitCode = 1;
  }

  developer.log(
    'Media processing cleanup worker stopped.',
    name: 'media.processing.cleanup',
  );
}
