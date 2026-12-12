import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../config/app_config.dart';
import '../services/demo_data.dart';
import '../services/language.dart';
import '../services/office_settings.dart';
import '../services/session.dart';
import '../widgets/app_shell.dart' show MamsLogo;
import '../widgets/ui/ui.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String role = 'Staff'; // Default role
  bool _obscurePassword = true;
  bool _isLoading = false;
  late TextEditingController _idController;
  late TextEditingController _passwordController;
  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  @override
  void initState() {
    super.initState();
    _idController = TextEditingController();
    _passwordController = TextEditingController();
  }

  @override
  void dispose() {
    _idController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Finds the sign-in email for a Staff or Admin ID.
  ///
  /// Reads the single document loginIds/{id}, which holds only that ID's
  /// email. The security rules allow reading one ID before sign-in but not
  /// listing them, so the staff list isn't exposed to anyone with the app.
  Future<String?> _lookupEmailForId(String idInput) async {
    final id = idInput.trim();
    if (id.isEmpty || id.contains('/')) return null;
    final snap = await _firestore.collection('loginIds').doc(id).get();
    final email = snap.data()?['email'];
    return (email is String && email.trim().isNotEmpty) ? email.trim() : null;
  }

  /// The public demo accounts. They only reach demo data (see firestore.rules).
  static const demoPassword = 'MamsDemo2026';

  void _signInDemo({required bool admin}) {
    if (_isLoading) return;
    setState(() {
      role = admin ? 'Admin' : 'Staff';
      _idController.text = admin ? 'demo-admin' : 'demo-staff';
      _passwordController.text = demoPassword;
    });
    _login();
  }

  Future<void> _login() async {
    if (_idController.text.isEmpty || _passwordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Please fill in all fields'))),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Resolve email from staffId/adminId
      final resolvedEmail = await _lookupEmailForId(_idController.text.trim());
      if (resolvedEmail == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('User ID not found. Please check with admin.')),
          ),
        );
        return;
      }

      final credential = await _auth.signInWithEmailAndPassword(
        email: resolvedEmail,
        password: _passwordController.text,
      );

      // The role always comes from the profile an admin created, never from
      // the Staff/Admin toggle. No profile means the account isn't set up
      // (or the staff member was removed), so don't let them in.
      final userDoc = await _firestore
          .collection('users')
          .doc(credential.user?.uid)
          .get();
      final storedRole = userDoc.data()?['role'];
      if (storedRole is! String || storedRole.trim().isEmpty) {
        await _auth.signOut();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr('This account is not set up yet. Please check with admin.'),
            ),
          ),
        );
        return;
      }
      final resolvedRole = storedRole.trim();
      Session.role = resolvedRole.toLowerCase();
      Session.isDemo = userDoc.data()?['demo'] == true;
      // Office hours and holidays, before anything works out late or absent.
      await OfficeSettings.load(demo: Session.isDemo).timeout(const Duration(seconds: 8), onTimeout: () {});
      // Demo accounts fill in today's sample data before the console opens.
      await DemoData.prepare().timeout(
        const Duration(seconds: 8),
        onTimeout: () {},
      );

      if (!mounted) return;
      if (resolvedRole.toLowerCase() == 'admin') {
        Navigator.pushReplacementNamed(context, '/adminHome');
      } else {
        Navigator.pushReplacementNamed(context, '/staffHome');
      }
    } on FirebaseAuthException catch (e) {
      String message = tr('Login failed. Please check your credentials.');
      if (e.code == 'user-not-found') {
        message = tr('No user found for that email/ID.');
      } else if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        // Newer Firebase projects report a wrong password as invalid-credential.
        message = tr('Incorrect password.');
      } else if (e.code == 'too-many-requests') {
        message = tr('Too many attempts. Please wait a moment and try again.');
      } else if (e.code == 'network-request-failed') {
        message = tr('No internet connection. Please check your network.');
      } else if (e.code == 'invalid-email') {
        message = tr('Invalid email/ID format.');
      } else if (e.code == 'user-disabled') {
        message = tr('This account has been disabled. Please check with admin.');
      }
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } on FirebaseException catch (e) {
      // Firestore errors (e.g. the database rules refusing the ID lookup).
      if (!mounted) return;
      final message = e.code == 'permission-denied'
          ? tr('Sign-in is blocked by the database settings (permission denied). '
                'Ask the system admin to check the Firestore security rules.')
          : e.code == 'unavailable'
          ? tr('Cannot reach the server. Please check your internet connection.')
          : tr('Sign-in failed ({code}). Please try again.', {'code': e.code});
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Unexpected error: {error}', {'error': e}))),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 480;
    return Scaffold(
      backgroundColor: MamsColors.sidebar,
      body: Stack(
        children: [
          const Positioned.fill(child: _LoginBackground()),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? MamsSpace.lg : MamsSpace.xxl,
                  vertical: MamsSpace.xxl,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: EdgeInsets.all(compact ? MamsSpace.xl : 40),
                        decoration: BoxDecoration(
                          color: MamsColors.background,
                          borderRadius: BorderRadius.circular(MamsRadius.hero),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 60,
                              offset: const Offset(0, 24),
                            ),
                          ],
                        ),
                        child: AutofillGroup(child: _form()),
                      ),
                      const SizedBox(height: MamsSpace.xl),
                      Text(
                        '© ${DateTime.now().year} ${AppConfig.appName}',
                        textAlign: TextAlign.center,
                        style: MamsText.body(
                          size: 12,
                          weight: FontWeight.w400,
                          color: MamsColors.sidebarText.withValues(alpha: 0.5),
                        ),
                      ),
                      const SizedBox(height: MamsSpace.xs),
                      // Named in its own language, so the people who need it can read it.
                      Center(
                        child: TextButton.icon(
                          onPressed: Language.toggle,
                          style: TextButton.styleFrom(
                            foregroundColor: MamsColors.sidebarText,
                          ),
                          icon: const Icon(LucideIcons.languages, size: 16),
                          label: Text(Language.other.label),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _form() {
    final isStaff = role == 'Staff';
    final idLabel = isStaff ? tr('Staff ID') : tr('Admin ID');
    final labelStyle = MamsText.body(weight: FontWeight.w500);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: MamsLogo(size: 64)),
        const SizedBox(height: MamsSpace.lg),
        Text(
          AppConfig.appName,
          textAlign: TextAlign.center,
          style: MamsText.display(size: 28),
        ),
        const SizedBox(height: MamsSpace.xs),
        Text(
          AppConfig.appFullName,
          textAlign: TextAlign.center,
          style: MamsText.body(
            size: 13,
            weight: FontWeight.w400,
            color: MamsColors.mutedText,
          ),
        ),
        const SizedBox(height: MamsSpace.xxl),
        MamsSegmented<String>(
          options: {'Staff': tr('Staff'), 'Admin': tr('Admin')},
          value: role,
          onChanged: (r) => setState(() => role = r),
        ),
        const SizedBox(height: MamsSpace.xxl),
        Text(idLabel, style: labelStyle),
        const SizedBox(height: MamsSpace.sm),
        TextField(
          controller: _idController,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.username],
          decoration: InputDecoration(hintText: isStaff ? tr('Enter your Staff ID') : tr('Enter your Admin ID')),
        ),
        const SizedBox(height: MamsSpace.lg),
        Text(tr('Password'), style: labelStyle),
        const SizedBox(height: MamsSpace.sm),
        TextField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.password],
          onSubmitted: (_) {
            if (!_isLoading) _login();
          },
          decoration: InputDecoration(
            hintText: tr('Enter your password'),
            suffixIcon: IconButton(
              tooltip: _obscurePassword ? tr('Show password') : tr('Hide password'),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              icon: Icon(
                _obscurePassword ? LucideIcons.eyeOff : LucideIcons.eye,
                size: 18,
                color: MamsColors.mutedText,
              ),
            ),
          ),
        ),
        const SizedBox(height: MamsSpace.xxl),
        GoldButton(
          label: _isLoading
              ? tr('Signing in...')
              : (isStaff ? tr('Sign in as staff') : tr('Sign in as admin')),
          trailingArrow: !_isLoading,
          loading: _isLoading,
          expand: true,
          onPressed: _login,
        ),
        const SizedBox(height: MamsSpace.xxl),
        _DemoBox(
          enabled: !_isLoading,
          onStaff: () => _signInDemo(admin: false),
          onAdmin: () => _signInDemo(admin: true),
        ),
      ],
    );
  }
}

