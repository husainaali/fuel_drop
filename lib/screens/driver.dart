import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../data/session.dart';
import '../services/device.dart';
import '../router.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/signature_pad.dart';
import 'customer_track.dart' show dial, hm;

AppUser _me(BuildContext c) => c.read(sessionProvider).user!;

Stream<bool> connected() =>
    FirebaseDatabase.instance.ref('.info/connected').onValue.map((e) => e.snapshot.value == true);

bool _today(int? ms) {
  if (ms == null) return false;
  final d = DateTime.fromMillisecondsSinceEpoch(ms), n = DateTime.now();
  return d.year == n.year && d.month == n.month && d.day == n.day;
}

/// Today's stops for a tanker: finished today first, then open ones in route order.
List<FuelOrder> routeOf(List<FuelOrder> orders) {
  final done = orders.where((o) => o.atLeast('signed') && _today(o.times['signed'])).toList()
    ..sort((a, b) => (a.times['signed'] ?? 0).compareTo(b.times['signed'] ?? 0));
  final open = orders.where((o) => !o.atLeast('signed')).toList()
    ..sort((a, b) {
      // A stop already under way always stays first.
      final s = b.step.compareTo(a.step);
      if (a.atLeast('en_route') || b.atLeast('en_route')) return s;
      return (a.stopOrder ?? a.dueAt).compareTo(b.stopOrder ?? b.dueAt);
    });
  return [...done, ...open];
}

/// Publishes the tanker position while the driver is on duty.
class DriverLocation {
  static StreamSubscription? _sub;
  static String? _tid;

  static Future<void> start(String tid) async {
    if (_tid == tid && _sub != null) return;
    await stop();
    _tid = tid;
    final first = await Gps.current();
    if (first != null) await Repo.i.publishLocation(tid, first.latitude, first.longitude);
    _sub = Gps.track().listen((p) => Repo.i.publishLocation(tid, p.latitude, p.longitude), onError: (_) {});
  }

  static Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _tid = null;
  }
}

class _DarkScaffold extends StatelessWidget {
  const _DarkScaffold({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: FD.night,
        body: DefaultTextStyle(
          style: FD.ui(14, color: FD.paper),
          child: PhoneFrame(bg: FD.night, child: SafeArea(child: child)),
        ),
      );
}

// D1 Today's route
class DriverRouteScreen extends StatelessWidget {
  const DriverRouteScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final me = _me(context);
    if (me.tankerId == null) {
      return _DarkScaffold(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('No tanker assigned to ${me.name} yet. Ask the office.', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FdButton('Sign out', kind: BtnKind.ghostDark, onTap: () => context.read(sessionProvider.notifier).signOut()),
            ]),
          ),
        ),
      );
    }
    return _DarkScaffold(
      child: Live<Tanker?>(
        Repo.i.tanker(me.tankerId!),
        dark: true,
        builder: (context, t) => t == null
            ? const Center(child: Text('Tanker not found'))
            : Live<List<FuelOrder>>(
                Repo.i.tankerOrders(t.id),
                dark: true,
                builder: (context, orders) => _RouteBody(t: t, stops: routeOf(orders)),
              ),
      ),
    );
  }
}

class _RouteBody extends StatefulWidget {
  const _RouteBody({required this.t, required this.stops});
  final Tanker t;
  final List<FuelOrder> stops;

  @override
  State<_RouteBody> createState() => _RouteBodyState();
}

