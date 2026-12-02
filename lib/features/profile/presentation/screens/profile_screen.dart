
import 'package:flutter/material.dart';

import '../../../auth/data/auth_repository.dart';
import '../../../auth/models/auth_user.dart';
import '../../../memorial_profiles/models/memorial_profile.dart';
import '../../../memorial_profiles/presentation/screens/memorial_profile_detail_screen.dart';
import '../../../memorial_profiles/presentation/widgets/memorial_profile_card.dart';
import '../../../posts/data/posts_repository.dart';
import '../../../posts/models/post.dart';
import '../../../posts/presentation/widgets/post_card.dart';
import '../../data/profile_repository.dart';
import '../widgets/profile_header.dart';
import '../widgets/profile_stats.dart';
import '../widgets/profile_tabs.dart';
import 'user_connections_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.user,
    required this.authRepository,
    this.refreshVersion = 0,
  });

  final AuthUser user;
  final AuthRepository authRepository;
  final int refreshVersion;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  final PostsRepository _postsRepository = PostsRepository();
  final ProfileRepository _profileRepository = ProfileRepository();

  List<Post> _posts = [];
  List<MemorialProfile> _memorialProfiles = [];

  int _followersCount = 0;
  int _followingCount = 0;
  int _postsCount = 0;
  int _memorialProfilesCount = 0;

  bool _isLoadingPosts = true;
  bool _isLoadingMorePosts = false;
  bool _hasMorePosts = false;
  bool _isLoadingProfileData = true;

  String? _postsError;
  String? _loadMoreError;
  String? _profileDataError;
  String? _nextCursor;

  int _postsRequestGeneration = 0;

  @override
  void initState() {
    super.initState();

    _tabController = TabController(length: 3, vsync: this);

    _loadMyPosts();
    _loadProfileData();
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.user.id != widget.user.id) {
      _loadMyPosts();
      _loadProfileData();
      return;
    }

    if (oldWidget.refreshVersion != widget.refreshVersion) {
      _refreshProfile();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _openConnections(UserConnectionsType type) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UserConnectionsScreen(
          userId: widget.user.id,
          currentUserId: widget.user.id,
          authRepository: widget.authRepository,
          type: type,
        ),
      ),
    );
  }

  Future<String> _requireAccessToken() async {
    final token = await widget.authRepository.readAccessToken();

    if (token == null || token.isEmpty) {
      throw Exception('نشست کاربری معتبر نیست. لطفاً دوباره وارد شوید.');
    }

    return token;
  }

  int _readCount(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  Future<void> _refreshProfile() async {
    await Future.wait([
      _loadMyPosts(),
      _loadProfileData(),
    ]);
  }

  Future<void> _loadProfileData() async {
    if (!mounted) return;

    setState(() {
      _isLoadingProfileData = true;
      _profileDataError = null;
    });

    try {
      final token = await _requireAccessToken();

      final results = await Future.wait([
        _profileRepository.getUserProfile(
          userId: widget.user.id,
          token: token,
        ),
        _profileRepository.getMyMemorialProfiles(token: token),
      ]);

      final response = results[0] as Map<String, dynamic>;
      final memorialProfiles = results[1] as List<Map<String, dynamic>>;

      if (response['status'] == 'blocked') {
        throw Exception('دسترسی به اطلاعات این حساب امکان‌پذیر نیست.');
      }

      if (response['status'] != 'found') {
        throw const FormatException(
          'اطلاعات پروفایل در پاسخ سرور معتبر نیست.',
        );
      }

      final profileData = response['profile'];

      if (profileData is! Map) {
        throw const FormatException(
          'ساختار اطلاعات پروفایل معتبر نیست.',
        );
      }

      final profile = Map<String, dynamic>.from(profileData);
      final statsData = profile['stats'];

      final stats = statsData is Map
          ? Map<String, dynamic>.from(statsData)
          : profile;

      final parsedMemorialProfiles = memorialProfiles
          .map(MemorialProfile.fromJson)
          .toList(growable: false);

      if (!mounted) return;

      setState(() {
        _followersCount = _readCount(stats['followers_count']);
        _followingCount = _readCount(stats['following_count']);
        _postsCount = _readCount(stats['posts_count']);

        _memorialProfiles = parsedMemorialProfiles;

        _memorialProfilesCount = stats['memorial_profiles_count'] == null
            ? parsedMemorialProfiles.length
            : _readCount(stats['memorial_profiles_count']);

        _isLoadingProfileData = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _profileDataError = error.toString();
        _isLoadingProfileData = false;
      });
    }
  }

  Future<void> _loadMyPosts() async {
    if (!mounted) return;

    final generation = ++_postsRequestGeneration;

    setState(() {
      _isLoadingPosts = true;
      _isLoadingMorePosts = false;
      _hasMorePosts = false;
      _postsError = null;
      _loadMoreError = null;
      _nextCursor = null;
      _posts = [];
    });

    try {
      final token = await _requireAccessToken();

      final page = await _postsRepository.getOwnPosts(
        token: token,
        limit: 20,
      );

      if (!mounted || generation != _postsRequestGeneration) return;

      setState(() {
        _posts = page.posts;
        _hasMorePosts = page.hasMore;
        _nextCursor = page.nextCursor;
        _isLoadingPosts = false;
      });
    } catch (error) {
      if (!mounted || generation != _postsRequestGeneration) return;

      setState(() {
        _postsError = error.toString();
        _isLoadingPosts = false;
      });
    }
  }

  Future<void> _loadMorePosts() async {
    if (!mounted ||
        _isLoadingPosts ||
        _isLoadingMorePosts ||
        !_hasMorePosts ||
        _nextCursor == null) {
      return;
    }

    final generation = _postsRequestGeneration;
    final requestedCursor = _nextCursor!;

    setState(() {
      _isLoadingMorePosts = true;
      _loadMoreError = null;
    });

    try {
      final token = await _requireAccessToken();

      final page = await _postsRepository.getOwnPosts(
        token: token,
        limit: 20,
        cursor: requestedCursor,
      );

      if (!mounted || generation != _postsRequestGeneration) return;

      if (page.hasMore && page.nextCursor == requestedCursor) {
        throw const FormatException(
          'نشانگر صفحه بعد تغییر نکرده است.',
        );
      }

      setState(() {
        final existingIds = _posts.map((post) => post.id).toSet();
        final newPosts = page.posts.where(
          (post) => existingIds.add(post.id),
        );

        _posts = [..._posts, ...newPosts];
        _hasMorePosts = page.hasMore;
        _nextCursor = page.nextCursor;
        _isLoadingMorePosts = false;
      });
    } catch (error) {
      if (!mounted || generation != _postsRequestGeneration) return;

      setState(() {
        _loadMoreError = error.toString();
        _isLoadingMorePosts = false;
      });
    }
  }

  Future<void> _openMemorialProfile(MemorialProfile profile) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MemorialProfileDetailScreen(
          profileId: profile.id,
          currentUserId: widget.user.id,
          authRepository: widget.authRepository,
        ),
      ),
    );

    if (!mounted) return;

    await _loadProfileData();
  }

  Widget _buildProfileHeader(BuildContext context) {
    final bio = widget.user.bio?.trim();

    return ProfileHeader(
      displayName: widget.user.displayName,
      username: widget.user.username,
      isPrivate: widget.user.isPrivate,
      bio: bio,
      emptyBioMessage: 'هنوز بیوگرافی‌ای برای پروفایل نوشته نشده است.',
      stats: ProfileStats(
        postsCount: _postsCount,
        followersCount: _followersCount,
        followingCount: _followingCount,
        memorialProfilesCount: _memorialProfilesCount,
        isLoading: _isLoadingProfileData,
        error: _profileDataError,
        onRetry: _loadProfileData,
        onFollowersTap: () {
          _openConnections(UserConnectionsType.followers);
        },
        onFollowingTap: () {
          _openConnections(UserConnectionsType.following);
        },
      ),
    );
  }

  Widget _buildPostsTab(BuildContext context) {
    if (_isLoadingPosts) {
      return ListView(
        key: PageStorageKey<String>('my-profile-posts-loading'),
        physics: AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 300,
            child: Center(
              child: CircularProgressIndicator(),
            ),
          ),
        ],
      );
    }

    if (_postsError != null) {
      return ListView(
        key: const PageStorageKey<String>('my-profile-posts-error'),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 300,
            child: _buildMessageState(
              context,
              icon: Icons.cloud_off_outlined,
              title: 'دریافت پست‌ها ناموفق بود',
              message: _postsError!,
              action: TextButton.icon(
                onPressed: _loadMyPosts,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('تلاش مجدد'),
              ),
            ),
          ),
        ],
      );
    }

    if (_posts.isEmpty) {
      return ListView(
        key: const PageStorageKey<String>('my-profile-posts-empty'),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 300,
            child: _buildMessageState(
              context,
              icon: Icons.post_add_rounded,
              title: 'هنوز پستی منتشر نکرده‌اید',
              message: widget.user.isPrivate
                  ? 'پست‌هایی که در حساب خصوصی خود منتشر می‌کنید، در این بخش نمایش داده می‌شوند.'
                  : 'پست‌های شما پس از انتشار در این بخش نمایش داده می‌شوند.',
            ),
          ),
        ],
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis == Axis.vertical &&
            notification.metrics.extentAfter < 400 &&
            !_isLoadingPosts &&
            !_isLoadingMorePosts &&
            _hasMorePosts) {
          _loadMorePosts();
        }

        return false;
      },
      child: ListView.builder(
        key: const PageStorageKey<String>('my-profile-posts'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: _posts.length +
            (_hasMorePosts || _loadMoreError != null ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == _posts.length) {
            return _buildLoadMoreFooter(context);
          }

          final post = _posts[index];

          return PostCard(
            key: ValueKey(post.id),
            post: post,
            authRepository: widget.authRepository,
          );
        },
      ),
    );
  }

  Widget _buildMemorialProfilesTab(BuildContext context) {
    if (_isLoadingProfileData) {
      return ListView(
        key: PageStorageKey<String>('my-profile-memorials-loading'),
        physics: AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 300,
            child: Center(
              child: CircularProgressIndicator(),
            ),
          ),
        ],
      );
    }

    if (_profileDataError != null) {
      return ListView(
        key: const PageStorageKey<String>('my-profile-memorials-error'),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 300,
            child: _buildMessageState(
              context,
              icon: Icons.cloud_off_outlined,
              title: 'دریافت اطلاعات ناموفق بود',
              message: _profileDataError!,
              action: TextButton(
                onPressed: _loadProfileData,
                child: const Text('تلاش دوباره'),
              ),
            ),
          ),
        ],
      );
    }

    if (_memorialProfiles.isEmpty) {
      return ListView(
        key: const PageStorageKey<String>('my-profile-memorials-empty'),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 300,
            child: _buildMessageState(
              context,
              icon: Icons.favorite_border_rounded,
              title: 'هنوز پروفایل یادبودی ندارید',
              message:
                  'پروفایل عزیزان آسمانی که ساخته‌اید یا دنبال می‌کنید، اینجا نمایش داده می‌شود.',
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      key: const PageStorageKey<String>('my-profile-memorials'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: _memorialProfiles.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final profile = _memorialProfiles[index];

        return MemorialProfileCard(
          key: ValueKey(profile.id),
          profile: profile,
          viewerName: 'من',
          onTap: () => _openMemorialProfile(profile),
        );
      },
    );
  }

  Widget _buildLoadMoreFooter(BuildContext context) {
    if (_isLoadingMorePosts) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_loadMoreError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            Text(
              'دریافت ادامه پست‌ها ناموفق بود.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            TextButton.icon(
              onPressed: _loadMorePosts,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('تلاش مجدد'),
            ),
          ],
        ),
      );
    }

    return const SizedBox(height: 20);
  }

  Widget _buildUnavailableTab(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String message,
  }) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(
          height: 300,
          child: _buildMessageState(
            context,
            icon: icon,
            title: title,
            message: message,
          ),
        ),
      ],
    );
  }

  Widget _buildMessageState(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String message,
    Widget? action,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: colors.primary),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.8,
                color: colors.onSurfaceVariant,
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: 12),
              action,
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ProfileTabs(
        header: _buildProfileHeader(context),
        controller: _tabController,
        onRefresh: _refreshProfile,
        tabs: const [
          Tab(text: 'پست‌ها'),
          Tab(text: 'عزیزان من'),
          Tab(text: 'رویدادهای من'),
        ],
        children: [
          _buildPostsTab(context),
          _buildMemorialProfilesTab(context),
          _buildUnavailableTab(
            context,
            icon: Icons.event_note_rounded,
            title: 'رویدادهای من',
            message:
                'رویدادهای متعلق به حساب شما در این بخش نمایش داده می‌شوند.',
          ),
        ],
      ),
    );
  }
}
