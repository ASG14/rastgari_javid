import 'dart:async';

import 'package:flutter/material.dart';

import '../../../auth/data/auth_repository.dart';
import '../../../auth/models/auth_user.dart';
import '../../../../app/navigation/app_navigation.dart';
import '../../data/posts_repository.dart';
import '../../models/post.dart';
import '../../models/post_feed_scope.dart';
import '../widgets/post_card.dart';

class PostFeedScreen extends StatefulWidget {
  const PostFeedScreen({
    super.key,
    required this.user,
    required this.authRepository,
    this.initialScope = PostFeedScope.following,
  });

  final AuthUser user;
  final AuthRepository authRepository;

  /// فیلتر اولیه‌ی فید؛ کاربر می‌تواند در صفحه آن را تغییر دهد.
  final PostFeedScope initialScope;

  @override
  State<PostFeedScreen> createState() => _PostFeedScreenState();
}

class _PostFeedScreenState extends State<PostFeedScreen> {
  final PostsRepository _postsRepository = PostsRepository();
  final ScrollController _scrollController = ScrollController();

  static const int _pageSize = 20;
  static const double _loadMoreThreshold = 500;

  List<Post> _posts = [];

  late PostFeedScope _scope = widget.initialScope;

  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;

  String? _nextCursor;
  String? _errorMessage;
  String? _loadMoreErrorMessage;

  int _requestGeneration = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    _loadPosts();
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;

