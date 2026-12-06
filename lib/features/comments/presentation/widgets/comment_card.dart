import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

import '../../models/comment.dart';

class CommentCard extends StatelessWidget {
  const CommentCard({
    super.key,
    required this.comment,
    required this.timeLabel,
    required this.onReply,
    this.replyToName,
    this.isReplying = false,
    this.isHighlighted = false,
    this.onAuthorTap,
  });

  final Comment comment;
  final String timeLabel;
  final VoidCallback onReply;
  final String? replyToName;
  final bool isReplying;

  /// وقتی دیدگاه از اعلان انتخاب شده باشد، برای چند لحظه برجسته می‌شود.
  final bool isHighlighted;

  /// در صورت مقداردهی، نام و یوزرنیم نویسنده دیدگاه قابل کلیک می‌شوند.
  final VoidCallback? onAuthorTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final author = comment.author;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.s5),
      decoration: BoxDecoration(
        color: isHighlighted
            ? colors.primaryContainer.withValues(alpha: 0.6)
            : isReplying
            ? colors.primaryContainer.withValues(alpha: 0.25)
            : colors.surface,
        borderRadius: AppRadius.r5All,
        border: Border.all(
          color: isHighlighted || isReplying
              ? colors.primary.withValues(alpha: 0.6)
              : colors.outlineVariant.withValues(alpha: 0.6),
          width: isHighlighted ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: colors.primaryContainer,
                child: Text(
                  author.displayName.isNotEmpty ? author.displayName[0] : '؟',
                  style: AppTypography.t8.copyWith(
                    color: colors.onPrimaryContainer,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s4),
              Expanded(
                child: InkWell(
                  onTap: onAuthorTap,
                  borderRadius: AppRadius.r3All,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        author.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s2),
                      Text(
                        '@${author.username}',
                        textDirection: TextDirection.ltr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s2),
                      Text(
                        timeLabel,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s4),
          if (replyToName != null) ...[
            Text(
              'در پاسخ به $replyToName',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.s2),
          ],
          Text(
            comment.content,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.9),
          ),
          const SizedBox(height: AppSpacing.s2),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: onReply,
              icon: Icon(
                isReplying ? Icons.edit_note_rounded : Icons.reply_rounded,
                size: 18,
              ),
              label: Text(isReplying ? 'در حال پاسخ' : 'پاسخ'),
            ),
          ),
        ],
      ),
    );
  }
}
