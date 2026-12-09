import 'dart:developer' as developer;
import 'dart:io';

import 'package:backend/src/features/media/application/media_upload_cleanup_worker.dart';
import 'package:backend/src/features/media/data/media_upload_cleanup_repository.dart';
import 'package:backend/src/features/media/infrastructure/local_media_storage.dart';

Future<void> main() async {
  final configuredWorkerId = Platform.environment['RJ_MEDIA_CLEANUP_WORKER_ID']
      ?.trim();

  final workerId = configuredWorkerId != null && configuredWorkerId.isNotEmpty
      ? configuredWorkerId
      : 'media-cleanup-worker-$pid';

  final worker = MediaUploadCleanupWorker(
    repository: const MediaUploadCleanupRepository(),
    storage: LocalMediaStorage(),
    workerId: workerId,
  );

  developer.log(
    'Media upload cleanup worker started.',
    name: 'media.upload.cleanup',
  );

  void handleShutdown(ProcessSignal signal) {
    developer.log(
      'Media upload cleanup worker received $signal and is stopping.',
      name: 'media.upload.cleanup',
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
      'Media upload cleanup worker stopped unexpectedly.',
      error: error,
      stackTrace: stackTrace,
      name: 'media.upload.cleanup',
      level: 1000,
    );

    exitCode = 1;
  }

  developer.log(
    'Media upload cleanup worker stopped.',
    name: 'media.upload.cleanup',
  );
}
