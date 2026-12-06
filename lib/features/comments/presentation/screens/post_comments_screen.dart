import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

import '../../../../app/navigation/app_navigation.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../posts/models/post.dart';
import '../../../posts/models/post_author.dart';
import '../../../../core/ui/app_date_format.dart';
import '../../../../core/ui/app_snackbar.dart';
import '../../../../core/ui/readable_error.dart';
import '../../data/comments_repository.dart';
import '../../models/comment.dart';
import '../widgets/comment_card.dart';

class PostCommentsScreen extends StatefulWidget {
  const PostCommentsScreen({
    super.key,
    required this.post,
    required this.authRepository,
    this.highlightCommentId,
  });

  final Post post;
  final AuthRepository authRepository;

  /// اگر مقدار داشته باشد، صفحه به همان دیدگاه اسکرول و آن را برجسته می‌کند.
  final int? highlightCommentId;

  @override
  State<PostCommentsScreen> createState() => _PostCommentsScreenState();
}

class _PostCommentsScreenState extends State<PostCommentsScreen> {
  final CommentsRepository _repository = CommentsRepository();
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _itemKeys = {};

  Timer? _highlightTimer;
  String? _highlightedCommentId;

  /// ارتفاع تقریبی هر دیدگاه؛ فقط برای رسیدن سریع به محدوده‌ی هدف استفاده می‌شود.
  static const double _estimatedItemExtent = 170;

  List<Comment> _comments = [];
  Comment? _replyingTo;

  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _hasCreatedComment = false;

  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _scrollController.dispose();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadComments() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final token = await widget.authRepository.readAccessToken();

      if (token == null || token.isEmpty) {
        throw Exception('برای مشاهده گفتگوها باید وارد حساب کاربری شوید.');
      }

      final comments = await _repository.getPostComments(
        postId: widget.post.id,
        token: token,
      );

      if (!mounted) return;

      setState(() {
        _comments = comments;
        _isLoading = false;
      });

