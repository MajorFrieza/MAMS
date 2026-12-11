import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/admin_data.dart';
import '../../services/session.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_shell.dart';
import 'approvals_tab.dart';
import 'overview_tab.dart';
import 'report_dialog.dart';
import 'settings_tab.dart';
import 'staff_tab.dart';

/// Admin console: Overview, Approvals and Staff in the shared app shell.
class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  final _data = AdminData();
  String _name = '';

  // Built once so each tab keeps its state when the shell rebuilds.
  late final _overview = OverviewTab(data: _data);
  late final _approvals = ApprovalsTab(data: _data);
  late final _staff = StaffTab(data: _data);
  late final _settings = SettingsTab(data: _data);

  @override
  void initState() {
    super.initState();
    _loadName();
  }

  Future<void> _loadName() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final snap = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (!mounted) return;
      setState(() => _name = (snap.data()?['name'] ?? user.email ?? '').toString());
      if (_name.isNotEmpty) _data.adminName = _name;
    } catch (e) {
      debugPrint('Admin name: $e');
    }
  }

  Future<void> _signOut() async {
    await FirebaseAuth.instance.signOut();
    Session.clear();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
  }

  @override
  void dispose() {
    _data.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _data,
      builder: (context, _) {
        final pending = _data.pending.length;
        final staffCount = _data.staff.length;
        return AppShell(
          portalLabel: 'Admin console',
          userName: _name.isEmpty ? 'Admin' : _name,
          userSubtitle: Session.isDemo ? 'Admin · Demo' : 'Admin',
          onSignOut: _signOut,
          hasUnreadNotifications: pending > 0,
          bellOpensTab: 1,
          destinations: [
            ShellDestination(
              icon: LucideIcons.layoutDashboard,
              label: 'Overview',
              title: 'Attendance overview',
              shortTitle: 'Overview',
              subtitle: formatDayMonth(DateTime.now()),
              action: (
                label: 'Monthly report',
                icon: LucideIcons.download,
                onPressed: () => showReportDialog(context, _data),
              ),
              child: _overview,
            ),
            ShellDestination(
              icon: LucideIcons.clipboardCheck,
              label: 'Approvals',
              title: 'Leave approvals',
              subtitle: pending == 0 ? 'Nothing waiting for review' : '$pending waiting for review',
              child: _approvals,
            ),
            ShellDestination(
              icon: LucideIcons.users,
              label: 'Staff',
              title: 'Staff',
              subtitle: '$staffCount active account${staffCount == 1 ? '' : 's'}',
              child: _staff,
            ),
            ShellDestination(
              icon: LucideIcons.settings,
              label: 'Settings',
              title: 'Settings',
              subtitle: 'Office, hours and public holidays',
              child: _settings,
            ),
          ],
        );
      },
    );
  }
}
