import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../models/attendance_record.dart';
import '../../services/admin_data.dart';
import '../../services/language.dart';
import '../../services/working_hours.dart';
import '../../utils/formatters.dart';
import '../../widgets/ui/ui.dart';
import 'form_dialog.dart';

/// Opens the "Mark attendance" dialog for [staff]. Returns a message to show
/// once something was saved or removed, or null if the admin cancelled.
Future<String?> showMarkAttendanceDialog(
  BuildContext context, {
  required AdminData data,
  required StaffMember staff,
  DateTime? day,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _MarkAttendanceDialog(data: data, staff: staff, day: day),
  );
}

/// Lets an admin record or correct a staff member's attendance by hand, for
/// when the face check-in couldn't be used (phone broken, out of battery,
/// camera fault). The record is flagged `manual` with who marked it.
class _MarkAttendanceDialog extends StatefulWidget {
  const _MarkAttendanceDialog({required this.data, required this.staff, this.day});

  final AdminData data;
  final StaffMember staff;

  /// The day to open on; today if not given.
  final DateTime? day;

  @override
  State<_MarkAttendanceDialog> createState() => _MarkAttendanceDialogState();
}

class _MarkAttendanceDialogState extends State<_MarkAttendanceDialog> {
  final _formKey = GlobalKey<FormState>();
  final _note = TextEditingController();

  late DateTime _day = _clamp(widget.day ?? _today);

  /// The date picker offers the last 90 days.
  static DateTime _clamp(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    final earliest = _today.subtract(const Duration(days: 90));
    return d.isAfter(_today) ? _today : (d.isBefore(earliest) ? earliest : d);
  }

  TimeOfDay? _in;
  TimeOfDay? _out;
  String _status = 'Present';

  /// True when the chosen day already has a record (so Save corrects it).
  bool _exists = false;
  bool _existingManual = false;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  static DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  static TimeOfDay? _parse(String? text) {
    final t = parseClockTime(text);
    return t == null ? null : TimeOfDay(hour: t.hour, minute: t.minute);
  }

  static String _fmt(TimeOfDay t) => formatClockTime(t.hour, t.minute);

