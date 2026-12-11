import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../services/attendance_month.dart';
import '../utils/formatters.dart';
import 'ui/ui.dart';

/// Colours for each kind of day, shared by the calendar and its legend.
({Color fill, Color text, Color dot})? _dayColors(DayKind kind) => switch (kind) {
  DayKind.onTime => (
    fill: MamsColors.success.withValues(alpha: 0.14),
    text: MamsColors.foreground,
    dot: MamsColors.success,
  ),
  DayKind.late => (
    fill: MamsColors.warning.withValues(alpha: 0.18),
    text: MamsColors.foreground,
    dot: MamsColors.warning,
  ),
  DayKind.leave => (fill: _leave.withValues(alpha: 0.12), text: MamsColors.foreground, dot: _leave),
  DayKind.absent => (
    fill: MamsColors.danger.withValues(alpha: 0.10),
    text: MamsColors.foreground,
    dot: MamsColors.danger,
  ),
  DayKind.holiday => (
    fill: MamsColors.gold.withValues(alpha: 0.16),
    text: MamsColors.foreground,
    dot: MamsColors.gold,
  ),
  DayKind.closed || DayKind.none => null,
};

const _leave = Color(0xFF4F6FA8);

/// A staff member's month, loaded with [load], as a calendar with the
/// month's totals and the details of the chosen day.
///
/// [dayAction] adds a button under the chosen day (the admin's "Edit this
/// day"); return true from it to reload the month.
class MonthAttendanceView extends StatefulWidget {
  const MonthAttendanceView({super.key, required this.load, this.dayAction});

  final Future<AttendanceMonth> Function(DateTime month) load;
  final ({String label, IconData icon, Future<bool> Function(DateTime day) onPressed})? dayAction;

  @override
  State<MonthAttendanceView> createState() => _MonthAttendanceViewState();
}

class _MonthAttendanceViewState extends State<MonthAttendanceView> {
  late DateTime _month = _thisMonth;
  late DateTime _selected = dateOnly(DateTime.now());
  late Future<AttendanceMonth> _data = widget.load(_month);

  static DateTime get _thisMonth {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  void _go(int delta) {
    final month = DateTime(_month.year, _month.month + delta);
    final today = dateOnly(DateTime.now());
    setState(() {
      _month = month;
      // Today in this month; otherwise the month's first day.
      _selected = month == _thisMonth ? today : month;
      _data = widget.load(month);
    });
  }

  void _reload() => setState(() => _data = widget.load(_month));

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AttendanceMonth>(
      future: _data,
      builder: (context, snap) {
        final month = snap.data;
        final failed = snap.hasError;
        final calendar = MamsPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _MonthHeader(
                month: _month,
                onPrevious: () => _go(-1),
                onNext: _month == _thisMonth ? null : () => _go(1),
              ),
              const SizedBox(height: MamsSpace.lg),
              MonthCalendar(
                month: _month,
                marks: month,
                selected: _selected,
                onSelect: (d) => setState(() => _selected = d),
              ),
              const SizedBox(height: MamsSpace.lg),
              const _Legend(),
              if (failed) ...[
                const SizedBox(height: MamsSpace.md),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'This month could not load. Check your internet connection.',
                        style: MamsText.body(size: 13, weight: FontWeight.w400, color: MamsColors.danger),
                      ),
                    ),
                    TextButton(onPressed: _reload, child: const Text('Try again')),
                  ],
                ),
              ],
            ],
          ),
        );
        final details = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SummaryPanel(summary: month?.summary),
            const SizedBox(height: MamsSpace.xxl),
            _DayPanel(
              day: _selected,
              mark: month?.dayOf(_selected),
              loading: month == null && !failed,
              action: widget.dayAction == null || _selected.isAfter(dateOnly(DateTime.now()))
                  ? null
                  : GoldButton(
                      label: widget.dayAction!.label,
                      icon: widget.dayAction!.icon,
                      onPressed: () async {
                        if (await widget.dayAction!.onPressed(_selected)) _reload();
                      },
                    ),
            ),
          ],
        );
        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 900) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 14, child: calendar),
                  const SizedBox(width: MamsSpace.xxl),
                  Expanded(flex: 10, child: details),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                calendar,
                const SizedBox(height: MamsSpace.xxl),
                details,
              ],
            );
          },
        );
      },
    );
  }
}

class _MonthHeader extends StatelessWidget {
  const _MonthHeader({required this.month, required this.onPrevious, required this.onNext});

  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        MamsIconButton(icon: LucideIcons.chevronLeft, tooltip: 'Previous month', onPressed: onPrevious),
        Expanded(
          child: Text(
            formatMonthYear(month),
            textAlign: TextAlign.center,
            style: MamsText.display(size: 18, weight: FontWeight.w600),
          ),
        ),
        Opacity(
          opacity: onNext == null ? 0.35 : 1,
          child: MamsIconButton(icon: LucideIcons.chevronRight, tooltip: 'Next month', onPressed: onNext),
        ),
      ],
    );
  }
}

