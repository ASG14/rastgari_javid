/// قالب‌های زمان یکدست برای کل برنامه.
abstract final class AppDateFormat {
  /// زمان نسبی برای پست‌ها و دیدگاه‌ها، مثل «۵ دقیقه پیش».
  static String relative(DateTime date, {DateTime? now}) {
    final difference = (now ?? DateTime.now()).difference(date);

    if (difference.inSeconds < 60) return 'همین حالا';
    if (difference.inMinutes < 60) {
      return '${difference.inMinutes} دقیقه پیش';
    }
    if (difference.inHours < 24) {
      return '${difference.inHours} ساعت پیش';
    }
    if (difference.inDays == 1) return 'دیروز';
    if (difference.inDays < 7) {
      return '${difference.inDays} روز پیش';
    }

    return shortDate(date);
  }

  /// ساعت محلی به‌صورت HH:mm، مثلاً برای اعلان‌های امروز.
  static String clock(DateTime date) {
    final local = date.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');

    return '$hour:$minute';
  }

  /// تاریخ کوتاه به‌صورت dd/MM/yyyy.
  static String shortDate(DateTime date) {
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');

    return '$day/$month/${local.year}';
  }
}
