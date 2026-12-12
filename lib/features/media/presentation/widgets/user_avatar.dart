
import 'package:flutter/material.dart';

import '../../utils/media_asset_url.dart';

/// Displays a user's profile image using its media asset ID.
///
/// If the asset ID is missing or the image cannot be loaded, a fallback
/// containing the user's initial (or a supplied icon) is displayed.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.mediaAssetId,
    required this.displayName,
    this.radius = 22,
    this.fallbackIcon,
    this.border,
    this.backgroundColor,
    this.foregroundColor,
  });

  final int? mediaAssetId;
  final String displayName;
  final double radius;
  final IconData? fallbackIcon;
  final BoxBorder? border;
  final Color? backgroundColor;
  final Color? foregroundColor;

  Widget _buildFallback(
    BuildContext context, {
    required bool showLoading,
  }) {
    final colors = Theme.of(context).colorScheme;
    final background = backgroundColor ?? colors.primaryContainer;
    final foreground = foregroundColor ?? colors.onPrimaryContainer;

    if (showLoading) {
      return ColoredBox(
        color: background,
        child: Center(
          child: SizedBox(
            width: radius * 0.7,
            height: radius * 0.7,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: foreground,
            ),
          ),
        ),
      );
    }

    final normalizedName = displayName.trim();

    if (fallbackIcon != null) {
      return ColoredBox(
        color: background,
        child: Center(
          child: Icon(
            fallbackIcon,
            size: radius,
            color: foreground,
          ),
        ),
      );
    }

    if (normalizedName.isEmpty) {
      return ColoredBox(
        color: background,
        child: Center(
          child: Icon(
            Icons.person_rounded,
            size: radius,
            color: foreground,
          ),
        ),
      );
    }

    return ColoredBox(
      color: background,
      child: Center(
        child: Text(
          normalizedName.substring(0, 1),
          style: TextStyle(
            fontSize: radius * 0.85,
            fontWeight: FontWeight.w800,
            color: foreground,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final imageUrl = MediaAssetUrl.thumbnail(mediaAssetId);
    final diameter = radius * 2;

    final avatar = imageUrl == null
        ? _buildFallback(context, showLoading: false)
        : Image.network(
            imageUrl,
            width: diameter,
            height: diameter,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) {
              return _buildFallback(context, showLoading: false);
            },
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;

              return _buildFallback(context, showLoading: true);
            },
          );

    return Container(
      padding: EdgeInsets.all(border == null ? 0 : 1.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: border,
      ),
      child: ClipOval(
        child: SizedBox(
          width: diameter,
          height: diameter,
          child: avatar,
        ),
      ),
    );
  }
}