final _demoButtonStyle = OutlinedButton.styleFrom(
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
);

/// One-tap sign-in to the public demo, with sample staff and records.
class _DemoBox extends StatelessWidget {
  const _DemoBox({
    required this.enabled,
    required this.onStaff,
    required this.onAdmin,
  });

  final bool enabled;
  final VoidCallback onStaff;
  final VoidCallback onAdmin;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(MamsSpace.lg),
      decoration: BoxDecoration(
        color: MamsColors.muted,
        borderRadius: BorderRadius.circular(MamsRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                LucideIcons.sparkles,
                size: 16,
                color: MamsColors.gold,
              ),
              const SizedBox(width: MamsSpace.sm),
              Text(
                tr('Try the demo'),
                style: MamsText.body(weight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: MamsSpace.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: enabled ? onStaff : null,
                  icon: const Icon(LucideIcons.userRound, size: 16),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(tr('Demo staff'), maxLines: 1, softWrap: false),
                  ),
                  style: _demoButtonStyle,
                ),
              ),
              const SizedBox(width: MamsSpace.sm),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: enabled ? onAdmin : null,
                  icon: const Icon(LucideIcons.shieldCheck, size: 16),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(tr('Demo admin'), maxLines: 1, softWrap: false),
                  ),
                  style: _demoButtonStyle,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Dark backdrop for the sign-in card: the circuit grid and a large, faint
/// gold MAMS logo.
class _LoginBackground extends StatelessWidget {
  const _LoginBackground();

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final logo = size.shortestSide * 1.1;
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: MamsColors.inkGradient),
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Positioned.fill(child: CircuitGrid()),
          IgnorePointer(
            child: Opacity(
              opacity: 0.07,
              child: ColorFiltered(
                colorFilter: const ColorFilter.mode(
                  MamsColors.sidebarGold,
                  BlendMode.srcIn,
                ),
                child: Image.asset(
                  'assets/images/logo.png',
                  width: logo,
                  height: logo,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
