import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/app_notification.dart';
import '../providers/notification_provider.dart';
import '../utils/theme.dart';
import '../utils/design.dart';
import '../widgets/empty_state.dart';
import '../widgets/ui/app_button.dart';
import '../widgets/ui/app_card.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationProvider);
    final scheme = SchemeTheme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (notifications.isNotEmpty)
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: scheme.primary,
                minimumSize: const Size(64, AppTapTarget.min),
              ),
              onPressed: () =>
                  ref.read(notificationProvider.notifier).markAllRead(),
              child: const Text('Mark all read'),
            ),
          if (notifications.isNotEmpty)
            AppIconButton(
              icon: Icons.delete_sweep_outlined,
              tooltip: 'Clear all',
              color: scheme.muted,
              onPressed: () => _confirmClear(context, ref),
            ),
        ],
      ),
      body: notifications.isEmpty
          ? _buildEmpty(scheme)
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.lg),
              itemCount: notifications.length,
              separatorBuilder: (_, index) =>
                  const SizedBox(height: AppSpacing.md),
              itemBuilder: (_, i) => _NotifCard(notification: notifications[i]),
            ),
    );
  }

  Widget _buildEmpty(SchemeTheme scheme) => EmptyState(
    icon: Icons.notifications_none_rounded,
    iconColor: scheme.muted.withValues(alpha: 0.5),
    title: 'No notifications yet',
    subtitle: 'Budget alerts and spending tips will appear here.',
  );

  void _confirmClear(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Clear All Notifications'),
        content: const Text(
          'This will remove all notifications. Are you sure?',
        ),
        actions: [
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.ghost,
            onPressed: () => Navigator.pop(context),
          ),
          AppButton(
            label: 'Clear All',
            variant: AppButtonVariant.danger,
            onPressed: () {
              ref.read(notificationProvider.notifier).clearAll();
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}

class _NotifCard extends ConsumerWidget {
  final AppNotification notification;
  const _NotifCard({required this.notification});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = SchemeTheme.of(context);
    final theme = Theme.of(context);
    final (icon, color, label) = _indicator(scheme, notification.type);

    return AppCard(
      onTap: () =>
          ref.read(notificationProvider.notifier).markRead(notification.id),
      padding: const EdgeInsets.all(AppSpacing.lg),
      borderColor: notification.isRead ? null : color,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        notification.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: notification.isRead
                              ? FontWeight.w500
                              : FontWeight.bold,
                          color: scheme.ink,
                        ),
                      ),
                    ),
                    if (!notification.isRead)
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                // Severity is never color-only: text label + icon accompany the hue.
                Row(
                  children: [
                    Icon(icon, color: color, size: 12),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  notification.body,
                  style: theme.textTheme.labelMedium,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  DateFormat('MMM d, h:mm a').format(notification.time),
                  style: theme.textTheme.labelMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  (IconData, Color, String) _indicator(SchemeTheme scheme, NotifType type) =>
      switch (type) {
        NotifType.budgetExceeded => (
          Icons.warning_rounded,
          scheme.error,
          'Budget exceeded',
        ),
        NotifType.budgetWarning => (
          Icons.trending_up_rounded,
          scheme.warning,
          'Budget warning',
        ),
        NotifType.tip => (
          Icons.lightbulb_outline_rounded,
          scheme.primary,
          'Tip',
        ),
      };
}
