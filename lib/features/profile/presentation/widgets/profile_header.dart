import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';
import '../../../media/utils/media_asset_url.dart';

class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.displayName,
    required this.username,
    required this.isPrivate,
    required this.stats,
    this.avatarMediaAssetId,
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
  final int? avatarMediaAssetId;
  final Widget stats;
  final Widget? action;
  final EdgeInsetsGeometry padding;
  final String? emptyBioMessage;

  Widget _buildAvatar(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final imageUrl = MediaAssetUrl.thumbnail(avatarMediaAssetId);

    return CircleAvatar(
      radius: 39,
      backgroundColor: colors.primaryContainer,
      foregroundColor: colors.onPrimaryContainer,
      child: ClipOval(
        child: SizedBox(
          width: 78,
          height: 78,
          child: imageUrl == null
              ? const _AvatarFallback()
              : Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  width: 78,
                  height: 78,
                  errorBuilder: (context, error, stackTrace) {
                    return const _AvatarFallback();
                  },
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;

                    return const _AvatarFallback(showLoading: true);
                  },
                ),
        ),
      ),
    );
  }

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
              _buildAvatar(context),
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

class _AvatarFallback extends StatelessWidget {
  const _AvatarFallback({this.showLoading = false});

  final bool showLoading;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return ColoredBox(
      color: colors.primaryContainer,
      child: Center(
        child: showLoading
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.onPrimaryContainer,
                ),
              )
            : Icon(
                Icons.person_rounded,
                size: 42,
                color: colors.onPrimaryContainer,
              ),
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
