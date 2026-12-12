import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/language.dart';
import '../../services/leave_notifications.dart';
import '../../utils/formatters.dart';
import '../../widgets/attendance_row.dart' show EmptyState;
import '../../widgets/ui/ui.dart';

/// Full-page list of unread leave decisions. Opened from the header bell.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _stream = LeaveNotifications.unread();
  bool _marking = false;

  Future<void> _markAllRead() async {
    setState(() => _marking = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await LeaveNotifications.markAllRead();
      messenger.showSnackBar(SnackBar(content: Text(tr('All notifications marked as read'))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(tr('Could not mark as read: {error}', {'error': e}))));
    } finally {
      if (mounted) setState(() => _marking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = MamsSpace.pagePadding(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Notifications'))),
      body: StreamBuilder<List<LeaveNotification>>(
        stream: _stream,
        builder: (context, snap) {
          if (snap.hasError) {
            debugPrint('Notifications stream error: ${snap.error}');
            return Center(
              child: EmptyState(
                icon: LucideIcons.triangleAlert,
                title: tr('Notifications could not load'),
                message: tr('Please try again later.'),
              ),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final items = snap.data!;

          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: EdgeInsets.all(pad),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          items.isEmpty
                              ? tr('Leave decisions from your admin show up here.')
                              : tr('{n} unread', {'n': items.length}),
                          style: MamsText.body(weight: FontWeight.w400, color: MamsColors.mutedText),
                        ),
                      ),
                      if (items.isNotEmpty)
                        TextButton.icon(
                          onPressed: _marking ? null : _markAllRead,
                          icon: const Icon(LucideIcons.checkCheck, size: 16),
                          label: Text(tr('Mark all as read')),
                        ),
                    ],
                  ),
                  const SizedBox(height: MamsSpace.md),
                  if (items.isEmpty)
                    MamsPanel(
                      child: EmptyState(
                        icon: LucideIcons.bellOff,
                        title: tr("You're all caught up"),
                        message: tr('No new leave decisions.'),
                      ),
                    )
                  else
                    for (final n in items) ...[
                      LeaveNotificationCard(n),
                      const SizedBox(height: MamsSpace.md),
                    ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One leave decision. Used on this page and in the Clock in panel.
class LeaveNotificationCard extends StatelessWidget {
  const LeaveNotificationCard(this.n, {super.key, this.compact = false});

  final LeaveNotification n;

  /// Compact rows go inside another panel (no card border).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = n.isApproved ? MamsColors.success : MamsColors.danger;
    final range = (n.startDate != null && n.endDate != null)
        ? formatDateRange(n.startDate!, n.endDate!)
        : null;

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(MamsRadius.chip),
          ),
          child: Icon(n.isApproved ? LucideIcons.circleCheck : LucideIcons.circleX, size: 18, color: color),
        ),
        const SizedBox(width: MamsSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(n.isApproved ? '{type} leave approved' : tr('{type} leave rejected'), {
                  'type': leaveTypeName(n.leaveType),
                }),
                style: MamsText.body(weight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                [?range, if (n.updatedAt != null) timeAgo(n.updatedAt!)].join('  ·  '),
                style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText),
              ),
            ],
          ),
        ),
        const SizedBox(width: MamsSpace.sm),
        StatusPill(n.isApproved ? MamsStatus.approved : MamsStatus.rejected),
      ],
    );

    if (compact) {
      return Padding(padding: const EdgeInsets.symmetric(vertical: MamsSpace.md), child: row);
    }
    return MamsPanel(padding: const EdgeInsets.all(MamsSpace.lg), child: row);
  }
}
