import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/session.dart';
import '../router.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/entrance_fader.dart';

/// Staggered entrance for the n-th element of a form.
Widget _enter(int i, Widget child) =>
    EntranceFader(delay: Duration(milliseconds: 70 * i), offset: 18, blur: 4, child: child);

// 01 Welcome
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget choice(String title, String sub, String icon, Color iconBg, Color iconFg, String to, {bool primary = false}) =>
        Material(
          color: FD.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: primary ? FD.navy : FD.line, width: 1.5),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => context.go(to),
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
                const EntranceFader(blur: 8, child: FdLogo(width: 150, color: FD.paper, window: FD.amber)),
                const SizedBox(height: 18),
                _enter(1, Text('Fuel Drop', style: FD.serif(46, color: FD.paper, height: 1))),
                const SizedBox(height: 18),
                _enter(
                  2,
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 280),
                    child: Text(
                      'Fueling you, wherever you are — vehicles, boats, generators and machines, refilled on site.',
                      style: FD.ui(16, color: FD.line, height: 1.45),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                _enter(
                  3,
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
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _enter(4, Text('GET STARTED', style: FD.mono(12, color: FD.muted, letterSpacing: 1.5))),
                const SizedBox(height: 14),
                _enter(
                  5,
                  choice('Sign in', 'Customers, drivers and office staff', Ic.arrow, FD.amber, FD.navy, '/login',
                      primary: true),
                ),
                const SizedBox(height: 14),
                _enter(
                  6,
                  choice('New customer', 'Create an account to order fuel', Ic.building, FD.navy, FD.paper,
                      '/register'),
                ),
                const SizedBox(height: 14),
                _enter(
                  7,
                  Text('Drivers and office staff: your account is set up by the office.',
                      textAlign: TextAlign.center, style: FD.ui(13, color: FD.muted)),
                ),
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

/// Shared layout for sign in and registration.
class _AuthPage extends StatelessWidget {
  const _AuthPage({required this.title, required this.sub, required this.fields, required this.button, this.footer});
  final String title, sub;
  final List<Widget> fields;
  final Widget button;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    var i = 0;
    return Scaffold(
      body: PhoneFrame(
        child: SafeArea(
          child: CustomScrollView(slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: AutofillGroup(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      SquareButton(icon: Ic.back, label: 'Back', onTap: () => context.go('/')),
                      const FdLogo(width: 64),
                    ]),
                    const SizedBox(height: 24),
                    _enter(i++, Text(title, style: FD.serif(34, height: 1.1))),
                    const SizedBox(height: 8),
                    _enter(i++, Text(sub, style: FD.ui(15, color: FD.muted, height: 1.5))),
                    const SizedBox(height: 24),
                    for (final f in fields) _enter(i++, f),
                    const Spacer(),
                    const SizedBox(height: 24),
                    _enter(i++, button),
                    if (footer != null) ...[const SizedBox(height: 14), _enter(i++, footer!)],
                  ]),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// +973 prefix and an 8-digit Bahrain mobile number.
class _PhoneField extends StatelessWidget {
  const _PhoneField({required this.controller});
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
              controller: controller,
              mono: true,
              hint: '3600 0000',
              keyboard: TextInputType.phone,
              // "username" lets iOS Keychain / Google save the number with the password.
              autofillHints: const [AutofillHints.username],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
              action: TextInputAction.next,
            ),
          ),
        ]),
      ]);
}

class _PasswordField extends StatefulWidget {
  const _PasswordField({required this.controller, this.label = 'Password', this.isNew = false, this.onSubmitted});
  final TextEditingController controller;
  final String label;
  final bool isNew;
  final ValueChanged<String>? onSubmitted;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool hidden = true;

  @override
  Widget build(BuildContext context) => FdField(
        controller: widget.controller,
        label: widget.label,
        obscure: hidden,
        hint: widget.isNew ? 'At least 6 characters' : null,
        autofillHints: [widget.isNew ? AutofillHints.newPassword : AutofillHints.password],
        action: widget.onSubmitted == null ? TextInputAction.next : TextInputAction.done,
        onSubmitted: widget.onSubmitted,
        suffixIcon: IconButton(
          tooltip: hidden ? 'Show password' : 'Hide password',
          onPressed: () => setState(() => hidden = !hidden),
          icon: FdIcon(hidden ? Ic.eye : Ic.eyeOff, size: 20, color: FD.muted),
        ),
      );
}

