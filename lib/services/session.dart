import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'demo_data.dart';
import 'office_settings.dart';

/// Who is signed in: their role and whether they are a public demo account.
///
/// Set when signing in, and again by [RoleGate] when the web app is reloaded
/// on a deep link, so every screen can check [isDemo] without another read.
class Session {
  Session._();

  /// 'admin' or 'staff', or null when nobody is signed in.
  static String? role;

  /// True for the demo accounts on the sign-in screen. Their data is kept
  /// apart from real staff by the Firestore rules.
  static bool isDemo = false;

  /// Reads users/{uid} for the signed-in user. Returns false (and clears the
  /// session) when there is no user or no profile.
  static Future<bool> load() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      clear();
      return false;
    }
    final snap = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
    final data = snap.data();
    final r = data?['role'];
    if (r is! String || r.trim().isEmpty) {
      clear();
      return false;
    }
    role = r.trim().toLowerCase();
    isDemo = data?['demo'] == true;
    await OfficeSettings.load(demo: isDemo);
    return true;
  }

  static void clear() {
    role = null;
    isDemo = false;
    OfficeSettings.current.value = OfficeSettings.defaults;
  }

  /// Extra fields for a new record, so demo records carry the demo flag.
  static Map<String, dynamic> get demoField => isDemo ? const {'demo': true} : const {};
}

/// Shows [child] only to a signed-in user with [role]; anyone else goes back
/// to the sign-in screen. Protects deep links such as /#/adminHome on the web.
class RoleGate extends StatefulWidget {
  const RoleGate({super.key, required this.role, required this.child});

  final String role;
  final Widget child;

  @override
  State<RoleGate> createState() => _RoleGateState();
}

class _RoleGateState extends State<RoleGate> {
  late bool _ready = Session.role == widget.role &&
      FirebaseAuth.instance.currentUser != null;

  @override
  void initState() {
    super.initState();
    if (!_ready) _check();
  }

  Future<void> _check() async {
    var ok = false;
    try {
      // On a fresh web load, Firebase restores the session asynchronously.
      await FirebaseAuth.instance.authStateChanges().first;
      ok = await Session.load() && Session.role == widget.role;
      if (ok) await DemoData.prepare().timeout(const Duration(seconds: 8), onTimeout: () {});
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (ok) {
      setState(() => _ready = true);
    } else {
      Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return widget.child;
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
