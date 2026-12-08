import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/admin_data.dart';
import '../../services/staff_admin.dart';
import '../../widgets/attendance_row.dart' show EmptyState, DividedColumn;
import '../../widgets/ui/ui.dart';

/// Admin "Staff": every staff account with add, edit, password reset and
/// remove.
class StaffTab extends StatefulWidget {
  const StaffTab({super.key, required this.data});

  final AdminData data;

  @override
  State<StaffTab> createState() => _StaffTabState();
}

class _StaffTabState extends State<StaffTab> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toast(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _add() async {
    final message = await showDialog<String>(
      context: context,
      builder: (_) => const _CreateStaffDialog(),
    );
    if (message != null && mounted) _toast(message);
  }

  Future<void> _edit(StaffMember s) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _EditStaffDialog(staff: s),
    );
    if (saved == true && mounted) _toast('Saved ${s.name}\'s details.');
  }

  Future<void> _reset(StaffMember s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send password reset?'),
        content: Text(
          '${s.name} will get an email at ${s.email} with a link to choose a new password.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          GoldButton(label: 'Send email', icon: LucideIcons.mail, onPressed: () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (ok != true) return;
    final error = await StaffAdmin.sendPasswordReset(s);
    if (mounted) _toast(error ?? 'Reset link sent to ${s.email}.');
  }

  Future<void> _remove(StaffMember s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${s.name}?'),
        content: const Text(
          'This deletes their profile, attendance and leave records, and they can no longer '
          'sign in. It can\'t be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          DangerOutlineButton(
            label: 'Remove',
            icon: LucideIcons.trash2,
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (ok != true) return;
    _toast('Removing ${s.name}…');
    final error = await StaffAdmin.remove(s);
    if (mounted) _toast(error ?? '${s.name} was removed.');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.data,
      builder: (context, _) {
        final data = widget.data;
        final pad = MamsSpace.pagePadding(context);
        final q = _query.trim().toLowerCase();
        final list = q.isEmpty
            ? data.staff
            : data.staff
                .where((s) =>
                    s.name.toLowerCase().contains(q) ||
                    s.staffId.toLowerCase().contains(q) ||
                    s.department.toLowerCase().contains(q) ||
                    s.email.toLowerCase().contains(q))
                .toList();

        Widget body;
        if (!data.staffLoaded) {
          body = const Padding(
            padding: EdgeInsets.all(MamsSpace.lg),
            child: Center(child: CircularProgressIndicator()),
          );
        } else if (data.staffError != null) {
          body = EmptyState(
            icon: LucideIcons.triangleAlert,
            title: 'Staff could not load',
            message: data.staffError,
          );
        } else if (data.staff.isEmpty) {
          body = const EmptyState(
            icon: LucideIcons.userPlus,
            title: 'No staff yet',
            message: 'Add your first staff member to get started.',
          );
        } else if (list.isEmpty) {
          body = EmptyState(icon: LucideIcons.searchX, title: 'No staff match "$_query"');
        } else {
          body = DividedColumn(
            children: [
              for (final s in list)
                _StaffRow(
                  staff: s,
                  onEdit: () => _edit(s),
                  onReset: () => _reset(s),
                  onRemove: () => _remove(s),
                ),
            ],
          );
        }

        return ListView(
          padding: EdgeInsets.all(pad),
          children: [
            MamsPanel(
              title: 'Staff accounts',
              trailing: GoldButton(label: 'Add staff', icon: LucideIcons.userPlus, onPressed: _add),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (data.staff.length > 5) ...[
                    TextField(
                      controller: _search,
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(
                        hintText: 'Search by name, ID, department or email',
                        prefixIcon: Icon(LucideIcons.search, size: 18, color: MamsColors.mutedText),
                      ),
                    ),
                    const SizedBox(height: MamsSpace.sm),
                  ],
                  body,
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StaffRow extends StatelessWidget {
  const _StaffRow({
    required this.staff,
    required this.onEdit,
    required this.onReset,
    required this.onRemove,
  });

  final StaffMember staff;
  final VoidCallback onEdit;
  final VoidCallback onReset;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final s = staff;
    final muted = MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText);
    final balances = 'Annual ${s.annual} · Compassionate ${s.compassionate}';
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        return InkWell(
          onTap: onEdit,
          borderRadius: BorderRadius.circular(MamsRadius.chip),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: MamsSpace.md),
            child: Row(
              children: [
                AvatarInitials(s.name),
                const SizedBox(width: MamsSpace.md),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.name, overflow: TextOverflow.ellipsis, style: MamsText.body(weight: FontWeight.w600)),
                      Text(
                        [
                          if (s.staffId.isNotEmpty) 'ID ${s.staffId}',
                          if (s.department.isNotEmpty) s.department,
                        ].join(' · '),
                        overflow: TextOverflow.ellipsis,
                        style: muted,
                      ),
                      if (!wide) Text(balances, overflow: TextOverflow.ellipsis, style: muted),
                    ],
                  ),
                ),
                if (wide) ...[
                  Expanded(
                    flex: 3,
                    child: Text(s.email, overflow: TextOverflow.ellipsis, style: muted),
                  ),
                  Expanded(flex: 3, child: Text(balances, style: muted)),
                ],
                PopupMenuButton<String>(
                  tooltip: 'Actions',
                  icon: const Icon(LucideIcons.ellipsisVertical, size: 18, color: MamsColors.mutedText),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(MamsRadius.control)),
                  color: MamsColors.card,
                  onSelected: (v) => switch (v) {
                    'edit' => onEdit(),
                    'reset' => onReset(),
                    _ => onRemove(),
                  },
                  itemBuilder: (_) => [
                    _item('edit', LucideIcons.pencil, 'Edit details & leave'),
                    _item('reset', LucideIcons.keyRound, 'Send password reset'),
                    _item('remove', LucideIcons.trash2, 'Remove staff', danger: true),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  PopupMenuItem<String> _item(String value, IconData icon, String label, {bool danger = false}) {
    final color = danger ? MamsColors.danger : MamsColors.foreground;
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: MamsSpace.md),
          Text(label, style: MamsText.body(color: color)),
        ],
      ),
    );
  }
}

String? _daysError(String? v) {
  final n = int.tryParse((v ?? '').trim());
  if (n == null || n < 0 || n > 365) return '0 to 365';
  return null;
}

final _digitsOnly = [FilteringTextInputFormatter.digitsOnly];

/// Form for a new staff account. Stays open with the error if creating fails;
/// closes with a success message.
class _CreateStaffDialog extends StatefulWidget {
  const _CreateStaffDialog();

  @override
  State<_CreateStaffDialog> createState() => _CreateStaffDialogState();
}

class _CreateStaffDialogState extends State<_CreateStaffDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _staffId = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _department = TextEditingController();
  final _annual = TextEditingController(text: '8');
  final _compassionate = TextEditingController(text: '3');
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _staffId, _email, _password, _department, _annual, _compassionate]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final staff = NewStaff(
      name: _name.text.trim(),
      staffId: _staffId.text.trim(),
      email: _email.text.trim().toLowerCase(),
      password: _password.text,
      department: _department.text.trim(),
      annualDays: int.parse(_annual.text.trim()),
      compassionateDays: int.parse(_compassionate.text.trim()),
    );
    final error = await StaffAdmin.create(staff);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop('Account created. ${staff.name} can sign in with Staff ID ${staff.staffId}.');
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _FormDialog(
      title: 'Add staff',
      formKey: _formKey,
      busy: _busy,
      error: _error,
      submitLabel: 'Create account',
      onSubmit: _submit,
      fields: [
        TextFormField(
          controller: _name,
          enabled: !_busy,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Full name'),
          validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the staff name' : null,
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: _staffId,
                enabled: !_busy,
                decoration: const InputDecoration(labelText: 'Staff ID', hintText: 'e.g. 1002'),
                validator: (v) => StaffAdmin.idPattern.hasMatch((v ?? '').trim())
                    ? null
                    : 'Letters, numbers, - or _',
              ),
            ),
            const SizedBox(width: MamsSpace.md),
            Expanded(
              child: TextFormField(
                controller: _department,
                enabled: !_busy,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Department', hintText: 'Optional'),
              ),
            ),
          ],
        ),
        TextFormField(
          controller: _email,
          enabled: !_busy,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Email', hintText: 'Used for password resets'),
          validator: (v) =>
              StaffAdmin.emailPattern.hasMatch((v ?? '').trim()) ? null : 'Enter a valid email',
        ),
        TextFormField(
          controller: _password,
          enabled: !_busy,
          obscureText: _obscure,
          decoration: InputDecoration(
            labelText: 'Temporary password',
            suffixIcon: IconButton(
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(_obscure ? LucideIcons.eyeOff : LucideIcons.eye, size: 18),
            ),
          ),
          validator: (v) => (v ?? '').length < 6 ? 'At least 6 characters' : null,
        ),
        _BalanceFields(annual: _annual, compassionate: _compassionate, enabled: !_busy),
      ],
    );
  }
}