class _RouteBodyState extends State<_RouteBody> {
  bool busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.t.onDuty) DriverLocation.start(widget.t.id);
  }

  Future<void> toggleDuty() async {
    final on = !widget.t.onDuty;
    await Repo.i.setOnDuty(widget.t, on);
    on ? DriverLocation.start(widget.t.id) : DriverLocation.stop();
  }

  Future<void> load() async {
    final t = widget.t;
    final ctrls = [for (final c in t.compartments) TextEditingController(text: c.capacityL.round().toString())];
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: FD.paper,
        title: Text('Loaded at depot', style: FD.serif(22)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < t.compartments.length; i++) ...[
            FdField(
              controller: ctrls[i],
              label: 'C${i + 1} · ${fuelName(t.compartments[i].fuelType)} (max ${L(t.compartments[i].capacityL)})',
              mono: true,
              suffix: 'L',
              keyboard: TextInputType.number,
            ),
            const SizedBox(height: 12),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save load')),
        ],
      ),
    );
    if (ok != true) return;
    final litres = [
      for (var i = 0; i < ctrls.length; i++)
        (double.tryParse(ctrls[i].text) ?? 0).clamp(0, t.compartments[i].capacityL).toDouble()
    ];
    await Repo.i.loadTanker(t, litres, widget.stops.where((o) => !o.atLeast('signed')).toList());
  }

  Future<void> dip() async {
    final c = TextEditingController();
    final v = await showDialog<double>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: FD.paper,
        title: Text('Tank dip', style: FD.serif(22)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Measured litres left in all compartments. The office reconciles this against what you loaded and dispensed.',
              style: FD.ui(13, color: FD.muted)),
          const SizedBox(height: 12),
          FdField(controller: c, mono: true, suffix: 'L', keyboard: TextInputType.number),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, double.tryParse(c.text)), child: const Text('Save')),
        ],
      ),
    );
    if (v != null) await Repo.i.tankDip(widget.t, v);
  }

  Future<void> start(FuelOrder o) async {
    setState(() => busy = true);
    try {
      if (!o.atLeast('en_route')) {
        await Repo.i.setStatus(o, 'en_route', actor: 'Driver', text: 'On the way to ${o.companyName}');
      }
      if (mounted) context.go(o.atLeast('dispensing') ? '/d/dispense/${o.id}' : '/d/job/${o.id}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final stops = widget.stops;
    final done = stops.where((o) => o.atLeast('signed')).length;
    final open = stops.where((o) => !o.atLeast('signed')).toList();
    final next = open.firstOrNull;
    final loadedToday = t.loadedDay == Repo.dayKey();

    // Litres still needed per fuel vs on board.
    final need = <String, double>{};
    for (final o in open) {
      for (final l in o.lines) {
        need[l.fuelType] = (need[l.fuelType] ?? 0) + l.requestedL;
      }
    }
    final needTotal = need.values.fold(0.0, (a, b) => a + b);
    final short = need.entries.where((e) => t.litresOf(e.key) < e.value).map((e) => fuelShort(e.key)).toList();

    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 12), children: [
          Row(children: [
            Expanded(
              child: GestureDetector(
                onLongPress: () => context.read(sessionProvider.notifier).signOut(),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${t.code} · ${DateFormat('EEE d MMM').format(DateTime.now()).toUpperCase()}',
                      style: FD.mono(12, color: FD.nightMuted)),
                  const SizedBox(height: 2),
                  Text("Today's route", style: FD.serif(26, color: FD.paper)),
                ]),
              ),
            ),
            Semantics(
              button: true,
              label: t.onDuty ? 'On duty, tap to go off duty' : 'Off duty, tap to go on duty',
              child: Material(
                color: t.onDuty ? FD.teal : FD.navy,
                shape: StadiumBorder(side: t.onDuty ? BorderSide.none : const BorderSide(color: FD.nightLine, width: 1.5)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: toggleDuty,
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: t.onDuty ? FD.mint : FD.nightMuted),
                      ),
                      const SizedBox(width: 8),
                      Text(t.onDuty ? 'On duty' : 'Off duty', style: FD.ui(13, color: FD.paper, weight: FontWeight.w800)),
                    ]),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SquareButton(icon: Ic.user, label: 'Profile and settings', dark: true, onTap: () => context.go('/d/settings')),
          ]),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: FD.navy, borderRadius: BorderRadius.circular(22)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text('TANKER LOAD', style: FD.label(color: FD.nightMuted))),
                Text(loadedToday ? 'Loaded ${hm(t.loadedAt)} · depot' : 'Not loaded today', style: FD.ui(12, color: FD.nightMuted)),
              ]),
              const SizedBox(height: 14),
              for (final (i, c) in t.compartments.indexed) ...[
                Row(children: [
                  Expanded(child: Text('C${i + 1} · ${fuelName(c.fuelType)}', style: FD.ui(13, color: FD.paper, weight: FontWeight.w800))),
                  Text('${litresFmt.format(c.currentL)} / ${L(c.capacityL)}', style: FD.mono(13, color: FD.paper)),
                ]),
                const SizedBox(height: 6),
                BarGauge(c.capacityL == 0 ? 0 : c.currentL / c.capacityL * 100,
                    height: 22, track: FD.night, border: FD.nightLine, color: c.fuelType == 'diesel' ? FD.amber : FD.sky),
                const SizedBox(height: 14),
              ],
              Container(
                padding: const EdgeInsets.only(top: 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: FD.nightDivider))),
                child: Row(children: [
                  Expanded(child: Text("Needed for today's jobs", style: FD.ui(12, color: FD.nightMuted))),
                  Text(
                    short.isEmpty ? '${L(needTotal)} ✓ enough' : '${L(needTotal)} · short ${short.join(', ')}',
                    style: FD.mono(12, color: short.isEmpty ? FD.paper : FD.amber, weight: FontWeight.w700),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: FdButton(loadedToday ? 'Reload' : 'Record loading',
                      kind: loadedToday ? BtnKind.ghostDark : BtnKind.amber, height: 40, radius: 12, fontSize: 13, onTap: load),
                ),
                const SizedBox(width: 8),
                Expanded(child: FdButton('Tank dip', kind: BtnKind.ghostDark, height: 40, radius: 12, fontSize: 13, onTap: dip)),
              ]),
            ]),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: Text('${stops.length} STOPS · $done DONE', style: FD.label(color: FD.nightMuted))),
            StreamBuilder<bool>(
              stream: connected(),
              builder: (_, s) => Text(
                s.data == true ? 'Office synced' : 'Offline · will sync',
                style: FD.ui(12, color: s.data == true ? FD.nightMuted : FD.amber),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          if (stops.isEmpty) Text('No stops assigned yet.', style: FD.ui(13, color: FD.nightMuted)),
          for (final (i, o) in stops.indexed) _StopRow(n: i + 1, o: o, next: o == next),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: FdButton(
          next == null
              ? 'No open stops'
              : next.atLeast('en_route')
                  ? 'Continue stop ${stops.indexOf(next) + 1} · ${next.companyName}'
                  : 'Start stop ${stops.indexOf(next) + 1} · ${next.companyName}',
          trailingIcon: next == null ? null : Ic.arrow,
          height: 58,
          busy: busy,
          onTap: next == null ? null : () => start(next),
        ),
      ),
    ]);
  }
}

