import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../data/session.dart';
import '../services/device.dart';
import '../router.dart';
import '../theme.dart';
import '../widgets/common.dart';

const customerNav = [
  NavItem('Home', Ic.home, '/c'),
  NavItem('Order', Ic.drop, '/c/order'),
  NavItem('Schedules', Ic.calendar, '/c/schedules'),
  NavItem('Assets', Ic.grid, '/c/assets'),
];

AppUser _me(BuildContext c) => c.read(sessionProvider).user!;

String greeting() {
  final h = DateTime.now().hour;
  return h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
}

bool _active(FuelOrder o) => !o.atLeast('signed');

// C1 Fleet home
class CustomerHome extends StatelessWidget {
  const CustomerHome({super.key});

  @override
  Widget build(BuildContext context) {
    final me = _me(context);
    final cid = me.companyId!;
    return Scaffold(
      bottomNavigationBar: const PhoneFrame(child: FdBottomNav(items: customerNav, current: 0)),
      body: PhoneFrame(
        child: SafeArea(
          bottom: false,
          child: Live<List<Asset>>(
            Repo.i.assets(cid),
            builder: (context, assets) => Live<List<FuelOrder>>(
              Repo.i.customerOrders(cid),
              builder: (context, orders) => Live<List<Site>>(
                Repo.i.sites(cid),
                builder: (context, sites) =>
                    _HomeBody(me: me, assets: assets, orders: orders, sites: sites),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeBody extends StatelessWidget {
  const _HomeBody({required this.me, required this.assets, required this.orders, required this.sites});
  final AppUser me;
  final List<Asset> assets;
  final List<FuelOrder> orders;
  final List<Site> sites;

  @override
  Widget build(BuildContext context) {
    final low = assets.where((a) => a.levelPct < 25).length;
    final scheduled = orders.where((o) => o.mode == 'scheduled' && _active(o)).length;
    final active = orders.where((o) => _active(o) && o.atLeast('assigned')).toList()
      ..sort((a, b) => b.step.compareTo(a.step));
    final waiting = orders.where((o) => o.status == 'placed' || o.status == 'approved').toList();
    final siteLine = sites.isEmpty
        ? 'No sites yet'
        : sites.length == 1
            ? sites.first.name
            : '${sites.first.name} + ${sites.length - 1} site${sites.length > 2 ? 's' : ''}';

    Widget stat(String n, String label, {Color color = FD.paper}) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(n, style: FD.serif(34, color: color)),
            Text(label, style: FD.ui(12, color: FD.onNavyMuted)),
          ],
        );

    return ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 24), children: [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(greeting(), style: FD.ui(13, color: FD.muted)),
            const SizedBox(height: 2),
            Text(me.name, style: FD.serif(22), maxLines: 2, overflow: TextOverflow.ellipsis),
          ]),
        ),
        SquareButton(icon: Ic.bell, label: 'Account', onTap: () => _accountSheet(context, me)),
      ]),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: FD.navy, borderRadius: BorderRadius.circular(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('FLEET FUEL STATUS', style: FD.label(color: FD.onNavyMuted))),
            Text(siteLine, style: FD.ui(12, color: FD.onNavyMuted)),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: stat('${assets.length}', 'assets')),
            Expanded(child: stat('$low', 'running low', color: FD.amber)),
            Expanded(child: stat('$scheduled', 'scheduled')),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: FdButton('Call a tanker',
                  icon: Ic.bolt, height: 52, radius: 16, fontSize: 14, onTap: () => context.go('/c/order?mode=call')),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FdButton('Schedule',
                  icon: Ic.calendar,
                  kind: BtnKind.outlineDark,
                  height: 52,
                  radius: 16,
                  fontSize: 14,
                  onTap: () => context.go('/c/schedules')),
            ),
          ]),
        ]),
      ),
      for (final o in [...active.take(2), ...waiting.take(1)]) ...[
        const SizedBox(height: 16),
        _ActiveBanner(o),
      ],
      const SizedBox(height: 16),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text('Running low', style: FD.ui(17, weight: FontWeight.w800))),
        GestureDetector(
          onTap: () => context.go('/c/asset'),
          child: Text('+ Add asset', style: FD.ui(13, weight: FontWeight.w700).copyWith(decoration: TextDecoration.underline)),
        ),
      ]),
      const SizedBox(height: 10),
      if (assets.isEmpty)
        _EmptyCard(
          text: 'Add the vehicles, boats, generators and tanks you want us to fill.',
          action: 'Add your first asset',
          onTap: () => context.go('/c/asset'),
        ),
      for (final a in assets.take(5)) ...[AssetRow(a), const SizedBox(height: 10)],
    ]);
  }
}

