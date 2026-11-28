import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../data/session.dart';
import '../router.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Light for customers and office, dark for the driver app.
class _Pal {
  const _Pal(this.dark, this.bg, this.fg, this.muted, this.card, this.line);
  final bool dark;
  final Color bg, fg, muted, card, line;
  static const light = _Pal(false, FD.paper, FD.navy, FD.muted, FD.card, FD.line);
  static const night = _Pal(true, FD.night, FD.paper, FD.nightMuted, FD.nightTrack, FD.nightDivider);
}

AppUser _me(BuildContext c) => c.read(sessionProvider).user!;
_Pal _palOf(AppUser me) => me.role == Role.driver ? _Pal.night : _Pal.light;
String _base(AppUser me) => '${homeOf(me.role)}/settings';
String _roleName(Role r) => switch (r) { Role.customer => 'Customer', Role.driver => 'Driver', Role.office => 'Office' };

/// Notification choices per role: (key, title, description).
List<(String, String, String)> _prefsFor(Role r) => switch (r) {
      Role.customer => const [
          ('orderUpdates', 'Order updates', 'Approved, assigned, on the way, delivered.'),
          ('tankerArrival', 'Tanker arriving', 'When the tanker is close to your site.'),
          ('scheduleReminders', 'Schedule reminders', 'A reminder before a scheduled delivery.'),
          ('invoices', 'Receipts and invoices', 'When your signed receipt is ready.'),
        ],
      Role.driver => const [
          ('newStops', 'New stops', 'When the office adds a stop to your route.'),
          ('routeChanges', 'Route changes', 'When a stop is moved or cancelled.'),
          ('lowStock', 'Low tanker stock', 'When the tanker may not cover the jobs left.'),
        ],
      Role.office => const [
          ('newRequests', 'New requests', 'When a customer places an order.'),
          ('criticalOrders', 'Critical orders', 'Urgent orders that need a tanker now.'),
          ('lowStock', 'Low tanker stock', 'When a tanker cannot cover its jobs.'),
          ('invoiceHolds', 'Invoices on hold', 'When an invoice waits for review.'),
        ],
    };

// ---------------------------------------------------------------- shell

class _Page extends StatelessWidget {
  const _Page({required this.me, required this.title, required this.children, this.backTo});
  final AppUser me;
  final String title;
  final List<Widget> children;
  final String? backTo;

  @override
  Widget build(BuildContext context) {
    final p = _palOf(me);
    return Scaffold(
      backgroundColor: p.bg,
      body: DefaultTextStyle(
        style: FD.ui(14, color: p.fg),
        child: PhoneFrame(
          bg: p.bg,
          child: SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(children: [
                  SquareButton(icon: Ic.back, label: 'Back', dark: p.dark, onTap: () => context.go(backTo ?? homeOf(me.role))),
                  const SizedBox(width: 14),
                  Expanded(child: Text(title, style: FD.serif(24, color: p.fg))),
                ]),
              ),
              Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 28), children: children)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.p, this.children);
  final _Pal p;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.line, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
            children[i],
          ],
        ]),
      );
}

class _Tile extends StatelessWidget {
  const _Tile(this.p, this.icon, this.title, {this.subtitle, this.onTap, this.trailing, this.color});
  final _Pal p;
  final String icon, title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color? color;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            FdIcon(icon, size: 22, color: color ?? p.fg),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: FD.ui(15, color: color ?? p.fg, weight: FontWeight.w700)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: FD.ui(12, color: p.muted)),
                ],
              ]),
            ),
            if (trailing != null) trailing! else if (onTap != null) FdIcon(Ic.chevron, size: 18, color: p.muted),
          ]),
        ),
      );
}

Widget _gap([double h = 16]) => SizedBox(height: h);

