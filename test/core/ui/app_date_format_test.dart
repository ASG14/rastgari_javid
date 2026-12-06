import 'package:flutter_test/flutter_test.dart';
import 'package:rastgari_javid/core/ui/app_date_format.dart';

void main() {
  final now = DateTime(2026, 1, 10, 12);

  test('relative shows the expected Persian labels', () {
    expect(
      AppDateFormat.relative(
        now.subtract(const Duration(seconds: 30)),
        now: now,
      ),
      'همین حالا',
    );
    expect(
      AppDateFormat.relative(
        now.subtract(const Duration(minutes: 5)),
        now: now,
      ),
      '5 دقیقه پیش',
    );
    expect(
      AppDateFormat.relative(
        now.subtract(const Duration(hours: 3)),
        now: now,
      ),
      '3 ساعت پیش',
    );
    expect(
      AppDateFormat.relative(
        now.subtract(const Duration(days: 1)),
        now: now,
      ),
      'دیروز',
    );
    expect(
      AppDateFormat.relative(
        now.subtract(const Duration(days: 3)),
        now: now,
      ),
      '3 روز پیش',
    );
  });

  test('relative falls back to a short date for older items', () {
    // تاریخ باید قبل از now باشد؛ در غیر این صورت به عنوان «همین حالا» شناخته می‌شود.
    final old = DateTime(2025, 3, 4);

    expect(AppDateFormat.relative(old, now: now), '04/03/2025');
  });

  test('shortDate pads day and month', () {
    expect(AppDateFormat.shortDate(DateTime(2026, 2, 3)), '03/02/2026');
  });
}