void _accountSheet(BuildContext context, AppUser me) => showModalBottomSheet(
      context: context,
      backgroundColor: FD.paper,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(me.name, style: FD.serif(22)),
            const SizedBox(height: 4),
            Text(me.phone, style: FD.mono(14, color: FD.muted)),
            const SizedBox(height: 20),
            FdButton('Sign out', kind: BtnKind.outline, icon: Ic.logout, onTap: () {
              Navigator.pop(context);
              context.read(sessionProvider.notifier).signOut();
            }),
          ]),
        ),
      ),
    );

class _ActiveBanner extends StatelessWidget {
  const _ActiveBanner(this.o);
  final FuelOrder o;

  @override
  Widget build(BuildContext context) {
    final title = switch (o.status) {
      'placed' => 'Order ${o.code} sent to the office',
      'approved' => 'Order ${o.code} approved',
      'assigned' || 'loaded' => 'Tanker ${o.tankerCode} assigned',
      'dispensing' => 'Tanker ${o.tankerCode} is dispensing',
      _ => 'Tanker ${o.tankerCode} is on the way',
    };
    final live = o.atLeast('en_route');
    final when = o.isCall
        ? 'ASAP'
        : o.scheduledAt == null
            ? ''
            : DateFormat('EEE HH:mm').format(DateTime.fromMillisecondsSinceEpoch(o.scheduledAt!));
    return Material(
      color: FD.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => context.go('/c/track/${o.id}'),
        child: CustomPaint(
          painter: _DashedBorder(radius: 18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: live ? FD.teal : FD.amber,
                  boxShadow: [BoxShadow(color: live ? FD.tealSoft : const Color(0xFFF6DDB1), spreadRadius: 5)],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: FD.ui(14, weight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('${o.assetSummary} · ${fuelName(o.mainFuel)} · ${L(o.totalL)}', style: FD.ui(12, color: FD.muted)),
                ]),
              ),
              Text(when, style: FD.mono(15, weight: FontWeight.w700)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  _DashedBorder({required this.radius});
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final p = Paint()
      ..color = FD.navy
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), p);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => false;
}

class AssetRow extends StatelessWidget {
  const AssetRow(this.a, {super.key});
  final Asset a;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: FD.card, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          TubeGauge(a.levelPct),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.name, style: FD.ui(15, weight: FontWeight.w800), overflow: TextOverflow.ellipsis),
              const SizedBox(height: 3),
              Text('${assetKinds[a.kind]} · ${a.siteName}', style: FD.ui(12, color: FD.muted)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${a.levelPct.round()}%', style: FD.mono(16, weight: FontWeight.w700)),
            const SizedBox(height: 4),
            Pill(fuelTag(a.fuelType)),
          ]),
        ]),
      );
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.text, required this.action, required this.onTap});
  final String text, action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: FD.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: FD.grey, width: 1.5),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(text, style: FD.ui(13, color: FD.muted, height: 1.4)),
          const SizedBox(height: 12),
          FdButton(action, kind: BtnKind.navy, height: 44, radius: 14, fontSize: 14, onTap: onTap),
        ]),
      );
}

