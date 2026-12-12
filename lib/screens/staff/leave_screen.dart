import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/language.dart';
import '../../services/leave_attachments.dart';
import '../../services/session.dart';
import '../../utils/formatters.dart';
import '../../widgets/attachment_viewer.dart';
import '../../widgets/attendance_row.dart' show EmptyState, DividedColumn;
import '../../widgets/ui/ui.dart';

class LeaveScreen extends StatefulWidget {
  const LeaveScreen({super.key});

  @override
  State<LeaveScreen> createState() => _LeaveScreenState();
}

class _LeaveScreenState extends State<LeaveScreen> {
  String? selectedLeaveType = 'Annual Leave';
  DateTime? startDate;
  DateTime? endDate;
  final List<String> leaveTypes = ['Annual Leave', 'Compassionate Leave'];

  /// The picked file, already resized to fit (see [LeaveAttachments]).
  PreparedAttachment? _attachment;
  bool _preparingFile = false;

  // Live leave history and balances
  List<Map<String, dynamic>> leaveHistory = [];
  Map<String, int> leaveBalances = {'Annual': 0, 'Compassionate': 0};

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _leaveSub;
  StreamSubscription? _balanceSub; // Real-time balance updates
  String _staffName = '';
  bool _submitting = false;
  final _reasonController = TextEditingController();

  Future<void> _pickFile() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        withData: true,
        type: FileType.custom,
        allowedExtensions: LeaveAttachments.allowedExtensions,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      if (file.size > LeaveAttachments.maxPickBytes) {
        messenger.showSnackBar(
          SnackBar(content: Text(tr('That file is too large. Please choose one under 25 MB.'))),
        );
        return;
      }