    if (_scrollController.position.extentAfter < _loadMoreThreshold) {
      unawaited(_loadMorePosts());
    }
  }

  void _scheduleLoadMoreIfNeeded() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _handleScroll();
    });
  }

  Future<String> _requireAccessToken() async {
    final token = await widget.authRepository.readAccessToken();

    if (token == null || token.isEmpty) {
      throw Exception('نشست کاربری معتبر نیست. لطفاً دوباره وارد شوید.');
    }

    return token;
  }

  Future<void> _loadPosts() async {
    final requestGeneration = ++_requestGeneration;

    setState(() {
      _isLoading = true;
      _isLoadingMore = false;
      _hasMore = true;
      _nextCursor = null;
      _errorMessage = null;
      _loadMoreErrorMessage = null;
    });

    try {
      final token = await _requireAccessToken();

      final page = await _postsRepository.getPublicPosts(
        token: token,
        limit: _pageSize,
        scope: _scope,
      );

      if (!mounted || requestGeneration != _requestGeneration) return;

      setState(() {
        _posts = page.posts;
        _hasMore = page.hasMore;
        _nextCursor = page.nextCursor;
        _isLoading = false;
      });

      _scheduleLoadMoreIfNeeded();
    } catch (error) {
      if (!mounted || requestGeneration != _requestGeneration) return;

      setState(() {
        _errorMessage = error.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMorePosts() async {
    if (_isLoading ||
        _isLoadingMore ||
        !_hasMore ||
        _nextCursor == null ||
        _errorMessage != null) {
      return;
    }

    final requestGeneration = _requestGeneration;
    final requestedCursor = _nextCursor!;

    setState(() {
      _isLoadingMore = true;
      _loadMoreErrorMessage = null;
    });

    try {
      final token = await _requireAccessToken();

      final page = await _postsRepository.getPublicPosts(
        token: token,
        limit: _pageSize,
        cursor: requestedCursor,
        scope: _scope,
      );

      if (!mounted || requestGeneration != _requestGeneration) return;

      if (page.hasMore && page.nextCursor == requestedCursor) {
        throw const FormatException(
          'نشانگر صفحه بعد تغییر نکرده است؛ برای جلوگیری از بارگذاری تکراری، درخواست متوقف شد.',
        );
      }

      setState(() {
        final existingIds = _posts.map((post) => post.id).toSet();
        final newPosts = page.posts.where((post) => existingIds.add(post.id));

        _posts = [..._posts, ...newPosts];
        _hasMore = page.hasMore;
        _nextCursor = page.nextCursor;
        _isLoadingMore = false;
      });

      _scheduleLoadMoreIfNeeded();
    } catch (error) {
      if (!mounted || requestGeneration != _requestGeneration) return;

      setState(() {
        _loadMoreErrorMessage = error.toString();
        _isLoadingMore = false;
      });
    }
  }

  void _openAuthorProfile(Post post) {
    final authorId = int.tryParse(post.author.id);

    if (authorId == null || authorId < 1) {
      _showMessage('شناسه نویسنده معتبر نیست.');
      return;
    }

    AppNavigation.openUserProfile(
      context: context,
      targetUserId: authorId,
      currentUserId: widget.user.id,
      authRepository: widget.authRepository,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Widget _buildPaginationFooter(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (_isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_loadMoreErrorMessage != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          children: [
            Text(
              'دریافت نوشته‌های بعدی ناموفق بود.',
              style: theme.textTheme.bodyMedium?.copyWith(color: colors.error),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _loadMorePosts,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('تلاش مجدد'),
            ),
          ],
        ),
      );
    }

    if (_hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: OutlinedButton(
            onPressed: _loadMorePosts,
            child: const Text('بارگذاری نوشته‌های بیشتر'),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Text(
          'به پایان نوشته‌ها رسیدید',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: RefreshIndicator(
        onRefresh: _loadPosts,
        child: ListView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            _buildWelcomeCard(context),
            const SizedBox(height: 24),
            Row(
              children: [
                Container(
                  width: 4,
                  height: 24,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(width: 9),
                Text(
                  'تازه‌ترین نوشته‌ها',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.auto_awesome_outlined,
                  color: colors.primary,
                  size: 21,
                ),
              ],
            ),
            const SizedBox(height: 14),
            _buildScopeSelector(context),
            const SizedBox(height: 14),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 56),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_errorMessage != null)
              _buildErrorState(context)
            else if (_posts.isEmpty)
              _buildEmptyState(context)
            else ...[
              for (final post in _posts)
                PostCard(
                  key: ValueKey(post.id),
                  post: post,
                  authRepository: widget.authRepository,
                  onAuthorTap: () => _openAuthorProfile(post),
                ),
              _buildPaginationFooter(context),
            ],
          ],
        ),
      ),
    );
  }

  void _selectScope(PostFeedScope scope) {
    if (scope == _scope) return;

    setState(() {
      _scope = scope;
    });

    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }

    _loadPosts();
  }

  Widget _buildScopeSelector(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _ScopeTile(
            icon: Icons.people_outline_rounded,
            label: 'تجربیات دوستان شما',
            selected: _scope == PostFeedScope.following,
            onTap: () => _selectScope(PostFeedScope.following),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ScopeTile(
            icon: Icons.public_rounded,
            label: 'تجربیات عموم کاربران',
            selected: _scope == PostFeedScope.all,
            onTap: () => _selectScope(PostFeedScope.all),
          ),
        ),
      ],
    );
  }

  Widget _buildWelcomeCard(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [colors.primaryContainer, colors.surfaceContainerHighest],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.primary.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: colors.surface.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  Icons.spa_outlined,
                  color: colors.primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'رستگاری جاوید',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'فضایی برای شنیدن و همراهی',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'سلام ${widget.user.displayName}،',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'اینجا جایی است برای خاطره‌ها، تجربه‌ها و همراهی با یکدیگر.',
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.9,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
      child: Column(
        children: [
          Icon(Icons.cloud_off_outlined, size: 48, color: colors.error),
          const SizedBox(height: 12),
          Text(
            'دریافت نوشته‌ها ناموفق بود',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _errorMessage ?? 'خطای نامشخص',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.7,
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _loadPosts,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('تلاش مجدد'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Icon(Icons.forum_outlined, size: 48, color: colors.primary),
          const SizedBox(height: 12),
          Text(
            _scope == PostFeedScope.following
                ? 'هنوز نوشته‌ای از دوستان شما منتشر نشده است'
                : 'هنوز نوشته‌ای منتشر نشده است',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'وقتی نوشته‌های عمومی منتشر شوند، اینجا نمایش داده می‌شوند.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.7,
            ),
          ),
        ],
      ),
    );
  }
}

/// کارت انتخاب فیلتر فید؛ دو کارت هم‌اندازه در کنار یکدیگر.
class _ScopeTile extends StatelessWidget {
  const _ScopeTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final foreground = selected
        ? colors.onPrimaryContainer
        : colors.onSurfaceVariant;

    return Material(
      color: selected ? colors.primaryContainer : colors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected
                  ? colors.primary.withValues(alpha: 0.4)
                  : colors.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: foreground),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: foreground,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
