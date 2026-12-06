import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

import '../../../auth/data/auth_repository.dart';
import '../../../auth/models/auth_user.dart';
import '../../../../app/navigation/app_navigation.dart';
import '../../../../core/network/access_token.dart';
import '../../../../core/state/paginated_controller.dart';
import '../../../../core/ui/app_snackbar.dart';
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

  late PostFeedScope _scope = widget.initialScope;

  late final PaginatedController<Post> _feed = PaginatedController<Post>(
    fetchPage: _fetchPage,
    idOf: (post) => post.id,
  );

  // نمای ساده از وضعیت صفحه‌بندی برای بخش‌های build.
  List<Post> get _posts => _feed.items;
  bool get _isLoading => _feed.isLoading;
  bool get _hasMore => _feed.hasMore;
  String? get _errorMessage => _feed.error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    _feed.addListener(_scheduleLoadMoreIfNeeded);
    _feed.refresh();
  }

  @override
  void dispose() {
    _feed.removeListener(_scheduleLoadMoreIfNeeded);
    _feed.dispose();
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;

    if (_scrollController.position.extentAfter < _loadMoreThreshold) {
      unawaited(_feed.loadMore());
    }
  }

  void _scheduleLoadMoreIfNeeded() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _handleScroll();
    });
  }

  Future<void> _loadPosts() => _feed.refresh();

  Future<void> _loadMorePosts() => _feed.loadMore();

  Future<PageResult<Post>> _fetchPage(String? cursor) async {
    final token = await requireAccessToken(
      widget.authRepository.readAccessToken,
    );

    final page = await _postsRepository.getPublicPosts(
      token: token,
      limit: _pageSize,
      cursor: cursor,
      scope: _scope,
    );

    return PageResult<Post>(
      items: page.posts,
      hasMore: page.hasMore,
      nextCursor: page.nextCursor,
    );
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
    AppSnackbar.show(context, message);
  }

  Widget _buildPaginationFooter(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (_feed.isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.s7),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_feed.loadMoreError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
        child: Column(
          children: [
            Text(
              'دریافت نوشته‌های بعدی ناموفق بود.',
              style: theme.textTheme.bodyMedium?.copyWith(color: colors.error),
            ),
            const SizedBox(height: AppSpacing.s4),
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
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s5),
        child: Center(
          child: OutlinedButton(
            onPressed: _loadMorePosts,
            child: const Text('بارگذاری نوشته‌های بیشتر'),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s7),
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
    return ListenableBuilder(
      listenable: _feed,
      builder: (context, _) => _buildFeed(context),
    );
  }

  Widget _buildFeed(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: RefreshIndicator(
        onRefresh: _loadPosts,
        child: ListView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.s5,
            AppSpacing.s4,
            AppSpacing.s5,
            AppSpacing.s7,
          ),
          children: [
            _buildWelcomeCard(context),
            const SizedBox(height: AppSpacing.s7),
            Row(
              children: [
                Container(
                  width: 4,
                  height: 24,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: AppRadius.r2All,
                  ),
                ),
                const SizedBox(width: AppSpacing.s3),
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
            const SizedBox(height: AppSpacing.s5),
            _buildScopeSelector(context),
            const SizedBox(height: AppSpacing.s5),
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
        const SizedBox(width: AppSpacing.s4),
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
      padding: const EdgeInsets.all(AppSpacing.s6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [colors.primaryContainer, colors.surfaceContainerHighest],
        ),
        borderRadius: AppRadius.r6All,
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
                  borderRadius: AppRadius.r4All,
                ),
                child: Icon(
                  Icons.spa_outlined,
                  color: colors.primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: AppSpacing.s4),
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
                    const SizedBox(height: AppSpacing.s2),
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
          const SizedBox(height: AppSpacing.s7),
          Text(
            'سلام ${widget.user.displayName}،',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.5,
            ),
          ),
          const SizedBox(height: AppSpacing.s2),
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
      padding: const EdgeInsets.symmetric(
        vertical: AppSpacing.s10,
        horizontal: AppSpacing.s4,
      ),
      child: Column(
        children: [
          Icon(Icons.cloud_off_outlined, size: 48, color: colors.error),
          const SizedBox(height: AppSpacing.s4),
          Text(
            'دریافت نوشته‌ها ناموفق بود',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.s3),
          Text(
            _errorMessage ?? 'خطای نامشخص',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.7,
            ),
          ),
          const SizedBox(height: AppSpacing.s6),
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
          const SizedBox(height: AppSpacing.s4),
          Text(
            _scope == PostFeedScope.following
                ? 'هنوز نوشته‌ای از دوستان شما منتشر نشده است'
                : 'هنوز نوشته‌ای منتشر نشده است',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.s3),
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
      borderRadius: AppRadius.r5All,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.r5All,
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
          decoration: BoxDecoration(
            borderRadius: AppRadius.r5All,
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
              const SizedBox(width: AppSpacing.s3),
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