class _StopRow extends StatelessWidget {
  const _StopRow({required this.n, required this.o, required this.next});
  final int n;
  final FuelOrder o;
  final bool next;

  @override
  Widget build(BuildContext context) {
    final done = o.atLeast('signed');
    final urgent = !done && !next && o.isCall;
    final time = o.isCall
        ? (done ? hm(o.times['signed']) : 'ASAP')
        : hm(o.scheduledAt);
    final detail = done
        ? 'Delivered · ${L(o.dispensedL ?? o.totalL)} ${fuelShort(o.mainFuel)} · signed'
        : o.isCall
            ? '${o.siteName} · ${L(o.totalL)} ${fuelShort(o.mainFuel)}'
            : '${o.siteName} · ${o.lines.length == 1 ? o.lines.first.name : '${o.lines.length} assets'} · ${L(o.totalL)}';
    final (Color badgeBg, Color badgeFg, Border? badgeBorder) = done
        ? (FD.teal, FD.paper, null)
        : next
            ? (FD.amber, FD.navy, null)
            : urgent
                ? (FD.paper, FD.red, null)
                : (FD.navy, FD.paper, Border.all(color: FD.nightLine, width: 1.5));
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 40,
          child: Column(children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(10), border: badgeBorder),
              child: Text('$n', style: FD.mono(13, color: badgeFg, weight: FontWeight.w700)),
            ),
            Expanded(child: Container(width: 2, color: FD.nightDivider)),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Opacity(
            opacity: done ? 0.7 : 1,
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: next ? FD.paper : FD.navy,
                borderRadius: BorderRadius.circular(16),
                border: urgent ? Border.all(color: FD.amber, width: 1.5) : null,
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(urgent ? 'CALL ORDER · ${o.companyName}' : o.companyName,
                        style: FD.ui(14, color: next ? FD.navy : FD.paper, weight: FontWeight.w800)),
                  ),
                  Text(time, style: FD.mono(13, color: next ? FD.navy : FD.paper, weight: FontWeight.w700)),
                ]),
                const SizedBox(height: 4),
                Text(detail, style: FD.ui(12, color: next ? FD.muted : FD.nightMuted)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Loads order + this tanker's route + tanker for the stop screens.
class _StopLoader extends StatelessWidget {
  const _StopLoader({required this.orderId, required this.builder});
  final String orderId;
  final Widget Function(BuildContext, FuelOrder, Tanker, List<FuelOrder> route) builder;

  @override
  Widget build(BuildContext context) {
    final tid = _me(context).tankerId!;
    return _DarkScaffold(
      child: Live<FuelOrder?>(
        Repo.i.order(orderId),
        dark: true,
        builder: (context, o) => o == null
            ? const Center(child: Text('Order not found'))
            : Live<Tanker?>(
                Repo.i.tanker(tid),
                dark: true,
                builder: (context, t) => t == null
                    ? const SizedBox()
                    : Live<List<FuelOrder>>(
                        Repo.i.tankerOrders(tid),
                        dark: true,
                        builder: (context, all) => builder(context, o, t, routeOf(all)),
                      ),
              ),
      ),
    );
  }
}

Widget _stopHeader(BuildContext context, String back, Widget title) => Row(children: [
      SquareButton(icon: Ic.back, label: 'Back', dark: true, onTap: () => context.go(back)),
      const SizedBox(width: 12),
      Expanded(child: title),
    ]);

// D2 Job & safety check
class DriverJobScreen extends StatefulWidget {
  const DriverJobScreen({super.key, required this.orderId});
  final String orderId;

  @override
  State<DriverJobScreen> createState() => _DriverJobScreenState();
}

class _DriverJobScreenState extends State<DriverJobScreen> {
  static const checks = [
    'Engine of each asset is off',
    'Earth / grounding cable attached',
    'Fire extinguisher placed within reach',
    'No-smoking zone confirmed',
    'Spill kit and drip tray ready',
  ];
  final done = List.filled(checks.length, false);
  bool busy = false;

  Future<void> callCustomer(FuelOrder o) async {
    final s = await Repo.i.db.child('companies/${o.companyId}/phone').get();
    if (s.value != null) {
      await dial('${s.value}');
    } else if (mounted) {
      toast(context, 'No phone number on file for ${o.companyName}');
    }
  }

  Future<void> callOffice() async {
    final s = await Repo.i.db.child('config/officePhone').get();
    if (s.value != null) await dial('${s.value}');
  }

  @override
  Widget build(BuildContext context) => _StopLoader(
        orderId: widget.orderId,
        builder: (context, o, t, route) {
          final n = route.indexWhere((x) => x.id == o.id) + 1;
          final all = done.every((d) => d);
          final comp = t.compartments.indexWhere((c) => c.fuelType == o.mainFuel);
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _stopHeader(
                context,
                '/d',
                Text('STOP $n OF ${route.length} · ${o.code}', style: FD.mono(12, color: FD.nightMuted, letterSpacing: 1)),
              ),
              Expanded(
                child: ListView(padding: const EdgeInsets.only(top: 14), children: [
                  Text(o.companyName, style: FD.serif(28, color: FD.paper, height: 1.1)),
                  const SizedBox(height: 4),
                  Text(o.siteName, style: FD.ui(13, color: FD.nightMuted)),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(
                      child: _BigAction('Navigate', Ic.navigate, primary: true, onTap: o.siteLat == null
                          ? null
                          : () => launchUrl(Uri.parse(
                              'https://www.google.com/maps/dir/?api=1&destination=${o.siteLat},${o.siteLng}&travelmode=driving'))),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: _BigAction('Customer', Ic.phone, onTap: () => callCustomer(o))),
                    const SizedBox(width: 8),
                    Expanded(child: _BigAction('Office', Ic.monitor, onTap: callOffice)),
                  ]),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    decoration: BoxDecoration(color: FD.navy, borderRadius: BorderRadius.circular(20)),
                    child: Column(children: [
                      Row(children: [
                        Expanded(
                          child: Text(
                              'TO FILL · ${fuelTag(o.mainFuel)}${comp >= 0 ? ' FROM C${comp + 1}' : ''}',
                              style: FD.label(color: FD.nightMuted)),
                        ),
                        Text(L(o.totalL), style: FD.mono(13, color: FD.paper, weight: FontWeight.w700)),
                      ]),
                      const SizedBox(height: 8),
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 3.6,
                        children: [
                          for (final l in o.lines)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(color: FD.night, borderRadius: BorderRadius.circular(12)),
                              child: Row(children: [
                                Expanded(child: Text(l.name, overflow: TextOverflow.ellipsis, style: FD.ui(13, color: FD.paper))),
                                Text(litresFmt.format(l.requestedL), style: FD.mono(13, color: FD.paper)),
                              ]),
                            ),
                        ],
                      ),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  Text('SAFETY CHECK · ${done.where((d) => d).length}/${checks.length}', style: FD.label(color: FD.nightMuted)),
                  const SizedBox(height: 8),
                  for (var i = 0; i < checks.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Material(
                        color: FD.navy,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => setState(() => done[i] = !done[i]),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 46),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Row(children: [
                              Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: done[i] ? FD.amber : null,
                                  borderRadius: BorderRadius.circular(8),
                                  border: done[i] ? null : Border.all(color: FD.grey, width: 1.5),
                                ),
                                child: done[i] ? const Center(child: FdIcon(Ic.tick, size: 14, stroke: 3)) : null,
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Text(checks[i], style: FD.ui(14, color: FD.paper, weight: FontWeight.w600))),
                            ]),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 10),
              FdButton(
                all ? 'Arrived · start dispensing' : 'Complete safety check to start',
                kind: all ? BtnKind.amber : BtnKind.ghostDark,
                height: 58,
                busy: busy,
                onTap: !all
                    ? null
                    : () async {
                        setState(() => busy = true);
                        await Repo.i.setStatus(o, 'dispensing', actor: 'Driver', text: 'Arrived · safety check 5/5 complete');
                        if (context.mounted) context.go('/d/dispense/${o.id}');
                      },
              ),
            ]),
          );
        },
      );
}