/// Edit name, department and leave balances.
class _EditStaffDialog extends StatefulWidget {
  const _EditStaffDialog({required this.staff});

  final StaffMember staff;

  @override
  State<_EditStaffDialog> createState() => _EditStaffDialogState();
}

class _EditStaffDialogState extends State<_EditStaffDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.staff.name);
  late final _department = TextEditingController(text: widget.staff.department);
  late final _annual = TextEditingController(text: '${widget.staff.annual}');
  late final _compassionate = TextEditingController(text: '${widget.staff.compassionate}');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _department, _annual, _compassionate]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await StaffAdmin.update(
      widget.staff,
      name: _name.text.trim(),
      department: _department.text.trim(),
      annual: int.parse(_annual.text.trim()),
      compassionate: int.parse(_compassionate.text.trim()),
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.staff;
    return _FormDialog(
      title: 'Edit ${s.name}',
      subtitle: 'Staff ID ${s.staffId.isEmpty ? '—' : s.staffId} · ${s.email}',
      formKey: _formKey,
      busy: _busy,
      error: _error,
      submitLabel: 'Save',
      onSubmit: _submit,
      fields: [
        TextFormField(
          controller: _name,
          enabled: !_busy,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Full name'),
          validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the staff name' : null,
        ),
        TextFormField(
          controller: _department,
          enabled: !_busy,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Department'),
        ),
        _BalanceFields(annual: _annual, compassionate: _compassionate, enabled: !_busy, label: 'Leave days left'),
      ],
    );
  }
}