Widget _error(String? e) => AnimatedSize(
      duration: const Duration(milliseconds: 200),
      child: e == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(e, style: FD.ui(13, color: FD.red, weight: FontWeight.w600)),
            ),
    );

String? _e164(TextEditingController phone) {
  final digits = phone.text.replaceAll(RegExp(r'\D'), '');
  return digits.length == 8 ? '+973$digits' : null;
}

// 02 Sign in — everyone, phone + password
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final phone = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    phone.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final e164 = _e164(phone);
    if (e164 == null) return setState(() => error = 'Enter your 8-digit Bahrain mobile number');
    if (password.text.isEmpty) return setState(() => error = 'Enter your password');
    setState(() {
      busy = true;
      error = null;
    });
    final err = await context.read(sessionProvider.notifier).signIn(e164, password.text);
    // On success the navigator moves to the role's home screen.
    if (mounted) {
      setState(() {
        busy = false;
        error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) => _AuthPage(
        title: 'Welcome back',
        sub: 'Sign in with your mobile number and password.',
        fields: [
          _PhoneField(controller: phone),
          const SizedBox(height: 16),
          _PasswordField(controller: password, onSubmitted: (_) => submit()),
          _error(error),
        ],
        button: FdButton('Sign in', trailingIcon: Ic.arrow, height: 58, busy: busy, onTap: submit),
        footer: Center(
          child: TextButton(
            onPressed: () => context.go('/register'),
            child: Text.rich(TextSpan(style: FD.ui(14, color: FD.muted), children: [
              const TextSpan(text: 'New customer? '),
              TextSpan(text: 'Create an account', style: FD.ui(14, weight: FontWeight.w800)),
            ])),
          ),
        ),
      );
}

// 03 Register — customers only (company or individual)
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  int kind = 0; // 0 company, 1 individual
  final cr = TextEditingController();
  final name = TextEditingController();
  final phone = TextEditingController();
  final password = TextEditingController();
  final confirm = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    for (final c in [cr, name, phone, password, confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    final e164 = _e164(phone);
    final err = name.text.trim().isEmpty
        ? 'Enter your ${kind == 0 ? 'company' : 'full'} name'
        : e164 == null
            ? 'Enter your 8-digit Bahrain mobile number'
            : password.text.length < 6
                ? 'Password must be at least 6 characters'
                : password.text != confirm.text
                    ? 'Passwords do not match'
                    : null;
    if (err != null) return setState(() => error = err);
    setState(() {
      busy = true;
      error = null;
    });
    final result = await context.read(sessionProvider.notifier).register(
          e164: e164!,
          password: password.text,
          kind: kind == 0 ? 'company' : 'individual',
          name: name.text.trim(),
          cr: kind == 0 && cr.text.trim().isNotEmpty ? cr.text.trim() : null,
        );
    if (mounted) {
      setState(() {
        busy = false;
        error = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) => _AuthPage(
        title: 'Create your account',
        sub: 'One account for your whole operation — invite your site managers later.',
        fields: [
          Segmented(options: const ['Company', 'Individual'], index: kind, onChanged: (i) => setState(() => kind = i)),
          const SizedBox(height: 20),
          FdField(
            controller: name,
            label: kind == 0 ? 'Company name' : 'Full name',
            hint: kind == 0 ? 'Al Noor Marine & Logistics' : 'Your name',
            autofillHints: [kind == 0 ? AutofillHints.organizationName : AutofillHints.name],
            action: TextInputAction.next,
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            child: kind == 0
                ? Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: FdField(
                        controller: cr,
                        label: 'Commercial registration (CR) no.',
                        mono: true,
                        hint: 'CR 123456-1',
                        action: TextInputAction.next),
                  )
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: 20),
          _PhoneField(controller: phone),
          const SizedBox(height: 16),
          _PasswordField(controller: password, isNew: true),
          const SizedBox(height: 16),
          _PasswordField(controller: confirm, label: 'Confirm password', isNew: true, onSubmitted: (_) => submit()),
          _error(error),
        ],
        button: FdButton('Create account', trailingIcon: Ic.arrow, height: 58, busy: busy, onTap: submit),
        footer: Center(
          child: TextButton(
            onPressed: () => context.go('/login'),
            child: Text.rich(TextSpan(style: FD.ui(14, color: FD.muted), children: [
              const TextSpan(text: 'Already have an account? '),
              TextSpan(text: 'Sign in', style: FD.ui(14, weight: FontWeight.w800)),
            ])),
          ),
        ),
      );
}
