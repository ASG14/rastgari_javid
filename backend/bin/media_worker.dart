
import 'dart:developer' as developer;
import 'dart:io';

import 'package:backend/src/features/media/application/media_processing_worker.dart';
import 'package:backend/src/features/media/data/media_processing_job_repository.dart';
import 'package:backend/src/features/media/infrastructure/local_media_storage.dart';

Future<void> main() async {
  final configuredWorkerId =
      Platform.environment['RJ_MEDIA_WORKER_ID']?.trim();

  final workerId = configuredWorkerId != null &&
          configuredWorkerId.isNotEmpty
      ? configuredWorkerId
      : 'media-worker-$pid';

  final worker = MediaProcessingWorker(
    repository: MediaProcessingJobRepository(),
    storage: LocalMediaStorage(),
    workerId: workerId,
  );

  developer.log(
    'Media processing worker started.',
    name: 'media.worker',
  );

  void handleShutdown(ProcessSignal signal) {
    developer.log(
      'Media processing worker received $signal and is stopping.',
      name: 'media.worker',
    );
    worker.stop();
  }

  // Ctrl+C works on Windows and Unix-like systems.
  ProcessSignal.sigint.watch().listen(handleShutdown);

  // SIGTERM is not supported for listening on Windows.
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(handleShutdown);
  }

  try {
    await worker.runForever();
  } catch (error, stackTrace) {
    developer.log(
      'Media processing worker stopped unexpectedly.',
      error: error,
      stackTrace: stackTrace,
      name: 'media.worker',
      level: 1000,
    );

    exitCode = 1;
  }

  developer.log(
    'Media processing worker stopped.',
    name: 'media.worker',
  );
}