// ---------------------------------------------------------------- main settings

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final me = _me(context);
    final p = _palOf(me);
    final base = _base(me);
    return _Page(me: me, title: 'Settings', children: [
      InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.go('$base/profile'),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: FD.navy, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: FD.amber, shape: BoxShape.circle),
              child: Text(me.name.isEmpty ? '?' : me.name.characters.first.toUpperCase(),
                  style: FD.serif(24, color: FD.navy)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(me.name, style: FD.serif(19, color: FD.paper), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(me.phone, style: FD.mono(13, color: FD.onNavyMuted)),
              ]),
            ),
            Pill(_roleName(me.role).toUpperCase(), bg: FD.amber, fg: FD.navy),
          ]),
        ),
      ),
      _gap(22),
      SectionLabel('Account', dark: p.dark),
      _gap(8),
      _Group(p, [
        _Tile(p, Ic.user, 'Profile', subtitle: 'Your name and details', onTap: () => context.go('$base/profile')),
        _Tile(p, Ic.bell, 'Notifications', subtitle: 'Choose what we tell you', onTap: () => context.go('$base/notifications')),
        _Tile(p, Ic.lock, 'Change password', subtitle: 'Keep your account safe', onTap: () => context.go('$base/password')),
      ]),
      _gap(22),
      SectionLabel('Help and legal', dark: p.dark),
      _gap(8),
      _Group(p, [
        _Tile(p, Ic.phone, 'Contact us', subtitle: 'Call or message the office', onTap: () => context.go('$base/contact')),
        _Tile(p, Ic.shield, 'Privacy policy', subtitle: 'How we use your information', onTap: () => context.go('$base/privacy')),
        _Tile(p, Ic.info, 'About Fuel Drop', subtitle: 'Version and credits', onTap: () => context.go('$base/about')),
      ]),
      _gap(24),
      FdButton('Sign out',
          kind: p.dark ? BtnKind.ghostDark : BtnKind.outline,
          icon: Ic.logout,
          onTap: () => context.read(sessionProvider.notifier).signOut()),
      if (me.role == Role.customer) ...[
        _gap(28),
        SectionLabel('Danger zone'),
        _gap(8),
        _Group(p, [
          _Tile(p, Ic.trash, 'Delete my account',
              subtitle: 'Removes your profile, sites and assets', color: FD.red, onTap: () => _confirmDelete(context, me)),
        ]),
      ],
    ]);
  }
}

Future<void> _confirmDelete(BuildContext context, AppUser me) async {
  final pass = TextEditingController();
  String? error;
  bool busy = false;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        backgroundColor: FD.paper,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text('Delete your account?', style: FD.serif(22)),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              'This removes your profile, sites and assets and you will not be able to sign in again. '
              'Past orders and invoices are kept for our records.\n\nType your password to confirm.',
              style: FD.ui(14, color: FD.muted, height: 1.4),
            ),
            _gap(14),
            FdField(controller: pass, obscure: true, hint: 'Password', action: TextInputAction.done),
            if (error != null) ...[
              _gap(10),
              Text(error!, style: FD.ui(13, color: FD.red, weight: FontWeight.w700)),
            ],
          ]),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(ctx),
            child: Text('Keep my account', style: FD.ui(14, weight: FontWeight.w800)),
          ),
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    if (pass.text.isEmpty) return setState(() => error = 'Enter your password.');
                    setState(() {
                      busy = true;
                      error = null;
                    });
                    final err = await ctx.read(sessionProvider.notifier).deleteAccount(pass.text);
                    if (!ctx.mounted) return;
                    if (err == null) return Navigator.pop(ctx); // signed out: the app returns to the welcome screen
                    setState(() {
                      busy = false;
                      error = err;
                    });
                  },
            child: busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: FD.red))
                : Text('Delete', style: FD.ui(14, color: FD.red, weight: FontWeight.w800)),
          ),
        ],
      ),
    ),
  );
  pass.dispose();
}