class _BigAction extends StatelessWidget {
  const _BigAction(this.label, this.icon, {this.primary = false, this.onTap});
  final String label, icon;
  final bool primary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: primary ? FD.amber : FD.navy,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: primary ? BorderSide.none : const BorderSide(color: FD.nightLine, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(
            height: 64,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              FdIcon(icon, color: primary ? FD.navy : FD.paper, stroke: 2),
              const SizedBox(height: 4),
              Text(label, style: FD.ui(12, color: primary ? FD.navy : FD.paper, weight: primary ? FontWeight.w800 : FontWeight.w700)),
            ]),
          ),
        ),
      );
}

// D3 Dispensing · NFC
class DriverDispenseScreen extends StatelessWidget {
  const DriverDispenseScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) => _StopLoader(
        orderId: orderId,
        builder: (context, o, t, route) => Live<Delivery>(
          Repo.i.delivery(o.id),
          dark: true,
          builder: (context, d) => Live<List<Asset>>(
            Repo.i.assets(o.companyId),
            dark: true,
            builder: (context, assets) => _Dispense(o: o, t: t, d: d, assets: assets),
          ),
        ),
      );
}

class _Dispense extends StatefulWidget {
  const _Dispense({required this.o, required this.t, required this.d, required this.assets});
  final FuelOrder o;
  final Tanker t;
  final Delivery d;
  final List<Asset> assets;

