import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/admin_data.dart';
import '../../services/language.dart';
import '../../utils/formatters.dart';
import '../../widgets/attachment_viewer.dart';
import '../../widgets/attendance_row.dart' show EmptyState;
import '../../widgets/ui/ui.dart';

/// Admin "Leave approvals": a card per request with Approve / Reject.
class ApprovalsTab extends StatefulWidget {
  const ApprovalsTab({super.key, required this.data});

  final AdminData data;

  @override
  State<ApprovalsTab> createState() => _ApprovalsTabState();
}

class _ApprovalsTabState extends State<ApprovalsTab> {
  bool _showPending = true;

  Future<void> _decide(LeaveItem item, String status) async {
    final messenger = ScaffoldMessenger.of(context);
    final message = await widget.data.decide(item, status);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.data,
      builder: (context, _) {
        final data = widget.data;
        final pad = MamsSpace.pagePadding(context);
        final pending = data.pending;
        final decided = data.leaves.where((l) => !l.isPending).toList();
        final items = _showPending ? pending : decided;

        Widget body;
        if (!data.leavesLoaded) {
          body = const Padding(
            padding: EdgeInsets.all(MamsSpace.xxl),
            child: Center(child: CircularProgressIndicator()),
          );
        } else if (data.leavesError != null) {
          body = MamsPanel(
            child: EmptyState(
              icon: LucideIcons.triangleAlert,
              title: tr('Leave requests could not load'),
              message: data.leavesError,
            ),
          );
        } else if (items.isEmpty) {
          body = MamsPanel(
            child: EmptyState(
              icon: LucideIcons.clipboardCheck,
              title: _showPending ? tr('Nothing waiting for review') : tr('No decisions yet'),
              message: _showPending
                  ? tr('New leave requests from staff will appear here.')
                  : tr('Approved and rejected requests will appear here.'),
            ),
          );
        } else {
          body = LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 720 ? 2 : 1;
              final w = (constraints.maxWidth - MamsSpace.lg * (cols - 1)) / cols;
              return Wrap(
                spacing: MamsSpace.lg,
                runSpacing: MamsSpace.lg,
                children: [
                  for (final l in items)
                    SizedBox(
                      width: w,
                      child: _RequestCard(
                        item: l,
                        balance: data.staffByUid(l.uid)?.balanceFor(l.balanceKey),
                        busy: data.isDeciding(l),
                        onDecide: (status) => _decide(l, status),
                      ),
                    ),
                ],
              );
            },
          );
        }

        return ListView(
          padding: EdgeInsets.all(pad),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: MamsSegmented<bool>(
                  options: {
                    true: tr('Pending ({n})', {'n': pending.length}),
                    false: tr('Decided ({n})', {'n': decided.length}),
                  },
                  value: _showPending,
                  onChanged: (v) => setState(() => _showPending = v),
                ),
              ),
            ),
            const SizedBox(height: MamsSpace.lg),
            body,
          ],
        );
      },
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.item,
    required this.balance,
    required this.busy,
    required this.onDecide,
  });

  final LeaveItem item;
  final int? balance;
  final bool busy;
  final void Function(String status) onDecide;

  @override
  Widget build(BuildContext context) {
    final l = item;
    final days = l.days;
    final muted = MamsText.body(weight: FontWeight.w400, color: MamsColors.mutedText);
    final short = balance != null && l.isPending && days > balance!;

    return MamsPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AvatarInitials(l.staffName),
              const SizedBox(width: MamsSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.staffName, overflow: TextOverflow.ellipsis, style: MamsText.body(weight: FontWeight.w600)),
                    Text(
                      '${leaveTypeName(l.type)} · ${daysText(days)}',
                      style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: MamsSpace.sm),
              StatusPill.fromText(l.status),
            ],
          ),
          const SizedBox(height: MamsSpace.lg),
          Container(
            padding: const EdgeInsets.all(MamsSpace.md),
            decoration: BoxDecoration(
              color: MamsColors.muted,
              borderRadius: BorderRadius.circular(MamsRadius.control),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.dateRange, style: MamsText.body(weight: FontWeight.w500)),
                if (l.reason.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(l.reason, style: muted),
                ],
                if (balance != null && l.isPending) ...[
                  const SizedBox(height: 6),
                  Text(
                    short
                        ? tr(balance == 1 ? 'Only 1 {type} day left' : tr('Only {n} {type} days left'), {
                            'n': balance!,
                            'type': leaveTypeName(l.balanceKey).toLowerCase(),
                          })
                        : tr(
                            balance == 1
                                ? tr('1 {type} day left · {after} after approval')
                                : tr('{n} {type} days left · {after} after approval'),
                            {
                              'n': balance!,
                              'type': leaveTypeName(l.balanceKey).toLowerCase(),
                              'after': balance! - days,
                            },
                          ),
                    style: MamsText.body(
                      size: 12,
                      weight: FontWeight.w500,
                      color: short ? MamsColors.danger : MamsColors.mutedText,
                    ),
                  ),
                ],
                if (l.hasAttachment) ...[
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () => openLeaveAttachment(
                      context,
                      leaveRef: l.ref,
                      attachmentId: l.attachmentId,
                      legacyUrl: l.attachmentUrl,
                      name: l.attachmentName,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.paperclip, size: 13, color: MamsColors.onAccent),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            l.attachmentName ?? tr('View attachment'),
                            overflow: TextOverflow.ellipsis,
                            style: MamsText.body(size: 12, weight: FontWeight.w600, color: MamsColors.onAccent)
                                .copyWith(decoration: TextDecoration.underline),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (l.isPending) ...[
            const SizedBox(height: MamsSpace.lg),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : () => onDecide('Rejected'),
                    icon: const Icon(LucideIcons.x, size: 16),
                    label: Text(tr('Reject')),
                  ),
                ),
                const SizedBox(width: MamsSpace.sm),
                Expanded(
                  child: GoldButton(
                    label: tr('Approve'),
                    icon: LucideIcons.check,
                    expand: true,
                    loading: busy,
                    onPressed: () => onDecide('Approved'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
