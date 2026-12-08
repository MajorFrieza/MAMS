import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../config/app_config.dart';
import '../services/demo_data.dart';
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
        const SnackBar(content: Text('Please fill in all fields')),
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
          const SnackBar(
            content: Text('User ID not found. Please check with admin.'),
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
          const SnackBar(
            content: Text('This account is not set up yet. Please check with admin.'),
          ),
        );
        return;
      }
      final resolvedRole = storedRole.trim();
      Session.role = resolvedRole.toLowerCase();
      Session.isDemo = userDoc.data()?['demo'] == true;
      // Demo accounts fill in today's sample data before the console opens.
      await DemoData.prepare().timeout(const Duration(seconds: 8), onTimeout: () {});

      if (!mounted) return;
      if (resolvedRole.toLowerCase() == 'admin') {
        Navigator.pushReplacementNamed(context, '/adminHome');
      } else {
        Navigator.pushReplacementNamed(context, '/staffHome');
      }
    } on FirebaseAuthException catch (e) {
      String message = 'Login failed. Please check your credentials.';
      if (e.code == 'user-not-found') {
        message = 'No user found for that email/ID.';
      } else if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        // Newer Firebase projects report a wrong password as invalid-credential.
        message = 'Incorrect password.';
      } else if (e.code == 'too-many-requests') {
        message = 'Too many attempts. Please wait a moment and try again.';
      } else if (e.code == 'network-request-failed') {
        message = 'No internet connection. Please check your network.';
      } else if (e.code == 'invalid-email') {
        message = 'Invalid email/ID format.';
      } else if (e.code == 'user-disabled') {
        message = 'This account has been disabled. Please check with admin.';
      }
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } on FirebaseException catch (e) {
      // Firestore errors (e.g. the database rules refusing the ID lookup).
      if (!mounted) return;
      final message = e.code == 'permission-denied'
          ? 'Sign-in is blocked by the database settings (permission denied). '
              'Ask the system admin to check the Firestore security rules.'
          : e.code == 'unavailable'
              ? 'Cannot reach the server. Please check your internet connection.'
              : 'Sign-in failed (${e.code}). Please try again.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unexpected error: ${e.toString()}')),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MamsSpace.isDesktop(context);
    return Scaffold(
      body: desktop
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Expanded(flex: 55, child: _BrandPanel()),
                Expanded(
                  flex: 45,
                  child: _formScrollable(showLogo: false),
                ),
              ],
            )
          : SafeArea(child: _formScrollable(showLogo: true)),
    );
  }

  Widget _formScrollable({required bool showLogo}) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: MamsSpace.xxl,
          vertical: MamsSpace.xxxl,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: AutofillGroup(child: _form(showLogo: showLogo)),
        ),
      ),
    );
  }

  Widget _form({required bool showLogo}) {
    final isStaff = role == 'Staff';
    final idLabel = isStaff ? 'Staff ID' : 'Admin ID';
    final labelStyle = MamsText.body(weight: FontWeight.w500);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showLogo) ...[
          Row(
            children: [
              const MamsLogo(size: 44),
              const SizedBox(width: MamsSpace.md),
              Text('MAMS', style: MamsText.display(size: 20)),
            ],
          ),
          const SizedBox(height: MamsSpace.xxxl),
        ],
        Text('Welcome back', style: MamsText.display(size: 30)),
        const SizedBox(height: MamsSpace.xs),
        Text(
          isStaff
              ? 'Sign in with your staff ID.'
              : 'Sign in with your admin ID.',
          style: MamsText.body(weight: FontWeight.w400, color: MamsColors.mutedText),
        ),
        const SizedBox(height: MamsSpace.xxl),
        MamsSegmented<String>(
          options: const {'Staff': 'Staff', 'Admin': 'Admin'},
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
          decoration: InputDecoration(
            hintText: 'Enter your $idLabel',
          ),
        ),
        const SizedBox(height: MamsSpace.lg),
        Text('Password', style: labelStyle),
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
            hintText: 'Enter your password',
            suffixIcon: IconButton(
              tooltip: _obscurePassword ? 'Show password' : 'Hide password',
              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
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
              ? 'Signing in...'
              : (isStaff ? 'Sign in as staff' : 'Sign in as admin'),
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
        const SizedBox(height: MamsSpace.xxl),
        Text(
          '© ${DateTime.now().year} ${AppConfig.appName} · ${AppConfig.appFullName}',
          textAlign: TextAlign.center,
          style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText),
        ),
      ],
    );
  }
}