  @override
  State<_Dispense> createState() => _DispenseState();
}

class _DispenseState extends State<_Dispense> {
  final start = TextEditingController();
  final end = TextEditingController();
  String? lineId;
  bool busy = false;
  String? nfcError;

  DeliveryLine? dl(String assetId) => widget.d.lines.where((l) => l.assetId == assetId).firstOrNull;

  OrderLine get line {
    final o = widget.o;
    return o.lines.firstWhere((l) => !(dl(l.assetId)?.done ?? false), orElse: () => o.lines.last);
  }

  void _syncFields() {
    if (lineId == line.assetId) return;
    lineId = line.assetId;
    final cur = dl(line.assetId);
    // Meter start defaults to where the previous asset finished.
    final prevEnd = widget.d.lines.where((l) => l.meterEnd != null).map((l) => l.meterEnd!).fold<double?>(
        null, (a, b) => a == null || b > a ? b : a);
    start.text = (cur?.meterStart ?? prevEnd)?.toStringAsFixed(1) ?? '';
    end.text = '';
    nfcError = null;
  }

  @override
  void dispose() {
    start.dispose();
    end.dispose();
    super.dispose();
  }

  Future<void> scan() async {
    final asset = widget.assets.where((a) => a.id == line.assetId).firstOrNull;
    if (!await Nfc.available()) {
      await _manual('NFC is not available on this phone.');
      return;
    }
    if (asset?.nfcTagId == null) {
      await _manual('${line.name} has no NFC tag paired yet.');
      return;
    }
    if (mounted) toast(context, 'Hold the phone near the tag on ${line.name}');
    final id = await Nfc.readTagId(prompt: 'Tap the tag on ${line.name}');
    if (!mounted) return;
    if (id == null) {
      setState(() => nfcError = 'No tag read — try again');
    } else if (id != asset!.nfcTagId) {
      setState(() => nfcError = 'Wrong tank: that tag is not ${line.name}');
      await Repo.i.log('Driver', 'Wrong tag tapped at ${line.name} ($id)', orderId: widget.o.id, tankerId: widget.t.id);
    } else {
      await Repo.i.nfcVerified(widget.o, line, manual: false);
    }
  }

