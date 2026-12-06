import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

class UserConnectionCard extends StatelessWidget {
  const UserConnectionCard({
    super.key,
    required this.user,
    required this.onTap,
  });

  final Map<String, dynamic> user;
  final VoidCallback onTap;

  String get _displayName {
    final value = user['display_name']?.toString().trim();
    return value == null || value.isEmpty ? 'کاربر' : value;
  }

  String get _username => user['username']?.toString() ?? '';

  Map<String, dynamic> get _relationship {
    final value = user['relationship'];
    return value is Map
        ? Map<String, dynamic>.from(value)
        : <String, dynamic>{};
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final isFollowing = _relationship['is_following'] == true;
    final isFollowedBy = _relationship['is_followed_by'] == true;

    return Material(
      color: colors.surface,
      borderRadius: AppRadius.r4All,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.r4All,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s5,
            vertical: AppSpacing.s4,
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 25,
                backgroundColor: colors.primaryContainer,
                foregroundColor: colors.onPrimaryContainer,
                child: const Icon(Icons.person_rounded, size: 28),
              ),
              const SizedBox(width: AppSpacing.s4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s2),
                    Text(
                      '@$_username',
                      textDirection: TextDirection.ltr,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (isFollowing || isFollowedBy) ...[
                      const SizedBox(height: AppSpacing.s3),
                      Wrap(
                        spacing: 6,
                        children: [
                          if (isFollowing)
                            _RelationLabel(
                              text: 'دنبال می‌کنید',
                              color: colors.primary,
                            ),
                          if (isFollowedBy)
                            _RelationLabel(
                              text: 'دنبال‌کننده شما',
                              color: colors.secondary,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s3),
              Icon(Icons.chevron_left_rounded, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _RelationLabel extends StatelessWidget {
  const _RelationLabel({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: color, fontWeight: FontWeight.w600),
    );
  }
}
