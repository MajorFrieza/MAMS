import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/language.dart';
import '../../services/office_settings.dart';
import '../../services/working_hours.dart';
import '../../utils/formatters.dart';
import '../../widgets/attendance_row.dart' show EmptyState, DividedColumn;
import '../../widgets/ui/ui.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _loadingProfile = true;
  String? _profileError;

  String name = '';
  String staffId = '';
  String role = '';
  String email = '';
  String department = '';
  String position = '';
  DateTime? joinDate;
  String status = '';

  @override
  void initState() {
    super.initState();
    _loadProfile();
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
          _profileError = tr('Not signed in');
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
        position = (data['position'] ?? data['jobTitle'] ?? '').toString();
        // Prefer explicit joinDate/createdAt fields, fall back to auth creation time
        final createdAtField = data['joinDate'] ?? data['createdAt'];
        if (createdAtField != null) {
          try {
            if (createdAtField is Timestamp) {
              joinDate = createdAtField.toDate();
            } else if (createdAtField is String) {
              joinDate = DateTime.parse(createdAtField);
            } else if (createdAtField is DateTime) {
              joinDate = createdAtField;
            }
          } catch (_) {
            // ignore parse errors
          }
        } else if (FirebaseAuth.instance.currentUser?.metadata.creationTime != null) {
          joinDate = FirebaseAuth.instance.currentUser!.metadata.creationTime;
        }
        status = (data['status'] ?? 'Active').toString();
        _loadingProfile = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingProfile = false;
        _profileError = tr('Failed to load profile');
      });
    }
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final pad = MamsSpace.pagePadding(context);
    final desktop = MamsSpace.isDesktop(context);
    return RefreshIndicator(
      color: MamsColors.gold,
      onRefresh: _loadProfile,
      child: ListView(
        padding: EdgeInsets.all(pad),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (desktop)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _profileCard()),
                const SizedBox(width: MamsSpace.xxl),
                Expanded(child: _hoursPanel()),
              ],
            )
          else ...[
            _profileCard(),
            const SizedBox(height: MamsSpace.xxl),
            _hoursPanel(),
          ],
        ],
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
        child: EmptyState(icon: LucideIcons.triangleAlert, title: _profileError!, message: tr('Pull down to try again.')),
      );
    }

    final roleLabel = position.isNotEmpty
        ? position
        : (role.isEmpty ? tr('Staff') : tr('${role[0].toUpperCase()}${role.substring(1)}'));
    return StaffProfileCard(
      name: name,
      subtitle: department.isEmpty ? roleLabel : '$roleLabel · $department',
      staffId: staffId,
      email: email,
      department: department,
      joined: joinDate == null ? '' : formatDate(joinDate!),
    );
  }

  /// The next few public holidays, if the admin has added any.
  List<Widget> _upcomingHolidays() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final next = OfficeSettings.current.value.holidays.where((h) => !h.date.isBefore(today)).take(4).toList();
    if (next.isEmpty) return const [];
    final muted = MamsText.body(size: 13, weight: FontWeight.w400, color: MamsColors.mutedText);
    return [
      const SizedBox(height: MamsSpace.lg),
      Text(tr('Upcoming public holidays'), style: MamsText.body(weight: FontWeight.w600)),
      const SizedBox(height: MamsSpace.xs),
      for (final h in next)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(child: Text(h.name, style: MamsText.body(weight: FontWeight.w400))),
              Text(formatShortDate(h.date), style: muted),
            ],
          ),
        ),
    ];
  }

  Widget _hoursPanel() {
    return MamsPanel(
      title: tr('Working hours'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DividedColumn(
            children: [
              for (var day = 1; day <= 7; day++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: MamsSpace.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(weekdayName(day), style: MamsText.body(weight: FontWeight.w500)),
                      ),
                      Text(
                        WorkingHours.getFormattedHours(day),
                        style: MamsText.body(
                          weight: FontWeight.w400,
                          color: WorkingHours.getHoursForDay(day) == null
                              ? MamsColors.mutedText
                              : MamsColors.foreground,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          ..._upcomingHolidays(),
          const SizedBox(height: MamsSpace.lg),
          Container(
            padding: const EdgeInsets.all(MamsSpace.md),
            decoration: BoxDecoration(
              color: MamsColors.accent,
              borderRadius: BorderRadius.circular(MamsRadius.control),
            ),
            child: Text(
              tr('Check-ins after the start time are marked Late automatically.'),
              style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.onAccent),
            ),
          ),
        ],
      ),
    );
  }
}

/// Profile card from the design: ink banner, overlapping initials avatar,
/// name, role line and a two-column details grid.
class StaffProfileCard extends StatelessWidget {
  const StaffProfileCard({
    super.key,
    required this.name,
    required this.subtitle,
    required this.staffId,
    required this.email,
    required this.department,
    required this.joined,
  });

  final String name;
  final String subtitle;
  final String staffId;
  final String email;
  final String department;
  final String joined;

  @override
  Widget build(BuildContext context) {
    final fields = [
      (tr('Staff ID'), staffId),
      (tr('Email'), email),
      (tr('Department'), department),
      (tr('Joined'), joined),
    ];

    return Container(
      decoration: BoxDecoration(
        color: MamsColors.card,
        borderRadius: BorderRadius.circular(MamsRadius.hero),
        border: Border.all(color: MamsColors.border),
        boxShadow: MamsShadows.soft,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(
            height: 112,
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: MamsColors.inkGradient),
              child: CircuitGrid(opacity: 1),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(MamsSpace.xxl, 0, MamsSpace.xxl, MamsSpace.xxl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Transform.translate(
                  offset: const Offset(0, -40),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: MamsColors.card, width: 4),
                    ),
                    child: AvatarInitials(name.isEmpty ? '?' : name, size: 80),
                  ),
                ),
                Transform.translate(
                  offset: const Offset(0, -28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name.isEmpty ? tr('Unnamed staff') : name, style: MamsText.display(size: 24)),
                      Text(
                        subtitle,
                        style: MamsText.body(weight: FontWeight.w400, color: MamsColors.mutedText),
                      ),
                    ],
                  ),
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final w = (constraints.maxWidth - MamsSpace.lg) / 2;
                    return Wrap(
                      spacing: MamsSpace.lg,
                      runSpacing: MamsSpace.lg,
                      children: [
                        for (final (label, value) in fields)
                          SizedBox(
                            width: w,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  label.toUpperCase(),
                                  style: MamsText.body(
                                    size: 12,
                                    weight: FontWeight.w500,
                                    color: MamsColors.mutedText,
                                  ).copyWith(letterSpacing: 0.6),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  value.isEmpty ? '—' : value,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: MamsText.body(weight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