      _focusHighlightedComment();
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _errorMessage = _readableError(error);
      });
    }
  }

  Future<void> _submitComment() async {
    final content = _controller.text.trim();

    if (_isSubmitting || content.isEmpty) return;

    if (content.length > 5000) {
      _showMessage('متن دیدگاه نمی‌تواند بیشتر از ۵۰۰۰ کاراکتر باشد.');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final token = await widget.authRepository.readAccessToken();

      if (token == null || token.isEmpty) {
        throw Exception('برای ثبت دیدگاه باید وارد حساب کاربری شوید.');
      }

      final parentComment = _replyingTo;

      final createdComment = await _repository.createComment(
        postId: widget.post.id,
        content: content,
        token: token,
        parentCommentId: parentComment?.id,
      );

      if (!mounted) return;

      setState(() {
        _insertCommentInOrder(createdComment);
        _hasCreatedComment = true;
        _isSubmitting = false;
        _replyingTo = null;
        _controller.clear();
      });

      _focusNode.unfocus();
      _showMessage(
        parentComment == null ? 'دیدگاه شما ثبت شد.' : 'پاسخ شما ثبت شد.',
      );
    } catch (error) {
      if (!mounted) return;

      setState(() => _isSubmitting = false);
      _showMessage(_readableError(error));
    }
  }

  void _insertCommentInOrder(Comment comment) {
    if (!comment.isReply) {
      _comments = [..._comments, comment];
      return;
    }

    final parentId = comment.parentCommentId;
    if (parentId == null) {
      _comments = [..._comments, comment];
      return;
    }

    var insertIndex = _comments.indexWhere((item) => item.id == parentId);

    if (insertIndex == -1) {
      _comments = [..._comments, comment];
      return;
    }

    insertIndex++;

    while (insertIndex < _comments.length &&
        _comments[insertIndex].parentCommentId == parentId) {
      insertIndex++;
    }

    final updatedComments = [..._comments];
    updatedComments.insert(insertIndex, comment);
    _comments = updatedComments;
  }

  GlobalKey _keyFor(String commentId) {
    return _itemKeys.putIfAbsent(commentId, GlobalKey.new);
  }

  void _focusHighlightedComment() {
    final targetId = widget.highlightCommentId?.toString();

    if (targetId == null) return;

    final index = _comments.indexWhere((comment) => comment.id == targetId);

    if (index == -1) return;

    setState(() => _highlightedCommentId = targetId);

    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => _highlightedCommentId = null);
    });

    // ابتدا به نزدیکی دیدگاه می‌رویم تا ویجت آن ساخته شود، سپس دقیقاً به آن می‌رسیم.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;

      final estimatedOffset = index * _estimatedItemExtent;

      _scrollController.jumpTo(
        estimatedOffset.clamp(0.0, _scrollController.position.maxScrollExtent),
      );

      WidgetsBinding.instance.addPostFrameCallback((_) {
        final targetContext = _itemKeys[targetId]?.currentContext;

        if (targetContext == null) return;

        Scrollable.ensureVisible(
          targetContext,
          alignment: 0.2,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      });
    });
  }

  void _startReply(Comment comment) {
    final target = comment.isReply ? _findParentComment(comment) : comment;

    if (target == null) {
      _showMessage('دیدگاه اصلی برای پاسخ دادن پیدا نشد.');
      return;
    }

    setState(() => _replyingTo = target);
    _focusNode.requestFocus();
  }

  Comment? _findParentComment(Comment comment) {
    final parentId = comment.parentCommentId;

    if (parentId == null) return null;

    for (final item in _comments) {
      if (item.id == parentId) return item;
    }

    return null;
  }

  void _cancelReply() {
    setState(() => _replyingTo = null);
    _focusNode.unfocus();
  }

  void _openAuthorProfile(PostAuthor author) {
    final authorId = int.tryParse(author.id);

    if (authorId == null || authorId < 1) {
      _showMessage('شناسه نویسنده معتبر نیست.');
      return;
    }

    AppNavigation.openUserProfile(
      context: context,
      targetUserId: authorId,
      authRepository: widget.authRepository,
    );
  }

  String _readableError(Object error) => readableErrorMessage(error);

  void _showMessage(String message) {
    if (!mounted) return;

    AppSnackbar.show(context, message);
  }

  String _formatTime(DateTime date) => AppDateFormat.relative(date);

  void _handleBack() {
    Navigator.of(context).pop(_hasCreatedComment);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('گفتگوها'),
          leading: IconButton(
            onPressed: _handleBack,
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: 'بازگشت',
          ),
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(
                AppSpacing.s5,
                AppSpacing.s4,
                AppSpacing.s5,
                AppSpacing.s3,
              ),
              padding: const EdgeInsets.all(AppSpacing.s5),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: AppRadius.r4All,
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Text(
                widget.post.content,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.8),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.s5,
                AppSpacing.s2,
                AppSpacing.s5,
                AppSpacing.s3,
              ),
              child: Row(
                children: [
                  Text(
                    'دیدگاه‌ها',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s3,
                      vertical: AppSpacing.s2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: AppRadius.r5All,
                    ),
                    child: Text(
                      '${_comments.length}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: _isLoading ? null : _loadComments,
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: 'بارگذاری مجدد',
                  ),
                ],
              ),
            ),
            Expanded(child: _buildCommentsBody(context)),
            _buildComposer(context),
          ],
        ),
      ),
    );
  }

  Widget _buildCommentsBody(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 42),
              const SizedBox(height: AppSpacing.s4),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.s4),
              FilledButton.icon(
                onPressed: _loadComments,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('تلاش دوباره'),
              ),
            ],
          ),
        ),
      );
    }

    if (_comments.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.forum_outlined,
                size: 48,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(height: AppSpacing.s4),
              Text(
                'هنوز دیدگاهی ثبت نشده است.',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.s2),
              Text(
                'اولین دیدگاه را شما بنویسید.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final commentsById = {for (final comment in _comments) comment.id: comment};

    return ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s5,
        AppSpacing.s2,
        AppSpacing.s5,
        AppSpacing.s5,
      ),
      itemCount: _comments.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.s4),
      itemBuilder: (context, index) {
        final comment = _comments[index];
        final parent = comment.parentCommentId == null
            ? null
            : commentsById[comment.parentCommentId];

        return Padding(
          padding: EdgeInsetsDirectional.only(
            start: comment.isReply ? AppSpacing.s7 : 0,
          ),
          child: KeyedSubtree(
            key: _keyFor(comment.id),
            child: CommentCard(
              key: ValueKey(comment.id),
              comment: comment,
              timeLabel: _formatTime(comment.createdAt),
              onReply: () => _startReply(comment),
              replyToName: parent?.author.displayName,
              isReplying: _replyingTo?.id == comment.id,
              isHighlighted: _highlightedCommentId == comment.id,
              onAuthorTap: () => _openAuthorProfile(comment.author),
            ),
          ),
        );
      },
    );
  }

  Widget _buildComposer(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final replyingTo = _replyingTo;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s5,
          AppSpacing.s4,
          AppSpacing.s5,
          AppSpacing.s4,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(top: BorderSide(color: colors.outlineVariant)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (replyingTo != null) ...[
              Row(
                children: [
                  Icon(Icons.reply_rounded, size: 18, color: colors.primary),
                  const SizedBox(width: AppSpacing.s3),
                  Expanded(
                    child: Text(
                      'در پاسخ به ${replyingTo.author.displayName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _isSubmitting ? null : _cancelReply,
                    child: const Text('لغو'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s2),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    enabled: !_isSubmitting,
                    minLines: 1,
                    maxLines: 5,
                    maxLength: 5000,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: replyingTo == null
                          ? 'دیدگاه خود را بنویسید...'
                          : 'پاسخ خود را بنویسید...',
                      counterText: '',
                      filled: true,
                      fillColor: colors.surfaceContainerLow,
                      border: OutlineInputBorder(
                        borderRadius: AppRadius.r4All,
                        borderSide: BorderSide(color: colors.outlineVariant),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: AppRadius.r4All,
                        borderSide: BorderSide(color: colors.outlineVariant),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: AppRadius.r4All,
                        borderSide: BorderSide(
                          color: colors.primary,
                          width: 1.5,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.s5,
                        vertical: AppSpacing.s4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s3),
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s2),
                  child: IconButton.filled(
                    onPressed: _isSubmitting ? null : _submitComment,
                    tooltip: replyingTo == null ? 'ثبت دیدگاه' : 'ثبت پاسخ',
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: AppSpacing.s6,
                            height: AppSpacing.s6,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
