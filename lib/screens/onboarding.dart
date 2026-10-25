import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/session.dart';
import '../router.dart';
import '../theme.dart';
import '../widgets/common.dart';

// 01 Welcome · choose role
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget role(String title, String sub, String icon, Color iconBg, Color iconFg, Role r, {bool primary = false}) =>
        Material(
          color: FD.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: primary ? FD.navy : FD.line, width: 1.5),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => context.go('/login?role=${r.name}'),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(14)),
                  child: Center(child: FdIcon(icon, size: 26, color: iconFg)),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: FD.ui(17, weight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(sub, style: FD.ui(13, color: FD.muted)),
                  ]),
                ),
                const FdIcon(Ic.chevron, color: FD.navy, stroke: 2),
              ]),
            ),
          ),
        );

    return Scaffold(
      body: PhoneFrame(
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              decoration: const BoxDecoration(
                color: FD.navy,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
              ),
              padding: EdgeInsets.fromLTRB(28, 56 + MediaQuery.paddingOf(context).top / 2, 28, 40),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const FdLogo(width: 132, color: FD.paper, window: FD.amber, stroke: 7),
                const SizedBox(height: 18),
                Text('Fuel Drop', style: FD.serif(46, color: FD.paper, height: 1)),
                const SizedBox(height: 18),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: Text(
                    'Fueling you, wherever you are — vehicles, boats, generators and machines, refilled on site.',
                    style: FD.ui(16, color: FD.line, height: 1.45),
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final f in fuelTypes)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: f == 'diesel' ? FD.amber : null,
                        borderRadius: BorderRadius.circular(999),
                        border: f == 'diesel' ? null : Border.all(color: FD.nightLine),
                      ),
                      child: Text(fuelTag(f),
                          style: FD.mono(12,
                              color: f == 'diesel' ? FD.navy : FD.paper,
                              weight: f == 'diesel' ? FontWeight.w700 : FontWeight.w500)),
                    ),
                ]),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('CONTINUE AS', style: FD.mono(12, color: FD.muted, letterSpacing: 1.5)),
                const SizedBox(height: 14),
                role('Customer', 'Order fuel for your fleet, boats, generators', Ic.building, FD.amber, FD.navy,
                    Role.customer,
                    primary: true),
                const SizedBox(height: 14),
                role('Tanker driver', 'Route, dispensing and customer sign-off', Ic.truck, FD.navy, FD.paper,
                    Role.driver),
                const SizedBox(height: 14),
                role('Management office', 'Dispatch, tankers and reconciliation', Ic.office, FD.teal, FD.paper,
                    Role.office),
              ]),
            ),
            const SizedBox(height: 8),
            const DottedHose(),
          ]),
        ),
      ),
    );
  }
}

