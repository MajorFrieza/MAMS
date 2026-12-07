import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/leave_notifications.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_shell.dart';
import 'clock_screen.dart';
import 'leave_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';

class StaffHomeScreen extends StatefulWidget {
  const StaffHomeScreen({super.key});

  @override
  State<StaffHomeScreen> createState() => _StaffHomeScreenState();
}

class _StaffHomeScreenState extends State<StaffHomeScreen> {
  String _name = '';
  String _staffId = '';
  bool _hasUnread = false;
  StreamSubscription<List<LeaveNotification>>? _unreadSub;

  // Built once so the tabs keep their state when the shell rebuilds.
  final _clock = const ClockScreen();
  final _leave = const LeaveScreen();
  final _profile = const ProfileScreen();

  @override
  void initState() {
    super.initState();
    _loadUser();
    _unreadSub = LeaveNotifications.unread().listen(
      (items) {
        if (mounted) setState(() => _hasUnread = items.isNotEmpty);
      },
      onError: (Object e) => debugPrint('Unread notifications error: $e'),
    );
  }

  @override
  void dispose() {
    _unreadSub?.cancel();
    super.dispose();
  }

  Future<void> _loadUser() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final data = snap.data() ?? {};
      if (!mounted) return;
      setState(() {
        _name = (data['name'] ?? user.email ?? '').toString();
        _staffId = (data['staffId'] ?? '').toString();
      });
    } catch (e) {
      debugPrint('Staff home: could not load user: $e');
    }
  }

  Future<void> _signOut() async {
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
  }

  void _openNotifications() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const NotificationsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final firstName = _name.split(RegExp(r'\s+')).first;
    return AppShell(
      portalLabel: 'Staff portal',
      userName: _name.isEmpty ? 'Staff' : _name,
      userSubtitle: _staffId.isEmpty ? 'Staff' : 'Staff ID $_staffId',
      onSignOut: _signOut,
      onNotifications: _openNotifications,
      hasUnreadNotifications: _hasUnread,
      destinations: [
        ShellDestination(
          icon: LucideIcons.fingerprint,
          label: 'Clock in',
          title: firstName.isEmpty ? 'Clock in' : 'Hi, $firstName',
          subtitle: formatLongDate(DateTime.now()),
          child: _clock,
        ),
        ShellDestination(
          icon: LucideIcons.calendar,
          label: 'Leave',
          title: 'Leave',
          subtitle: 'Balances, requests and history',
          child: _leave,
        ),
        ShellDestination(
          icon: LucideIcons.user,
          label: 'Profile',
          title: 'Profile',
          subtitle: 'Your details and working hours',
          child: _profile,
        ),
      ],
    );
  }
}