      setState(() => _preparingFile = true);
      final prepared = await LeaveAttachments.prepare(file);
      if (!mounted) return;
      setState(() => _attachment = prepared);
    } on AttachmentException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(tr('File selection failed: {error}', {'error': e}))));
    } finally {
      if (mounted) setState(() => _preparingFile = false);
    }
  }

  Future<void> _submitLeaveRequest() async {
    if (selectedLeaveType == null || startDate == null || endDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Please choose the From and To dates'))),
      );
      return;
    }
    if (_reasonController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Please briefly explain your leave'))),
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('You must be signed in to submit a leave')),
        ),
      );
      return;
    }

    if (_submitting) return;
    // Validate balance before submitting
    final daysRequested = _dayCount(startDate!, endDate!);
    final balanceKey = _keyFor(selectedLeaveType);
    final available = _available(balanceKey);

    if (available < daysRequested) {
      final hasPending = available < (leaveBalances[balanceKey] ?? 0);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              hasPending
                  ? tr('Not enough {type} leave. Available: {available} (some days are already in pending requests), requested: {requested}.')
                  : tr('Not enough {type} leave. Available: {available}, requested: {requested}.'),
              {
                'type': leaveTypeName(balanceKey).toLowerCase(),
                'available': daysText(available),
                'requested': daysText(daysRequested),
              },
            ),
          ),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final leaveRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('leaveRequests')
          .doc();
      final file = _attachment;

      // The request and its attachment are written in one batch, so a request
      // never ends up half-saved with a missing file.
      final batch = FirebaseFirestore.instance.batch();
      final attachmentId =
          file == null ? null : LeaveAttachments.addToBatch(batch, leaveRef, file);

      batch.set(leaveRef, {
        'staffId': user.uid,
        'staffName': _staffName.isNotEmpty
            ? _staffName
            : (user.displayName ?? user.email ?? user.uid),
        'leaveType': selectedLeaveType,
        'startDate': startDate!.toIso8601String(),
        'endDate': endDate!.toIso8601String(),
        'reason': _reasonController.text.trim(),
        'attachmentId': attachmentId,
        'attachmentName': file?.name,
        'attachmentType': file?.contentType,
        'attachmentSize': file?.bytes.length,
        'attachmentStatus': file == null ? null : 'uploaded',
        'status': 'Pending',
        'adminComment': null,
        'appliedDate': DateTime.now().toIso8601String(),
        'approvedDate': null,
        'createdAt': DateTime.now().toIso8601String(),
        'updatedAt': null,
        ...Session.demoField,
      });
      await batch.commit();

      if (mounted) {
        setState(() {
          selectedLeaveType = 'Annual Leave';
          startDate = null;
          endDate = null;
          _attachment = null;
        });
        _reasonController.clear();
      }
      messenger.showSnackBar(SnackBar(content: Text(tr('Leave request submitted'))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(tr('Submit failed: {error}', {'error': e}))));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // Balances are set by the admin (the security rules don't let staff
    // change them), so this only listens.
    _balanceSub = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((doc) {
          if (!mounted) return;
          final data = doc.data() ?? const {};
          final balances = (data['leaveBalances'] as Map?) ?? const {};
          int read(String key) {
            final n = (balances[key] as num?)?.toInt() ?? 0;
            return n < 0 ? 0 : n;
          }

          setState(() {
            _staffName = (data['name'] ?? data['displayName'] ?? '').toString();
            leaveBalances = {
              'Annual': read('Annual'),
              'Compassionate': read('Compassionate'),
            };
          });
        }, onError: (Object e) => debugPrint('Leave balance listener: $e'));

    // subscribe to leaveRequests collection for this user
    _leaveSub = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('leaveRequests')
        .orderBy('appliedDate', descending: true)
        .snapshots()
        .listen((snapshot) {
          if (mounted) {
            setState(() {
              leaveHistory = snapshot.docs.map((d) {
                final m = d.data();
                final startDateStr = m['startDate'] as String?;
                final endDateStr = m['endDate'] as String?;
                DateTime? startDate, endDate;
                if (startDateStr != null) {
                  try {
                    startDate = DateTime.parse(startDateStr);
                  } catch (e) {
                    startDate = null;
                  }
                }
                if (endDateStr != null) {
                  try {
                    endDate = DateTime.parse(endDateStr);
                  } catch (e) {
                    endDate = null;
                  }
                }
                String formatApplied(String raw) {
                  if (raw.isEmpty) return '';
                  try {
                    final dt = DateTime.parse(raw);
                    return formatDate(dt);
                  } catch (_) {
                    return raw.split('T').first;
                  }
                }

                return {
                  'dateRange': (startDate != null && endDate != null)
                      ? formatDateRange(startDate, endDate)
                      : '${startDateStr ?? ''} - ${endDateStr ?? ''}',
                  'leaveType': m['leaveType'] ?? '',
                  'status': m['status'] ?? '',
                  'dayCount': (startDate != null && endDate != null)
                      ? _dayCount(startDate, endDate)
                      : 0,
                  'startYear': startDate?.year,
                  'reason': (m['reason'] ?? '').toString(),
                  'start': startDate,
                  'end': endDate,
                  'appliedDate': formatApplied(m['appliedDate'] ?? ''),
                  'ref': d.reference,
                  'attachmentId': m['attachmentId'],
                  'attachmentUrl': m['attachmentUrl'],
                  'attachmentName':
                      m['attachmentName'] ??
                      (m['attachmentUrl'] != null
                          ? (m['attachmentUrl'] as String).split('/').last
                          : null),
                };
              }).toList();
            });
          }
        }, onError: (Object e) => debugPrint('Leave history listener: $e'));
  }

  @override
  void dispose() {
    _leaveSub?.cancel();
    _balanceSub?.cancel();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _openAttachment(Map<String, dynamic> leave) => openLeaveAttachment(
        context,
        leaveRef: leave['ref'] as DocumentReference,
        attachmentId: leave['attachmentId'] as String?,
        legacyUrl: leave['attachmentUrl'] as String?,
        name: leave['attachmentName'] as String?,
      );


  /// Calendar days from start to end, both included.
  static int _dayCount(DateTime start, DateTime end) =>
      DateTime(end.year, end.month, end.day)
          .difference(DateTime(start.year, start.month, start.day))
          .inDays +
      1;

  int? get _daysRequested =>
      (startDate != null && endDate != null) ? _dayCount(startDate!, endDate!) : null;

  static String _keyFor(String? leaveType) =>
      (leaveType ?? '').toLowerCase().contains('compassionate') ? 'Compassionate' : 'Annual';

  /// Balance minus days already asked for in requests still waiting for a
  /// decision, so several pending requests can't add up to more than is left.
  int _available(String key) {
    var pending = 0;
    for (final l in leaveHistory) {
      if (l['status'] == 'Pending' && _keyFor(l['leaveType']?.toString()) == key) {
        pending += (l['dayCount'] as int?) ?? 0;
      }
    }
    final left = (leaveBalances[key] ?? 0) - pending;
    return left < 0 ? 0 : left;
  }

  Future<void> _pickStart() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: startDate ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      startDate = picked;
      // Keep the range valid if the new start is after the chosen end.
      if (endDate != null && endDate!.isBefore(picked)) endDate = null;
    });
  }

  Future<void> _pickEnd() async {
    final now = DateTime.now();
    final first = startDate ?? DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: endDate ?? first,
      firstDate: first,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => endDate = picked);
  }

  /// "21 Dec – 23 Dec", "1 Dec", with the year only when it isn't this year.
  static String _shortRange(DateTime start, DateTime end) {
    final thisYear = DateTime.now().year;
    String f(DateTime d) =>
        d.year == thisYear ? formatDayShortMonth(d) : '${formatDayShortMonth(d)} ${d.year}';
    return DateUtils.isSameDay(start, end) ? f(start) : '${f(start)} – ${f(end)}';
  }

  /// Days of approved leave this year, per balance type.
  int _usedThisYear(String key) {
    final year = DateTime.now().year;
    var used = 0;
    for (final l in leaveHistory) {
      if (l['status'] == 'Approved' &&
          l['startYear'] == year &&
          _keyFor(l['leaveType']?.toString()) == key) {
        used += (l['dayCount'] as int?) ?? 0;
      }
    }
    return used;
  }

  @override
  Widget build(BuildContext context) {
    final pad = MamsSpace.pagePadding(context);
    final desktop = MamsSpace.isDesktop(context);
    final form = _formPanel();
    final history = _historyPanel();
    return ListView(
      padding: EdgeInsets.all(pad),
      children: [
        _balanceCards(),
        const SizedBox(height: MamsSpace.xxl),
        if (desktop)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 10, child: form),
              const SizedBox(width: MamsSpace.xxl),
              Expanded(flex: 13, child: history),
            ],
          )
        else ...[
          form,
          const SizedBox(height: MamsSpace.xxl),
          history,
        ],
      ],
    );
  }

  Widget _balanceCards() {
    final cards = [
      for (final key in const ['Annual', 'Compassionate'])
        _BalanceCard(
          type: key,
          left: leaveBalances[key] ?? 0,
          used: _usedThisYear(key),
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 560) {
          return Column(
            children: [cards[0], const SizedBox(height: MamsSpace.lg), cards[1]],
          );
        }
        return Row(
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: MamsSpace.lg),
            Expanded(child: cards[1]),
          ],
        );
      },
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: MamsSpace.sm),
        child: Text(text, style: MamsText.body(weight: FontWeight.w500)),
      );

  Widget _formPanel() {
    final days = _daysRequested;
    final balanceKey = _keyFor(selectedLeaveType);
    final balance = _available(balanceKey);
    final overBalance = days != null && days > balance;

    return MamsPanel(
      title: tr('New application'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: MamsSpace.sm,
            runSpacing: MamsSpace.sm,
            children: [
              for (final type in leaveTypes)
                _TypeChip(
                  label: leaveTypeName(type),
                  selected: selectedLeaveType == type,
                  onTap: () => setState(() => selectedLeaveType = type),
                ),
            ],
          ),
          const SizedBox(height: MamsSpace.lg),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label(tr('From')),
                    _DateField(value: startDate, hint: tr('Select'), onTap: _pickStart),
                  ],
                ),
              ),
              const SizedBox(width: MamsSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label(tr('To')),
                    _DateField(value: endDate, hint: tr('Select'), onTap: _pickEnd),
                  ],
                ),
              ),
            ],
          ),
          if (days != null) ...[
            const SizedBox(height: MamsSpace.sm),
            Text(
              '${daysText(days)} · ${overBalance ? tr('only {n} left', {'n': balance}) : tr('{n} left after this', {'n': balance - days})}',
              style: MamsText.body(
                size: 12,
                weight: FontWeight.w500,
                color: overBalance ? MamsColors.danger : MamsColors.mutedText,
              ),
            ),
          ],
          const SizedBox(height: MamsSpace.lg),
          _label(tr('Reason')),
          TextField(
            controller: _reasonController,
            minLines: 3,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(hintText: tr('Briefly explain your leave')),
          ),
          const SizedBox(height: MamsSpace.lg),
          _label(tr('Attachment (optional)')),
          _attachmentPicker(),
          const SizedBox(height: MamsSpace.lg),
          GoldButton(
            label: _submitting ? tr('Submitting…') : tr('Submit request'),
            icon: LucideIcons.plus,
            loading: _submitting,
            expand: true,
            onPressed: _preparingFile ? null : _submitLeaveRequest,
          ),
        ],
      ),
    );
  }

  Widget _attachmentPicker() {
    final muted = MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText);

    if (_preparingFile) {
      return Container(
        padding: const EdgeInsets.all(MamsSpace.md),
        decoration: BoxDecoration(
          color: MamsColors.muted,
          borderRadius: BorderRadius.circular(MamsRadius.input),
        ),
        child: Row(
          children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: MamsSpace.md),
            Expanded(child: Text(tr('Preparing file…'), style: MamsText.body(size: 13, weight: FontWeight.w600))),
          ],
        ),
      );
    }

    final file = _attachment;
    if (file != null) {
      final isPdf = file.contentType == 'application/pdf';
      final detail = file.wasResized
          ? tr('{size} · resized from {original}', {
              'size': LeaveAttachments.formatSize(file.bytes.length),
              'original': LeaveAttachments.formatSize(file.originalSize!),
            })
          : LeaveAttachments.formatSize(file.bytes.length);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: MamsSpace.md, vertical: MamsSpace.sm),
        decoration: BoxDecoration(
          color: MamsColors.muted,
          borderRadius: BorderRadius.circular(MamsRadius.input),
          border: Border.all(color: MamsColors.border),
        ),
        child: Row(
          children: [
            if (isPdf)
              const IconTile(LucideIcons.fileText, size: 36)
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(file.bytes, width: 36, height: 36, fit: BoxFit.cover),
              ),
            const SizedBox(width: MamsSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    overflow: TextOverflow.ellipsis,
                    style: MamsText.body(size: 13, weight: FontWeight.w600),
                  ),
                  Text(detail, style: muted),
                ],
              ),
            ),
            IconButton(
              tooltip: tr('Remove file'),
              onPressed: () => setState(() => _attachment = null),
              icon: Icon(LucideIcons.x, size: 18, color: MamsColors.mutedText),
            ),
          ],
        ),
      );
    }

    return OutlinedButton.icon(
      onPressed: _pickFile,
      icon: const Icon(LucideIcons.paperclip, size: 16),
      label: Text(
        tr('Attach PDF or photo (e.g. medical certificate)'),
        overflow: TextOverflow.ellipsis,
        style: MamsText.body(size: 13, weight: FontWeight.w500, color: MamsColors.mutedText),
      ),
      style: OutlinedButton.styleFrom(
        alignment: Alignment.centerLeft,
        foregroundColor: MamsColors.mutedText,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(MamsRadius.input)),
      ),
    );
  }

  Widget _historyPanel() {
    return MamsPanel(
      title: tr('My requests'),
      child: leaveHistory.isEmpty
          ? EmptyState(
              icon: LucideIcons.calendarDays,
              title: tr('No leave requests yet'),
              message: tr('Requests you submit will appear here.'),
            )
          : DividedColumn(
              children: [
                for (final leave in leaveHistory) _LeaveRow(leave: leave, onOpenAttachment: _openAttachment),
              ],
            ),
    );
  }
}

