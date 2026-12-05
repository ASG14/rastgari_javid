/// شناسه کاربر واردشده در نشست فعلی.
///
/// MainNavigation در ابتدای نشست این مقدار را ثبت و هنگام خروج پاک می‌کند.
/// به این ترتیب صفحات عمیق‌تر (مثل گفتگوها) بدون دریافت prop جداگانه می‌توانند
/// کاربر فعلی را بشناسند.
class SessionUser {
  SessionUser._();

  static int? _userId;

  static int? get userId => _userId;

  static void setUserId(int userId) {
    _userId = userId;
  }

  static void clear() {
    _userId = null;
  }
}
