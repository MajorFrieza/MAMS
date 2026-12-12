import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/admin_data.dart';
import '../../services/language.dart';
import '../../services/location_service.dart';
import '../../services/office_settings.dart';
import '../../services/session.dart';
import '../../services/working_hours.dart';
import '../../utils/formatters.dart';
import '../../widgets/attendance_row.dart' show DividedColumn, EmptyState;
import '../../widgets/ui/ui.dart';

/// Admin "Settings": the office's name and location, the check-in range,
/// opening hours and public holidays. Changes are kept as a draft until the
/// admin saves them.
class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key, required this.data});

  final AdminData data;

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  final _formKey = GlobalKey<FormState>();
  late OfficeSettings _saved = OfficeSettings.current.value;
  late OfficeSettings _draft = _saved;
  late final _name = TextEditingController(text: _saved.name);
  late final _lat = TextEditingController(text: '${_saved.lat}');
  late final _lng = TextEditingController(text: '${_saved.lng}');
  late final _radius = TextEditingController(text: _saved.radius.round().toString());
  bool _saving = false;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    OfficeSettings.current.addListener(_onSettingsLoaded);
  }

  @override
  void dispose() {
    OfficeSettings.current.removeListener(_onSettingsLoaded);
    for (final c in [_name, _lat, _lng, _radius]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The saved settings can arrive after this tab was built; show them unless
  /// the admin already started changing things.
  void _onSettingsLoaded() {
    if (!mounted || _dirty) return;
    _reset(OfficeSettings.current.value);
  }

  void _reset(OfficeSettings s) {
    setState(() {
      _saved = s;
      _draft = s;
      _name.text = s.name;
      _lat.text = '${s.lat}';
      _lng.text = '${s.lng}';
      _radius.text = s.radius.round().toString();
    });
  }

  /// The draft with the text fields read in (invalid numbers keep the old
  /// value; the form shows the error).
  OfficeSettings get _current => _draft.copyWith(
    name: _name.text.trim(),
    lat: double.tryParse(_lat.text.trim()),
    lng: double.tryParse(_lng.text.trim()),
    radius: double.tryParse(_radius.text.trim()),
  );

  bool get _dirty => _current != _saved;

  void _toast(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final next = _current;
    for (final entry in next.hours.entries) {
      final h = entry.value;
      if (h != null && h.end <= h.start) {
        _toast(tr('{day} closes before it opens. Check its hours.', {'day': weekdayName(entry.key)}));
        return;
      }
    }
    setState(() => _saving = true);
    try {
      await OfficeSettings.save(next, demo: Session.isDemo, by: widget.data.adminName);
      if (!mounted) return;
      _reset(next);
      _toast(
        Session.isDemo
            ? tr('Saved. In the demo, this changes only the demo office.')
            : tr('Saved. Staff see the changes next time they open the app.'),
      );
    } catch (e) {
      debugPrint('Save settings: $e');
      if (mounted) _toast(tr('Could not save. Check your internet connection, then try again.'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    final pos = await LocationService.instance.getCurrentPosition();
    if (!mounted) return;
    setState(() => _locating = false);
    if (pos == null) {
      _toast(tr('Could not read this device\'s location. Allow location access, then try again.'));
      return;
    }
    setState(() {
      _lat.text = pos.latitude.toStringAsFixed(6);
      _lng.text = pos.longitude.toStringAsFixed(6);
    });
    _toast(
      tr('Location set to where this device is (±{n} m). Save to keep it.', {'n': pos.accuracy.round()}),
    );
  }

  Future<void> _openMap() async {
    final s = _current;
    final ok = await launchUrl(
      Uri.parse('https://www.google.com/maps/search/?api=1&query=${s.lat},${s.lng}'),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) _toast(tr('Could not open the map.'));
  }

  Future<void> _pickTime(int weekday, {required bool start}) async {
    final h = _draft.hours[weekday]!;
    final minutes = start ? h.start : h.end;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (picked == null) return;
    final value = picked.hour * 60 + picked.minute;
    setState(() {
      _draft = _draft.copyWith(
        hours: {..._draft.hours, weekday: start ? DayHours(value, h.end) : DayHours(h.start, value)},
      );
    });
  }

  void _setOpen(int weekday, bool open) {
    setState(() {
      _draft = _draft.copyWith(
        hours: {
          ..._draft.hours,
          weekday: open ? (OfficeSettings.defaults.hours[weekday] ?? DayHours(510, 1050)) : null,
        },
      );
    });
  }

  Future<void> _addHoliday() async {
    final holiday = await showDialog<Holiday>(context: context, builder: (_) => const _HolidayDialog());
    if (holiday == null) return;
    if (_draft.holidayOn(holiday.date) != null) {
      _toast(tr('{date} is already a holiday.', {'date': formatDate(holiday.date)}));
      return;
    }
    setState(() {
      _draft = _draft.copyWith(
        holidays: [..._draft.holidays, holiday]..sort((a, b) => a.date.compareTo(b.date)),
      );
    });
  }

  void _removeHoliday(Holiday h) {
    setState(() => _draft = _draft.copyWith(holidays: [..._draft.holidays]..remove(h)));
  }

  @override
  Widget build(BuildContext context) {
    final pad = MamsSpace.pagePadding(context);
    final desktop = MamsSpace.isDesktop(context);
    final office = _officePanel();
    final hours = _hoursPanel();
    final holidays = _holidaysPanel();
    return Form(
      key: _formKey,
      onChanged: () => setState(() {}),
      child: ListView(
        padding: EdgeInsets.all(pad),
        children: [
          if (Session.isDemo) ...[
            _Note(
              icon: LucideIcons.info,
              text: tr('This is the demo office. Changes here affect only the demo, never a real office.'),
            ),
            const SizedBox(height: MamsSpace.lg),
          ],
          if (_dirty) ...[_saveBar(), const SizedBox(height: MamsSpace.lg)],
          if (desktop)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    children: [
                      office,
                      const SizedBox(height: MamsSpace.xxl),
                      hours,
                    ],
                  ),
                ),
                const SizedBox(width: MamsSpace.xxl),
                Expanded(child: holidays),
              ],
            )
          else ...[
            office,
            const SizedBox(height: MamsSpace.xxl),
            hours,
            const SizedBox(height: MamsSpace.xxl),
            holidays,
          ],
        ],
      ),
    );
  }

  Widget _saveBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: MamsSpace.lg, vertical: MamsSpace.md),
      decoration: BoxDecoration(
        color: MamsColors.accent,
        borderRadius: BorderRadius.circular(MamsRadius.control),
        border: Border.all(color: MamsColors.gold.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.pencil, size: 16, color: MamsColors.onAccent),
          const SizedBox(width: MamsSpace.sm),
          Expanded(
            child: Text(
              tr('You have unsaved changes.'),
              style: MamsText.body(size: 13, weight: FontWeight.w500, color: MamsColors.onAccent),
            ),
          ),
          TextButton(onPressed: _saving ? null : () => _reset(_saved), child: Text(tr('Discard'))),
          const SizedBox(width: MamsSpace.xs),
          GoldButton(label: tr('Save changes'), loading: _saving, onPressed: _save),
        ],
      ),
    );
  }

  Widget _officePanel() {
    String? number(String? v, double min, double max, String problem) {
      final n = double.tryParse((v ?? '').trim());
      if (n == null || n < min || n > max) return problem;
      return null;
    }

    return MamsPanel(
      title: tr('Office'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _name,
            maxLength: 80,
            decoration: InputDecoration(labelText: tr('Office name'), counterText: ''),
            validator: (v) => (v ?? '').trim().isEmpty ? tr('Enter a name') : null,
          ),
          const SizedBox(height: MamsSpace.md),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _lat,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: InputDecoration(labelText: tr('Latitude')),
                  validator: (v) => number(v, -90, 90, tr('Enter a latitude')),
                ),
              ),
              const SizedBox(width: MamsSpace.md),
              Expanded(
                child: TextFormField(
                  controller: _lng,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: InputDecoration(labelText: tr('Longitude')),
                  validator: (v) => number(v, -180, 180, tr('Enter a longitude')),
                ),
              ),
            ],
          ),
          const SizedBox(height: MamsSpace.sm),
          Wrap(
            spacing: MamsSpace.sm,
            runSpacing: MamsSpace.sm,
            children: [
              OutlinedButton.icon(
                onPressed: _locating ? null : _useMyLocation,
                icon: _locating
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(LucideIcons.locateFixed, size: 18),
                label: Text(tr('Use this device\'s location')),
              ),
              OutlinedButton.icon(
                onPressed: _openMap,
                icon: const Icon(LucideIcons.map, size: 18),
                label: Text(tr('Check on a map')),
              ),
            ],
          ),
          const SizedBox(height: MamsSpace.lg),
          TextFormField(
            controller: _radius,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: tr('Check-in range (metres)'),
              helperText: tr(
                'Staff must be this close to the office to check in. 100 to 200 m suits most offices.',
              ),
              helperMaxLines: 2,
            ),
            validator: (v) => number(v, 20, 5000, tr('Enter a range from 20 to 5000 m')),
          ),
        ],
      ),
    );
  }

  Widget _hoursPanel() {
    final muted = MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText);
    Widget time(int weekday, {required bool start}) {
      final h = _draft.hours[weekday]!;
      return OutlinedButton(
        onPressed: () => _pickTime(weekday, start: start),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: MamsSpace.md),
          minimumSize: const Size(0, 36),
        ),
        child: Text(WorkingHours.formatMinutes(start ? h.start : h.end)),
      );
    }

    return MamsPanel(
      title: tr('Office hours'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DividedColumn(
            children: [
              for (var d = 1; d <= 7; d++)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: MamsSpace.sm),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 96,
                        child: Text(weekdayName(d), style: MamsText.body(weight: FontWeight.w500)),
                      ),
                      Switch(
                        value: _draft.hours[d] != null,
                        onChanged: (open) => _setOpen(d, open),
                        activeTrackColor: MamsColors.gold,
                      ),
                      SizedBox(width: MamsSpace.sm),
                      Expanded(
                        child: _draft.hours[d] == null
                            ? Text(tr('Closed'), style: muted)
                            : Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: MamsSpace.xs,
                                children: [
                                  time(d, start: true),
                                  Text(tr('to'), style: muted),
                                  time(d, start: false),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          SizedBox(height: MamsSpace.md),
          _Note(
            icon: LucideIcons.timerReset,
            text: tr(
              'A check-in after the opening time is Late. Changing the hours changes how past days show too.',
            ),
          ),
        ],
      ),
    );
  }

  Widget _holidaysPanel() {
    final today = DateTime.now();
    final startOfToday = DateTime(today.year, today.month, today.day);
    final upcoming = _draft.holidays.where((h) => !h.date.isBefore(startOfToday)).toList();
    final past = _draft.holidays.where((h) => h.date.isBefore(startOfToday)).toList();
    Widget row(Holiday h, {bool faded = false}) {
      final color = faded ? MamsColors.mutedText : MamsColors.foreground;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: MamsSpace.xs),
        child: Row(
          children: [
            Container(
              width: 44,
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: faded ? MamsColors.muted : MamsColors.accent,
                borderRadius: BorderRadius.circular(MamsRadius.input),
              ),
              child: Column(
                children: [
                  Text(
                    formatDayShortMonth(h.date).split(' ').last.toUpperCase(),
                    style: MamsText.body(size: 10, weight: FontWeight.w600, color: color),
                  ),
                  Text('${h.date.day}', style: MamsText.display(size: 16, color: color)),
                ],
              ),
            ),
            SizedBox(width: MamsSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    h.name,
                    style: MamsText.body(weight: FontWeight.w600, color: color),
                  ),
                  Text(
                    '${weekdayName(h.date.weekday)}${h.date.year == today.year ? '' : ', ${h.date.year}'}',
                    style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: tr('Remove {name}', {'name': h.name}),
              onPressed: () => _removeHoliday(h),
              icon: Icon(LucideIcons.trash2, size: 18, color: MamsColors.mutedText),
            ),
          ],
        ),
      );
    }

    return MamsPanel(
      title: tr('Public holidays'),
      trailing: GoldButton(label: tr('Add'), icon: LucideIcons.plus, onPressed: _addHoliday),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_draft.holidays.isEmpty)
            EmptyState(
              icon: LucideIcons.calendarHeart,
              title: tr('No holidays yet'),
              message: tr('Add the days the office is closed. They won\'t count as absences.'),
            )
          else ...[
            if (upcoming.isEmpty)
              Text(
                tr('No holidays coming up.'),
                style: MamsText.body(size: 13, weight: FontWeight.w400, color: MamsColors.mutedText),
              ),
            for (final h in upcoming) row(h),
            if (past.isNotEmpty) ...[
              SizedBox(height: MamsSpace.md),
              Text(
                tr('PAST'),
                style: MamsText.body(size: 11, weight: FontWeight.w600, color: MamsColors.mutedText),
              ),
              for (final h in past.reversed) row(h, faded: true),
            ],
          ],
          SizedBox(height: MamsSpace.md),
          _Note(
            icon: LucideIcons.calendarCheck,
            text: tr('Holidays show on every calendar and are left out of absences and reports.'),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(MamsSpace.md),
      decoration: BoxDecoration(
        color: MamsColors.muted,
        borderRadius: BorderRadius.circular(MamsRadius.control),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: MamsColors.mutedText),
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

/// Asks for a holiday's date and name.
class _HolidayDialog extends StatefulWidget {
  const _HolidayDialog();

  @override
  State<_HolidayDialog> createState() => _HolidayDialogState();
}

class _HolidayDialogState extends State<_HolidayDialog> {
  final _name = TextEditingController();
  DateTime? _date;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _submit() {
    final name = _name.text.trim();
    if (_date == null || name.isEmpty) {
      setState(() => _error = _date == null ? tr('Pick the date.') : tr('Enter the holiday\'s name.'));
      return;
    }
    Navigator.of(context).pop(Holiday(DateTime(_date!.year, _date!.month, _date!.day), name));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Add a public holiday'), style: MamsText.display(size: 20)),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(LucideIcons.calendar, size: 18),
              label: Text(_date == null ? tr('Pick the date') : formatLongDate(_date!)),
            ),
            const SizedBox(height: MamsSpace.md),
            TextField(
              controller: _name,
              maxLength: 60,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: tr('Name'),
                hintText: tr('e.g. Hari Raya Aidilfitri'),
                counterText: '',
              ),
              onSubmitted: (_) => _submit(),
            ),
            if (_error != null) ...[
              const SizedBox(height: MamsSpace.sm),
              Text(
                _error!,
                style: MamsText.body(size: 13, weight: FontWeight.w400, color: MamsColors.danger),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Cancel'))),
        GoldButton(label: tr('Add holiday'), onPressed: _submit),
      ],
    );
  }
}
