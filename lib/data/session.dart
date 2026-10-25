import 'dart:async';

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

/// Signed-in user and their role. Customers self-register; drivers and office
/// staff must be listed under staff/{phone} by the office first.
class Session extends Notifier<SessionState> {
  @override
  SessionState build() {
    final sub = FirebaseAuth.instance.authStateChanges().listen(_onAuth);
    ref.onDispose(sub.cancel);
    return const SessionState();
  }

  AppUser? get user => state.user;

  // Phone verification state
  String? _verificationId;
  ConfirmationResult? _webConfirmation;
  int? _resendToken;

  Future<void> _onAuth(User? u) async {
    AppUser? loaded;
    if (u != null) {
      try {
        loaded = await Repo.i.loadUser(u.uid);
      } catch (_) {
        loaded = null;
      }
    }
    state = SessionState(ready: true, user: loaded);
  }

  /// Sends the SMS code. Completes when the code has been sent (or, on Android,
  /// when the code was auto-retrieved and the user is already signed in).
  Future<void> sendCode(String phone) async {
    final auth = FirebaseAuth.instance;
    if (kIsWeb) {
      _webConfirmation = await auth.signInWithPhoneNumber(phone);
      return;
    }
    final done = Completer<void>();
    await auth.verifyPhoneNumber(
      phoneNumber: phone,
      forceResendingToken: _resendToken,
      verificationCompleted: (cred) async {
        await auth.signInWithCredential(cred);
        if (!done.isCompleted) done.complete();
      },
      verificationFailed: (e) {
        if (!done.isCompleted) done.completeError(e);
      },
      codeSent: (id, token) {
        _verificationId = id;
        _resendToken = token;
        if (!done.isCompleted) done.complete();
      },
      codeAutoRetrievalTimeout: (id) => _verificationId = id,
    );
    return done.future;
  }

  Future<User> verify(String code) async {
    final auth = FirebaseAuth.instance;
    if (auth.currentUser != null) return auth.currentUser!;
    final UserCredential cred;
    if (kIsWeb) {
      cred = await _webConfirmation!.confirm(code);
    } else {
      cred = await auth.signInWithCredential(
          PhoneAuthProvider.credential(verificationId: _verificationId!, smsCode: code));
    }
    return cred.user!;
  }

  /// After OTP: make sure users/{uid} exists for the chosen role.
  /// Returns an error message, or null on success.
  Future<String?> finishSignIn({
    required User fbUser,
    required Role wanted,
    String kind = 'company',
    String name = '',
    String? cr,
  }) async {
    final phone = fbUser.phoneNumber ?? '';
    var u = await Repo.i.loadUser(fbUser.uid);
    if (u == null) {
      if (wanted == Role.customer) {
        final staff = await _staffOrNull(phone);
        if (staff != null) {
          u = await Repo.i.linkStaff(fbUser.uid, phone, staff);
        } else {
          if (name.trim().isEmpty) return 'Enter your ${kind == 'company' ? 'company' : 'full'} name';
          u = await Repo.i.createCustomer(uid: fbUser.uid, phone: phone, kind: kind, name: name.trim(), cr: cr);
        }
      } else {
        final staff = await _staffOrNull(phone);
        if (staff == null) {
          await FirebaseAuth.instance.signOut();
          return '$phone is not registered as office or driver staff. Ask the office to add you.';
        }
        u = await Repo.i.linkStaff(fbUser.uid, phone, staff);
      }
    }
    state = SessionState(ready: true, user: u);
    return null;
  }

  Future<Map<String, dynamic>?> _staffOrNull(String phone) async {
    try {
      return await Repo.i.staffEntry(phone);
    } catch (_) {
      return null; // rules deny reading entries that are not yours
    }
  }

  Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
    state = const SessionState(ready: true);
  }
}
