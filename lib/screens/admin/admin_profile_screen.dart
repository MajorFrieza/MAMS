import '../../services/leave_attachments.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import '../../firebase_options.dart';

class AdminProfileScreen extends StatefulWidget {
  const AdminProfileScreen({super.key});

  @override
  State<AdminProfileScreen> createState() => _AdminProfileScreenState();
}

class _AdminProfileScreenState extends State<AdminProfileScreen> {
  static const _brandYellow = Color(0xFFFACC15);
  static const _textYellow700 = Color(0xFFB45309);
  final int _currentIndex = 2;

  // Profile state variables
  String _adminName = 'Admin User';
  String _adminEmail = 'admin@company.com';
  String _adminId = 'ADMIN-001';
  String _role = 'admin';
  bool _loadingProfile = true;
  String? _profileError;
  bool _creatingStaff = false;
  bool _deletingStaff = false;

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
          _profileError = 'Not signed in';
        });
        return;
      }

      // Primary: lower-case 'users', fallback to 'Users'
      final usersColl = FirebaseFirestore.instance.collection('users');
      final upperUsersColl = FirebaseFirestore.instance.collection('Users');

      DocumentSnapshot<Map<String, dynamic>> snap = await usersColl
          .doc(uid)
          .get();
      if (!snap.exists) {
        snap = await upperUsersColl.doc(uid).get();
      }

      final data = snap.data() ?? {};

      setState(() {
        _adminName =
            (data['name'] ??
                    data['fullName'] ??
                    data['adminName'] ??
                    _adminName)
                .toString();
        _adminEmail = (data['email'] ?? _adminEmail).toString();
        _adminId = (data['adminId'] ?? data['adminID'] ?? _adminId).toString();
        _role = (data['role'] ?? _role).toString();
        _loadingProfile = false;
      });
    } catch (e) {
      setState(() {
        _loadingProfile = false;
        _profileError = 'Failed to load profile';
      });
    }
  }

  void _showCreateStaffDialog() {
    showDialog<void>(
      context: context,
      builder: (_) => _CreateStaffDialog(
        onCreate: _createStaffAccount,
        onDone: (message) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
        },
      ),
    );
  }

  /// Creates the sign-in account, profile and Staff ID lookup for a new
  /// staff member. Returns null on success, or a message for the admin.
  Future<String?> _createStaffAccount(_NewStaff staff) async {
    if (_creatingStaff) return 'Please wait, another account is being created.';
    setState(() => _creatingStaff = true);
    FirebaseApp? secondary;
    User? newUser;
    try {
      final firestore = FirebaseFirestore.instance;
      // Staff IDs are how people sign in, so each one must be unique.
      final loginIdRef = firestore.collection('loginIds').doc(staff.staffId);
      if ((await loginIdRef.get()).exists) {
        return 'Staff ID ${staff.staffId} is already in use.';
      }

      // A second Firebase app creates the account, so the admin stays signed
      // in on the main one. Clear any copy left over from an earlier failure.
      for (final app in Firebase.apps.where((a) => a.name == 'staffCreator').toList()) {
        await app.delete();
      }
      secondary = await Firebase.initializeApp(
        name: 'staffCreator',
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final auth = FirebaseAuth.instanceFor(app: secondary);
      final cred = await auth.createUserWithEmailAndPassword(
        email: staff.email,
        password: staff.password,
      );
      newUser = cred.user;
      if (newUser == null) return 'Could not create the account. Please try again.';
      try {
        await newUser.updateDisplayName(staff.name);
      } catch (_) {}

      // Profile and Staff ID lookup are saved together or not at all.
      final now = DateTime.now().toIso8601String();
      final batch = firestore.batch();
      batch.set(firestore.collection('users').doc(newUser.uid), {
        'name': staff.name,
        'displayName': staff.name,
        'staffId': staff.staffId,
        'email': staff.email,
        'role': 'staff',
        'status': 'Active',
        'createdAt': now,
        'joinDate': now,
        'leaveBalances': {
          'Annual': staff.annualDays,
          'Compassionate': staff.compassionateDays,
        },
      });
      batch.set(loginIdRef, {'email': staff.email, 'uid': newUser.uid, 'role': 'staff'});
      await batch.commit();
      newUser = null; // saved; nothing to undo
      return null;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'email-already-in-use':
          return 'The email ${staff.email} already has an account. If it belonged to a removed '
              'staff member, delete it in Firebase Console > Authentication, or use another email.';
        case 'invalid-email':
          return 'That email address is not valid.';
        case 'weak-password':
          return 'The password is too weak. Use at least 6 characters.';
        case 'network-request-failed':
          return 'No internet connection. Please try again.';
        default:
          return 'Could not create the account (${e.code}).';
      }
    } on FirebaseException catch (e) {
      return e.code == 'permission-denied'
          ? 'The database refused this. Make sure your admin profile has role "admin".'
          : 'Could not save the staff profile (${e.code}).';
    } catch (e) {
      return 'Could not create the account: $e';
    } finally {
      // If the profile wasn't saved, remove the half-made sign-in account so
      // the email can be used again.
      if (newUser != null) {
        try {
          await newUser.delete();
        } catch (_) {}
      }
      if (secondary != null) {
        try {
          await FirebaseAuth.instanceFor(app: secondary).signOut();
          await secondary.delete();
        } catch (_) {}
      }
      if (mounted) setState(() => _creatingStaff = false);
    }
  }

  void _showDeleteStaffDialog() async {
    _StaffOption? selectedStaff;
    List<_StaffOption> staffOptions = [];
    bool loading = true;
    String? error;

    Future<void> loadStaff() async {
      try {
        final snap = await FirebaseFirestore.instance
            .collection('users')
            .where('role', isEqualTo: 'staff')
            .get();
        staffOptions = snap.docs
            .map(
              (d) => _StaffOption(
                uid: d.id,
                name:
                    (d.data()['name'] ??
                            d.data()['fullName'] ??
                            d.data()['staffName'] ??
                            d.data()['email'] ??
                            'Unknown')
                        .toString(),
                staffId: (d.data()['staffId'] ?? d.data()['userID'] ?? '')
                    .toString(),
              ),
            )
            .toList();
        error = null;
      } catch (e) {
        error = 'Failed to load staff';
      } finally {
        loading = false;
      }
    }

    // Load before showing dialog so initial state renders
    await loadStaff();

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDialog) {
          return AlertDialog(
            title: const Text('Delete Staff Account'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Remove a staff member from the system.',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 16),
                  if (loading)
                    const Center(child: CircularProgressIndicator())
                  else if (error != null)
                    Column(
                      children: [
                        Text(error!, style: TextStyle(color: Colors.red[700])),
                        TextButton(
                          onPressed: () async {
                            setStateDialog(() {
                              loading = true;
                              error = null;
                            });
                            await loadStaff();
                            setStateDialog(() {});
                          },
                          child: const Text('Retry'),
                        ),
                      ],
                    )
                  else
                    DropdownButtonFormField<_StaffOption>(
                      initialValue: selectedStaff,
                      hint: const Text('Select a staff member'),
                      isExpanded: true,
                      items: staffOptions
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(
                                s.displayName,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        setStateDialog(() {
                          selectedStaff = value;
                        });
                      },
                      decoration: InputDecoration(
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: selectedStaff == null
                      ? Colors.red.shade100
                      : Colors.red.shade400,
                  foregroundColor: selectedStaff == null
                      ? Colors.red.shade300
                      : Colors.white,
                  minimumSize: const Size(double.infinity, 44),
                ),
                onPressed: _deletingStaff
                    ? null
                    : () async {
                        if (selectedStaff == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Select a staff member'),
                            ),
                          );
                          return;
                        }
                        setState(() {
                          _deletingStaff = true;
                        });
                        setStateDialog(() {});
                        Navigator.pop(ctx);
                        final msg = await _deleteStaffAccount(selectedStaff!);
                        if (mounted) {
                          setState(() {
                            _deletingStaff = false;
                          });
                          ScaffoldMessenger.of(
                            context,
                          ).showSnackBar(SnackBar(content: Text(msg)));
                        }
                      },
                child: _deletingStaff
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Delete Account'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<String> _deleteStaffAccount(_StaffOption staff) async {
    try {
      // Delete attendance subcollection
      final userRef = FirebaseFirestore.instance
          .collection('users')
          .doc(staff.uid);
      final attendanceSnap = await userRef.collection('attendance').get();
      for (final doc in attendanceSnap.docs) {
        await doc.reference.delete();
      }
      // Delete leaveRequests subcollection
      final leaveSnap = await userRef.collection('leaveRequests').get();
      for (final doc in leaveSnap.docs) {
        // Attachments live under each request; delete them first so they
        // don't linger in the database using up free-tier space.
        await LeaveAttachments.deleteAll(doc.reference);
        await doc.reference.delete();
      }
      // Delete user doc and the sign-in lookup for their Staff ID
      await userRef.delete();
      if (staff.staffId.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('loginIds')
            .doc(staff.staffId)
            .delete();
      }
      return 'Staff ${staff.displayName} deleted.';
    } catch (e) {
      return 'Error deleting staff: $e';
    }
  }

  void _onNavTap(int index) {
    if (index == _currentIndex) return;
    switch (index) {
      case 0:
        Navigator.pushReplacementNamed(context, '/adminHome');
        break;
      case 1:
        Navigator.pushReplacementNamed(context, '/adminLeave');
        break;
      case 2:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Admin Profile',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Manage your admin account',
                style: TextStyle(fontSize: 14, color: Colors.grey[700]),
              ),
              const SizedBox(height: 20),
              _card(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 42,
                      backgroundColor: _brandYellow,
                      child: const Icon(
                        Icons.shield_outlined,
                        size: 42,
                        color: Colors.black,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _adminName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _role.isNotEmpty ? _role : 'System Administrator',
                      style: const TextStyle(
                        fontSize: 14,
                        color: Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _brandYellow.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Administrator',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _textYellow700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Account Information',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (_loadingProfile)
                          const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    if (_profileError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _profileError!,
                        style: TextStyle(color: Colors.red[700], fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 16),
                    _InfoRow(
                      icon: Icons.badge_outlined,
                      label: 'Admin ID',
                      value: _adminId,
                    ),
                    const SizedBox(height: 14),
                    _InfoRow(
                      icon: Icons.mail_outline,
                      label: 'Email',
                      value: _adminEmail,
                    ),
                    const SizedBox(height: 14),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Staff Management',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _secondaryButton(
                      label: 'Create New Staff Account',
                      icon: Icons.person_add_alt,
                      onPressed: _showCreateStaffDialog,
                    ),
                    const SizedBox(height: 10),
                    _secondaryButton(
                      label: 'Delete Staff Account',
                      icon: Icons.delete_outline,
                      onPressed: _showDeleteStaffDialog,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _actionButton(
                label: 'Logout',
                icon: Icons.logout,
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  await FirebaseAuth.instance.signOut();
                  navigator.pushNamedAndRemoveUntil('/', (_) => false);
                },
                isDestructive: true,
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        backgroundColor: _brandYellow,
        currentIndex: _currentIndex,
        selectedItemColor: Colors.black,
        unselectedItemColor: Colors.grey,
        onTap: _onNavTap,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.fact_check),
            label: 'Attendance',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_month),
            label: 'Leave',
          ),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey[300]!),
      ),
      padding: const EdgeInsets.all(16),
      child: child,
    );
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
    bool isDestructive = false,
  }) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 12),
          side: BorderSide(
            color: isDestructive ? Colors.red.shade200 : Colors.grey.shade300,
          ),
          foregroundColor: isDestructive ? Colors.red.shade700 : Colors.black87,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        icon: Icon(icon, size: 18),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }

  Widget _secondaryButton({
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 12),
          side: BorderSide(color: Colors.grey.shade300),
          foregroundColor: Colors.black87,
          backgroundColor: Colors.grey.shade100,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        icon: Icon(icon, size: 18),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: Colors.grey[700]),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ],
    );
  }
}

