import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../models/attendance_record.dart';
import '../../services/attendance_database.dart';
import '../../services/working_hours.dart';
import '../../utils/formatters.dart';
import '../../widgets/attendance_row.dart';
import '../../widgets/ui/ui.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final AttendanceDatabase _attendanceDb = AttendanceDatabase();
  List<AttendanceRecord> _history = [];
  bool _loadingHistory = true;
  String? _historyError;

  bool _loadingProfile = true;
  String? _profileError;

  String name = '';
  String staffId = '';
  String role = '';
  String email = '';
  String department = '';
  String joinDate = '';
  String status = '';

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadHistory();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _loadingProfile = true;
      _profileError = null;
    });
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) {
        setState(() {
          _loadingProfile = false;
          _profileError = 'Not signed in';
        });
        return;
      }

      final usersColl = FirebaseFirestore.instance.collection('users');
      final upperUsersColl = FirebaseFirestore.instance.collection('Users');
      DocumentSnapshot<Map<String, dynamic>> snap = await usersColl.doc(uid).get();
      if (!snap.exists) {
        snap = await upperUsersColl.doc(uid).get();
      }
      final data = snap.data() ?? {};
      if (!mounted) return;

      setState(() {
        name = (data['name'] ?? data['fullName'] ?? data['staffName'] ?? data['email'] ?? '').toString();
        staffId = (data['staffId'] ?? data['employeeId'] ?? data['userID'] ?? '').toString();
        role = (data['role'] ?? 'staff').toString();
        email = (data['email'] ?? FirebaseAuth.instance.currentUser?.email ?? '').toString();
        department = (data['department'] ?? '').toString();
        // Prefer explicit joinDate/createdAt fields, fall back to auth creation time
        final createdAtField = data['joinDate'] ?? data['createdAt'];
        if (createdAtField != null) {
          try {
            if (createdAtField is Timestamp) {
              joinDate = formatDate(createdAtField.toDate());
            } else if (createdAtField is String) {
              joinDate = formatDate(DateTime.parse(createdAtField));
            } else if (createdAtField is DateTime) {
              joinDate = formatDate(createdAtField);
            }
          } catch (_) {
            // ignore parse errors
          }
        } else if (FirebaseAuth.instance.currentUser?.metadata.creationTime != null) {
          joinDate = formatDate(FirebaseAuth.instance.currentUser!.metadata.creationTime!);
        }
        status = (data['status'] ?? 'Active').toString();
        _loadingProfile = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingProfile = false;
        _profileError = 'Failed to load profile';
      });
    }
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loadingHistory = true;
      _historyError = null;
    });
    try {
      final records = await _attendanceDb.getAllAttendance();
      if (!mounted) return;
      setState(() {
        _history = records;
        _loadingHistory = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingHistory = false;
        _historyError = 'Could not load attendance history.';
      });
    }
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final pad = MamsSpace.pagePadding(context);
    return RefreshIndicator(
      color: MamsColors.gold,
      onRefresh: () => Future.wait([_loadProfile(), _loadHistory()]),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 900;
          return ListView(
            padding: EdgeInsets.all(pad),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: _profileCard()),
                    const SizedBox(width: MamsSpace.xxl),
                    Expanded(flex: 6, child: _hoursPanel()),
                  ],
                )
              else ...[
                _profileCard(),
                const SizedBox(height: MamsSpace.lg),
                _hoursPanel(),
              ],
              const SizedBox(height: MamsSpace.xxl),
              _historyPanel(),
            ],
          );
        },
      ),
    );
  }

  Widget _profileCard() {
    if (_loadingProfile) {
      return const MamsPanel(
        child: Padding(
          padding: EdgeInsets.all(MamsSpace.xxl),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (_profileError != null) {
      return MamsPanel(
        child: EmptyState(icon: LucideIcons.triangleAlert, title: _profileError!, message: 'Pull down to try again.'),
      );
    }

    final roleLabel = role.isEmpty ? 'Staff' : '${role[0].toUpperCase()}${role.substring(1)}';
    return MamsPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AvatarInitials(name.isEmpty ? '?' : name, size: 64),
              const SizedBox(width: MamsSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name.isEmpty ? 'Unnamed staff' : name, style: MamsText.display(size: 20)),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: MamsSpace.sm,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          department.isEmpty ? roleLabel : '$roleLabel · $department',
                          style: MamsText.body(weight: FontWeight.w400, color: MamsColors.mutedText),
                        ),
                        StatusPill(
                          status.toLowerCase() == 'active' ? MamsStatus.present : MamsStatus.leave,
                          label: status,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: MamsSpace.xl),
          const Divider(height: 1, color: MamsColors.border),
          const SizedBox(height: MamsSpace.sm),
          _InfoRow(icon: LucideIcons.idCard, label: 'Staff ID', value: staffId),
          _InfoRow(icon: LucideIcons.mail, label: 'Email', value: email),
          if (department.isNotEmpty)
            _InfoRow(icon: LucideIcons.building2, label: 'Department', value: department),
          _InfoRow(icon: LucideIcons.calendar, label: 'Joined', value: joinDate),
        ],
      ),
    );
  }

  Widget _hoursPanel() {
    final today = DateTime.now().weekday;
    return MamsPanel(
      title: 'Working hours',
      trailing: Text(
        'Late after start time',
        style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText),
      ),
      child: Column(
        children: [
          for (var day = 1; day <= 7; day++)
            _HoursRow(
              day: weekdayName(day),
              hours: WorkingHours.getFormattedHours(day),
              isToday: day == today,
            ),
        ],
      ),
    );
  }

  Widget _historyPanel() {
    Widget body;
    if (_loadingHistory) {
      body = const Padding(
        padding: EdgeInsets.all(MamsSpace.lg),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_historyError != null) {
      body = EmptyState(icon: LucideIcons.triangleAlert, title: _historyError!);
    } else if (_history.isEmpty) {
      body = const EmptyState(
        icon: LucideIcons.history,
        title: 'No records yet',
        message: 'Your check-ins will appear here.',
      );
    } else {
      body = DividedColumn(children: [for (final r in _history) AttendanceRow(r)]);
    }
    return MamsPanel(
      title: 'Attendance history',
      trailing: _history.isEmpty
          ? null
          : Text(
              '${_history.length} record${_history.length == 1 ? '' : 's'}',
              style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText),
            ),
      child: body,
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: MamsSpace.sm),
      child: Row(
        children: [
          IconTile(icon),
          const SizedBox(width: MamsSpace.md),
          SizedBox(
            width: 90,
            child: Text(label, style: MamsText.body(size: 13, weight: FontWeight.w400, color: MamsColors.mutedText)),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '–' : value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: MamsText.body(weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _HoursRow extends StatelessWidget {
  const _HoursRow({required this.day, required this.hours, required this.isToday});

  final String day;
  final String hours;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final closed = hours == 'Closed';
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: MamsSpace.md, vertical: 10),
      decoration: BoxDecoration(
        color: isToday ? MamsColors.accent : Colors.transparent,
        borderRadius: BorderRadius.circular(MamsRadius.control),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Text(
                  day,
                  style: MamsText.body(
                    weight: isToday ? FontWeight.w700 : FontWeight.w500,
                    color: isToday ? MamsColors.onAccent : MamsColors.foreground,
                  ),
                ),
                if (isToday) ...[
                  const SizedBox(width: MamsSpace.sm),
                  Text('TODAY', style: MamsText.overline(color: MamsColors.onAccent).copyWith(fontSize: 10)),
                ],
              ],
            ),
          ),
          Text(
            closed ? 'Closed' : hours.replaceAll(' - ', ' – '),
            style: MamsText.display(
              size: 14,
              weight: FontWeight.w600,
              color: closed ? MamsColors.mutedText : (isToday ? MamsColors.onAccent : MamsColors.foreground),
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }
}
