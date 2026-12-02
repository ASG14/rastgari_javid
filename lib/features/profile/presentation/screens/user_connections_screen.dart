import 'package:flutter/material.dart';

import '../../../auth/data/auth_repository.dart';
import '../../data/user_profile_repository.dart';
import '../widgets/user_connection_card.dart';
import 'user_profile_screen.dart';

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

  final List<Map<String, dynamic>> _users = [];

  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = false;

  String? _error;
  int _offset = 0;

  bool get _isFollowers => widget.type == UserConnectionsType.followers;

  String get _pageTitle =>
      widget.title ?? (_isFollowers ? 'دنبال‌کنندگان' : 'دنبال‌شوندگان');

  @override
  void initState() {
    super.initState();

    _scrollController.addListener(_handleScroll);
    _loadConnections();
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();

    super.dispose();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients ||
        _isLoading ||
        _isLoadingMore ||
        !_hasMore) {
      return;
    }

    if (_scrollController.position.extentAfter < 350) {
      _loadMore();
    }
  }

  Future<String> _readToken() async {
    final token = await widget.authRepository.readAccessToken();

    if (token == null || token.isEmpty) {
      throw Exception('نشست کاربری معتبر نیست. دوباره وارد شوید.');
    }

    return token;
  }

  Future<void> _loadConnections() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
      _offset = 0;
      _users.clear();
    });

    try {
      final token = await _readToken();

      final response = _isFollowers
          ? await _repository.getFollowers(
              userId: widget.userId,
              token: token,
              limit: _pageSize,
              offset: 0,
            )
          : await _repository.getFollowing(
              userId: widget.userId,
              token: token,
              limit: _pageSize,
              offset: 0,
            );

      final items = response['items'];
      final pagination = response['pagination'];

      if (items is! List || pagination is! Map) {
        throw const FormatException('ساختار فهرست کاربران معتبر نیست.');
      }

      final parsedUsers = items
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      if (!mounted) return;

      setState(() {
        _users.addAll(parsedUsers);
        _offset = parsedUsers.length;
        _hasMore = pagination['has_more'] == true;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || _isLoading || !_hasMore) return;

    setState(() {
      _isLoadingMore = true;
      _error = null;
    });

    try {
      final token = await _readToken();

      final response = _isFollowers
          ? await _repository.getFollowers(
              userId: widget.userId,
              token: token,
              limit: _pageSize,
              offset: _offset,
            )
          : await _repository.getFollowing(
              userId: widget.userId,
              token: token,
              limit: _pageSize,
              offset: _offset,
            );

      final items = response['items'];
      final pagination = response['pagination'];

      if (items is! List || pagination is! Map) {
        throw const FormatException('ساختار صفحه بعد معتبر نیست.');
      }

      final newUsers = items
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      if (!mounted) return;

      setState(() {
        final existingIds = _users
            .map((user) => user['id']?.toString())
            .toSet();

        _users.addAll(
          newUsers.where((user) => existingIds.add(user['id']?.toString())),
        );

        _offset += newUsers.length;
        _hasMore = pagination['has_more'] == true;
        _isLoadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
        _isLoadingMore = false;
      });
    }
  }

  void _openUserProfile(Map<String, dynamic> user) {
    final userId = int.tryParse(user['id']?.toString() ?? '');

    if (userId == null || userId < 1) return;

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UserProfileScreen(
          userId: userId,
          currentUserId: widget.currentUserId,
          authRepository: widget.authRepository,
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final message = _isFollowers
        ? 'هنوز کسی این کاربر را دنبال نمی‌کند.'
        : 'این کاربر هنوز کسی را دنبال نمی‌کند.';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.people_outline_rounded,
              size: 48,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 44),
            const SizedBox(height: 12),
            const Text(
              'دریافت فهرست کاربران ناموفق بود.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _error ?? '',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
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
                  padding: const EdgeInsets.all(16),
                  itemCount:
                      _users.length +
                      (_isLoadingMore || _hasMore || _error != null ? 1 : 0),
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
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
                        padding: EdgeInsets.all(16),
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