  Future<void> _manual(String why) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: FD.paper,
        title: Text('Confirm tank manually?', style: FD.serif(20)),
        content: Text('$why The office will see this line as not NFC-verified.', style: FD.ui(14)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text("It's the right tank")),
        ],
      ),
    );
    if (ok == true) await Repo.i.nfcVerified(widget.o, line, manual: true);
  }

  Future<void> next() async {
    final s = double.tryParse(start.text), e = double.tryParse(end.text);
    if (s == null || e == null || e <= s) {
      toast(context, 'Enter the meter start and end readings');
      return;
    }
    setState(() => busy = true);
    try {
      String? photo;
      try {
        photo = await MeterPhoto.take();
      } catch (_) {}
      if (photo == null && mounted) toast(context, 'No meter photo — the office will see this line without proof');
      await Repo.i.meterEnd(widget.o, line, s, e, photo);
      final remaining = widget.o.lines.where((l) => l.assetId != line.assetId && !(dl(l.assetId)?.done ?? false));
      if (remaining.isEmpty && mounted) context.go('/d/handover/${widget.o.id}');
    } catch (err) {
      if (mounted) toast(context, '$err');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    _syncFields();
    final o = widget.o, t = widget.t;
    final idx = o.lines.indexWhere((l) => l.assetId == line.assetId);
    final cur = dl(line.assetId);
    final verified = cur?.nfcVerifiedAt != null;
    final s = double.tryParse(start.text), e = double.tryParse(end.text);
    final now = (s != null && e != null && e > s) ? e - s : 0.0;
    final ci = t.compartments.indexWhere((c) => c.fuelType == line.fuelType);
    final soFar = widget.d.lines.where((l) => l.done).fold(0.0, (a, l) => a + l.dispensedL);
    final remaining = ci < 0 ? 0.0 : t.compartments[ci].currentL - soFar - now;
    final mins = cur?.nfcVerifiedAt == null
        ? 0.0
        : DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(cur!.nfcVerifiedAt!)).inSeconds / 60;
    final flow = mins > 0.5 && now > 0 ? now / mins : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _stopHeader(
          context,
          '/d/job/${o.id}',
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Dispensing · ${o.companyName.split(' ').first}', style: FD.ui(16, color: FD.paper, weight: FontWeight.w800)),
            Text('ASSET ${idx + 1} OF ${o.lines.length} · ${fuelTag(line.fuelType)}${ci >= 0 ? ' C${ci + 1}' : ''}',
                style: FD.mono(12, color: FD.nightMuted)),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.only(top: 16), children: [
            Row(children: [
              for (final (i, l) in o.lines.indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: (dl(l.assetId)?.done ?? false) ? FD.teal : (l.assetId == line.assetId ? FD.amber : null),
                      borderRadius: BorderRadius.circular(12),
                      border: (dl(l.assetId)?.done ?? false) || l.assetId == line.assetId
                          ? null
                          : Border.all(color: FD.nightLine, width: 1.5),
                    ),
                    child: Text(
                      '${_short(l.name)}${(dl(l.assetId)?.done ?? false) ? ' ✓' : ''}',
                      overflow: TextOverflow.ellipsis,
                      style: FD.mono(13,
                          color: l.assetId == line.assetId ? FD.navy : FD.paper,
                          weight: l.assetId == line.assetId || (dl(l.assetId)?.done ?? false) ? FontWeight.w700 : FontWeight.w500),
                    ),
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 16),
            Material(
              color: FD.navy,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: verified ? FD.teal : (nfcError != null ? FD.red : FD.amber), width: 1.5),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: verified ? null : scan,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(children: [
                    FdIcon(Ic.nfc, size: 26, color: verified ? FD.mint : FD.amber),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                          verified
                              ? (cur!.nfcManual ? 'Confirmed manually · ${line.name}' : 'Tank tag verified · ${line.name}')
                              : 'Tap the tank tag on ${line.name}',
                          style: FD.ui(14, color: FD.paper, weight: FontWeight.w800),
                        ),
                        Text(
                          verified
                              ? 'Tapped ${hm(cur!.nfcVerifiedAt)} · matches order line'
                              : (nfcError ?? 'Proves the right tank gets the fuel'),
                          style: FD.ui(12, color: nfcError != null && !verified ? FD.amber : FD.nightMuted),
                        ),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: PumpDial(
                value: now,
                target: line.requestedL,
                size: 280,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('METER', style: FD.mono(12, color: FD.nightMuted, letterSpacing: 2)),
                  Text(now.toStringAsFixed(1), style: FD.mono(54, color: FD.paper, weight: FontWeight.w700, letterSpacing: -2)),
                  Text('of ${L(line.requestedL)} requested', style: FD.ui(14, color: FD.nightMuted)),
                  if (flow != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: FD.nightTrack, borderRadius: BorderRadius.circular(999)),
                      child: Text('${flow.round()} L/min', style: FD.mono(12, color: FD.paper, weight: FontWeight.w700)),
                    ),
                  ],
                ]),
              ),
            ),
            Row(children: [
              Expanded(child: _MeterBox('Meter start', start, enabled: verified, onChanged: () => setState(() {}))),
              const SizedBox(width: 8),
              Expanded(child: _MeterBox('Meter end', end, enabled: verified, onChanged: () => setState(() {}))),
            ]),
            const SizedBox(height: 8),
            Text(ci < 0 ? 'No ${fuelName(line.fuelType)} compartment on this tanker' : 'C${ci + 1} remaining after this: ${L(remaining)}',
                style: FD.ui(12, color: ci < 0 || remaining < 0 ? FD.amber : FD.nightMuted)),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: FdButton('Pause', kind: BtnKind.ghostDark, height: 58, fontSize: 15, onTap: () => context.go('/d'))),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FdButton('Photo meter & next',
                icon: Ic.camera, height: 58, fontSize: 15, busy: busy, onTap: verified && now > 0 ? next : null),
          ),
        ]),
      ]),
    );
  }

  static String _short(String n) {
    final m = RegExp(r'([A-Z]{1,3}-?\d+)$').firstMatch(n);
    return m?.group(1) ?? (n.length > 6 ? n.substring(0, 6) : n);
  }
}

