import 'dart:io';

import 'package:backend/src/core/database/database_pool.dart';
import 'package:backend/src/features/media/data/media_processing_health_repository.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

void main() {
  final databaseName = Platform.environment['RJ_DB_NAME'] ?? '';

  group('MediaProcessingHealthRepository integration', () {
    const repository = MediaProcessingHealthRepository();

    setUpAll(() async {
      if (!databaseName.toLowerCase().endsWith('_test')) {
        throw StateError(
          'Integration tests require a dedicated database whose name '
          'ends with "_test". Current database: "$databaseName".',
        );
      }

      await database.execute(Sql.named('SELECT 1'));
    });

    test('returns all expected health metrics', () async {
      final snapshot = await repository.getSnapshot();

      const expectedKeys = {
        'pending_jobs',
        'due_pending_jobs',
        'processing_jobs',
        'expired_processing_leases',
        'failed_jobs',
        'processing_cleanup_pending',
        'processing_cleanup_due',
        'processing_cleanup_leased',
        'oldest_pending_age_seconds',
        'upload_cleanup_pending',
        'upload_cleanup_due',
        'upload_cleanup_leased',
      };

      expect(snapshot.keys.toSet(), expectedKeys);

      for (final value in snapshot.values) {
        expect(value, greaterThanOrEqualTo(0));
      }
    });

    test('due jobs do not exceed pending jobs', () async {
      final snapshot = await repository.getSnapshot();

      expect(
        snapshot['due_pending_jobs'],
        lessThanOrEqualTo(snapshot['pending_jobs']!),
      );
    });

    test('expired leases do not exceed processing jobs', () async {
      final snapshot = await repository.getSnapshot();

      expect(
        snapshot['expired_processing_leases'],
        lessThanOrEqualTo(snapshot['processing_jobs']!),
      );
    });

    test('due cleanup does not exceed pending cleanup', () async {
      final snapshot = await repository.getSnapshot();

      expect(
        snapshot['processing_cleanup_due'],
        lessThanOrEqualTo(snapshot['processing_cleanup_pending']!),
      );

      expect(
        snapshot['upload_cleanup_due'],
        lessThanOrEqualTo(snapshot['upload_cleanup_pending']!),
      );

      expect(
        snapshot['processing_cleanup_leased'],
        lessThanOrEqualTo(snapshot['processing_cleanup_pending']!),
      );

      expect(
        snapshot['upload_cleanup_leased'],
        lessThanOrEqualTo(snapshot['upload_cleanup_pending']!),
      );
    });
  });
}