/// One-tap sign-in to the public demo, with sample staff and records.
class _DemoBox extends StatelessWidget {
  const _DemoBox({required this.enabled, required this.onStaff, required this.onAdmin});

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
              const Icon(LucideIcons.sparkles, size: 16, color: MamsColors.gold),
              const SizedBox(width: MamsSpace.sm),
              Text('Try the demo', style: MamsText.body(weight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: MamsSpace.xs),
          Text(
            'Explore with sample staff and records. No sign-up needed.',
            style: MamsText.body(size: 13, weight: FontWeight.w400, color: MamsColors.mutedText),
          ),
          const SizedBox(height: MamsSpace.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: enabled ? onStaff : null,
                  icon: const Icon(LucideIcons.userRound, size: 16),
                  label: const Text('Demo staff'),
                ),
              ),
              const SizedBox(width: MamsSpace.sm),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: enabled ? onAdmin : null,
                  icon: const Icon(LucideIcons.shieldCheck, size: 16),
                  label: const Text('Demo admin'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Left half of the desktop sign-in: ink surface with the brand story.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    return InkSurface(
      radius: 0,
      glow: false,
      padding: const EdgeInsets.all(48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const MamsLogo(size: 44, onDark: true),
              const SizedBox(width: MamsSpace.md),
              Text('MAMS', style: MamsText.display(size: 20, color: MamsColors.sidebarStrong)),
            ],
          ),
          const Spacer(),
          Text('STAFF ATTENDANCE', style: MamsText.overline()),
          const SizedBox(height: MamsSpace.lg),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Your face is your\n'),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: ShaderMask(
                    blendMode: BlendMode.srcIn,
                    shaderCallback: MamsColors.goldGradient.createShader,
                    child: Text(
                      'time card.',
                      style: MamsText.display(size: 48, height: 1.05),
                    ),
                  ),
                ),
              ],
            ),
            style: MamsText.display(size: 48, height: 1.05, color: MamsColors.sidebarStrong),
          ),
          const SizedBox(height: MamsSpace.lg),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Text(
              'Check in in seconds with face recognition, see lateness at a glance '
              'and handle leave without the paperwork.',
              style: MamsText.body(
                size: 15,
                weight: FontWeight.w400,
                color: MamsColors.sidebarText.withValues(alpha: 0.75),
              ),
            ),
          ),
          const SizedBox(height: MamsSpace.xxxl),
          const Row(
            children: [
              Expanded(child: _FeatureTile(icon: LucideIcons.scanFace, label: 'Face check-in')),
              SizedBox(width: MamsSpace.md),
              Expanded(child: _FeatureTile(icon: LucideIcons.clockAlert, label: 'Late detection')),
              SizedBox(width: MamsSpace.md),
              Expanded(child: _FeatureTile(icon: LucideIcons.mapPin, label: 'Location verified')),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(MamsSpace.lg),
      decoration: BoxDecoration(
        color: MamsColors.sidebarRaised.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(MamsRadius.control),
        border: Border.all(color: MamsColors.sidebarBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: MamsColors.sidebarGold),
          const SizedBox(height: MamsSpace.md),
          Text(
            label,
            style: MamsText.body(weight: FontWeight.w600, color: MamsColors.sidebarStrong),
          ),
        ],
      ),
    );
  }
}
