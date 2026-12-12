import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../firebase_options.dart';
import 'admin_data.dart';
import 'language.dart';
import 'leave_attachments.dart';

/// Details for a new staff account.
class NewStaff {
  const NewStaff({
    required this.name,
    required this.staffId,
    required this.email,
    required this.password,
    required this.department,
    required this.annualDays,
    required this.compassionateDays,
  });

  final String name;
  final String staffId;
  final String email;
  final String password;
  final String department;
  final int annualDays;
  final int compassionateDays;
}

/// Admin actions on staff accounts. Everything here works on Firebase's free
/// plan: no Cloud Functions, so accounts are created from the app itself.
///
/// Each method returns null on success, or a message for the admin.
class StaffAdmin {
  StaffAdmin._();

  static FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Staff IDs become document IDs, so keep them to safe characters.
  static final idPattern = RegExp(r'^[A-Za-z0-9_-]{1,30}$');
  static final emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static bool _busy = false;

  /// Creates the sign-in account, profile and Staff ID lookup.
  static Future<String?> create(NewStaff staff) async {
    if (_busy) return tr('Please wait, another account is being created.');
    _busy = true;
    FirebaseApp? secondary;
    User? newUser;
    try {
      final loginIdRef = _db.collection('loginIds').doc(staff.staffId);
      if ((await loginIdRef.get()).exists) {
        return tr('Staff ID {id} is already in use.', {'id': staff.staffId});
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
      final cred = await FirebaseAuth.instanceFor(app: secondary).createUserWithEmailAndPassword(
        email: staff.email,
        password: staff.password,
      );
      newUser = cred.user;
      if (newUser == null) return tr('Could not create the account. Please try again.');
      try {
        await newUser.updateDisplayName(staff.name);
      } catch (_) {}

      // Profile and Staff ID lookup are saved together or not at all.
      final now = DateTime.now().toIso8601String();
      final batch = _db.batch();
      batch.set(_db.collection('users').doc(newUser.uid), {
        'name': staff.name,
        'displayName': staff.name,
        'staffId': staff.staffId,
        'email': staff.email,
        'department': staff.department,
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
          return tr(
            'The email {email} already has an account. If it belonged to a removed '
            'staff member, delete it in Firebase Console > Authentication, or use another email.',
            {'email': staff.email},
          );
        case 'invalid-email':
          return tr('That email address is not valid.');
        case 'weak-password':
          return tr('The password is too weak. Use at least 6 characters.');
        case 'network-request-failed':
          return tr('No internet connection. Please try again.');
        default:
          return tr('Could not create the account ({code}).', {'code': e.code});
      }
    } on FirebaseException catch (e) {
      return e.code == 'permission-denied'
          ? tr('The database refused this. Make sure your admin profile has role "admin".')
          : tr('Could not save the staff profile ({code}).', {'code': e.code});
    } catch (e) {
      return tr('Could not create the account: {error}', {'error': e});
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
      _busy = false;
    }
  }

  /// Sets leave balances and editable details.
  static Future<String?> update(
    StaffMember staff, {
    required String name,
    required String department,
    required int annual,
    required int compassionate,
  }) async {
    try {
      await _db.collection('users').doc(staff.uid).update({
        'name': name,
        'displayName': name,
        'department': department,
        'leaveBalances.Annual': annual,
        'leaveBalances.Compassionate': compassionate,
      });
      return null;
    } on FirebaseException catch (e) {
      return tr('Could not save ({code}).', {'code': e.code});
    }
  }

  /// Emails the staff member a link to choose a new password (free on Spark).
  static Future<String?> sendPasswordReset(StaffMember staff) async {
    if (!emailPattern.hasMatch(staff.email)) {
      return tr("{name} has no valid email address, so a reset link can't be sent.", {'name': staff.name});
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: staff.email);
      return null;
    } on FirebaseAuthException catch (e) {
      return e.code == 'user-not-found'
          ? tr('No sign-in account exists for {email}.', {'email': staff.email})
          : tr('Could not send the email ({code}).', {'code': e.code});
    }
  }

  /// Removes the profile, attendance, leave requests (with attachments) and
  /// Staff ID lookup. The sign-in account itself can only be deleted in the
  /// Firebase console on the free plan, but it can no longer sign in or write
  /// anything once these are gone.
  static Future<String?> remove(StaffMember staff) async {
    try {
      final userRef = _db.collection('users').doc(staff.uid);
      for (final doc in (await userRef.collection('attendance').get()).docs) {
        await doc.reference.delete();
      }
      for (final doc in (await userRef.collection('leaveRequests').get()).docs) {
        await LeaveAttachments.deleteAll(doc.reference);
        await doc.reference.delete();
      }
      if (staff.staffId.isNotEmpty) {
        await _db.collection('loginIds').doc(staff.staffId).delete();
      }
      await userRef.delete();
      return null;
    } on FirebaseException catch (e) {
      return tr('Could not remove {name} ({code}).', {'name': staff.name, 'code': e.code});
    }
  }
}
