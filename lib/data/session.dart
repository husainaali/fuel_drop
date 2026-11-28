import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'repo.dart';

final sessionProvider = NotifierProvider<Session, SessionState>(Session.new);

@immutable
class SessionState {
  const SessionState({this.ready = false, this.user});
  final bool ready;
  final AppUser? user;
}

/// Firebase Auth has no phone + password sign-in, so each phone number maps to
/// an email/password account. Keep in sync with admin/index.html and tool/make_admin.mjs.
String phoneEmail(String e164) => '${e164.replaceAll(RegExp(r'\D'), '')}@phone.fueldrop.app';

/// Signed-in user and their role. Customers register themselves; drivers and
/// office staff are created by an admin on the admin web page (admin/index.html).
class Session extends Notifier<SessionState> {
  @override
  SessionState build() {
    final sub = FirebaseAuth.instance.authStateChanges().listen(_onAuth);
    ref.onDispose(sub.cancel);
    return const SessionState();
  }

  AppUser? get user => state.user;

  // While registering, the auth account exists before users/{uid} does.
  bool _registering = false;

  Future<void> _onAuth(User? u) async {
    if (_registering) return;
    AppUser? loaded;
    if (u != null) {
      try {
        loaded = await Repo.i.loadUser(u.uid);
      } catch (_) {
        loaded = null;
      }
      if (loaded == null || loaded.disabled) {
        await FirebaseAuth.instance.signOut();
        loaded = null;
      }
    }
    state = SessionState(ready: true, user: loaded);
  }

  /// Returns an error message, or null on success.
  Future<String?> signIn(String e164, String password) async {
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(email: phoneEmail(e164), password: password);
    } on FirebaseAuthException catch (e) {
      return switch (e.code) {
        'invalid-credential' || 'wrong-password' || 'user-not-found' => 'Wrong phone number or password',
        'user-disabled' => 'This account has been disabled. Contact the office.',
        'too-many-requests' => 'Too many attempts. Try again in a few minutes.',
        'network-request-failed' => 'No connection. Check your internet and try again.',
        _ => e.message ?? e.code,
      };
    }
    final u = await Repo.i.loadUser(FirebaseAuth.instance.currentUser!.uid);
    if (u == null || u.disabled) {
      await FirebaseAuth.instance.signOut();
      return u == null ? 'No Fuel Drop profile for this number.' : 'This account has been disabled. Contact the office.';
    }
    state = SessionState(ready: true, user: u);
    return null;
  }

  /// Customer self-registration. Returns an error message, or null on success.
  Future<String?> register({
    required String e164,
    required String password,
    required String kind,
    required String name,
    String? cr,
  }) async {
    _registering = true;
    try {
      final cred = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(email: phoneEmail(e164), password: password);
      final u = await Repo.i.createCustomer(uid: cred.user!.uid, phone: e164, kind: kind, name: name, cr: cr);
      state = SessionState(ready: true, user: u);
      return null;
    } on FirebaseAuthException catch (e) {
      return switch (e.code) {
        'email-already-in-use' => 'This number already has an account. Sign in instead.',
        'weak-password' => 'Choose a stronger password (at least 6 characters).',
        'network-request-failed' => 'No connection. Check your internet and try again.',
        _ => e.message ?? e.code,
      };
    } catch (e) {
      // Profile write failed: drop the half-made auth account so the number can retry.
      await FirebaseAuth.instance.currentUser?.delete();
      return '$e';
    } finally {
      _registering = false;
    }
  }

  /// Reloads the profile after an edit so every screen shows the new name.
  Future<void> refreshUser() async {
    final u = state.user;
    if (u == null) return;
    final fresh = await Repo.i.loadUser(u.uid);
    if (fresh != null) state = SessionState(ready: true, user: fresh);
  }

  Future<String?> _reauth(String password) async {
    final fu = FirebaseAuth.instance.currentUser, me = state.user;
    if (fu == null || me == null) return 'You are signed out. Sign in again.';
    try {
      await fu.reauthenticateWithCredential(
          EmailAuthProvider.credential(email: phoneEmail(me.phone), password: password));
      return null;
    } on FirebaseAuthException catch (e) {
      return switch (e.code) {
        'invalid-credential' || 'wrong-password' => 'That password is not correct.',
        'too-many-requests' => 'Too many attempts. Try again in a few minutes.',
        'network-request-failed' => 'No connection. Check your internet and try again.',
        _ => e.message ?? e.code,
      };
    }
  }

  /// Returns an error message, or null on success.
  Future<String?> changePassword(String current, String next) async {
    final err = await _reauth(current);
    if (err != null) return err;
    try {
      await FirebaseAuth.instance.currentUser!.updatePassword(next);
      return null;
    } on FirebaseAuthException catch (e) {
      return e.code == 'weak-password' ? 'Choose a stronger password (at least 6 characters).' : (e.message ?? e.code);
    }
  }

  /// Customers only. Asks for the password again, removes their data, then the login itself.
  Future<String?> deleteAccount(String password) async {
    final me = state.user;
    if (me == null || me.role != Role.customer) return 'Only customer accounts can be deleted here.';
    final err = await _reauth(password);
    if (err != null) return err;
    try {
      final blocked = await Repo.i.deleteCustomer(me);
      if (blocked != null) return blocked;
      await FirebaseAuth.instance.currentUser!.delete();
      state = const SessionState(ready: true);
      return null;
    } catch (e) {
      return '$e';
    }
  }

  Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
    state = const SessionState(ready: true);
  }
}
