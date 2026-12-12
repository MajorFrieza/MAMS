import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/admin_data.dart';
import '../../services/language.dart';
import '../../services/working_hours.dart';
import '../../utils/formatters.dart';
import '../../widgets/attendance_row.dart' show EmptyState, DividedColumn;
import '../../widgets/ui/ui.dart';
import 'mark_attendance_dialog.dart';

/// Admin "Attendance overview": today's numbers, this week's chart and the
/// live list of today's check-ins.
class OverviewTab extends StatelessWidget {
  const OverviewTab({super.key, required this.data});

  final AdminData data;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: data,
      builder: (context, _) {
        final pad = MamsSpace.pagePadding(context);
        final desktop = MamsSpace.isDesktop(context);
        final week = _WeekPanel(data: data);
        final today = _TodayPanel(data: data);
        return ListView(
          padding: EdgeInsets.all(pad),
          children: [
            _stats(),
            const SizedBox(height: MamsSpace.xxl),
            if (desktop)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 10, child: week),
                  const SizedBox(width: MamsSpace.xxl),
                  Expanded(flex: 14, child: today),
                ],
              )
            else ...[
              week,
              const SizedBox(height: MamsSpace.xxl),
              today,
            ],
          ],
        );
      },
    );
  }

  Widget _stats() {
    final staffCount = data.staff.length;
    final todayMap = data.todayByUid;
    final staffIds = {for (final s in data.staff) s.uid};
    final checkedIn = todayMap.values.where((e) => staffIds.contains(e.uid)).toList();
    final present = checkedIn.length;
    final late = checkedIn.where((e) => e.isLate).length;
    final onLeave = data.onLeaveToday.where(staffIds.contains).length;
    final pct = staffCount == 0 ? 0 : (present * 100 / staffCount).round();
    final hours = WorkingHours.getHoursForDay(DateTime.now().weekday);
    final lateHint = hours == null
        ? tr('closed today')
        : tr('after {time}', {
            'time': WorkingHours.getFormattedHours(DateTime.now().weekday).split(' – ').first,
          });

    final tiles = [
      StatTile(label: tr('Staff'), value: '$staffCount', hint: tr('active accounts'), icon: LucideIcons.users),
      StatTile(label: tr('Present'), value: '$present', hint: tr('{pct}% of team', {'pct': pct}), icon: LucideIcons.userCheck),
      StatTile(label: tr('Late'), value: '$late', hint: lateHint, icon: LucideIcons.timerReset),
      StatTile(label: tr('On leave'), value: '$onLeave', hint: tr('approved today'), icon: LucideIcons.calendarOff),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final perRow = constraints.maxWidth >= 860 ? 4 : 2;
        final rows = <Widget>[];
        for (var i = 0; i < tiles.length; i += perRow) {
          if (i > 0) rows.add(const SizedBox(height: MamsSpace.lg));
          rows.add(
            Row(
              children: [
                for (var j = i; j < i + perRow; j++) ...[
                  if (j > i) const SizedBox(width: MamsSpace.lg),
                  Expanded(child: tiles[j]),
                ],
              ],
            ),
          );
        }
        return Column(children: rows);
      },
    );
  }
}

/// Stacked bars per working day: gold for on time, orange for late.
class _WeekPanel extends StatelessWidget {
  const _WeekPanel({required this.data});

  final AdminData data;

  @override
  Widget build(BuildContext context) {
    final start = data.weekStart;
    final days = [
      for (var i = 0; i < 7; i++)
        if (WorkingHours.getHoursForDay(i + 1) != null) start.add(Duration(days: i)),
    ];
    final staffIds = {for (final s in data.staff) s.uid};
    final counts = {
      for (final d in days)
        d: (
          onTime: data.week.where((e) => _same(e.day, d) && !e.isLate && staffIds.contains(e.uid)).length,
          late: data.week.where((e) => _same(e.day, d) && e.isLate && staffIds.contains(e.uid)).length,
        ),
    };
    final max = counts.values.fold<int>(0, (m, c) => c.onTime + c.late > m ? c.onTime + c.late : m);
    final today = DateTime.now();

    return MamsPanel(
      title: tr('This week'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (data.weekError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: MamsSpace.md),
              child: Text(
                tr('Attendance could not load: {error}', {'error': data.weekError!}),
                style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.danger),
              ),
            ),
          SizedBox(
            height: 192,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < days.length; i++) ...[
                  if (i > 0) const SizedBox(width: MamsSpace.md),
                  Expanded(
                    child: _Bar(
                      onTime: counts[days[i]]!.onTime,
                      late: counts[days[i]]!.late,
                      max: max,
                      label: shortWeekday(days[i].weekday),
                      isToday: _same(days[i], today),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: MamsSpace.lg),
          Row(
            children: [
              _legend(null, tr('On time')),
              const SizedBox(width: MamsSpace.lg),
              _legend(MamsColors.warning, tr('Late')),
            ],
          ),
        ],
      ),
    );
  }

  static bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  Widget _legend(Color? color, String label) => Row(
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          gradient: color == null ? MamsColors.goldGradient : null,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText),
      ),
    ],
  );
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.onTime,
    required this.late,
    required this.max,
    required this.label,
    required this.isToday,
  });

  final int onTime;
  final int late;
  final int max;
  final String label;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final total = onTime + late;
    final height = max == 0 || total == 0 ? 4.0 : (total / max) * 160;
    return Tooltip(
      message: tr('{onTime} on time · {late} late', {'onTime': onTime, 'late': late}),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(MamsRadius.chip),
            child: SizedBox(
              height: height,
              width: double.infinity,
              child: total == 0
                  ? ColoredBox(color: MamsColors.muted)
                  : Column(
                      children: [
                        if (late > 0)
                          Expanded(
                            flex: late,
                            child: ColoredBox(color: MamsColors.warning, child: SizedBox.expand()),
                          ),
                        if (onTime > 0)
                          Expanded(
                            flex: onTime,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(gradient: MamsColors.goldGradient),
                              child: SizedBox.expand(),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: MamsSpace.sm),
          Text(
            label,
            style: MamsText.body(
              size: 12,
              weight: isToday ? FontWeight.w700 : FontWeight.w400,
              color: isToday ? MamsColors.foreground : MamsColors.mutedText,
            ),
          ),
        ],
      ),
    );
  }
}