class _StaffOption {
  final String uid;
  final String staffId;
  final String name;

  _StaffOption({required this.uid, required this.staffId, required this.name});

  String get displayName => staffId.isNotEmpty ? '$name (ID: $staffId)' : name;
}

class _NewStaff {
  const _NewStaff({
    required this.name,
    required this.staffId,
    required this.email,
    required this.password,
    required this.annualDays,
    required this.compassionateDays,
  });

  final String name;
  final String staffId;
  final String email;
  final String password;
  final int annualDays;
  final int compassionateDays;
}

/// Form for a new staff account. Checks every field before anything is
/// created, and stays open with the error if creating fails.
class _CreateStaffDialog extends StatefulWidget {
  const _CreateStaffDialog({required this.onCreate, required this.onDone});

  final Future<String?> Function(_NewStaff staff) onCreate;
  final void Function(String message) onDone;

  @override
  State<_CreateStaffDialog> createState() => _CreateStaffDialogState();
}

class _CreateStaffDialogState extends State<_CreateStaffDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _staffId = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _annual = TextEditingController(text: '8');
  final _compassionate = TextEditingController(text: '3');
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  // Firestore document IDs can't contain "/" and some other characters, so
  // Staff IDs are kept to letters, numbers, "-" and "_".
  static final _idPattern = RegExp(r'^[A-Za-z0-9_-]{1,30}$');
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    for (final c in [_name, _staffId, _email, _password, _annual, _compassionate]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _days(String? v) {
    final n = int.tryParse((v ?? '').trim());
    if (n == null || n < 0 || n > 365) return 'Enter 0 to 365';
    return null;
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final staff = _NewStaff(
      name: _name.text.trim(),
      staffId: _staffId.text.trim(),
      email: _email.text.trim().toLowerCase(),
      password: _password.text,
      annualDays: int.parse(_annual.text.trim()),
      compassionateDays: int.parse(_compassionate.text.trim()),
    );
    final error = await widget.onCreate(staff);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      widget.onDone('Account created. ${staff.name} can sign in with Staff ID ${staff.staffId}.');
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  InputDecoration _dec(String label, {String? hint}) =>
      InputDecoration(labelText: label, hintText: hint);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create staff account'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                enabled: !_busy,
                textCapitalization: TextCapitalization.words,
                decoration: _dec('Full name'),
                validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the staff name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _staffId,
                enabled: !_busy,
                decoration: _dec('Staff ID', hint: 'e.g. 1001'),
                validator: (v) => _idPattern.hasMatch((v ?? '').trim())
                    ? null
                    : 'Letters, numbers, - or _ only (max 30)',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                decoration: _dec('Email', hint: 'Used for password resets'),
                validator: (v) =>
                    _emailPattern.hasMatch((v ?? '').trim()) ? null : 'Enter a valid email',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                enabled: !_busy,
                obscureText: _obscure,
                decoration: _dec('Temporary password').copyWith(
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  ),
                ),
                validator: (v) => (v ?? '').length < 6 ? 'At least 6 characters' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _annual,
                      enabled: !_busy,
                      keyboardType: TextInputType.number,
                      decoration: _dec('Annual leave days'),
                      validator: _days,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _compassionate,
                      enabled: !_busy,
                      keyboardType: TextInputType.number,
                      decoration: _dec('Compassionate days'),
                      validator: _days,
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: Colors.red[700], fontSize: 13)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFFACC15),
            foregroundColor: Colors.black,
          ),
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Create account'),
        ),
      ],
    );
  }
}