// ---------------------------------------------------------------- sub pages

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.page});
  final String page;

  @override
  Widget build(BuildContext context) => switch (page) {
        'profile' => const _ProfilePage(),
        'notifications' => const _NotificationsPage(),
        'password' => const _PasswordPage(),
        'contact' => const _ContactPage(),
        'privacy' => const _PrivacyPage(),
        'about' => const _AboutPage(),
        _ => const Scaffold(body: Center(child: Text('Page not found'))),
      };
}

// Profile
class _ProfilePage extends StatefulWidget {
  const _ProfilePage();
  @override
  State<_ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<_ProfilePage> {
  late final name = TextEditingController(text: _me(context).name);
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> save(AppUser me) async {
    final v = name.text.trim();
    if (v.length < 2) return toast(context, 'Enter your name');
    final session = context.read(sessionProvider.notifier);
    setState(() => busy = true);
    try {
      await Repo.i.updateName(me, v);
      await session.refreshUser();
      if (mounted) toast(context, 'Profile saved');
    } catch (e) {
      if (mounted) toast(context, 'Could not save: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget info(_Pal p, String label, String value, {bool mono = false}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Expanded(child: Text(label, style: FD.ui(13, color: p.muted, weight: FontWeight.w700))),
          Flexible(
            child: Text(value,
                textAlign: TextAlign.right,
                style: mono ? FD.mono(14, color: p.fg, weight: FontWeight.w700) : FD.ui(14, color: p.fg, weight: FontWeight.w700)),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final me = _me(context);
    final p = _palOf(me);
    return _Page(me: me, title: 'Profile', backTo: _base(me), children: [
      FdField(controller: name, label: me.role == Role.customer ? 'Name or company name' : 'Your name', dark: p.dark),
      _gap(18),
      _Group(p, [
        info(p, 'Phone number', me.phone, mono: true),
        info(p, 'Account type', _roleName(me.role)),
        if (me.role == Role.customer && me.companyId != null)
          Live<Company?>(
            Repo.i.company(me.companyId!),
            builder: (context, c) => c == null
                ? const SizedBox.shrink()
                : Column(children: [
                    info(p, 'Customer type', c.kind == 'company' ? 'Company' : 'Individual'),
                    if (c.cr != null && c.cr!.isNotEmpty) ...[Divider(height: 1, thickness: 1, color: p.line), info(p, 'CR number', c.cr!, mono: true)],
                  ]),
          ),
        if (me.role == Role.driver && me.tankerId != null)
          Live<Tanker?>(
            Repo.i.tanker(me.tankerId!),
            dark: true,
            builder: (context, t) => t == null
                ? const SizedBox.shrink()
                : Column(children: [
                    info(p, 'Tanker', t.code, mono: true),
                    Divider(height: 1, thickness: 1, color: p.line),
                    info(p, 'Plate', t.plate, mono: true),
                  ]),
          ),
      ]),
      _gap(10),
      Text('Your phone number is your login, so it cannot be changed here. Contact the office if it must change.',
          style: FD.ui(12, color: p.muted, height: 1.4)),
      _gap(22),
      FdButton('Save changes', busy: busy, onTap: () => save(me)),
    ]);
  }
}

// Notifications
class _NotificationsPage extends StatelessWidget {
  const _NotificationsPage();

  @override
  Widget build(BuildContext context) {
    final me = _me(context);
    final p = _palOf(me);
    return _Page(me: me, title: 'Notifications', backTo: _base(me), children: [
      Text('Choose which updates you want about Fuel Drop. Your choices are saved to your account.',
          style: FD.ui(14, color: p.muted, height: 1.4)),
      _gap(16),
      Live<Map<String, bool>>(
        Repo.i.prefs(me.uid),
        dark: p.dark,
        builder: (context, on) => _Group(p, [
          for (final (key, title, desc) in _prefsFor(me.role))
            _Tile(
              p,
              Ic.bell,
              title,
              subtitle: desc,
              trailing: Switch(
                value: on[key] ?? true,
                activeTrackColor: FD.teal,
                activeThumbColor: Colors.white,
                onChanged: (v) => Repo.i.setPref(me.uid, key, v).catchError((e) {
                  if (context.mounted) toast(context, 'Could not save: $e');
                }),
              ),
            ),
        ]),
      ),
    ]);
  }
}

// Change password
class _PasswordPage extends StatefulWidget {
  const _PasswordPage();
  @override
  State<_PasswordPage> createState() => _PasswordPageState();
}

class _PasswordPageState extends State<_PasswordPage> {
  final current = TextEditingController(), next = TextEditingController(), again = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    current.dispose();
    next.dispose();
    again.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (current.text.isEmpty) return setState(() => error = 'Enter your current password.');
    if (next.text.length < 6) return setState(() => error = 'The new password needs at least 6 characters.');
    if (next.text != again.text) return setState(() => error = 'The two new passwords do not match.');
    if (next.text == current.text) return setState(() => error = 'Choose a password you have not used now.');
    setState(() {
      busy = true;
      error = null;
    });
    final err = await context.read(sessionProvider.notifier).changePassword(current.text, next.text);
    if (!mounted) return;
    setState(() {
      busy = false;
      error = err;
    });
    if (err == null) {
      current.clear();
      next.clear();
      again.clear();
      toast(context, 'Password changed');
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = _me(context);
    final p = _palOf(me);
    return _Page(me: me, title: 'Change password', backTo: _base(me), children: [
      Text('Enter your current password, then choose a new one.', style: FD.ui(14, color: p.muted, height: 1.4)),
      _gap(18),
      FdField(controller: current, label: 'Current password', obscure: true, dark: p.dark),
      _gap(14),
      FdField(controller: next, label: 'New password', obscure: true, dark: p.dark),
      _gap(14),
      FdField(controller: again, label: 'New password again', obscure: true, dark: p.dark),
      if (error != null) ...[
        _gap(12),
        Text(error!, style: FD.ui(13, color: p.dark ? FD.amber : FD.red, weight: FontWeight.w700)),
      ],
      _gap(22),
      FdButton('Change password', busy: busy, onTap: save),
      _gap(14),
      Text('Forgot your password? Ask the office to reset it for you.', style: FD.ui(12, color: p.muted, height: 1.4)),
    ]);
  }
}

// Contact us
class _ContactPage extends StatelessWidget {
  const _ContactPage();

  @override
  Widget build(BuildContext context) {
    final me = _me(context);
    final p = _palOf(me);
    return _Page(me: me, title: 'Contact us', backTo: _base(me), children: [
      Text('Something wrong with an order or your account? Talk to the Fuel Drop office. Please have your order number ready.',
          style: FD.ui(14, color: p.muted, height: 1.4)),
      _gap(18),
      FutureBuilder<String?>(
        future: Repo.i.officePhone(),
        builder: (context, s) {
          final phone = s.data;
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(strokeWidth: 2.5)));
          }
          if (phone == null || phone.isEmpty) {
            return Text('The office number is not set yet.', style: FD.ui(14, color: p.muted));
          }
          final digits = phone.replaceAll(RegExp(r'\D'), '');
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line, width: 1.5)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('OFFICE', style: FD.label(color: p.muted)),
                _gap(6),
                SelectableText(phone, style: FD.mono(22, color: p.fg, weight: FontWeight.w700)),
              ]),
            ),
            _gap(14),
            FdButton('Call the office', icon: Ic.phone, onTap: () => launchUrl(Uri.parse('tel:$phone'))),
            _gap(10),
            FdButton('Send a text message',
                icon: Ic.message,
                kind: p.dark ? BtnKind.ghostDark : BtnKind.outline,
                onTap: () => launchUrl(Uri.parse('sms:$phone'))),
            _gap(10),
            FdButton('WhatsApp',
                kind: p.dark ? BtnKind.ghostDark : BtnKind.outline,
                onTap: () => launchUrl(Uri.parse('https://wa.me/$digits'), mode: LaunchMode.externalApplication)),
          ]);
        },
      ),
    ]);
  }
}

