import 'package:flutter/foundation.dart';

import '../ui/readable_error.dart';

/// یک صفحه از داده به‌همراه نشانگر صفحه‌ی بعد.
///
/// برای صفحه‌بندی با cursor، [nextCursor] همان cursor بعدی است.
/// برای صفحه‌بندی با offset، می‌توان عدد offset بعدی را به‌صورت رشته برگرداند.
class PageResult<T> {
  const PageResult({
    required this.items,
    required this.hasMore,
    this.nextCursor,
  });

  final List<T> items;
  final bool hasMore;
  final String? nextCursor;
}

/// تابعی که یک صفحه را از سرور می‌گیرد. cursor برای صفحه‌ی اول null است.
typedef PageFetcher<T> = Future<PageResult<T>> Function(String? cursor);

/// مدیریت یکدست صفحه‌بندی برای فید، فهرست‌ها و پروفایل‌ها.
///
/// این کلاس تمام منطق تکراری را دارد:
/// - جلوگیری از درخواست‌های هم‌زمان برای صفحه‌ی بعد
/// - نادیده‌گرفتن پاسخ‌های قدیمی بعد از refresh
/// - حذف آیتم‌های تکراری
/// - تشخیص cursor که پیشرفت نمی‌کند (جلوگیری از حلقه‌ی بی‌پایان)
///
/// نمونه‌ی آن را داخل State نگه دارید و با ListenableBuilder به آن گوش دهید.
class PaginatedController<T> extends ChangeNotifier {
  PaginatedController({
    required this.fetchPage,
    required this.idOf,
  });

  /// تابع دریافت یک صفحه از سرور.
  final PageFetcher<T> fetchPage;

  /// شناسه‌ی یکتای هر آیتم برای حذف تکراری‌ها.
  final Object? Function(T item) idOf;

  List<T> _items = <T>[];
  String? _nextCursor;
  String? _error;
  String? _loadMoreError;

  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  int _generation = 0;
  bool _disposed = false;

  List<T> get items => List.unmodifiable(_items);
  bool get isEmpty => _items.isEmpty;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasMore => _hasMore;
  String? get error => _error;
  String? get loadMoreError => _loadMoreError;

  /// بارگذاری صفحه‌ی اول از نو. نتیجه‌ی درخواست‌های قبلی نادیده گرفته می‌شود.
  Future<void> refresh() async {
    final generation = ++_generation;

    _isLoading = true;
    _isLoadingMore = false;
    _error = null;
    _loadMoreError = null;
    _nextCursor = null;
    _hasMore = false;
    _safeNotify();

    try {
      final page = await fetchPage(null);

      if (!_isCurrent(generation)) return;

      _items = _dedupe(page.items, <T>[]);
      _hasMore = page.hasMore;
      _nextCursor = page.nextCursor;
    } catch (error) {
      if (!_isCurrent(generation)) return;

      _error = readableErrorMessage(error);
      _items = <T>[];
    } finally {
      if (_isCurrent(generation)) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  /// بارگذاری صفحه‌ی بعد. اگر در حال بارگذاری باشد یا صفحه‌ی بعدی نباشد، کاری نمی‌کند.
  Future<void> loadMore() async {
    if (_isLoading || _isLoadingMore || !_hasMore || _error != null) return;

    final cursor = _nextCursor;

    if (cursor == null) return;

    final generation = _generation;

    _isLoadingMore = true;
    _loadMoreError = null;
    _safeNotify();

    try {
      final page = await fetchPage(cursor);

      if (!_isCurrent(generation)) return;

      if (page.hasMore && page.nextCursor == cursor) {
        throw const FormatException(
          'نشانگر صفحه‌ی بعد تغییر نکرده است؛ بارگذاری متوقف شد.',
        );
      }

      _items = _dedupe(page.items, _items);
      _hasMore = page.hasMore;
      _nextCursor = page.nextCursor;
    } catch (error) {
      if (!_isCurrent(generation)) return;

      _loadMoreError = readableErrorMessage(error);
    } finally {
      if (_isCurrent(generation)) {
        _isLoadingMore = false;
        _safeNotify();
      }
    }
  }

  /// پاک‌کردن کامل فهرست و لغو درخواست‌های در حال انجام (مثلاً وقتی حساب قابل مشاهده نیست).
  void clear() {
    _generation++;
    _items = <T>[];
    _nextCursor = null;
    _hasMore = false;
    _error = null;
    _loadMoreError = null;
    _isLoading = false;
    _isLoadingMore = false;
    _safeNotify();
  }

  /// حذف یک آیتم از فهرست بدون بارگذاری مجدد (مثلاً بعد از حذف پست).
  void removeWhere(bool Function(T item) test) {
    _items = _items.where((item) => !test(item)).toList();
    _safeNotify();
  }

  bool _isCurrent(int generation) => !_disposed && generation == _generation;

  List<T> _dedupe(List<T> incoming, List<T> existing) {
    final seen = existing.map(idOf).toSet();
    final result = <T>[...existing];

    for (final item in incoming) {
      if (seen.add(idOf(item))) {
        result.add(item);
      }
    }

    return result;
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}