// Assets tab
class AssetsScreen extends StatelessWidget {
  const AssetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cid = _me(context).companyId!;
    return Scaffold(
      bottomNavigationBar: const PhoneFrame(child: FdBottomNav(items: customerNav, current: 3)),
      body: PhoneFrame(
        child: SafeArea(
          bottom: false,
          child: Live<List<Asset>>(
            Repo.i.assets(cid),
            builder: (context, assets) => ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 24), children: [
              Row(children: [
                Expanded(child: Text('Assets', style: FD.serif(30))),
                SizedBox(
                  width: 140,
                  child: FdButton('+ Add asset',
                      kind: BtnKind.navy, height: 44, radius: 14, fontSize: 14, onTap: () => context.go('/c/asset')),
                ),
              ]),
              const SizedBox(height: 16),
              if (assets.isEmpty)
                _EmptyCard(
                    text: 'No assets yet.', action: 'Add your first asset', onTap: () => context.go('/c/asset')),
              for (final a in assets) ...[AssetRow(a), const SizedBox(height: 10)],
            ]),
          ),
        ),
      ),
    );
  }
}

// C2 Add asset
class AddAssetScreen extends StatefulWidget {
  const AddAssetScreen({super.key});

  @override
  State<AddAssetScreen> createState() => _AddAssetScreenState();
}