/// Every staff member with today's status: checked in first, then on leave,
/// then not yet in.
class _TodayPanel extends StatelessWidget {
  const _TodayPanel({required this.data});

  final AdminData data;

  @override
  Widget build(BuildContext context) {
    if (!data.staffLoaded) {
      return MamsPanel(
        title: tr("Today's check-ins"),
        child: Padding(
          padding: EdgeInsets.all(MamsSpace.lg),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (data.staff.isEmpty) {
      return MamsPanel(
        title: tr("Today's check-ins"),
        child: EmptyState(
          icon: LucideIcons.users,
          title: data.staffError == null ? tr('No staff yet') : tr('Staff could not load'),
          message: data.staffError ?? tr('Add staff accounts in the Staff tab.'),
        ),
      );
    }

    final todayMap = data.todayByUid;
    final onLeave = data.onLeaveToday;
    final rows = [
      for (final s in data.staff)
        (
          staff: s,
          entry: todayMap[s.uid],
          status: todayMap[s.uid] != null
              ? (todayMap[s.uid]!.isLate ? 'Late' : 'Present')
              : (onLeave.contains(s.uid) ? 'Leave' : 'Absent'),
        ),
    ];
    int rank(String status) => switch (status) {
      'Present' || 'Late' => 0,
      'Leave' => 1,
      _ => 2,
    };
    rows.sort((a, b) {
      final r = rank(a.status).compareTo(rank(b.status));
      if (r != 0) return r;
      final ta = parseClockTime(a.entry?.checkIn), tb = parseClockTime(b.entry?.checkIn);
      if (ta != null && tb != null) return ta.compareTo(tb);
      return a.staff.name.compareTo(b.staff.name);
    });

    return MamsPanel(
      title: tr("Today's check-ins"),
      trailing: Text(
        tr('{n} of {total} in', {'n': todayMap.length, 'total': data.staff.length}),
        style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText),
      ),
      child: DividedColumn(
        children: [
          for (final r in rows)
            InkWell(
              onTap: () => _mark(context, r.staff),
              borderRadius: BorderRadius.circular(MamsRadius.input),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    AvatarInitials(r.staff.name),
                    const SizedBox(width: MamsSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.staff.name,
                            overflow: TextOverflow.ellipsis,
                            style: MamsText.body(weight: FontWeight.w600),
                          ),
                          Text.rich(
                            TextSpan(
                              text:
                                  '${r.staff.department.isNotEmpty ? r.staff.department : 'ID ${r.staff.staffId}'}'
                                  ' · ${r.entry == null ? '—' : trimClock(r.entry!.checkIn)}'
                                  '${r.entry?.manual == true ? ' · ${tr('by admin')}' : ''}',
                              children: [
                                if (r.entry?.faceSkipped == true && r.entry?.manual != true)
                                  TextSpan(
                                    text: ' · ${tr('face not checked')}',
                                    style: TextStyle(
                                      color: MamsColors.warning,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                            overflow: TextOverflow.ellipsis,
                            style: MamsText.body(
                              size: 12,
                              weight: FontWeight.w400,
                              color: MamsColors.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: MamsSpace.md),
                    StatusPill.fromText(r.status),
                    const SizedBox(width: MamsSpace.xs),
                    Icon(LucideIcons.chevronRight, size: 16, color: MamsColors.mutedText),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _mark(BuildContext context, StaffMember staff) async {
    final message = await showMarkAttendanceDialog(context, data: data, staff: staff);
    if (message == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}
