import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/leave_attachments.dart';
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
  String? selectedLeaveType;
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
          const SnackBar(content: Text('That file is too large. Please choose one under 25 MB.')),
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
      messenger.showSnackBar(SnackBar(content: Text('File selection failed: $e')));
    } finally {
      if (mounted) setState(() => _preparingFile = false);
    }
  }

  Future<void> _submitLeaveRequest() async {
    if (selectedLeaveType == null || startDate == null || endDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please complete all required fields')),
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You must be signed in to submit a leave'),
        ),
      );
      return;
    }

    // Validate balance before submitting
    final daysRequested = endDate!.difference(startDate!).inDays + 1;
    final balanceKey = selectedLeaveType!.toLowerCase().contains('annual')
        ? 'Annual'
        : 'Compassionate';
    final currentBalance = leaveBalances[balanceKey] ?? 0;

    if (currentBalance < daysRequested) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Insufficient $balanceKey balance. Available: $currentBalance days, Requested: $daysRequested days',
            ),
          ),
        );
      }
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
        'staffName': user.displayName ?? user.email ?? user.uid,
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
      });
      await batch.commit();

      if (mounted) {
        setState(() {
          selectedLeaveType = null;
          startDate = null;
          endDate = null;
          _attachment = null;
        });
        _reasonController.clear();
      }
      messenger.showSnackBar(const SnackBar(content: Text('Leave request submitted')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Submit failed: $e')));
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

    try {
      // load leave balances from user doc; initialize defaults to 1 if not present
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (userDoc.exists) {
        final data = userDoc.data();
        if (data != null && data['leaveBalances'] is Map) {
          final Map balances = data['leaveBalances'];
          if (mounted) {
            setState(() {
              // Reset negative balances to default (1)
              final annualBalance = (balances['Annual'] as int?) ?? 1;
              final compassionateBalance =
                  (balances['Compassionate'] as int?) ?? 1;
              leaveBalances['Annual'] = annualBalance < 0 ? 1 : annualBalance;
              leaveBalances['Compassionate'] = compassionateBalance < 0
                  ? 1
                  : compassionateBalance;
            });
          }
          // Persist corrected balances if any were negative
          final annualBalance = (balances['Annual'] as int?) ?? 1;
          final compassionateBalance = (balances['Compassionate'] as int?) ?? 1;
          if (annualBalance < 0 || compassionateBalance < 0) {
            await FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .set({
                  'leaveBalances': {
                    'Annual': annualBalance < 0 ? 1 : annualBalance,
                    'Compassionate': compassionateBalance < 0
                        ? 1
                        : compassionateBalance,
                  },
                }, SetOptions(merge: true));
          }
        } else {
          // Initialize default balances if not present
          if (mounted) {
            setState(() {
              leaveBalances = {'Annual': 1, 'Compassionate': 1};
            });
          }
          await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
            'leaveBalances': {'Annual': 1, 'Compassionate': 1},
          }, SetOptions(merge: true));
        }
      } else {
        // Create user doc with default balances
        if (mounted) {
          setState(() {
            leaveBalances = {'Annual': 1, 'Compassionate': 1};
          });
        }
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'leaveBalances': {'Annual': 1, 'Compassionate': 1},
        });
      }
    } catch (e) {
      // e.g. the security rules refuse a balance write; balances still load below.
      debugPrint('Leave balance setup skipped: $e');
    }

    // Real-time listener for balance updates
    _balanceSub = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((doc) {
          if (mounted) {
            final balances = (doc.data()?['leaveBalances'] as Map?) ?? {};
            setState(() {
              leaveBalances = {
                'Annual': (balances['Annual'] as int?) ?? 1,
                'Compassionate': (balances['Compassionate'] as int?) ?? 1,
              };
            });
          }
        });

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
                  'days': (startDate != null && endDate != null)
                      ? _daysLabel(endDate.difference(startDate).inDays + 1)
                      : '',
                  'leaveType': m['leaveType'] ?? '',
                  'status': m['status'] ?? '',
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
        });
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


  static String _daysLabel(int n) => '$n day${n == 1 ? '' : 's'}';

  int? get _daysRequested =>
      (startDate != null && endDate != null) ? endDate!.difference(startDate!).inDays + 1 : null;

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

  @override
  Widget build(BuildContext context) {
    final pad = MamsSpace.pagePadding(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        final form = _formPanel();
        final history = _historyPanel();
        return ListView(
          padding: EdgeInsets.all(pad),
          children: [
            _balanceTiles(),
            const SizedBox(height: MamsSpace.xxl),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: form),
                  const SizedBox(width: MamsSpace.xxl),
                  Expanded(flex: 6, child: history),
                ],
              )
            else ...[
              form,
              const SizedBox(height: MamsSpace.lg),
              history,
            ],
          ],
        );
      },
    );
  }

  Widget _balanceTiles() {
    return Row(
      children: [
        Expanded(
          child: StatTile(
            label: 'Annual leave',
            value: '${leaveBalances['Annual'] ?? 0}',
            icon: LucideIcons.calendarDays,
            hint: 'Days left',
          ),
        ),
        const SizedBox(width: MamsSpace.lg),
        Expanded(
          child: StatTile(
            label: 'Compassionate',
            value: '${leaveBalances['Compassionate'] ?? 0}',
            icon: LucideIcons.heartHandshake,
            hint: 'Days left',
          ),
        ),
      ],
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: MamsSpace.sm),
        child: Text(text, style: MamsText.body(weight: FontWeight.w600)),
      );

  Widget _formPanel() {
    final days = _daysRequested;
    final balanceKey = (selectedLeaveType ?? '').toLowerCase().contains('annual') ? 'Annual' : 'Compassionate';
    final balance = leaveBalances[balanceKey] ?? 0;
    final overBalance = selectedLeaveType != null && days != null && days > balance;

    return MamsPanel(
      title: 'Apply for leave',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _label('Leave type'),
          DropdownButtonFormField<String>(
            initialValue: selectedLeaveType,
            hint: Text(
              'Select leave type',
              style: MamsText.body(weight: FontWeight.w400, color: MamsColors.mutedText),
            ),
            style: MamsText.body(weight: FontWeight.w600),
            icon: const Icon(LucideIcons.chevronDown, size: 18),
            borderRadius: BorderRadius.circular(MamsRadius.control),
            items: [
              for (final type in leaveTypes) DropdownMenuItem(value: type, child: Text(type)),
            ],
            onChanged: (value) => setState(() => selectedLeaveType = value),
          ),
          const SizedBox(height: MamsSpace.lg),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label('Start date'),
                    _DateField(value: startDate, hint: 'Select', onTap: _pickStart),
                  ],
                ),
              ),
              const SizedBox(width: MamsSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label('End date'),
                    _DateField(value: endDate, hint: 'Select', onTap: _pickEnd),
                  ],
                ),
              ),
            ],
          ),
          if (days != null) ...[
            const SizedBox(height: MamsSpace.sm),
            Text(
              selectedLeaveType == null
                  ? '${_daysLabel(days)} selected'
                  : '${_daysLabel(days)} · ${overBalance ? 'only $balance left' : '${balance - days} left after this'}',
              style: MamsText.body(
                size: 12,
                weight: FontWeight.w500,
                color: overBalance ? MamsColors.danger : MamsColors.mutedText,
              ),
            ),
          ],
          const SizedBox(height: MamsSpace.lg),
          _label('Reason (optional)'),
          TextField(
            controller: _reasonController,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'e.g. Family event in Kuching'),
          ),
          const SizedBox(height: MamsSpace.lg),
          _label('Attachment (optional)'),
          _attachmentPicker(),
          const SizedBox(height: MamsSpace.xxl),
          GoldButton(
            label: _submitting ? 'Submitting…' : 'Submit request',
            icon: LucideIcons.send,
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
        padding: const EdgeInsets.all(MamsSpace.lg),
        decoration: BoxDecoration(
          color: MamsColors.muted,
          borderRadius: BorderRadius.circular(MamsRadius.control),
        ),
        child: Row(
          children: [
            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: MamsSpace.md),
            Expanded(child: Text('Preparing file…', style: MamsText.body(size: 13, weight: FontWeight.w600))),
          ],
        ),
      );
    }

    final file = _attachment;
    if (file != null) {
      final isPdf = file.contentType == 'application/pdf';
      final detail = file.wasResized
          ? '${LeaveAttachments.formatSize(file.bytes.length)} · resized from ${LeaveAttachments.formatSize(file.originalSize!)}'
          : LeaveAttachments.formatSize(file.bytes.length);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: MamsSpace.md, vertical: MamsSpace.sm),
        decoration: BoxDecoration(
          color: MamsColors.muted,
          borderRadius: BorderRadius.circular(MamsRadius.control),
          border: Border.all(color: MamsColors.border),
        ),
        child: Row(
          children: [
            if (isPdf)
              const IconTile(LucideIcons.fileText, size: 40)
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(MamsRadius.chip),
                child: Image.memory(file.bytes, width: 40, height: 40, fit: BoxFit.cover),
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
              tooltip: 'Remove file',
              onPressed: () => setState(() => _attachment = null),
              icon: const Icon(LucideIcons.x, size: 18, color: MamsColors.mutedText),
            ),
          ],
        ),
      );
    }

    return InkWell(
      onTap: _pickFile,
      borderRadius: BorderRadius.circular(MamsRadius.control),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: MamsSpace.xl, horizontal: MamsSpace.lg),
        decoration: BoxDecoration(
          color: MamsColors.background,
          borderRadius: BorderRadius.circular(MamsRadius.control),
          border: Border.all(color: MamsColors.border, width: 1.5),
        ),
        child: Column(
          children: [
            const IconTile(LucideIcons.upload, size: 40),
            const SizedBox(height: MamsSpace.sm),
            Text('Attach a file', style: MamsText.body(weight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(
              'PDF up to ${LeaveAttachments.formatSize(LeaveAttachments.maxBytes)}, or a photo (resized automatically)',
              textAlign: TextAlign.center,
              style: muted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _historyPanel() {
    return MamsPanel(
      title: 'Your requests',
      child: leaveHistory.isEmpty
          ? const EmptyState(
              icon: LucideIcons.calendarDays,
              title: 'No leave requests yet',
              message: 'Requests you submit will appear here.',
            )
          : DividedColumn(
              children: [
                for (final leave in leaveHistory) _LeaveRow(leave: leave, onOpenAttachment: _openAttachment),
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
        decoration: const InputDecoration(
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
    final muted = MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText);
    final hasAttachment = leave['attachmentId'] != null || leave['attachmentUrl'] != null;
    final days = (leave['days'] ?? '').toString();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: MamsSpace.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const IconTile(LucideIcons.calendarDays, size: 36),
          const SizedBox(width: MamsSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${leave['leaveType'] ?? 'Leave'}${days.isEmpty ? '' : ' · $days'}',
                  style: MamsText.body(weight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text((leave['dateRange'] ?? '').toString(), style: muted),
                if ((leave['appliedDate'] ?? '').toString().isNotEmpty)
                  Text('Applied ${leave['appliedDate']}', style: muted),
                if (hasAttachment)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: InkWell(
                      onTap: () => onOpenAttachment(leave),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.paperclip, size: 12, color: MamsColors.onAccent),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              (leave['attachmentName'] ?? 'View attachment').toString(),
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
          const SizedBox(width: MamsSpace.sm),
          StatusPill.fromText((leave['status'] ?? 'Pending').toString()),
        ],
      ),
    );
  }
}
