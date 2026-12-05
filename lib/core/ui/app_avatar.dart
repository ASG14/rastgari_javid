import 'package:flutter/material.dart';

/// آواتار یکدست کاربر. اگر تصویر نباشد، حرف اول نام نمایشی نشان داده می‌شود.
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    required this.displayName,
    this.avatarUrl,
    this.radius = 22,
  });

  final String displayName;
  final String? avatarUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final hasAvatar = avatarUrl != null && avatarUrl!.isNotEmpty;
    final trimmedName = displayName.trim();
    final initial = trimmedName.isNotEmpty ? trimmedName[0] : '؟';

    return CircleAvatar(
      radius: radius,
      backgroundColor: colors.primaryContainer,
      backgroundImage: hasAvatar ? NetworkImage(avatarUrl!) : null,
      child: hasAvatar
          ? null
          : Text(
              initial,
              style: TextStyle(
                color: colors.onPrimaryContainer,
                fontWeight: FontWeight.w800,
                fontSize: radius * 0.8,
              ),
            ),
    );
  }
}