/// A month grid, Monday first. Each day is tinted by what it was; tap a day
/// to choose it.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.marks,
    required this.selected,
    required this.onSelect,
  });

  final DateTime month;

  /// Null while loading: the grid shows plain days.
  final AttendanceMonth? marks;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final lead = first.weekday - 1; // blank cells before the 1st
    final cells = lead + daysInMonth;
    final rows = (cells / 7).ceil();
    final today = dateOnly(DateTime.now());
    final muted = MamsText.body(size: 12, weight: FontWeight.w500, color: MamsColors.mutedText);

    return Column(
      children: [
        Row(
          children: [
            for (final d in const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'])
              Expanded(
                child: Center(child: Text(d, style: muted)),
              ),
          ],
        ),
        const SizedBox(height: MamsSpace.sm),
        for (var r = 0; r < rows; r++)
          Row(
            children: [
              for (var c = 0; c < 7; c++)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final n = r * 7 + c - lead + 1;
                      if (n < 1 || n > daysInMonth) return const SizedBox(height: 52);
                      final day = DateTime(month.year, month.month, n);
                      return _DayCell(
                        day: day,
                        kind: marks?.dayOf(day)?.kind,
                        isToday: day == today,
                        isSelected: day == dateOnly(selected),
                        onTap: () => onSelect(day),
                      );
                    },
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.kind,
    required this.isToday,
    required this.isSelected,
    required this.onTap,
  });

  final DateTime day;
  final DayKind? kind;
  final bool isToday;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = kind == null ? null : _dayColors(kind!);
    final closed = kind == DayKind.closed;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Semantics(
        button: true,
        selected: isSelected,
        label: '${formatLongDate(day)}${kind == null ? '' : ', ${_kindName(kind!)}'}',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(MamsRadius.input),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 48,
            decoration: BoxDecoration(
              color: colors?.fill,
              borderRadius: BorderRadius.circular(MamsRadius.input),
              border: Border.all(
                color: isSelected ? MamsColors.foreground : (isToday ? MamsColors.gold : Colors.transparent),
                width: isSelected ? 2 : 1.5,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${day.day}',
                  style: MamsText.body(
                    size: 14,
                    weight: isToday ? FontWeight.w700 : FontWeight.w500,
                    color: closed ? MamsColors.mutedText.withValues(alpha: 0.6) : MamsColors.foreground,
                  ),
                ),
                const SizedBox(height: 3),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(color: colors?.dot, shape: BoxShape.circle),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _kindName(DayKind k) => switch (k) {
  DayKind.onTime => 'on time',
  DayKind.late => 'late',
  DayKind.leave => 'on leave',
  DayKind.absent => 'absent',
  DayKind.closed => 'office closed',
  DayKind.holiday => 'public holiday',
  DayKind.none => 'no record',
};

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget item(DayKind kind, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: _dayColors(kind)!.dot, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText),
        ),
      ],
    );
    return Wrap(
      spacing: MamsSpace.lg,
      runSpacing: MamsSpace.sm,
      alignment: WrapAlignment.center,
      children: [
        item(DayKind.onTime, 'On time'),
        item(DayKind.late, 'Late'),
        item(DayKind.leave, 'Leave'),
        item(DayKind.absent, 'Absent'),
        item(DayKind.holiday, 'Holiday'),
      ],
    );
  }
}

class _SummaryPanel extends StatelessWidget {
  const _SummaryPanel({required this.summary});

  final MonthSummary? summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    Widget figure(String label, String value, Color? dot) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: MamsText.display(size: 22, weight: FontWeight.w600)),
          const SizedBox(height: 2),
          Row(
            children: [
              if (dot != null) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                ),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    String n(int Function(MonthSummary) f) => s == null ? '–' : '${f(s)}';
    return MamsPanel(
      title: 'This month',
      trailing: s == null
          ? null
          : Text(
              '${formatHours(s.worked)} worked',
              style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText),
            ),
      child: Row(
        children: [
          figure('On time', n((s) => s.onTime), MamsColors.success),
          figure('Late', n((s) => s.late), MamsColors.warning),
          figure('Leave', n((s) => s.leave), _leave),
          figure('Absent', n((s) => s.absent), MamsColors.danger),
        ],
      ),
    );
  }
}

class _DayPanel extends StatelessWidget {
  const _DayPanel({required this.day, required this.mark, required this.loading, this.action});

  final DateTime day;
  final DayMark? mark;
  final bool loading;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final m = mark;
    final r = m?.record;
    final muted = MamsText.body(size: 13, weight: FontWeight.w400, color: MamsColors.mutedText);
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(label, style: muted)),
          Text(value, style: MamsText.body(weight: FontWeight.w500)),
        ],
      ),
    );

    final List<Widget> body;
    if (loading) {
      body = [
        const Padding(
          padding: EdgeInsets.all(MamsSpace.lg),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    } else if (r != null) {
      body = [
        line('Checked in', trimClock(r.checkIn)),
        line('Checked out', r.checkOut == null ? 'Not yet' : trimClock(r.checkOut)),
        if (m!.worked != null) line('Worked', formatHours(m.worked!)),
        if (r.manual) line('Entered by', 'Admin'),
        if (r.faceSkipped && !r.manual) line('Face scan', 'Not checked'),
      ];
    } else {
      final today = dateOnly(DateTime.now());
      final text = switch (m?.kind) {
        DayKind.leave => 'On ${m!.leaveType!.toLowerCase()} leave.',
        DayKind.absent => 'No check-in this day.',
        DayKind.closed => 'The office is closed on ${weekdayName(day.weekday)}s.',
        DayKind.holiday => 'Public holiday: ${m!.holidayName}. The office is closed.',
        _ when day == today => 'No check-in yet today.',
        _ when day.isAfter(today) => 'This day is still to come.',
        _ => 'Nothing recorded.',
      };
      body = [Text(text, style: muted)];
    }

    return MamsPanel(
      title: formatDayMonth(day),
      trailing: switch (m?.kind) {
        null || DayKind.closed || DayKind.none => null,
        DayKind.holiday => const StatusPill(MamsStatus.pending, label: 'Holiday'),
        _ => StatusPill.fromText(m!.label),
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...body,
          if (action != null && !loading) ...[const SizedBox(height: MamsSpace.lg), action!],
        ],
      ),
    );
  }
}