class _AddAssetScreenState extends State<AddAssetScreen> {
  String kind = 'generator';
  String fuel = 'diesel';
  final name = TextEditingController();
  final cap = TextEditingController();
  final lvl = TextEditingController();
  Site? site;
  String? tag;
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    cap.dispose();
    lvl.dispose();
    super.dispose();
  }

  Future<void> pair() async {
    if (!await Nfc.available()) {
      if (mounted) toast(context, 'NFC is not available on this device. Pair the tag from the phone app.');
      return;
    }
    if (mounted) toast(context, 'Hold the phone near the tank tag');
    final id = await Nfc.readTagId();
    if (!mounted) return;
    if (id == null) {
      toast(context, 'No tag read — try again');
    } else {
      setState(() => tag = id);
    }
  }

  Future<void> pickSite(List<Site> sites) async {
    final cid = _me(context).companyId!;
    final picked = await showModalBottomSheet<Object>(
      context: context,
      backgroundColor: FD.paper,
      builder: (_) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(20), children: [
          Text('Where is it?', style: FD.serif(22)),
          const SizedBox(height: 12),
          for (final s in sites)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const FdIcon(Ic.pin),
              title: Text(s.name, style: FD.ui(15, weight: FontWeight.w700)),
              subtitle: Text(s.access.isEmpty ? 'No access hours' : 'Access ${s.access}', style: FD.ui(12, color: FD.muted)),
              onTap: () => Navigator.pop(context, s),
            ),
          const SizedBox(height: 8),
          FdButton('+ New site at my location', kind: BtnKind.navy, height: 48, fontSize: 14, onTap: () => Navigator.pop(context, 'new')),
        ]),
      ),
    );
    if (!mounted || picked == null) return;
    if (picked is Site) {
      setState(() => site = picked);
      return;
    }
    final nameC = TextEditingController(), accessC = TextEditingController(text: '06:00–22:00');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: FD.paper,
        title: Text('New site', style: FD.serif(22)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          FdField(controller: nameC, label: 'Site name', hint: 'Sitra Yard · Gate 3'),
          const SizedBox(height: 12),
          FdField(controller: accessC, label: 'Access hours', mono: true),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Pin by GPS')),
        ],
      ),
    );
    if (ok != true || nameC.text.trim().isEmpty) return;
    final pos = await Gps.current();
    if (pos == null && mounted) toast(context, 'Location unavailable — site saved without a GPS pin');
    final id = await Repo.i.addSite(cid, name: nameC.text.trim(), access: accessC.text.trim(), lat: pos?.latitude, lng: pos?.longitude);
    if (!mounted) return;
    setState(() => site = Site(id, {'name': nameC.text.trim(), 'access': accessC.text.trim(), 'lat': pos?.latitude, 'lng': pos?.longitude}));
  }

  Future<void> save() async {
    final c = double.tryParse(cap.text);
    final l = double.tryParse(lvl.text);
    if (name.text.trim().isEmpty || c == null || c <= 0 || l == null || l < 0 || l > 100) {
      toast(context, 'Enter a name, tank capacity and a level between 0 and 100%');
      return;
    }
    if (site == null) {
      toast(context, 'Choose where the asset is');
      return;
    }
    setState(() => busy = true);
    try {
      await Repo.i.addAsset(_me(context).companyId!, {
        'kind': kind,
        'name': name.text.trim(),
        'fuelType': fuel,
        'capacityL': c,
        'levelPct': l,
        'siteId': site!.id,
        'siteName': site!.name,
        'nfcTagId': tag,
      });
      if (mounted) context.go('/c');
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cid = _me(context).companyId!;
    return Scaffold(
      body: PhoneFrame(
        child: SafeArea(
          child: Live<List<Site>>(
            Repo.i.sites(cid),
            builder: (context, sites) {
              site ??= sites.isEmpty ? null : sites.first;
              return ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 24), children: [
                Row(children: [
                  SquareButton(icon: Ic.back, label: 'Back', onTap: () => context.go('/c')),
                  const SizedBox(width: 12),
                  Text('Add an asset', style: FD.serif(26)),
                ]),
                const SizedBox(height: 18),
                Text('WHAT NEEDS FUEL?', style: FD.label()),
                const SizedBox(height: 10),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.3,
                  children: [
                    for (final k in assetKinds.entries)
                      Material(
                        color: kind == k.key ? FD.amber : FD.card,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: kind == k.key ? FD.navy : FD.line, width: 1.5),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => setState(() => kind = k.key),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            FdIcon(Ic.kinds[k.key]!, size: 26, stroke: 1.7),
                            const SizedBox(height: 6),
                            Text(k.value, style: FD.ui(12, weight: FontWeight.w700)),
                          ]),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                FdField(controller: name, label: 'Name or ID', hint: 'Generator G-5'),
                const SizedBox(height: 18),
                Text('Fuel type', style: FD.ui(13, weight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final f in fuelTypes)
                    ChoiceChip(
                      label: Text(fuelName(f)),
                      selected: fuel == f,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => fuel = f),
                      labelStyle: FD.ui(13, color: fuel == f ? FD.paper : FD.navy, weight: fuel == f ? FontWeight.w700 : FontWeight.w600),
                      backgroundColor: FD.card,
                      selectedColor: FD.navy,
                      side: BorderSide(color: fuel == f ? FD.navy : FD.line, width: 1.5),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    ),
                ]),
                const SizedBox(height: 18),
                Row(children: [
                  Expanded(child: FdField(controller: cap, label: 'Tank capacity', mono: true, suffix: 'L', hint: '450', keyboard: TextInputType.number)),
                  const SizedBox(width: 10),
                  Expanded(child: FdField(controller: lvl, label: 'Current level', mono: true, suffix: '%', hint: '30', keyboard: TextInputType.number)),
                ]),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                      color: FD.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: FD.line, width: 1.5)),
                  child: Row(children: [
                    const FdIcon(Ic.pin, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(site?.name ?? 'No site yet', style: FD.ui(14, weight: FontWeight.w800)),
                        Text(
                          site == null
                              ? 'Add the site where this asset is'
                              : '${site!.lat != null ? 'Pinned by GPS' : 'No GPS pin'}${site!.access.isEmpty ? '' : ' · access ${site!.access}'}',
                          style: FD.ui(12, color: FD.muted),
                        ),
                      ]),
                    ),
                    GestureDetector(
                      onTap: () => pickSite(sites),
                      child: Text(site == null ? 'Add' : 'Change',
                          style: FD.ui(13, weight: FontWeight.w700).copyWith(decoration: TextDecoration.underline)),
                    ),
                  ]),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: FD.navy, borderRadius: BorderRadius.circular(16)),
                  child: Row(children: [
                    const FdIcon(Ic.nfc, size: 26, color: FD.amber),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tag == null ? 'Pair an NFC tank tag' : 'Tag paired',
                            style: FD.ui(14, color: FD.paper, weight: FontWeight.w800)),
                        Text(tag ?? 'Drivers tap it to prove the right tank got fuel',
                            style: tag == null ? FD.ui(12, color: FD.onNavyMuted) : FD.mono(11, color: FD.mint)),
                      ]),
                    ),
                    SizedBox(
                      width: 72,
                      child: FdButton(tag == null ? 'Pair' : 'Redo', height: 40, radius: 12, fontSize: 13, onTap: pair),
                    ),
                  ]),
                ),
                const SizedBox(height: 24),
                FdButton('Save asset', kind: BtnKind.navy, busy: busy, onTap: save),
              ]);
            },
          ),
        ),
      ),
    );
  }
}