/// Leave type option ("Annual", "Compassionate").
class _TypeChip extends StatelessWidget {
  const _TypeChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? MamsColors.accent : Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? MamsColors.gold : MamsColors.border),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: MamsSpace.lg, vertical: 6),
          child: Text(
            label,
            style: MamsText.body(
              weight: FontWeight.w500,
              color: selected ? MamsColors.onAccent : MamsColors.mutedText,
            ),
          ),
        ),
      ),
    );
  }
}

/// "Annual  7 / 15" with a gold progress bar and "8 days used".
class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.type, required this.left, required this.used});

  final String type;
  final int left;
  final int used;

  @override
  Widget build(BuildContext context) {
    final total = left + used;
    final fraction = total == 0 ? 0.0 : left / total;
    return Container(
      padding: const EdgeInsets.all(MamsSpace.xl),
      decoration: BoxDecoration(
        color: MamsColors.card,
        borderRadius: BorderRadius.circular(MamsRadius.card),
        border: Border.all(color: MamsColors.border),
        boxShadow: MamsShadows.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  leaveTypeName(type),
                  style: MamsText.body(weight: FontWeight.w500, color: MamsColors.mutedText),
                ),
              ),
              Text.rich(
                TextSpan(
                  text: '$left',
                  style: MamsText.display(size: 24),
                  children: [
                    TextSpan(
                      text: ' / $total',
                      style: MamsText.body(weight: FontWeight.w500, color: MamsColors.mutedText),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: MamsSpace.lg),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 8,
              child: Stack(
                children: [
                  Positioned.fill(child: ColoredBox(color: MamsColors.muted)),
                  FractionallySizedBox(
                    widthFactor: fraction.clamp(0.0, 1.0),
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
            tr('{days} used', {'days': daysText(used)}),
            style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText),
          ),
        ],
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({required this.value, required this.hint, required this.onTap});

  final DateTime? value;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(MamsRadius.control),
      child: InputDecorator(
        decoration: InputDecoration(
          prefixIcon: Icon(LucideIcons.calendar, size: 18, color: MamsColors.mutedText),
        ),
        child: Text(
          value == null ? hint : formatDate(value!),
          style: MamsText.body(
            weight: value == null ? FontWeight.w400 : FontWeight.w600,
            color: value == null ? MamsColors.mutedText : MamsColors.foreground,
          ),
        ),
      ),
    );
  }
}

class _LeaveRow extends StatelessWidget {
  const _LeaveRow({required this.leave, required this.onOpenAttachment});

  final Map<String, dynamic> leave;
  final void Function(Map<String, dynamic> leave) onOpenAttachment;

  @override
  Widget build(BuildContext context) {
    final hasAttachment = leave['attachmentId'] != null || leave['attachmentUrl'] != null;
    final type = leaveName((leave['leaveType'] ?? '').toString());
    final start = leave['start'] as DateTime?, end = leave['end'] as DateTime?;
    final range = start != null && end != null ? _LeaveScreenState._shortRange(start, end) : '';
    final reason = (leave['reason'] ?? '').toString();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: MamsSpace.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$type${range.isEmpty ? '' : ' · $range'}',
                  style: MamsText.body(weight: FontWeight.w500),
                ),
                if (reason.isNotEmpty)
                  Text(
                    reason,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MamsText.body(weight: FontWeight.w400, color: MamsColors.mutedText),
                  ),
                if (hasAttachment)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: InkWell(
                      onTap: () => onOpenAttachment(leave),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.paperclip, size: 12, color: MamsColors.onAccent),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              (leave['attachmentName'] ?? tr('View attachment')).toString(),
                              overflow: TextOverflow.ellipsis,
                              style: MamsText.body(size: 12, weight: FontWeight.w600, color: MamsColors.onAccent)
                                  .copyWith(decoration: TextDecoration.underline),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: MamsSpace.md),
          StatusPill.fromText((leave['status'] ?? 'Pending').toString()),
        ],
      ),
    );
  }
}
