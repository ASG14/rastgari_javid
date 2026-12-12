import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

import '../../../../app/navigation/app_navigation.dart';
import '../../../../core/session/session_user.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../memorial_profiles/models/memorial_profile.dart';
import '../../../memorial_profiles/presentation/screens/memorial_profile_detail_screen.dart';
import '../../../memorial_profiles/presentation/widgets/memorial_profile_card.dart';
import '../../../posts/data/posts_repository.dart';
import '../../../posts/models/post.dart';
import '../../../posts/presentation/widgets/post_card.dart';
import '../../data/profile_repository.dart';
import '../../data/user_profile_repository.dart';
import '../../../../core/network/access_token.dart';
import '../../../../core/ui/app_snackbar.dart';
import '../../../../core/ui/app_state_view.dart';
import '../../../../core/state/paginated_controller.dart';
import '../widgets/profile_header.dart';
import '../widgets/profile_stats.dart';
import '../widgets/profile_tabs.dart';
import '../widgets/profile_section_view.dart';
import 'user_connections_screen.dart';

class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({
    super.key,
    required this.userId,
    required this.currentUserId,
    required this.authRepository,
  });

  final int userId;
  final int currentUserId;
  final AuthRepository authRepository;

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen>
    with TickerProviderStateMixin {
  final UserProfileRepository _repository = UserProfileRepository();
  final ProfileRepository _profileRepository = ProfileRepository();
  final PostsRepository _postsRepository = PostsRepository();

  static const int _pageSize = 20;

  late TabController _tabController;

  Map<String, dynamic>? _profile;
  Map<String, dynamic>? _relationship;

  List<MemorialProfile> _memorialProfiles = [];

  late final PaginatedController<Post> _postsCtrl = PaginatedController<Post>(
    fetchPage: _fetchPosts,
    idOf: (post) => post.id,
  );

  List<Post> get _posts => _postsCtrl.items;
  bool get _isLoadingPosts => _postsCtrl.isLoading;
  bool get _isLoadingMore => _postsCtrl.isLoadingMore;
  bool get _hasMore => _postsCtrl.hasMore;
  String? get _postsError => _postsCtrl.error;
  String? get _loadMoreError => _postsCtrl.loadMoreError;

  bool _isLoading = true;
  bool _isLoadingMemorialProfiles = false;
  bool _isUpdatingRelationship = false;

  String? _error;
  String? _memorialProfilesError;

  bool get _isOwnProfile {
    final sessionUserId = SessionUser.userId;

    if (sessionUserId != null) {
      return widget.userId == sessionUserId;
    }

    return widget.userId == widget.currentUserId;
  }

  bool get _isPrivate => _profile?['is_private'] == true;

  bool get _isFollowing => _relationship?['is_following'] == true;

  bool get _hasPendingRequest =>
      _relationship?['has_pending_follow_request'] == true;

  bool get _canViewPosts => _profile?['can_view_posts'] == true;

  String get _profileDisplayName =>
      _profile?['display_name']?.toString().trim().isNotEmpty == true
      ? _profile!['display_name'].toString().trim()
      : 'کاربر';

  @override
  void initState() {
    super.initState();

    _tabController = TabController(length: 2, vsync: this);
    _postsCtrl.addListener(_onPostsChanged);

    // اگر این صفحه برای خود کاربر باز شده باشد، به‌جای نمایش پروفایل مهمان،
    // به تب «پروفایل من» منتقل می‌شود.
    if (_isOwnProfile) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppNavigation.openOwnProfile(context);
      });
      return;
    }

    _loadProfile();
  }

  @override
  void dispose() {
    _postsCtrl.removeListener(_onPostsChanged);
    _postsCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _configureTabController(int length) {
    if (_tabController.length == length) return;

    final currentIndex = _tabController.index;
    final nextIndex = currentIndex.clamp(0, length - 1);

    _tabController.dispose();

    _tabController = TabController(
      length: length,
      vsync: this,
      initialIndex: nextIndex,
    );
  }

  void _openConnections(UserConnectionsType type) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UserConnectionsScreen(
          userId: widget.userId,
          currentUserId: widget.currentUserId,
          authRepository: widget.authRepository,
          type: type,
        ),
      ),
    );
  }

  Future<String> _readToken() {
    return requireAccessToken(
      widget.authRepository.readAccessToken,
      message: 'نشست کاربری معتبر نیست. دوباره وارد شوید.',
    );
  }

  int _readCount(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  Future<void> _loadProfile() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final token = await _readToken();

      final response = await _repository.getUserProfile(
        userId: widget.userId,
        token: token,
      );

      if (response['status'] == 'blocked') {
        throw Exception('نمایش این پروفایل امکان‌پذیر نیست.');
      }

      if (response['status'] != 'found') {
        throw Exception('پروفایل کاربر دریافت نشد.');
      }

      final profileData = response['profile'];

      if (profileData is! Map) {
        throw const FormatException('اطلاعات پروفایل در پاسخ سرور معتبر نیست.');
      }

      final profile = Map<String, dynamic>.from(profileData);
      final relationshipData = profile['relationship'];

      if (relationshipData is! Map) {
        throw const FormatException(
          'اطلاعات ارتباط کاربر در پاسخ سرور معتبر نیست.',
        );
      }

      final canViewContent = profile['can_view_posts'] == true;

      if (!mounted) return;

      _configureTabController(canViewContent ? 3 : 2);

      setState(() {
        _profile = profile;
        _relationship = Map<String, dynamic>.from(relationshipData);
        _isLoading = false;
      });

      if (canViewContent) {
        await Future.wait([_loadPosts(), _loadMemorialProfiles()]);
      } else {
        _postsCtrl.clear();

        setState(() {
          _memorialProfiles = [];
          _memorialProfilesError = null;
          _isLoadingMemorialProfiles = false;
        });
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
        _isLoading = false;
      });
    }
  }

  void _onPostsChanged() {
    if (mounted) setState(() {});
  }

  Future<PageResult<Post>> _fetchPosts(String? cursor) async {
    final token = await _readToken();

    final page = await _postsRepository.getUserPosts(
      userId: widget.userId,
      token: token,
      limit: _pageSize,
      cursor: cursor,
    );

    return PageResult<Post>(
      items: page.posts,
      hasMore: page.hasMore,
      nextCursor: page.nextCursor,
    );
  }

  Future<void> _loadPosts() {
    if (!_canViewPosts) return Future.value();

    return _postsCtrl.refresh();
  }

  Future<void> _loadMemorialProfiles() async {
    if (!mounted || _isLoadingMemorialProfiles || !_canViewPosts) {
      return;
    }

    setState(() {
      _isLoadingMemorialProfiles = true;
      _memorialProfilesError = null;
    });

    try {
      final token = await _readToken();

      final profiles = await _profileRepository.getUserMemorialProfiles(
        userId: widget.userId,
        token: token,
      );

      final parsedProfiles = profiles
          .map(MemorialProfile.fromJson)
          .toList(growable: false);

      if (!mounted) return;

      setState(() {
        _memorialProfiles = parsedProfiles;
        _isLoadingMemorialProfiles = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _memorialProfilesError = error.toString();
        _isLoadingMemorialProfiles = false;
      });
    }
  }

  Future<void> _openMemorialProfile(MemorialProfile profile) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MemorialProfileDetailScreen(
          profileId: profile.id,
          currentUserId: widget.currentUserId,
          authRepository: widget.authRepository,
        ),
      ),
    );

    if (!mounted || !_canViewPosts) return;

    await _loadMemorialProfiles();
  }

  Future<void> _loadMorePosts() {
    if (!_canViewPosts) return Future.value();

    return _postsCtrl.loadMore();
  }

  Future<void> _handleRelationshipAction() async {
    if (_isUpdatingRelationship || _isOwnProfile) return;

    setState(() => _isUpdatingRelationship = true);

    try {
      final token = await _readToken();

      if (_hasPendingRequest) {
        final requestId = await _repository.findOutgoingRequestId(
          targetUserId: widget.userId,
          token: token,
        );

        if (requestId == null) {
          throw Exception(
            'درخواست در انتظار پیدا نشد. صفحه را دوباره بارگذاری کنید.',
          );
        }

        await _repository.cancelFollowRequest(
          requestId: requestId,
          token: token,
        );
      } else if (_isFollowing) {
        final confirmed = await _confirmUnfollow();

        if (!confirmed) return;

        await _repository.unfollowUser(userId: widget.userId, token: token);
      } else {
        await _repository.followUser(userId: widget.userId, token: token);
      }

      await _loadProfile();
    } catch (error) {
      if (!mounted) return;

      AppSnackbar.show(context, 'عملیات انجام نشد: $error');
    } finally {
      if (mounted) {
        setState(() => _isUpdatingRelationship = false);
      }
    }
  }

  Future<bool> _confirmUnfollow() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('لغو دوستی'),
          content: const Text(
            'آیا مطمئن هستید که می‌خواهید دنبال‌کردن این کاربر را لغو کنید؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('لغو دوستی'),
            ),
          ],
        );
      },
    );

    return result == true;
  }

  void _openAuthorProfile(Post post) {
    final authorId = int.tryParse(post.author.id);

    if (authorId == null || authorId < 1) {
      _showMessage('شناسه نویسنده معتبر نیست.');
      return;
    }

    if (authorId == widget.userId) return;

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UserProfileScreen(
          userId: authorId,
          currentUserId: widget.currentUserId,
          authRepository: widget.authRepository,
        ),
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;

    AppSnackbar.show(context, message);
  }

  Widget _buildRelationshipButton() {
    final colors = Theme.of(context).colorScheme;

    final String label;
    final IconData icon;
    final bool outlined;

    if (_hasPendingRequest) {
      label = 'درخواست ارسال‌شده';
      icon = Icons.schedule_rounded;
      outlined = true;
    } else if (_isFollowing) {
      label = 'لغو دوستی';
      icon = Icons.person_remove_alt_1_rounded;
      outlined = true;
    } else {
      label = 'درخواست دوستی';
      icon = Icons.person_add_alt_1_rounded;
      outlined = false;
    }

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: _isUpdatingRelationship ? null : _handleRelationshipAction,
        icon: _isUpdatingRelationship
            ? const SizedBox(
                width: AppSpacing.s5,
                height: AppSpacing.s5,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(icon, size: 19),
        label: Text(_isUpdatingRelationship ? 'در حال انجام...' : label),
        style: OutlinedButton.styleFrom(
          foregroundColor: outlined ? colors.onSurface : colors.onPrimary,
          backgroundColor: outlined ? null : colors.primary,
          side: BorderSide(color: outlined ? colors.outline : colors.primary),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
          shape: const StadiumBorder(),
        ),
      ),
    );
  }

  Widget _buildStats() {
    final statsData = _profile?['stats'];
    final stats = statsData is Map
        ? Map<String, dynamic>.from(statsData)
        : _profile ?? <String, dynamic>{};

    // دسترسی به فهرست ارتباطات مطابق مجوز مشاهده محتوای حساب است.
    final canViewConnections = _canViewPosts;

    return ProfileStats(
      postsCount: _readCount(stats['posts_count']),
      followersCount: _readCount(stats['followers_count']),
      followingCount: _readCount(stats['following_count']),
      memorialProfilesCount: _readCount(stats['memorial_profiles_count']),
      onFollowersTap: canViewConnections
          ? () => _openConnections(UserConnectionsType.followers)
          : null,
      onFollowingTap: canViewConnections
          ? () => _openConnections(UserConnectionsType.following)
          : null,
    );
  }

  Widget _buildPostsSection() {
    if (!_canViewPosts) {
      return ProfileSectionView(
        storageKey: 'user-profile-posts-locked',
        isLoading: false,
        isEmpty: true,
        emptyIcon: Icons.lock_outline_rounded,
        emptyTitle: 'این حساب خصوصی است',
        emptyMessage: 'برای مشاهده نوشته‌ها و محتوای اختصاصی این کاربر، درخواست دوستی ارسال کنید.',
        itemCount: 0,
        itemBuilder: (context, index) => const SizedBox.shrink(),
      );
    }

    return ProfileSectionView(
      storageKey: 'user-profile-posts',
      isLoading: _isLoadingPosts,
      errorMessage: _postsError,
      onRetry: _loadPosts,
      isEmpty: _posts.isEmpty,
      emptyIcon: Icons.article_outlined,
      emptyTitle: 'هنوز نوشته‌ای منتشر نشده است',
      itemCount: _posts.length,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s4,
        AppSpacing.s4,
        AppSpacing.s4,
        AppSpacing.s7,
      ),
      itemBuilder: (context, index) {
        final post = _posts[index];

        return PostCard(
          key: ValueKey(post.id),
          post: post,
          authRepository: widget.authRepository,
          onAuthorTap: () => _openAuthorProfile(post),
        );
      },
      footerBuilder: (_) => ProfileLoadMoreFooter(
        isLoading: _isLoadingMore,
        hasMore: _hasMore,
        errorMessage: _loadMoreError,
        onLoadMore: _loadMorePosts,
        showLoadButton: true,
      ),
      onNearEnd: _hasMore ? _loadMorePosts : null,
    );
  }

  Widget _buildMemorialProfilesSection() {
    if (!_canViewPosts) {
      return ProfileSectionView(
        storageKey: 'user-profile-memorials-locked',
        isLoading: false,
        isEmpty: true,
        emptyIcon: Icons.lock_outline_rounded,
        emptyTitle: 'این حساب خصوصی است',
        emptyMessage:
            'عزیزان آسمانی این کاربر پس از تأیید دسترسی نمایش داده می‌شوند.',
        itemCount: 0,
        itemBuilder: (context, index) => const SizedBox.shrink(),
      );
    }

    return ProfileSectionView(
      storageKey: 'user-profile-memorials',
      isLoading: _isLoadingMemorialProfiles,
      errorMessage: _memorialProfilesError,
      onRetry: _loadMemorialProfiles,
      isEmpty: _memorialProfiles.isEmpty,
      emptyIcon: Icons.favorite_border_rounded,
      emptyTitle: 'هنوز پروفایل یادبودی ثبت نشده است',
      itemCount: _memorialProfiles.length,
      separatorHeight: 10,
      padding: const EdgeInsets.all(AppSpacing.s4),
      itemBuilder: (context, index) {
        final memorial = _memorialProfiles[index];

        return MemorialProfileCard(
          key: ValueKey(memorial.id),
          profile: memorial,
          viewerName: _profileDisplayName,
          onTap: () => _openMemorialProfile(memorial),
        );
      },
    );
  }

  Widget _buildEventsSection() {
    return ProfileSectionView(
      storageKey: 'user-profile-events',
      isLoading: false,
      isEmpty: true,
      emptyIcon: Icons.event_note_rounded,
      emptyTitle: 'رویدادها',
      emptyMessage: 'رویدادهای این کاربر در این بخش نمایش داده می‌شوند.',
      itemCount: 0,
      itemBuilder: (context, index) => const SizedBox.shrink(),
    );
  }

  Widget _buildProfileHeader() {
    return ProfileHeader(
      avatarMediaAssetId: _readCount(_profile?['avatar_media_asset_id']) > 0
          ? _readCount(_profile?['avatar_media_asset_id'])
          : null,
      displayName: _profileDisplayName,
      username: _profile?['username']?.toString() ?? '',
      isPrivate: _isPrivate,
      bio: _profile?['bio']?.toString(),
      stats: _buildStats(),
      action: _isOwnProfile ? null : _buildRelationshipButton(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s6,
        AppSpacing.s6,
        AppSpacing.s6,
        0,
      ),
    );
  }

  Widget _buildErrorState() {
    return AppStateView.error(
      message: _error ?? 'خطایی رخ داده است.',
      onRetry: _loadProfile,
    );
  }

  @override
  Widget build(BuildContext context) {
    final canViewContent = _canViewPosts;

    final tabs = <Widget>[
      const Tab(text: 'نوشته‌ها'),
      if (canViewContent) const Tab(text: 'عزیزان آسمانی'),
      const Tab(text: 'رویدادها'),
    ];

    final children = <Widget>[
      _buildPostsSection(),
      if (canViewContent) _buildMemorialProfilesSection(),
      _buildEventsSection(),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _profile?['username'] is String
                ? '@${_profile!['username']}'
                : 'پروفایل کاربر',
            textDirection: TextDirection.ltr,
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? _buildErrorState()
            : ProfileTabs(
                header: _buildProfileHeader(),
                controller: _tabController,
                onRefresh: _loadProfile,
                tabs: tabs,
                children: children,
              ),
      ),
    );
  }
}