// C3 New order · call or schedule
class OrderScreen extends StatefulWidget {
  const OrderScreen({super.key, this.later = false});
  final bool later;

  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  late bool later = widget.later;
  int day = 1;
  int slot = 0;
  String? repeat; // null | weekly | monthly
  final selected = <String>{};
  final litres = <String, double>{};
  bool initialised = false;
  bool busy = false;

  static const slots = ['06–08', '08–12', '12–16'];
  static const slotStart = [6, 8, 12];

  List<DateTime> get days {
    final t = DateTime.now();
    return List.generate(5, (i) => DateTime(t.year, t.month, t.day + i));
  }

  Future<void> editLitres(Asset a) async {
    final c = TextEditingController(text: (litres[a.id] ?? a.topUpL).round().toString());
    final v = await showDialog<double>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: FD.paper,
        title: Text(a.name, style: FD.serif(22)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Top up to full: ${L(a.topUpL)}', style: FD.ui(13, color: FD.muted)),
          const SizedBox(height: 12),
          FdField(controller: c, mono: true, suffix: 'L', keyboard: TextInputType.number),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, a.topUpL), child: const Text('Fill to full')),
          TextButton(onPressed: () => Navigator.pop(context, double.tryParse(c.text)), child: const Text('Set amount')),
        ],
      ),
    );
    if (v != null && v > 0) setState(() => litres[a.id] = v);
  }

  Future<void> submit(List<Asset> assets, List<Site> sites) async {
    final me = _me(context);
    final chosen = assets.where((a) => selected.contains(a.id)).toList();
    if (chosen.isEmpty) return;
    setState(() => busy = true);
    try {
      final d = days[day];
      final site = sites.where((s) => s.id == chosen.first.siteId).firstOrNull;
      final id = await Repo.i.placeOrder(
        companyId: me.companyId!,
        companyName: me.name,
        site: site,
        mode: later ? 'scheduled' : 'call',
        assets: chosen,
        litres: {for (final a in chosen) a.id: litres[a.id] ?? a.topUpL},
        scheduledAt: later ? DateTime(d.year, d.month, d.day, slotStart[slot]).millisecondsSinceEpoch : null,
        slot: later ? slots[slot] : null,
        recurrence: later ? repeat : null,
      );
      if (mounted) context.go('/c/track/$id');
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cid = _me(context).companyId!;
    return Scaffold(
      body: PhoneFrame(
        child: Live<List<Asset>>(
          Repo.i.assets(cid),
          builder: (context, assets) => Live<List<Site>>(
            Repo.i.sites(cid),
            builder: (context, sites) => Live<Map<String, double>>(
              Repo.i.prices(),
              builder: (context, prices) => Live<List<Tanker>>(
                Repo.i.tankers(),
                builder: (context, tankers) => _build(context, assets, sites, prices, tankers),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _build(BuildContext context, List<Asset> assets, List<Site> sites, Map<String, double> prices, List<Tanker> tankers) {
    if (!initialised && assets.isNotEmpty) {
      initialised = true;
      // Pre-select everything below half full.
      selected.addAll(assets.where((a) => a.levelPct < 50).map((a) => a.id));
      if (selected.isEmpty) selected.add(assets.first.id);
    }
    final chosen = assets.where((a) => selected.contains(a.id)).toList();
    final total = chosen.fold(0.0, (s, a) => s + (litres[a.id] ?? a.topUpL));
    final estimate = chosen.fold(0.0, (s, a) => s + (litres[a.id] ?? a.topUpL) * (prices[a.fuelType] ?? 0));
    final site = chosen.isEmpty ? null : sites.where((s) => s.id == chosen.first.siteId).firstOrNull;
    final fuel = chosen.isEmpty ? 'diesel' : chosen.first.fuelType;

    String nearest = 'Office confirms the tanker and ETA';
    if (site?.lat != null) {
      final ok = tankers.where((t) => t.onDuty && t.lat != null && t.litresOf(fuel) > 0).toList();
      if (ok.isNotEmpty) {
        final m = ok.map((t) => etaMinutes(distanceKm(t.lat!, t.lng!, site!.lat!, site.lng!))).reduce((a, b) => a < b ? a : b);
        nearest = 'Nearest tanker with ${fuelName(fuel)}: ~$m min';
      }
    }

    return Column(children: [
      Expanded(
        child: SafeArea(
          bottom: false,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 12), children: [
            Row(children: [
              SquareButton(icon: Ic.back, label: 'Back', onTap: () => context.go('/c')),
              const SizedBox(width: 12),
              Text('New order', style: FD.serif(26)),
            ]),
            const SizedBox(height: 14),
            Segmented(
              options: const ['Call now', 'Schedule'],
              icons: const [Ic.bolt, Ic.calendar],
              index: later ? 1 : 0,
              onChanged: (i) => setState(() => later = i == 1),
            ),
            const SizedBox(height: 14),
            if (!later)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                    color: FD.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: FD.line, width: 1.5)),
                child: Row(children: [
                  Container(width: 8, height: 8, decoration: const BoxDecoration(color: FD.teal, shape: BoxShape.circle)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(nearest, style: FD.ui(13))),
                  Text('+ CALL-OUT FEE', style: FD.mono(11, color: FD.brown, weight: FontWeight.w700)),
                ]),
              )
            else ...[
              Row(children: [
                for (var i = 0; i < days.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: Material(
                      color: day == i ? FD.amber : FD.card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: day == i ? FD.navy : FD.line, width: 1.5),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => day = i),
                        child: SizedBox(
                          height: 58,
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Text(DateFormat('EEE').format(days[i]), style: FD.ui(11)),
                            Text('${days[i].day}', style: FD.mono(17, weight: FontWeight.w700)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ]
              ]),
              const SizedBox(height: 8),
              Row(children: [
                for (var i = 0; i < slots.length; i++) ...[
                  Expanded(
                    flex: 10,
                    child: GestureDetector(
                      onTap: () => setState(() => slot = i),
                      child: Container(
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: slot == i ? FD.navy : null,
                          borderRadius: BorderRadius.circular(12),
                          border: slot == i ? null : Border.all(color: FD.line, width: 1.5),
                        ),
                        child: Text(slots[i],
                            style: FD.mono(13, color: slot == i ? FD.paper : FD.navy, weight: slot == i ? FontWeight.w700 : FontWeight.w500)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  flex: 13,
                  child: PopupMenuButton<String>(
                    onSelected: (v) => setState(() => repeat = v == 'none' ? null : v),
                    color: FD.paper,
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'none', child: Text('Just once')),
                      PopupMenuItem(value: 'weekly', child: Text('Every week')),
                      PopupMenuItem(value: 'monthly', child: Text('Every month')),
                    ],
                    child: Container(
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12), border: Border.all(color: FD.navy, width: 1.5)),
                      child: Text(switch (repeat) { 'weekly' => 'Weekly ▾', 'monthly' => 'Monthly ▾', _ => 'Repeat ▾' },
                          style: FD.ui(12, weight: FontWeight.w700)),
                    ),
                  ),
                ),
              ]),
            ],
            const SizedBox(height: 14),
            SectionLabel('Assets to fill', trailing: Text('${chosen.length} selected', style: FD.ui(12, color: FD.muted))),
            const SizedBox(height: 10),
            if (assets.isEmpty)
              _EmptyCard(text: 'Add an asset first so we know what to fill.', action: 'Add asset', onTap: () => context.go('/c/asset')),
            for (final a in assets) ...[
              _OrderAssetRow(
                a: a,
                on: selected.contains(a.id),
                litres: litres[a.id] ?? a.topUpL,
                fixed: litres.containsKey(a.id) && litres[a.id]! < a.topUpL,
                onToggle: () => setState(() => selected.contains(a.id) ? selected.remove(a.id) : selected.add(a.id)),
                onLitres: () => editLitres(a),
              ),
              const SizedBox(height: 8),
            ],
            if (site != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(children: [
                  const FdIcon(Ic.pin, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(TextSpan(style: FD.ui(13), children: [
                      TextSpan(text: site.name, style: FD.ui(13, weight: FontWeight.w800)),
                      const TextSpan(text: ' · pay on company credit'),
                    ])),
                  ),
                ]),
              ),
          ]),
        ),
      ),
      Container(
        decoration: const BoxDecoration(color: FD.navy, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        padding: EdgeInsets.fromLTRB(20, 18, 20, 18 + MediaQuery.paddingOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Total requested', style: FD.ui(12, color: FD.onNavyMuted)),
                Text.rich(TextSpan(children: [
                  TextSpan(text: litresFmt.format(total), style: FD.serif(32, color: FD.paper)),
                  TextSpan(text: ' L', style: FD.serif(16, color: FD.paper)),
                ])),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('Estimate', style: FD.ui(12, color: FD.onNavyMuted)),
              Text(prices.isEmpty ? 'BD —' : 'BD ${estimate.toStringAsFixed(3)}',
                  style: FD.mono(17, color: FD.paper, weight: FontWeight.w700)),
            ]),
          ]),
          const SizedBox(height: 14),
          FdButton(later ? 'Confirm scheduled delivery' : 'Call tanker now',
              busy: busy, onTap: chosen.isEmpty ? null : () => submit(assets, sites)),
        ]),
      ),
    ]);
  }
}

