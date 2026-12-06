import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.chat_bubble_outline_rounded,
              size: 64,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: AppSpacing.s5),
            Text('گفتگوها', style: theme.textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.s3),
            Text(
              'گفتگوهای خصوصی در این بخش نمایش داده می‌شوند.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.8,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
