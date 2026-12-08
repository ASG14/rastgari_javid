import 'package:backend/src/core/database/sql_rules.dart';
import 'package:test/test.dart';

void main() {
  test('notDeleted builds a soft-delete filter for the alias', () {
    expect(SqlRules.notDeleted('p'), 'p.deleted_at IS NULL');
  });

  test('activeUser requires an active status and no soft delete', () {
    expect(
      SqlRules.activeUser('u'),
      "u.status = 'active' AND u.deleted_at IS NULL",
    );
  });
}
