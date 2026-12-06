import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

import '../../../auth/data/auth_repository.dart';
import '../../data/user_profile_repository.dart';
import '../widgets/user_connection_card.dart';
import '../../../../app/navigation/app_navigation.dart';
import '../../../../core/network/access_token.dart';
import '../../../../core/state/paginated_controller.dart';

enum UserConnectionsType { followers, following }

class UserConnectionsScreen extends StatefulWidget {
  const UserConnectionsScreen({
    super.key,
    required this.userId,
    required this.currentUserId,
    required this.authRepository,
    required this.type,
    this.title,
  });

  final int userId;
  final int currentUserId;
  final AuthRepository authRepository;
  final UserConnectionsType type;
  final String? title;

  @override
  State<UserConnectionsScreen> createState() => _UserConnectionsScreenState();
}

class _UserConnectionsScreenState extends State<UserConnectionsScreen> {
  static const int _pageSize = 20;

  final UserProfileRepository _repository = UserProfileRepository();
  final ScrollController _scrollController = ScrollController();

  late final PaginatedController<Map<String, dynamic>> _connections =
      PaginatedController<Map<String, dynamic>>(
        fetchPage: _fetchPage,
        idOf: (user) => user['id']?.toString(),
      );

  List<Map<String, dynamic>> get _users => _connections.items;
  bool get _isLoading => _connections.isLoading;
  bool get _isLoadingMore => _connections.isLoadingMore;
  bool get _hasMore => _connections.hasMore;
  String? get _error => _connections.error ?? _connections.loadMoreError;

  bool get _isFollowers => widget.type == UserConnectionsType.followers;

  String get _pageTitle =>
      widget.title ?? (_isFollowers ? 'دنبال‌کنندگان' : 'دنبال‌شوندگان');

  @override
  void initState() {
    super.initState();

    _scrollController.addListener(_handleScroll);
    _connections.addListener(_scheduleLoadMoreIfNeeded);
    _connections.refresh();
  }

  @override
  void dispose() {
    _connections.removeListener(_scheduleLoadMoreIfNeeded);
    _connections.dispose();
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();

    super.dispose();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;

    if (_scrollController.position.extentAfter < 350) {
      unawaited(_connections.loadMore());
    }
  }

  void _scheduleLoadMoreIfNeeded() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _handleScroll();
    });
  }

  Future<PageResult<Map<String, dynamic>>> _fetchPage(String? cursor) async {
    final token = await requireAccessToken(
      widget.authRepository.readAccessToken,
      message: 'نشست کاربری معتبر نیست. دوباره وارد شوید.',
    );

    final offset = int.tryParse(cursor ?? '') ?? 0;

    final response = _isFollowers
        ? await _repository.getFollowers(
            userId: widget.userId,
            token: token,
            limit: _pageSize,
            offset: offset,
          )
        : await _repository.getFollowing(
            userId: widget.userId,
            token: token,
            limit: _pageSize,
            offset: offset,
          );

    final items = response['items'];
    final pagination = response['pagination'];

    if (items is! List || pagination is! Map) {
      throw const FormatException('ساختار فهرست کاربران معتبر نیست.');
    }

    final users = items
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();

    return PageResult<Map<String, dynamic>>(
      items: users,
      hasMore: pagination['has_more'] == true,
      nextCursor: (offset + users.length).toString(),
    );
  }

  Future<void> _loadConnections() => _connections.refresh();

  Future<void> _loadMore() => _connections.loadMore();

  void _openUserProfile(Map<String, dynamic> user) {
    final userId = int.tryParse(user['id']?.toString() ?? '');

    if (userId == null || userId < 1) return;

    AppNavigation.openUserProfile(
      context: context,
      targetUserId: userId,
      currentUserId: widget.currentUserId,
      authRepository: widget.authRepository,
    );
  }

  Widget _buildEmptyState() {
    final message = _isFollowers
        ? 'هنوز کسی این کاربر را دنبال نمی‌کند.'
        : 'این کاربر هنوز کسی را دنبال نمی‌کند.';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.people_outline_rounded,
              size: 48,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.s4),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 44),
            const SizedBox(height: AppSpacing.s4),
            const Text(
              'دریافت فهرست کاربران ناموفق بود.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.s3),
            Text(
              _error ?? '',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.s4),
            FilledButton.icon(
              onPressed: _loadConnections,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('تلاش مجدد'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _connections,
      builder: (context, _) => _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(_pageTitle)),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null && _users.isEmpty
            ? _buildErrorState()
            : _users.isEmpty
            ? _buildEmptyState()
            : RefreshIndicator(
                onRefresh: _loadConnections,
                child: ListView.separated(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(AppSpacing.s5),
                  itemCount:
                      _users.length +
                      (_isLoadingMore || _hasMore || _error != null ? 1 : 0),
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.s4),
                  itemBuilder: (context, index) {
                    if (index == _users.length) {
                      if (_error != null) {
                        return Center(
                          child: TextButton.icon(
                            onPressed: _loadMore,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text(
                              'تلاش مجدد برای دریافت ادامه فهرست',
                            ),
                          ),
                        );
                      }

                      return const Padding(
                        padding: EdgeInsets.all(AppSpacing.s5),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }

                    final user = _users[index];

                    return UserConnectionCard(
                      key: ValueKey(user['id']),
                      user: user,
                      onTap: () => _openUserProfile(user),
                    );
                  },
                ),
              ),
      ),
    );
  }
}
