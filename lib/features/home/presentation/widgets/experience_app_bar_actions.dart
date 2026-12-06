import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

/// دکمه‌های گفتگو و اعلان در AppBar صفحه‌ی تجربیات.
class ExperienceAppBarActions extends StatelessWidget {
  const ExperienceAppBarActions({
    super.key,
    required this.unreadNotificationCount,
    required this.onNotificationsTap,
    required this.onMessagesTap,
  });

  final int unreadNotificationCount;
  final VoidCallback onNotificationsTap;
  final VoidCallback onMessagesTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'گفتگوها',
          onPressed: onMessagesTap,
          icon: const Icon(Icons.chat_bubble_outline_rounded),
        ),
        IconButton(
          tooltip: 'اعلان‌ها',
          onPressed: onNotificationsTap,
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              const Icon(Icons.notifications_none_rounded),
              if (unreadNotificationCount > 0)
                PositionedDirectional(
                  top: -5,
                  end: -7,
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 17,
                      minHeight: 17,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s2,
                      vertical: 1,
                    ),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.error,
                      borderRadius: AppRadius.r3All,
                      border: Border.all(color: colors.surface, width: 1.5),
                    ),
                    child: Text(
                      unreadNotificationCount > 99
                          ? '99+'
                          : '$unreadNotificationCount',
                      style: TextStyle(
                        color: colors.onError,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