class _MeterBox extends StatelessWidget {
  const _MeterBox(this.label, this.c, {required this.enabled, required this.onChanged});
  final String label;
  final TextEditingController c;
  final bool enabled;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        decoration: BoxDecoration(color: FD.navy, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: FD.ui(12, color: FD.nightMuted)),
          TextField(
            controller: c,
            enabled: enabled,
            onChanged: (_) => onChanged(),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: FD.mono(15, color: FD.paper, weight: FontWeight.w700),
            cursorColor: FD.amber,
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: enabled ? '00000.0' : 'scan tag first',
              hintStyle: FD.mono(13, color: FD.nightLine),
            ),
          ),
        ]),
      );
}

// D4 Customer sign-off
class DriverHandoverScreen extends StatelessWidget {
  const DriverHandoverScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) => _StopLoader(
        orderId: orderId,
        builder: (context, o, t, route) => Live<Delivery>(
          Repo.i.delivery(o.id),
          dark: true,
          builder: (context, d) => Live<List<Asset>>(
            Repo.i.assets(o.companyId),
            dark: true,
            builder: (context, assets) => _Handover(o: o, t: t, d: d, assets: assets, stop: route.indexOf(o) + 1),
          ),
        ),
      );
}

class _Handover extends StatefulWidget {
  const _Handover({required this.o, required this.t, required this.d, required this.assets, required this.stop});
  final FuelOrder o;
  final Tanker t;
  final Delivery d;
  final List<Asset> assets;
  final int stop;

