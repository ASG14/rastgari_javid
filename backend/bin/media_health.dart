import 'dart:io';

import 'package:backend/src/core/database/database_pool.dart';
import 'package:backend/src/features/media/data/media_processing_health_repository.dart';

Future<void> main() async {
  try {
    const repository = MediaProcessingHealthRepository();

    final snapshot = await repository.getSnapshot();

    stdout.writeln('');
    stdout.writeln('====================================');
    stdout.writeln('       MEDIA INFRASTRUCTURE HEALTH');
    stdout.writeln('====================================');

    stdout.writeln('');
    stdout.writeln('PROCESSING JOBS');
    stdout.writeln('----------------');

    _printMetric(snapshot, 'pending_jobs', 'Pending jobs');
    _printMetric(snapshot, 'due_pending_jobs', 'Due pending jobs');
    _printMetric(snapshot, 'processing_jobs', 'Processing jobs');
    _printMetric(
      snapshot,
      'expired_processing_leases',
      'Expired processing leases',
    );
    _printMetric(snapshot, 'failed_jobs', 'Failed jobs');
    _printMetric(
      snapshot,
      'oldest_pending_age_seconds',
      'Oldest pending age (seconds)',
    );

    stdout.writeln('');
    stdout.writeln('PROCESSING OUTPUT CLEANUP');
    stdout.writeln('-------------------------');

    _printCleanupMetrics(
      snapshot,
      prefix: 'processing',
    );

    stdout.writeln('');
    stdout.writeln('UPLOAD SESSION CLEANUP');
    stdout.writeln('----------------------');

    _printCleanupMetrics(
      snapshot,
      prefix: 'upload',
    );

    final hasAttentionRequired =
        (snapshot['expired_processing_leases'] ?? 0) > 0 ||
        (snapshot['failed_jobs'] ?? 0) > 0 ||
        (snapshot['processing_cleanup_pending'] ?? 0) > 0 ||
        (snapshot['upload_cleanup_pending'] ?? 0) > 0;

    stdout.writeln('');
    stdout.writeln('====================================');

    if (hasAttentionRequired) {
      stdout.writeln('STATUS: ATTENTION REQUIRED');
    } else {
      stdout.writeln('STATUS: HEALTHY');
    }

    stdout.writeln('====================================');
  } catch (error, stackTrace) {
    stderr
      ..writeln('Media health check failed.')
      ..writeln(error)
      ..writeln(stackTrace);

    exitCode = 1;
  } finally {
    await database.close();
  }
}

void _printMetric(
  Map<String, int> snapshot,
  String key,
  String label,
) {
  stdout.writeln('  $label: ${snapshot[key] ?? 0}');
}

void _printCleanupMetrics(
  Map<String, int> snapshot, {
  required String prefix,
}) {
  stdout.writeln(
    '  Pending cleanup: '
    '${snapshot['${prefix}_cleanup_pending'] ?? 0}',
  );

  stdout.writeln(
    '  Due cleanup: '
    '${snapshot['${prefix}_cleanup_due'] ?? 0}',
  );

  stdout.writeln(
    '  Leased cleanup: '
    '${snapshot['${prefix}_cleanup_leased'] ?? 0}',
  );
}
