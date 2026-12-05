/// دامنه‌ی فیلتر فید پست‌ها.
enum PostFeedScope {
  /// تجربیات دوستان: پست‌های کاربرانی که دنبال می‌کنید و پست‌های خودتان.
  following('following'),

  /// تجربیات عموم کاربران: همه‌ی پست‌های قابل مشاهده برای شما.
  all('all');

  const PostFeedScope(this.apiValue);

  /// مقداری که به پارامتر scope در API ارسال می‌شود.
  final String apiValue;
}
