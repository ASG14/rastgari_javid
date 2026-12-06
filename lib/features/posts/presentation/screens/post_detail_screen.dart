import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

import '../../../../app/navigation/app_navigation.dart';
import '../../../auth/data/auth_repository.dart';
import '../../data/posts_repository.dart';
import '../../models/post.dart';
import '../widgets/post_card.dart';

/// نمایش یک پست مشخص، مثلاً از طریق اعلان.
class PostDetailScreen extends StatefulWidget {
  const PostDetailScreen({
    super.key,
    required this.postId,
    required this.authRepository,
  });

  final int postId;
  final AuthRepository authRepository;

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  final PostsRepository _repository = PostsRepository();

  Post? _post;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadPost();
  }

  Future<void> _loadPost() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final token = await widget.authRepository.readAccessToken();

      final post = await _repository.getPostById(
        postId: widget.postId,
        token: token,
      );

      if (!mounted) return;

      setState(() {
        _post = post;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = error.toString();
        _isLoading = false;
      });
    }
  }

  void _openAuthorProfile(Post post) {
    final authorId = int.tryParse(post.author.id);

    if (authorId == null || authorId < 1) return;

    AppNavigation.openUserProfile(
      context: context,
      targetUserId: authorId,
      authRepository: widget.authRepository,
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final post = _post;

    if (_errorMessage != null || post == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined, size: 44),
              const SizedBox(height: AppSpacing.s4),
              const Text(
                'دریافت نوشته ناموفق بود.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.s3),
              Text(
                _errorMessage ?? '',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.s4),
              FilledButton.icon(
                onPressed: _loadPost,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('تلاش مجدد'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s5,
        AppSpacing.s4,
        AppSpacing.s5,
        AppSpacing.s7,
      ),
      children: [
        PostCard(
          post: post,
          authRepository: widget.authRepository,
          onAuthorTap: () => _openAuthorProfile(post),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('نوشته')),
        body: _buildBody(context),
      ),
    );
  }
}
