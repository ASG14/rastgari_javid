import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.displayName,
    required this.username,
    required this.isPrivate,
    required this.stats,
    this.bio,
    this.action,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.s6,
      AppSpacing.s6,
      AppSpacing.s6,
      0,
    ),
    this.emptyBioMessage,
  });

  final String displayName;
  final String username;
  final String? bio;
  final bool isPrivate;
  final Widget stats;
  final Widget? action;
  final EdgeInsetsGeometry padding;
  final String? emptyBioMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final normalizedBio = bio?.trim() ?? '';
    final hasBio = normalizedBio.isNotEmpty;
    final normalizedEmptyMessage = emptyBioMessage?.trim() ?? '';

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 39,
                backgroundColor: colors.primaryContainer,
                foregroundColor: colors.onPrimaryContainer,
                child: const Icon(Icons.person_rounded, size: 42),
              ),
              const SizedBox(width: AppSpacing.s5),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s2),
                    Text(
                      '@$username',
                      textDirection: TextDirection.ltr,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s3),
                    _PrivacyLabel(isPrivate: isPrivate),
                  ],
                ),
              ),
            ],
          ),

          if (hasBio || normalizedEmptyMessage.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.s6),
            Text(
              hasBio ? normalizedBio : normalizedEmptyMessage,
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.9,
                color: hasBio ? colors.onSurface : colors.onSurfaceVariant,
              ),
            ),
          ],

          const SizedBox(height: AppSpacing.s7),

          stats,

          if (action != null) ...[
            const SizedBox(height: AppSpacing.s7),
            action!,
          ],

          const SizedBox(height: AppSpacing.s6),

          Divider(
            height: 1,
            color: colors.outlineVariant.withValues(alpha: 0.7),
          ),
        ],
      ),
    );
  }
}

class _PrivacyLabel extends StatelessWidget {
  const _PrivacyLabel({required this.isPrivate});

  final bool isPrivate;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s4,
        vertical: AppSpacing.s3,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: AppRadius.r5All,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPrivate ? Icons.lock_outline_rounded : Icons.public_rounded,
            size: 15,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.s2),
          Text(
            isPrivate ? 'حساب خصوصی' : 'حساب عمومی',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
