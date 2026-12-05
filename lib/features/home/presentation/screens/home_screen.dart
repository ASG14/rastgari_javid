import 'package:flutter/material.dart';

import '../../../auth/data/auth_repository.dart';
import '../../../auth/models/auth_user.dart';
import '../../../posts/models/post_feed_scope.dart';
import '../../../posts/presentation/screens/post_feed_screen.dart';

/// صفحه‌ی «تجربیات»: تب‌های فیلتر فید در بالا و فید پست‌ها در ادامه.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.user,
    required this.authRepository,
    this.feedRefreshVersion = 0,
  });

  final AuthUser user;
  final AuthRepository authRepository;
  final int feedRefreshVersion;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'تجربیات دوستان شما'),
              Tab(text: 'تجربیات عموم کاربران'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                PostFeedScreen(
                  key: ValueKey('following-$feedRefreshVersion'),
                  user: user,
                  authRepository: authRepository,
                  scope: PostFeedScope.following,
                ),
                PostFeedScreen(
                  key: ValueKey('all-$feedRefreshVersion'),
                  user: user,
                  authRepository: authRepository,
                  scope: PostFeedScope.all,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
