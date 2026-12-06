import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

class EventsScreen extends StatelessWidget {
  const EventsScreen({super.key});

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
              Icons.event_outlined,
              size: 64,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: AppSpacing.s5),
            Text('رویدادها', style: theme.textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.s3),
            Text(
              'رویدادهای مرتبط با مؤسسه در این بخش نمایش داده خواهند شد.',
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