  @override
  State<_Handover> createState() => _HandoverState();
}

class _HandoverState extends State<_Handover> {
  final received = TextEditingController();
  final sig = SignatureController();
  final padKey = GlobalKey<SignaturePadState>();
  bool busy = false;

  @override
  void dispose() {
    received.dispose();
    sig.dispose();
    super.dispose();
  }

  Future<void> confirm() async {
    if (received.text.trim().isEmpty || sig.isEmpty) {
      toast(context, 'Enter who received the fuel and get their signature');
      return;
    }
    setState(() => busy = true);
    try {
      // Offline: the write is queued locally and syncs later, so don't wait for the server.
      unawaited(Repo.i.signOff(
        o: widget.o,
        d: widget.d,
        t: widget.t,
        receivedBy: received.text.trim(),
        signature: sig.encode(padKey.currentState!.size),
        assets: widget.assets,
      ).catchError((Object e) {
        if (mounted) toast(context, 'Sign-off failed: $e');
      }));
      await Future.delayed(const Duration(milliseconds: 400));
      if (mounted) context.go('/d');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.o, d = widget.d;
    final total = d.dispensedL;
    final variance = total - o.totalL;
    final nfc = d.lines.where((l) => l.nfcVerifiedAt != null && !l.nfcManual).length;
    final photos = d.lines.where((l) => l.photo).length;
    final within = variance.abs() <= o.totalL * 0.01 + 2;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _stopHeader(context, '/d/dispense/${o.id}', Text('Hand over to customer', style: FD.serif(24, color: FD.paper))),
        Expanded(
          child: ListView(padding: const EdgeInsets.only(top: 14), children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              decoration: BoxDecoration(color: FD.paper, borderRadius: BorderRadius.circular(22)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: Text('DISPENSED', style: FD.label())),
                  Text('${litres1Fmt.format(total)} L', style: FD.serif(30, color: FD.navy)),
                ]),
                const SizedBox(height: 10),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final l in d.lines)
                    Container(
                      width: 72,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(color: FD.sand, borderRadius: BorderRadius.circular(10)),
                      child: Column(children: [
                        Text(_DispenseState._short(l.name), style: FD.ui(11, color: FD.navy, weight: FontWeight.w700)),
                        Text(l.dispensedL.toStringAsFixed(1), style: FD.mono(13, color: FD.navy, weight: FontWeight.w700)),
                      ]),
                    ),
                ]),
                const SizedBox(height: 10),
                Text(
                  'Requested ${L(o.totalL)} · variance ${variance >= 0 ? '+' : '−'}${variance.abs().toStringAsFixed(1)} L '
                  '(${within ? 'within tolerance' : 'check with customer'}) · $nfc/${d.lines.length} NFC tags · $photos meter photos',
                  style: FD.ui(12, color: within ? FD.muted : FD.red),
                ),
              ]),
            ),
            const SizedBox(height: 14),
            FdField(controller: received, label: 'Received by', hint: 'Name — role', dark: true),
            const SizedBox(height: 14),
            Text('Customer signature', style: FD.ui(13, color: FD.paper, weight: FontWeight.w700)),
            const SizedBox(height: 8),
            SignaturePad(key: padKey, controller: sig),
            const SizedBox(height: 14),
            StreamBuilder<bool>(
              stream: connected(),
              builder: (_, s) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(color: FD.navy, borderRadius: BorderRadius.circular(16)),
                child: Column(children: [
                  _sync('Receipt goes to the customer app', true),
                  const SizedBox(height: 8),
                  _sync('Office ledger updated · invoice drafted', true),
                  const SizedBox(height: 8),
                  _sync(s.data == true ? 'Online — syncs immediately' : 'Offline — syncs when signal returns', s.data == true),
                ]),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        FdButton('Confirm & close stop ${widget.stop}', height: 58, busy: busy, onTap: confirm),
      ]),
    );
  }

  Widget _sync(String text, bool ok) => Row(children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: ok ? FD.mint : FD.amber)),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: FD.ui(13, color: FD.paper))),
      ]);
}