class _OrderAssetRow extends StatelessWidget {
  const _OrderAssetRow(
      {required this.a, required this.on, required this.litres, required this.fixed, required this.onToggle, required this.onLitres});
  final Asset a;
  final bool on, fixed;
  final double litres;
  final VoidCallback onToggle, onLitres;

  @override
  Widget build(BuildContext context) => Material(
        color: FD.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: on ? FD.navy : FD.line, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: on ? FD.amber : null,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: on ? FD.navy : FD.grey, width: 1.5),
                ),
                child: on ? const Center(child: FdIcon(Ic.tick, size: 14, stroke: 3)) : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.name, style: FD.ui(14, weight: FontWeight.w800)),
                  Text('${fuelName(a.fuelType)} · ${fixed ? 'fixed amount' : 'top up to full'}',
                      style: FD.ui(12, color: FD.muted)),
                ]),
              ),
              InkWell(
                onTap: on ? onLitres : null,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text(L(litres),
                      style: FD.mono(15, weight: FontWeight.w700).copyWith(
                          decoration: on ? TextDecoration.underline : null, decorationStyle: TextDecorationStyle.dotted)),
                ),
              ),
            ]),
          ),
        ),
      );
}

// C4 Schedules
class SchedulesScreen extends StatelessWidget {
  const SchedulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cid = _me(context).companyId!;
    return Scaffold(
      bottomNavigationBar: const PhoneFrame(child: FdBottomNav(items: customerNav, current: 2)),
      body: PhoneFrame(
        child: SafeArea(
          bottom: false,
          child: Live<List<FuelOrder>>(
            Repo.i.customerOrders(cid),
            builder: (context, orders) {
              final upcoming = orders.where((o) => o.mode == 'scheduled' && _active(o) && o.scheduledAt != null).toList();
              final plans = upcoming.where((o) => o.recurrence != null).toList();
              final once = upcoming.where((o) => o.recurrence == null).toList();
              final today = DateTime.now();
              final start = DateTime(today.year, today.month, today.day - today.weekday % 7);
              final week = List.generate(7, (i) => DateTime(start.year, start.month, start.day + i));
              bool has(DateTime d) => upcoming.any((o) {
                    final t = DateTime.fromMillisecondsSinceEpoch(o.scheduledAt!);
                    return t.year == d.year && t.month == d.month && t.day == d.day;
                  });
              final weekNo = ((today.difference(DateTime(today.year)).inDays + DateTime(today.year).weekday) / 7).ceil();

              return ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 24), children: [
                Row(children: [
                  Expanded(child: Text('Schedules', style: FD.serif(30))),
                  SizedBox(
                    width: 130,
                    child: FdButton('+ New plan',
                        kind: BtnKind.navy, height: 44, radius: 14, fontSize: 14, onTap: () => context.go('/c/order?mode=later')),
                  ),
                ]),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: FD.card, borderRadius: BorderRadius.circular(22)),
                  child: Column(children: [
                    Row(children: [
                      Expanded(child: Text(DateFormat('MMMM y').format(today), style: FD.ui(15, weight: FontWeight.w800))),
                      Text('WEEK $weekNo', style: FD.mono(11, color: FD.muted)),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      for (final d in week)
                        Expanded(
                          child: Container(
                            height: 64,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: d.day == today.day && d.month == today.month ? FD.navy : null,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Text(DateFormat('EEE').format(d).toUpperCase(),
                                  style: FD.ui(10,
                                      weight: FontWeight.w700,
                                      color: d.day == today.day && d.month == today.month ? FD.paper : FD.navy)),
                              Text('${d.day}',
                                  style: FD.mono(16,
                                      weight: FontWeight.w700,
                                      color: d.day == today.day && d.month == today.month ? FD.paper : FD.navy)),
                              const SizedBox(height: 2),
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(shape: BoxShape.circle, color: has(d) ? FD.amber : Colors.transparent),
                              ),
                            ]),
                          ),
                        ),
                    ]),
                  ]),
                ),
                const SizedBox(height: 16),
                Text('RECURRING PLANS', style: FD.label()),
                const SizedBox(height: 10),
                if (plans.isEmpty)
                  Text('No recurring plans yet. Choose Schedule → Repeat when ordering.', style: FD.ui(13, color: FD.muted)),
                for (final (i, o) in plans.indexed) ...[_PlanCard(o, dark: i == 0), const SizedBox(height: 10)],
                if (once.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text('UPCOMING', style: FD.label()),
                  const SizedBox(height: 10),
                  for (final o in once) ...[_PlanCard(o, dark: false), const SizedBox(height: 10)],
                ],
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: FD.card,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: FD.grey, width: 1.5),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Smart refill (auto)', style: FD.ui(15, weight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text('Order automatically when any tank reports below 20%. Needs a connected level sensor.',
                        style: FD.ui(13, color: FD.muted, height: 1.4)),
                  ]),
                ),
              ]);
            },
          ),
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard(this.o, {required this.dark});
  final FuelOrder o;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final t = DateTime.fromMillisecondsSinceEpoch(o.scheduledAt!);
    final fg = dark ? FD.paper : FD.navy;
    final sub = dark ? FD.line : FD.muted;
    final every = switch (o.recurrence) {
      'weekly' => 'Every ${DateFormat('EEE').format(t)}',
      'monthly' => '${t.day}${_ord(t.day)} of each month',
      _ => DateFormat('EEE d MMM').format(t),
    };
    final names = o.lines.map((l) => l.name).join(', ');
    return Material(
      color: dark ? FD.navy : FD.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: dark ? BorderSide.none : const BorderSide(color: FD.line, width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.go('/c/track/${o.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(o.lines.length == 1 ? o.lines.first.name : '${fuelName(o.mainFuel)} top-up', style: FD.ui(16, color: fg, weight: FontWeight.w800))),
              Pill(o.recurrence == null ? o.code : (o.recurrence == 'weekly' ? 'WEEKLY' : 'MONTHLY'),
                  bg: dark ? FD.amber : FD.tealSoft, fg: FD.navy, size: 11),
            ]),
            const SizedBox(height: 10),
            Text('$every · ${o.slot ?? ''} · $names · ${fuelName(o.mainFuel)}', style: FD.ui(13, color: sub, height: 1.4)),
            const SizedBox(height: 10),
            Row(children: [
              Text.rich(TextSpan(style: FD.ui(12, color: sub), children: [
                const TextSpan(text: 'Next: '),
                TextSpan(text: DateFormat('EEE d MMM').format(t), style: FD.ui(12, color: fg, weight: FontWeight.w800)),
              ])),
              const SizedBox(width: 16),
              Text('${L(o.totalL)} / visit', style: FD.ui(12, color: sub)),
            ]),
          ]),
        ),
      ),
    );
  }

  static String _ord(int d) => (d >= 11 && d <= 13) ? 'th' : switch (d % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' };
}