class _BalanceFields extends StatelessWidget {
  const _BalanceFields({
    required this.annual,
    required this.compassionate,
    required this.enabled,
    this.label = 'Starting leave days',
  });

  final TextEditingController annual;
  final TextEditingController compassionate;
  final bool enabled;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: MamsText.body(size: 13, weight: FontWeight.w500, color: MamsColors.mutedText)),
        const SizedBox(height: MamsSpace.sm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: annual,
                enabled: enabled,
                keyboardType: TextInputType.number,
                inputFormatters: _digitsOnly,
                decoration: const InputDecoration(labelText: 'Annual'),
                validator: _daysError,
              ),
            ),
            const SizedBox(width: MamsSpace.md),
            Expanded(
              child: TextFormField(
                controller: compassionate,
                enabled: enabled,
                keyboardType: TextInputType.number,
                inputFormatters: _digitsOnly,
                decoration: const InputDecoration(labelText: 'Compassionate'),
                validator: _daysError,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Shared dialog frame: title, fields with spacing, error line and actions.
class _FormDialog extends StatelessWidget {
  const _FormDialog({
    required this.title,
    required this.formKey,
    required this.busy,
    required this.error,
    required this.submitLabel,
    required this.onSubmit,
    required this.fields,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final GlobalKey<FormState> formKey;
  final bool busy;
  final String? error;
  final String submitLabel;
  final VoidCallback onSubmit;
  final List<Widget> fields;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: MamsSpace.lg, vertical: MamsSpace.xxl),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: MamsText.display(size: 20)),
          if (subtitle != null)
            Text(subtitle!, style: MamsText.body(size: 13, weight: FontWeight.w400, color: MamsColors.mutedText)),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < fields.length; i++) ...[
                  if (i > 0) const SizedBox(height: MamsSpace.md),
                  fields[i],
                ],
                if (error != null) ...[
                  const SizedBox(height: MamsSpace.md),
                  Text(error!, style: MamsText.body(size: 13, weight: FontWeight.w500, color: MamsColors.danger)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        GoldButton(label: submitLabel, loading: busy, onPressed: onSubmit),
      ],
    );
  }
}
