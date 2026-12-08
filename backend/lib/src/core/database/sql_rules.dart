/// قواعد مشترک SQL برای ردیف‌های فعال.
///
/// به‌جای نوشتن دستی `alias.deleted_at IS NULL` در هر کوئری، از این توابع
/// استفاده کنید تا تعریف «ردیف فعال» در یک جا بماند.
abstract final class SqlRules {
  /// ردیف حذف‌نشده است.
  static String notDeleted(String alias) => '$alias.deleted_at IS NULL';

  /// کاربر فعال و حذف‌نشده است.
  static String activeUser(String alias) =>
      "$alias.status = 'active' AND $alias.deleted_at IS NULL";
}