  /// Loads the record for the chosen day so the form starts from it.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final doc = await widget.data.attendanceOn(widget.staff.uid, _day);
      if (!mounted) return;
      final d = doc?.data();
      setState(() {
        _exists = d != null;
        _existingManual = d?['manual'] == true;
        final shown = d == null ? null : AttendanceRecord.shownTimes(d);
        _in = _parse(shown?.checkIn);
        _out = _parse(shown?.checkOut);
        _status = shown?.status == 'Late' ? 'Late' : 'Present';
        _note.text = (d?['manualNote'] ?? '').toString();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = tr('Could not load this day: {error}', {'error': e});
      });
    }
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: _today.subtract(const Duration(days: 90)),
      lastDate: _today,
    );
    if (picked == null || picked == _day) return;
    _day = picked;
    await _load();
  }

  Future<void> _pickIn() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _in ?? const TimeOfDay(hour: 8, minute: 30),
    );
    if (picked == null) return;
    setState(() {
      _in = picked;
      // Suggest the status from office hours; the admin can still change it.
      _status = WorkingHours.determineStatus(
        checkInTime: DateTime(_day.year, _day.month, _day.day, picked.hour, picked.minute),
        weekday: _day.weekday,
      );
      _error = null;
    });
  }

  Future<void> _pickOut() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _out ?? const TimeOfDay(hour: 17, minute: 30),
    );
    if (picked == null) return;
    setState(() {
      _out = picked;
      _error = null;
    });
  }

  int _minutes(TimeOfDay t) => t.hour * 60 + t.minute;

  Future<void> _save() async {
    final checkIn = _in;
    if (checkIn == null) {
      setState(() => _error = tr('Choose a check-in time.'));
      return;
    }
    final out = _out;
    if (out != null && _minutes(out) <= _minutes(checkIn)) {
      setState(() => _error = tr('Check-out must be after check-in.'));
      return;
    }
    if (_day == _today) {
      final now = TimeOfDay.now();
      if (_minutes(checkIn) > _minutes(now) || (out != null && _minutes(out) > _minutes(now))) {
        setState(() => _error = tr('Times for today can’t be later than now.'));
        return;
      }
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.data.markAttendance(
      staff: widget.staff,
      day: _day,
      checkIn: _fmt(checkIn),
      checkOut: out == null ? null : _fmt(out),
      status: _status,
      note: _note.text,
      adminUid: FirebaseAuth.instance.currentUser?.uid ?? '',
      adminName: widget.data.adminName,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop(
      tr('Saved {name}’s attendance for {date}.', {'name': widget.staff.name, 'date': formatShortDate(_day)}),
    );
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Remove this record?'), style: MamsText.display(size: 20)),
        content: Text(
          tr('{name} will show as absent on {date}.', {
            'name': widget.staff.name,
            'date': formatShortDate(_day),
          }),
          style: MamsText.body(weight: FontWeight.w400),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr('Cancel'))),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: MamsColors.danger),
            child: Text(tr('Remove')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.data.clearAttendance(widget.staff, _day);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop(
      tr('Removed {name}’s attendance for {date}.', {
        'name': widget.staff.name,
        'date': formatShortDate(_day),
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdminFormDialog(
      title: tr('Mark attendance'),
      subtitle: widget.staff.name,
      formKey: _formKey,
      busy: _busy || _loading,
      error: _error,
      submitLabel: _exists ? tr('Save changes') : tr('Save attendance'),
      onSubmit: _save,
      secondaryAction: _exists && !_loading
          ? TextButton(
              onPressed: _busy ? null : _remove,
              style: TextButton.styleFrom(foregroundColor: MamsColors.danger),
              child: Text(tr('Remove')),
            )
          : null,
      fields: [
        _PickerField(
          label: tr('Date'),
          icon: LucideIcons.calendar,
          value: _day == _today
              ? tr('Today · {date}', {'date': formatShortDate(_day)})
              : formatShortDate(_day),
          onTap: _busy ? null : _pickDay,
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: MamsSpace.xl),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          if (_exists)
            _Hint(
              _existingManual
                  ? tr('This day was marked by an admin. Saving replaces it.')
                  : tr(
                      'This day has a face check-in. Saving corrects it and marks it as edited by an admin.',
                    ),
            ),
          Row(
            children: [
              Expanded(
                child: _PickerField(
                  label: tr('Check in'),
                  icon: LucideIcons.logIn,
                  value: _in == null ? null : trimClock(_fmt(_in!)),
                  hint: tr('Set time'),
                  onTap: _busy ? null : _pickIn,
                ),
              ),
              const SizedBox(width: MamsSpace.md),
              Expanded(
                child: _PickerField(
                  label: tr('Check out'),
                  icon: LucideIcons.logOut,
                  value: _out == null ? null : trimClock(_fmt(_out!)),
                  hint: tr('Optional'),
                  onTap: _busy ? null : _pickOut,
                  onClear: _out == null || _busy ? null : () => setState(() => _out = null),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Status'), style: MamsText.body(size: 13, weight: FontWeight.w500)),
              const SizedBox(height: 6),
              MamsSegmented<String>(
                options: {'Present': tr('On time'), 'Late': tr('Late')},
                value: _status,
                onChanged: (v) => setState(() => _status = v),
              ),
            ],
          ),
          TextFormField(
            controller: _note,
            enabled: !_busy,
            maxLength: 120,
            decoration: InputDecoration(
              labelText: tr('Note (optional)'),
              hintText: tr('e.g. Phone camera not working'),
            ),
          ),
        ],
      ],
    );
  }
}

/// A tappable field that shows a picked value (date or time).
class _PickerField extends StatelessWidget {
  const _PickerField({
    required this.label,
    required this.icon,
    required this.value,
    required this.onTap,
    this.hint = '',
    this.onClear,
  });

  final String label;
  final IconData icon;
  final String? value;
  final String hint;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final empty = value == null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(MamsRadius.input),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, size: 18, color: MamsColors.mutedText),
          suffixIcon: onClear == null
              ? null
              : IconButton(
                  tooltip: tr('Clear'),
                  onPressed: onClear,
                  icon: Icon(LucideIcons.x, size: 16, color: MamsColors.mutedText),
                ),
        ),
        child: Text(
          empty ? hint : value!,
          overflow: TextOverflow.ellipsis,
          style: MamsText.body(
            weight: empty ? FontWeight.w400 : FontWeight.w600,
            color: empty ? MamsColors.mutedText : MamsColors.foreground,
          ),
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(MamsSpace.md),
      decoration: BoxDecoration(
        color: MamsColors.muted,
        borderRadius: BorderRadius.circular(MamsRadius.input),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.info, size: 16, color: MamsColors.mutedText),
          const SizedBox(width: MamsSpace.sm),
          Expanded(
            child: Text(
              text,
              style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText),
            ),
          ),
        ],
      ),
    );
  }
}