// Privacy policy
class _PrivacyPage extends StatelessWidget {
  const _PrivacyPage();

  static const _sections = [
    ('What we collect',
        'Your name or company name, your phone number, and your company registration number if you are a company. '
            'For deliveries we also keep your sites and their map position, your assets (such as boats, generators and tanks), your orders and the fuel delivered. '
            'When a driver finishes a delivery we keep the meter readings, any meter photo, and the signature of the person who received the fuel.'),
    ('Location',
        'Drivers share their tanker position while they are on duty, so customers can follow the delivery on the map and the office can dispatch. '
            'Customers do not share their own phone location. We only use the site position you give us.'),
    ('How we use it',
        'To take your order, send a tanker, show you where it is, and give you a signed receipt and invoice. '
            'We also use it to keep the fuel stock of each tanker correct and to keep an audit log of changes.'),
    ('Who can see it',
        'Customers see only their own data. Drivers see the stops on their route. Office staff and the administrator see orders and accounts so they can run the service. '
            'We do not sell your information or share it for advertising.'),
    ('Where it is stored',
        'Your data is stored with Google Firebase (Authentication and Realtime Database), in the europe-west1 region. Access is limited by security rules for each role.'),
    ('How long we keep it',
        'We keep your profile while your account is open. Orders, invoices and signed receipts are kept after the account is deleted, because the business needs them for accounting and safety records.'),
    ('Your choices',
        'You can change your name, your password and your notification choices in Settings. '
            'Customers can delete their account in Settings. This removes your profile, sites and assets and you will not be able to sign in again.'),
    ('Contact',
        'Questions about your information? Open Contact us in Settings and talk to the office.'),
  ];

