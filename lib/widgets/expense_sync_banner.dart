import 'home_privacy.dart';
import '../utils/motion.dart';
import 'package:flutter/material.dart';

import '../providers/expense_provider.dart';
import '../utils/constants.dart';
import 'sync_health_sheet.dart';

class ExpenseSyncBanner extends StatelessWidget {
  const ExpenseSyncBanner({
    super.key,
    required this.provider,
    this.showCapture = true,
  });

  final bool showCapture;

  final ExpenseProvider provider;

  @override
  Widget build(BuildContext context) {
    final state = _state;
    if (state == null) return const SizedBox.shrink();

    final (:icon, :title, :color, :action, detail: raw) = state;
    final detail = HomePrivacy.mask(context, raw);
    return Semantics(
      liveRegion: true,
      button: action != null,
      label: '$title. $detail',
      child: AnimatedSwitcher(
        duration: AppMotion.duration(context),
        child: Material(
          key: ValueKey('$title$detail'),
          color: Colors.transparent,
          child: InkWell(
            onTap: action == null
                ? null
                : () {
                    if (provider.pendingSyncCount > 0) {
                      showModalBottomSheet<void>(
                        sheetAnimationStyle: AppMotion.sheet(context),
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: MediaQuery.sizeOf(context).height * .85,
                          ),
                          child: SyncHealthSheet(provider: provider),
                        ),
                      );
                    } else {
                      action();
                    }
                  },
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: color.withValues(alpha: .09),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color.withValues(alpha: .22)),
              ),
              child: Row(
                children: [
                  if (provider.isSyncing)
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: color,
                      ),
                    )
                  else
                    Icon(icon, color: color, size: 19),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: color,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          detail,
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                            fontSize: 11,
                            height: 1.25,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (action != null) ...[
                    const SizedBox(width: 8),
                    Icon(Icons.refresh_rounded, color: color, size: 19),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  ({
    IconData icon,
    String title,
    String detail,
    Color color,
    VoidCallback? action,
  })?
  get _state {
    if (showCapture && provider.captureError != null) {
      return (
        icon: Icons.notifications_off_outlined,
        title: 'Capture needs attention',
        detail: provider.captureError!,
        color: AppColors.warning,
        action: provider.loadData,
      );
    }
    if (provider.isSyncing) {
      return (
        icon: Icons.cloud_sync_outlined,
        title: 'Syncing changes',
        detail:
            '${provider.pendingSyncCount} ${provider.pendingSyncCount == 1 ? 'change' : 'changes'} remaining',
        color: AppColors.primaryStart,
        action: null,
      );
    }
    if (provider.syncError != null) {
      return (
        icon: Icons.cloud_off_rounded,
        title: 'Saved on this device',
        detail: provider.attentionCount > 0
            ? '${provider.attentionCount} changes need attention. Tap to retry eligible changes.'
            : 'Cloud sync paused. Tap to retry.',
        color: AppColors.warning,
        action: provider.retrySync,
      );
    }
    if (provider.loadError != null) {
      return (
        icon: Icons.wifi_off_rounded,
        title: 'Showing saved transactions',
        detail: provider.loadError!,
        color: AppColors.warning,
        action: provider.loadData,
      );
    }
    if (provider.pendingSyncCount > 0) {
      return (
        icon: Icons.cloud_queue_rounded,
        title: 'Saved on this device',
        detail: 'Waiting to sync securely.',
        color: AppColors.primaryStart,
        action: provider.syncPendingChanges,
      );
    }
    return null;
  }
}