// 02 Sign in — Company/Individual, CR no., phone + OTP
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.role});
  final Role role;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  int kind = 0; // 0 company, 1 individual
  final cr = TextEditingController();
  final name = TextEditingController();
  final phone = TextEditingController();
  final otp = TextEditingController();
  final otpFocus = FocusNode();
  bool codeSent = false;
  bool busy = false;
  String? error;
  int resendIn = 0;
  Timer? timer;

  bool get isCustomer => widget.role == Role.customer;

  @override
  void initState() {
    super.initState();
    otp.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    timer?.cancel();
    for (final c in [cr, name, phone, otp]) {
      c.dispose();
    }
    otpFocus.dispose();
    super.dispose();
  }

  String get e164 => '+973${phone.text.replaceAll(RegExp(r'\D'), '')}';

  Future<void> send() async {
    final digits = phone.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 8) {
      setState(() => error = 'Enter your 8-digit Bahrain mobile number');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await context.read(sessionProvider.notifier).sendCode(e164);
      if (!mounted) return;
      setState(() {
        codeSent = true;
        resendIn = 60;
      });
      timer?.cancel();
      timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (resendIn <= 1) t.cancel();
        if (mounted) setState(() => resendIn--);
      });
      otpFocus.requestFocus();
      if (FirebaseAuth.instance.currentUser != null) await verify(); // Android auto-retrieval
    } on FirebaseAuthException catch (e) {
      setState(() => error = e.message ?? e.code);
    } catch (e) {
      setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> verify() async {
    final session = context.read(sessionProvider.notifier);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final u = await session.verify(otp.text);
      final err = await session.finishSignIn(
        fbUser: u,
        wanted: widget.role,
        kind: kind == 0 ? 'company' : 'individual',
        name: name.text,
        cr: kind == 0 && cr.text.trim().isNotEmpty ? cr.text.trim() : null,
      );
      if (err != null) setState(() => error = err);
      // On success the router redirects to the role's home.
    } on FirebaseAuthException catch (e) {
      setState(() => error = e.code == 'invalid-verification-code' ? 'That code is not right' : (e.message ?? e.code));
    } catch (e) {
      setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.role) {
      Role.customer => 'Sign in to order fuel',
      Role.driver => 'Driver sign in',
      Role.office => 'Office sign in',
    };
    final sub = isCustomer
        ? 'One account for your whole operation — invite your site managers later.'
        : 'Use the mobile number the office registered for you.';
    return Scaffold(
      body: PhoneFrame(
        child: SafeArea(
          child: CustomScrollView(slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    SquareButton(icon: Ic.back, label: 'Back', onTap: () => context.go('/')),
                    const FdLogo(width: 56),
                  ]),
                  const SizedBox(height: 24),
                  Text(title, style: FD.serif(34, height: 1.1)),
                  const SizedBox(height: 8),
                  Text(sub, style: FD.ui(15, color: FD.muted, height: 1.5)),
                  const SizedBox(height: 24),
                  if (isCustomer) ...[
                    Segmented(options: const ['Company', 'Individual'], index: kind, onChanged: (i) => setState(() => kind = i)),
                    const SizedBox(height: 24),
                    FdField(controller: name, label: kind == 0 ? 'Company name' : 'Full name', hint: kind == 0 ? 'Al Noor Marine & Logistics' : 'Your name'),
                    if (kind == 0) ...[
                      const SizedBox(height: 16),
                      FdField(controller: cr, label: 'Commercial registration (CR) no.', mono: true, hint: 'CR 123456-1'),
                    ],
                    const SizedBox(height: 24),
                  ],
                  Text('Mobile number', style: FD.ui(13, weight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Row(children: [
                    Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: FD.navy, borderRadius: BorderRadius.circular(14)),
                      child: Text('+973', style: FD.mono(15, color: FD.paper, weight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FdField(
                        controller: phone,
                        mono: true,
                        hint: '3600 0000',
                        focused: !codeSent,
                        keyboard: TextInputType.phone,
                      ),
                    ),
                  ]),
                  if (codeSent) ...[
                    const SizedBox(height: 24),
                    Text('Enter the 6-digit code we sent', style: FD.ui(13, weight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    OtpBoxes(controller: otp, focusNode: otpFocus, onComplete: verify),
                    const SizedBox(height: 10),
                    resendIn > 0
                        ? Text.rich(TextSpan(style: FD.ui(13, color: FD.muted), children: [
                            const TextSpan(text: 'Resend code in '),
                            TextSpan(
                                text: '00:${resendIn.toString().padLeft(2, '0')}',
                                style: FD.mono(13, color: FD.navy, weight: FontWeight.w700)),
                          ]))
                        : GestureDetector(
                            onTap: busy ? null : send,
                            child: Text('Resend code',
                                style: FD.ui(13, weight: FontWeight.w700).copyWith(decoration: TextDecoration.underline)),
                          ),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 16),
                    Text(error!, style: FD.ui(13, color: FD.red, weight: FontWeight.w600)),
                  ],
                  const Spacer(),
                  const SizedBox(height: 24),
                  FdButton(
                    codeSent ? 'Verify & continue' : 'Send code',
                    trailingIcon: Ic.arrow,
                    height: 58,
                    busy: busy,
                    onTap: codeSent ? (otp.text.length == 6 ? verify : null) : send,
                  ),
                  const SizedBox(height: 12),
                  Text('Secured with Firebase Authentication',
                      textAlign: TextAlign.center, style: FD.ui(12, color: FD.muted)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Six OTP boxes over one hidden text field.
class OtpBoxes extends StatefulWidget {
  const OtpBoxes({super.key, required this.controller, required this.focusNode, required this.onComplete});
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onComplete;

  @override
  State<OtpBoxes> createState() => _OtpBoxesState();
}

class _OtpBoxesState extends State<OtpBoxes> {
  @override
  Widget build(BuildContext context) {
    final t = widget.controller.text;
    return Stack(children: [
      Row(children: [
        for (var i = 0; i < 6; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: FD.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: i == t.length && widget.focusNode.hasFocus ? FD.amber : (i < t.length ? FD.navy : FD.line),
                  width: i == t.length && widget.focusNode.hasFocus ? 2 : 1.5,
                ),
              ),
              child: Text(i < t.length ? t[i] : '', style: FD.mono(22, weight: FontWeight.w700)),
            ),
          ),
        ]
      ]),
      Positioned.fill(
        child: Opacity(
          opacity: 0,
          child: TextField(
            controller: widget.controller,
            focusNode: widget.focusNode,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            showCursor: false,
            onChanged: (v) {
              setState(() {});
              if (v.length == 6) widget.onComplete();
            },
          ),
        ),
      ),
    ]);
  }
}