  @override
  Widget build(BuildContext context) {
    final me = _me(context);
    final p = _palOf(me);
    return _Page(me: me, title: 'Privacy policy', backTo: _base(me), children: [
      Text('VERSION 1.0 · PROJECT DRAFT', style: FD.label(color: p.muted)),
      _gap(6),
      Text('This is the plain-language policy for the Fuel Drop project. It should be reviewed before public launch.',
          style: FD.ui(12, color: p.muted, height: 1.4)),
      for (final (h, body) in _sections) ...[
        _gap(20),
        Text(h, style: FD.serif(18, color: p.fg)),
        _gap(6),
        Text(body, style: FD.ui(14, color: p.fg, height: 1.5)),
      ],
    ]);
  }
}

// About
class _AboutPage extends StatelessWidget {
  const _AboutPage();

  @override
  Widget build(BuildContext context) {
    final me = _me(context);
    final p = _palOf(me);
    return _Page(me: me, title: 'About', backTo: _base(me), children: [
      _gap(10),
      Center(child: FdLogo(width: 110, color: p.fg)),
      _gap(14),
      Center(child: Text('Fuel Drop', style: FD.serif(28, color: p.fg))),
      _gap(4),
      Center(child: Text('Fuel comes to you.', style: FD.ui(14, color: p.muted))),
      _gap(24),
      _Group(p, [
        _Tile(p, Ic.info, 'Version', trailing: Text('1.0.0', style: FD.mono(14, color: p.fg, weight: FontWeight.w700))),
        _Tile(p, Ic.drop, 'Service', trailing: Text('Fuel delivery, Bahrain', style: FD.ui(13, color: p.muted, weight: FontWeight.w700))),
        _Tile(p, Ic.grid, 'Built with', trailing: Text('Flutter and Firebase', style: FD.ui(13, color: p.muted, weight: FontWeight.w700))),
      ]),
    ]);
  }
}
