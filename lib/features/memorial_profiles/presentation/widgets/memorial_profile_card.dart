import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';
import '../../../media/utils/media_asset_url.dart';
import '../../models/memorial_profile.dart';

class MemorialProfileCard extends StatelessWidget {
  const MemorialProfileCard({
    super.key,
    required this.profile,
    required this.onTap,
    this.creatorName,
    this.viewerName = 'من',
  });

  final MemorialProfile profile;
  final VoidCallback onTap;

  /// نام سازنده در پروفایل عمومی.
  /// در پروفایل شخصی مقدار «من» استفاده می‌شود.
  final String? creatorName;

  /// نام صاحب پروفایلی که کارت در آن نمایش داده می‌شود.
  final String viewerName;

  String _relationshipLabel(String? relationship) {
    return switch (relationship) {
      'mother' => 'مادر',
      'father' => 'پدر',
      'sister' => 'خواهر',
      'brother' => 'برادر',
      'child' => 'فرزند',
      'spouse' => 'همسر',
      'friend' => 'دوست',
      'other' => 'از نزدیکان',
      _ => 'از نزدیکان',
    };
  }

  String _buildRelationshipText() {
    final creatorRelationship = _relationshipLabel(profile.creatorRelationship);

    final creator = (creatorName?.trim().isNotEmpty ?? false)
        ? creatorName!.trim()
        : profile.creatorDisplayName ?? 'سازنده پروفایل';

    final creatorText = '$creatorRelationship $creator';

    if (profile.isCreator) {
      return creatorText.replaceFirst(creator, 'من');
    }

    final viewerRelationship = profile.relationship;

    if (viewerRelationship == null || viewerRelationship.isEmpty) {
      return creatorText;
    }

    final viewerText = '${_relationshipLabel(viewerRelationship)} $viewerName';

    return '$creatorText، $viewerText';
  }

  Widget _buildPhotoFallback(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return ColoredBox(
      color: colors.primaryContainer,
      child: Icon(
        Icons.favorite_rounded,
        color: colors.onPrimaryContainer,
        size: 30,
      ),
    );
  }

  Widget _buildProfilePhoto(BuildContext context) {
    final imageUrl = MediaAssetUrl.thumbnail(profile.photoMediaAssetId);

    if (imageUrl == null) {
      return _buildPhotoFallback(context);
    }

    return Image.network(
      imageUrl,
      width: 62,
      height: 62,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => _buildPhotoFallback(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      elevation: 0,
      color: colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.r5All,
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.65)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s5),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: AppRadius.r4All,
                child: SizedBox(
                  width: 62,
                  height: 62,
                  child: _buildProfilePhoto(context),
                ),
              ),
              const SizedBox(width: AppSpacing.s4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مرحوم ${profile.fullName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s3),
                    Text(
                      _buildRelationshipText(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.7,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s3),
                    Row(
                      children: [
                        Icon(
                          Icons.people_outline_rounded,
                          size: 15,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.s2),
                        Text(
                          '${profile.membersCount} همراه',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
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
