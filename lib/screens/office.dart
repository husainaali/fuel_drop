import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../data/session.dart';
import '../router.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'customer_track.dart' show dial, hm, showMeterPhotos;

const wideBreakpoint = 900.0;
bool isWide(BuildContext c) => MediaQuery.sizeOf(c).width >= wideBreakpoint;

bool _today(int? ms) {
  if (ms == null) return false;
  final d = DateTime.fromMillisecondsSinceEpoch(ms), n = DateTime.now();
  return d.year == n.year && d.month == n.month && d.day == n.day;
}

/// Late = past its slot (or 60 min after a call) and not yet on site.
int? lateMinutes(FuelOrder o) {
  if (o.atLeast('dispensing')) return null;
  final due = o.isCall ? o.createdAt + 60 * 60000 : (o.scheduledAt ?? 0) + 2 * 60 * 60000;
  final m = (DateTime.now().millisecondsSinceEpoch - due) ~/ 60000;
  return m > 0 ? m : null;
}

String whenLabel(FuelOrder o) {
  final late = lateMinutes(o);
  if (late != null) return 'late ${late >= 60 ? '${late ~/ 60}h' : '${late}m'}';
  if (o.atLeast('signed')) return hm(o.times['signed']);
  if (o.isCall) return 'ASAP';
  final t = DateTime.fromMillisecondsSinceEpoch(o.scheduledAt ?? o.createdAt);
  return _today(t.millisecondsSinceEpoch) ? DateFormat('HH:mm').format(t) : DateFormat('EEE HH:mm').format(t);
}

String detailOf(FuelOrder o) {
  final names = o.lines.length == 1 ? o.lines.first.name : '${o.lines.length} assets';
  return '$names · ${fuelName(o.mainFuel)}';
}

const _sections = [
  ('Dispatch board', '/o', Ic.kanban),
  ('Tankers & ledger', '/o/ledger', Ic.ledger),
  ('Customers & assets', '/o/customers', Ic.grid),
  ('Drivers & tankers', '/o/team', Ic.truck),
];
const _soon = ['Schedules', 'Invoices', 'Messages'];

/// Sidebar layout ≥ 900 px, bottom-nav mobile layout below.
class OfficeShell extends StatelessWidget {
  const OfficeShell({super.key, required this.section, required this.child});
  final int section;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isWide(context)) {
      return Scaffold(
        body: child,
        bottomNavigationBar: FdBottomNav(
          current: section.clamp(0, 3),
          items: const [
            NavItem('Dispatch', Ic.kanban, '/o'),
            NavItem('Ledger', Ic.ledger, '/o/ledger'),
            NavItem('Customers', Ic.grid, '/o/customers'),
            NavItem('Team', Ic.truck, '/o/team'),
            NavItem('Settings', Ic.user, '/o/settings'),
          ],
        ),
      );
    }
    return Scaffold(
      body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          width: 240,
          color: FD.navy,
          padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 18),
              child: Row(children: [
                const FdLogo(width: 44, color: FD.paper),
                const SizedBox(width: 10),
                Text('Fuel Drop', style: FD.serif(20, color: FD.paper)),
                const SizedBox(width: 6),
                Text('OFFICE', style: FD.mono(11, color: FD.onNavyMuted)),
              ]),
            ),
            for (final (i, s) in _sections.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  color: i == section ? FD.amber : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => context.go(s.$2),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Text(s.$1,
                          style: FD.ui(14,
                              color: i == section ? FD.navy : FD.paper,
                              weight: i == section ? FontWeight.w800 : FontWeight.w600)),
                    ),
                  ),
                ),
              ),
            for (final s in _soon)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Text(s, style: FD.ui(14, color: FD.paper.withValues(alpha: 0.45), weight: FontWeight.w600)),
                  const SizedBox(width: 8),
                  Text('SOON', style: FD.mono(10, color: FD.onNavyMuted.withValues(alpha: 0.6))),
                ]),
              ),
            const Spacer(),
            TextButton.icon(
              onPressed: () => context.go('/o/settings'),
              icon: const FdIcon(Ic.user, color: FD.onNavyMuted, size: 18),
              label: Text('Profile and settings', style: FD.ui(13, color: FD.onNavyMuted, weight: FontWeight.w700)),
              style: TextButton.styleFrom(alignment: Alignment.centerLeft),
            ),
            TextButton.icon(
              onPressed: () => context.read(sessionProvider.notifier).signOut(),
              icon: const FdIcon(Ic.logout, color: FD.onNavyMuted, size: 18),
              label: Text('Sign out', style: FD.ui(13, color: FD.onNavyMuted, weight: FontWeight.w700)),
              style: TextButton.styleFrom(alignment: Alignment.centerLeft),
            ),
          ]),
        ),
        Expanded(child: child),
      ]),
    );
  }
}

/// Everything the dispatch and ledger views need, live.
class OfficeData extends StatelessWidget {
  const OfficeData({super.key, required this.builder});
  final Widget Function(BuildContext, List<FuelOrder>, List<Tanker>, List<LedgerRow>) builder;

  @override
  Widget build(BuildContext context) => Live<List<FuelOrder>>(
        Repo.i.allOrders(),
        builder: (context, orders) => Live<List<Tanker>>(
          Repo.i.tankers(),
          builder: (context, tankers) => Live<List<LedgerRow>>(
            Repo.i.ledger(Repo.dayKey()),
            builder: (context, ledger) => builder(context, orders, tankers, ledger),
          ),
        ),
      );
}

class _Board {
  _Board(List<FuelOrder> orders, this.tankers, this.ledger) {
    for (final o in orders) {
      if (o.atLeast('signed')) {
        if (_today(o.times['signed'])) done.add(o);
      } else if (o.tankerId == null) {
        fresh.add(o);
      } else if (o.atLeast('en_route')) {
        road.add(o);
      } else {
        assigned.add(o);
      }
    }
    fresh.sort((a, b) => a.isCall == b.isCall ? a.dueAt.compareTo(b.dueAt) : (a.isCall ? -1 : 1));
    done.sort((a, b) => (b.times['signed'] ?? 0).compareTo(a.times['signed'] ?? 0));
  }
  final fresh = <FuelOrder>[], assigned = <FuelOrder>[], road = <FuelOrder>[], done = <FuelOrder>[];
  final List<Tanker> tankers;
  final List<LedgerRow> ledger;

  List<FuelOrder> get open => [...fresh, ...assigned, ...road];
  int get late => open.where((o) => lateMinutes(o) != null).length;
  List<LedgerRow> get flagged => ledger.where((r) => (r.varianceL ?? 0).abs() > 10).toList();
  double get dispensedToday => done.fold(0.0, (a, o) => a + (o.dispensedL ?? 0));
  int get onRoad => tankers.where((t) => t.onDuty).length;
}

// O1 / OM1 Dispatch
class DispatchScreen extends StatelessWidget {
  const DispatchScreen({super.key});

  @override
  Widget build(BuildContext context) => OfficeShell(
        section: 0,
        child: OfficeData(builder: (context, orders, tankers, ledger) {
          final b = _Board(orders, tankers, ledger);
          return isWide(context) ? _DispatchWide(b) : _DispatchMobile(b);
        }),
      );
}

Future<void> _autoAssign(BuildContext context, _Board b) async {
  final n = await Repo.i.autoAssign(b.fresh, b.tankers);
  if (context.mounted) {
    toast(context, n == 0 ? 'No on-duty tanker has enough fuel for the new orders' : 'Assigned $n order${n == 1 ? '' : 's'}');
  }
}

void openOrder(BuildContext context, FuelOrder o) {
  if (o.tankerId == null) {
    if (isWide(context)) {
      showDialog(
        context: context,
        builder: (_) => Dialog(
          backgroundColor: FD.paper,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460, maxHeight: 760),
            child: AssignPanel(orderId: o.id, inDialog: true),
          ),
        ),
      );
    } else {
      context.go('/o/assign/${o.id}');
    }
  } else {
    showDialog(context: context, builder: (_) => OrderDetailDialog(o));
  }
}

class _DispatchWide extends StatelessWidget {
  const _DispatchWide(this.b);
  final _Board b;

  @override
  Widget build(BuildContext context) {
    final calls = b.open.where((o) => o.isCall).length;
    return ListView(padding: const EdgeInsets.fromLTRB(32, 28, 32, 32), children: [
      Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.end, spacing: 12, runSpacing: 12, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(DateFormat('EEE d MMM · HH:mm').format(DateTime.now()).toUpperCase(),
              style: FD.mono(12, color: FD.muted, letterSpacing: 1.5)),
          const SizedBox(height: 4),
          Text('Dispatch board', style: FD.serif(34)),
        ]),
        Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 140,
            child: FdButton('Auto-assign', kind: BtnKind.outline, height: 44, radius: 12, fontSize: 14, onTap: () => _autoAssign(context, b)),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 230,
            child: FdButton('+ Order for a customer',
                kind: BtnKind.navy, height: 44, radius: 12, fontSize: 14, onTap: () => showDialog(context: context, builder: (_) => const OfficeOrderDialog())),
          ),
        ]),
      ]),
      const SizedBox(height: 22),
      LayoutBuilder(builder: (context, box) {
        final w = (box.maxWidth - 36) / 4;
        Widget kpi(String label, String value, String sub, {bool hot = false}) => SizedBox(
              width: w < 170 ? (box.maxWidth - 12) / 2 : w,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: hot ? FD.amber : FD.card, borderRadius: BorderRadius.circular(18)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: FD.ui(12, color: hot ? FD.navy : FD.muted, weight: hot ? FontWeight.w800 : FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(value, style: FD.serif(34)),
                  Text(sub, style: FD.ui(12, color: hot ? FD.navy : FD.muted, weight: hot ? FontWeight.w600 : FontWeight.w500)),
                ]),
              ),
            );
        return Wrap(spacing: 12, runSpacing: 12, children: [
          kpi('Open orders', '${b.open.length}', '$calls call · ${b.open.length - calls} scheduled'),
          kpi('Tankers on duty', '${b.onRoad} / ${b.tankers.length}',
              '${b.tankers.where((t) => t.loadedDay != Repo.dayKey()).length} not loaded today'),
          kpi('Dispensed today', L(b.dispensedToday), '${b.done.length} deliveries signed'),
          kpi('Needs attention', '${b.late + b.flagged.length}', '${b.late} late · ${b.flagged.length} variance',
              hot: b.late + b.flagged.isNotEmpty.toInt() > 0),
        ]);
      }),
      const SizedBox(height: 22),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: MediaQuery.sizeOf(context).width - 304),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, (title, list)) in [
                ('New requests', b.fresh),
                ('Assigned', b.assigned),
                ('En route / on site', b.road),
                ('Delivered today', b.done),
              ].indexed) ...[
                if (i > 0) const SizedBox(width: 14),
                SizedBox(
                  width: ((MediaQuery.sizeOf(context).width - 304 - 42) / 4).clamp(240, 420),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: FD.sand, borderRadius: BorderRadius.circular(20)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 4, 6, 10),
                        child: Row(children: [
                          Expanded(child: Text(title, style: FD.ui(14, weight: FontWeight.w800))),
                          Text('${list.length}', style: FD.mono(12, weight: FontWeight.w700)),
                        ]),
                      ),
                      if (list.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text('Nothing here', style: FD.ui(12, color: FD.muted)),
                        ),
                      for (final o in list.take(12)) ...[OrderCard(o), const SizedBox(height: 10)],
                    ]),
                  ),
                ),
              ],
            ]),
          ),
        ),
      ),
      const SizedBox(height: 22),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: FD.card, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('Live tankers', style: FD.ui(16, weight: FontWeight.w800))),
            InkWell(
              onTap: () => context.go('/o/ledger'),
              child: Text('Reconciliation →', style: FD.ui(13, weight: FontWeight.w700).copyWith(decoration: TextDecoration.underline)),
            ),
          ]),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, box) {
              final cols = (box.maxWidth / 260).floor().clamp(1, 6);
              final w = (box.maxWidth - (cols - 1) * 10) / cols;
              return Wrap(spacing: 10, runSpacing: 10, children: [
                for (final t in b.tankers) SizedBox(width: w, child: TankerTile(t, orders: b.open)),
              ]);
            },
          ),
        ]),
      ),
    ]);
  }
}

extension on bool {
  int toInt() => this ? 1 : 0;
}

class OrderCard extends StatelessWidget {
  const OrderCard(this.o, {super.key, this.mobile = false});
  final FuelOrder o;
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final late = lateMinutes(o) != null;
    final who = o.atLeast('signed')
        ? (o.invoiceHold ? 'Invoice held' : 'Invoiced')
        : o.tankerId == null
            ? null
            : '${o.tankerCode} ${o.driverName?.split(' ').first ?? ''}';
    return Material(
      color: FD.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(mobile ? 18 : 14),
        side: BorderSide(color: late || o.invoiceHold ? FD.red : Colors.transparent, width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(mobile ? 18 : 14),
        onTap: () => openOrder(context, o),
        child: Padding(
          padding: EdgeInsets.all(mobile ? 14 : 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Pill(o.isCall ? 'CALL' : 'SCHED', bg: o.isCall ? FD.navy : FD.tealSoft, fg: o.isCall ? FD.paper : FD.navy),
              const Spacer(),
              Text(whenLabel(o), style: FD.mono(12, color: late ? FD.red : FD.navy, weight: FontWeight.w700)),
            ]),
            const SizedBox(height: 6),
            Text(o.companyName, style: FD.ui(mobile ? 15 : 14, weight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(o.atLeast('signed') ? 'Signed · ${o.code}' : detailOf(o), style: FD.ui(12, color: FD.muted)),
            const SizedBox(height: 8),
            Container(height: 1, color: FD.sand),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text(L(o.dispensedL ?? o.totalL), style: FD.mono(mobile ? 14 : 13, weight: FontWeight.w700))),
              if (who == null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: FD.amber, borderRadius: BorderRadius.circular(10)),
                  child: Text('Assign →', style: FD.ui(12, weight: FontWeight.w800)),
                )
              else
                Text(who, style: FD.ui(12, weight: FontWeight.w800, color: o.invoiceHold ? FD.red : FD.navy)),
            ]),
          ]),
        ),
      ),
    );
  }
}

class TankerTile extends StatelessWidget {
  const TankerTile(this.t, {super.key, required this.orders});
  final Tanker t;
  final List<FuelOrder> orders;

  @override
  Widget build(BuildContext context) {
    final mine = orders.where((o) => o.tankerId == t.id).toList();
    final late = mine.any((o) => lateMinutes(o) != null);
    final status = !t.onDuty
        ? 'Off duty'
        : late
            ? 'Late'
            : mine.any((o) => o.status == 'dispensing')
                ? 'On site'
                : mine.any((o) => o.status == 'en_route')
                    ? 'En route'
                    : t.loadedDay != Repo.dayKey()
                        ? 'Loading'
                        : 'Ready';
    final warn = late || t.fillPct < 20;
    final idle = !t.onDuty || status == 'Loading';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: FD.line, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('${t.code} · ${t.driverName}', style: FD.ui(14, weight: FontWeight.w800), overflow: TextOverflow.ellipsis)),
          Pill(status,
              bg: warn ? FD.red : (idle ? FD.sand : FD.amber), fg: warn ? FD.card : FD.navy, size: 11),
        ]),
        const SizedBox(height: 8),
        BarGauge(t.fillPct, color: warn ? FD.red : FD.navy),
        const SizedBox(height: 8),
        Text(
          t.compartments.map((c) => '${fuelShort(c.fuelType)} ${L(c.currentL)}').join(' · ') +
              (mine.isEmpty ? '' : ' · ${mine.length} open stop${mine.length == 1 ? '' : 's'}'),
          style: FD.ui(12, color: FD.muted),
        ),
      ]),
    );
  }
}

class _DispatchMobile extends StatefulWidget {
  const _DispatchMobile(this.b);
  final _Board b;

  @override
  State<_DispatchMobile> createState() => _DispatchMobileState();
}

class _DispatchMobileState extends State<_DispatchMobile> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final b = widget.b;
    final tabs = [('New', b.fresh), ('Assigned', b.assigned), ('On road', b.road), ('Done', b.done)];
    Widget stat(String v, String l) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v, style: FD.serif(26, color: FD.paper)),
            Text(l, style: FD.ui(11, color: FD.onNavyMuted)),
          ]),
        );
    final k = b.dispensedToday;
    return Column(children: [
      Container(
        decoration: const BoxDecoration(color: FD.navy, borderRadius: BorderRadius.vertical(bottom: Radius.circular(28))),
        padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 20, 20, 18),
        child: Column(children: [
          Row(children: [
            const FdLogo(width: 40, color: FD.paper),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Dispatch', style: FD.serif(20, color: FD.paper)),
                Text('OFFICE · ${DateFormat('EEE d MMM HH:mm').format(DateTime.now()).toUpperCase()}',
                    style: FD.mono(11, color: FD.onNavyMuted)),
              ]),
            ),
            SquareButton(
              icon: Ic.plus,
              label: 'New order for a customer',
              filled: true,
              dark: true,
              onTap: () => showDialog(context: context, builder: (_) => const OfficeOrderDialog()),
            ),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            stat('${b.open.length}', 'open'),
            stat('${b.onRoad}/${b.tankers.length}', 'on duty'),
            stat(k >= 10000 ? '${(k / 1000).toStringAsFixed(1)}k' : litresFmt.format(k), 'litres'),
            Expanded(
              child: GestureDetector(
                onTap: () => context.go('/o/ledger'),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: FD.amber, borderRadius: BorderRadius.circular(12)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${b.late + b.flagged.length}', style: FD.serif(26)),
                    Text('alerts', style: FD.ui(11, weight: FontWeight.w800)),
                  ]),
                ),
              ),
            ),
          ]),
        ]),
      ),
      SizedBox(
        height: 60,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), children: [
          for (final (i, (label, list)) in tabs.indexed) ...[
            Material(
              color: i == tab ? FD.navy : FD.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: i == tab ? FD.navy : FD.line, width: 1.5),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() => tab = i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(children: [
                    Text(label, style: FD.ui(13, color: i == tab ? FD.paper : FD.navy, weight: i == tab ? FontWeight.w800 : FontWeight.w600)),
                    const SizedBox(width: 6),
                    Pill('${list.length}', bg: i == tab ? FD.amber : FD.sand, fg: FD.navy, size: 11),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          TextButton(onPressed: () => _autoAssign(context, b), child: Text('Auto-assign', style: FD.ui(13, weight: FontWeight.w800))),
        ]),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 16), children: [
          if (tabs[tab].$2.isEmpty) Text('Nothing here', style: FD.ui(13, color: FD.muted)),
          for (final o in tabs[tab].$2) ...[OrderCard(o, mobile: true), const SizedBox(height: 10)],
        ]),
      ),
    ]);
  }
}

// OM2 Assign tanker (page on mobile, dialog on web)
class AssignScreen extends StatelessWidget {
  const AssignScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) => Scaffold(body: SafeArea(child: AssignPanel(orderId: orderId)));
}

class AssignPanel extends StatefulWidget {
  const AssignPanel({super.key, required this.orderId, this.inDialog = false});
  final String orderId;
  final bool inDialog;

  @override
  State<AssignPanel> createState() => _AssignPanelState();
}

class _AssignPanelState extends State<AssignPanel> {
  String? sel;
  bool insertNext = true;
  bool busy = false;

  void close() => widget.inDialog ? Navigator.pop(context) : context.go('/o');

  @override
  Widget build(BuildContext context) => Live<FuelOrder?>(
        Repo.i.order(widget.orderId),
        builder: (context, o) => o == null
            ? const SizedBox()
            : Live<List<Tanker>>(
                Repo.i.tankers(),
                builder: (context, tankers) => Live<List<FuelOrder>>(
                  Repo.i.allOrders(),
                  builder: (context, orders) => _build(context, o, tankers, orders),
                ),
              ),
      );

  Widget _build(BuildContext context, FuelOrder o, List<Tanker> tankers, List<FuelOrder> orders) {
    int? eta(Tanker t) =>
        (t.lat == null || o.siteLat == null) ? null : etaMinutes(distanceKm(t.lat!, t.lng!, o.siteLat!, o.siteLng!));
    bool ok(Tanker t) => t.onDuty && t.litresOf(o.mainFuel) >= o.totalL;
    final list = [...tankers]..sort((a, b) {
        if (ok(a) != ok(b)) return ok(a) ? -1 : 1;
        return (eta(a) ?? 999).compareTo(eta(b) ?? 999);
      });
    sel ??= list.where(ok).firstOrNull?.id;
    final chosen = tankers.where((t) => t.id == sel).firstOrNull;
    final open = {for (final t in tankers) t.id: orders.where((x) => x.tankerId == t.id && !x.atLeast('signed')).length};

    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 12), children: [
          Row(children: [
            SquareButton(icon: Ic.back, label: 'Back to dispatch', onTap: close),
            const SizedBox(width: 12),
            Text('${o.isCall ? 'CALL' : 'SCHEDULED'} ORDER · ${o.code}', style: FD.mono(12, color: FD.muted, letterSpacing: 1)),
          ]),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: FD.card, borderRadius: BorderRadius.circular(22)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Pill(o.isCall ? 'CALL · ASAP' : 'SCHED · ${whenLabel(o)}',
                    bg: o.isCall ? FD.navy : FD.tealSoft, fg: o.isCall ? FD.paper : FD.navy),
                const Spacer(),
                Text('placed ${hm(o.createdAt)}', style: FD.ui(12, color: FD.muted)),
              ]),
              const SizedBox(height: 10),
              Text(o.companyName, style: FD.serif(26, height: 1.1)),
              const SizedBox(height: 4),
              Text('${detailOf(o)} · ${o.siteName}', style: FD.ui(13, color: FD.muted)),
              const SizedBox(height: 10),
              Row(children: [
                _mini('Litres', litresFmt.format(o.totalL), mono: true),
                const SizedBox(width: 8),
                _mini('Payment', 'Credit'),
                const SizedBox(width: 8),
                _mini('Priority', o.priority[0].toUpperCase() + o.priority.substring(1),
                    color: o.priority == 'normal' ? FD.navy : FD.red),
              ]),
            ]),
          ),
          const SizedBox(height: 14),
          SectionLabel('Pick a tanker', trailing: Text('sorted by ETA', style: FD.ui(12, color: FD.muted))),
          const SizedBox(height: 10),
          for (final t in list) ...[
            Opacity(
              opacity: ok(t) ? 1 : 0.55,
              child: Material(
                color: FD.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: sel == t.id ? FD.navy : FD.line, width: 1.5),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: ok(t) ? () => setState(() => sel = t.id) : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle, border: Border.all(color: sel == t.id ? FD.navy : FD.grey, width: 2)),
                        child: Center(
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: sel == t.id ? FD.amber : null),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${t.code} · ${t.driverName}', style: FD.ui(14, weight: FontWeight.w800)),
                          const SizedBox(height: 3),
                          Text(
                            !t.onDuty
                                ? 'Off duty'
                                : '${fuelName(o.mainFuel)} ${L(t.litresOf(o.mainFuel))} · ${open[t.id]} stop${open[t.id] == 1 ? '' : 's'} left',
                            style: FD.ui(12, color: FD.muted),
                          ),
                          const SizedBox(height: 4),
                          SizedBox(
                            width: 120,
                            child: BarGauge(t.fillPct, height: 6, color: t.fillPct < 20 ? FD.red : FD.navy),
                          ),
                        ]),
                      ),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(eta(t) == null ? '—' : '${eta(t)} min', style: FD.mono(16, weight: FontWeight.w700)),
                        Text('ETA', style: FD.ui(11, color: FD.muted)),
                      ]),
                    ]),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          CheckboxListTile(
            value: insertNext,
            onChanged: (v) => setState(() => insertNext = v ?? true),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: FD.navy,
            title: Text("Insert before driver's next stop and notify customer", style: FD.ui(13)),
          ),
        ]),
      ),
      Container(
        decoration: BoxDecoration(
          color: FD.navy,
          borderRadius: widget.inDialog ? BorderRadius.circular(28) : const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text('Assigning to', style: FD.ui(13, color: FD.onNavyMuted))),
            Text(chosen == null ? 'No tanker available' : '${chosen.code} · ${chosen.driverName}',
                style: FD.ui(13, color: FD.paper, weight: FontWeight.w800)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: FdButton('Call driver',
                  kind: BtnKind.outlineDark, height: 54, radius: 16, fontSize: 14,
                  onTap: chosen == null ? null : () => dial(chosen.driverPhone)),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FdButton('Assign & send',
                  height: 54,
                  radius: 16,
                  fontSize: 15,
                  busy: busy,
                  onTap: chosen == null
                      ? null
                      : () async {
                          setState(() => busy = true);
                          await Repo.i.assign(o, chosen, insertNext: insertNext);
                          if (mounted) close();
                        }),
            ),
          ]),
        ]),
      ),
    ]);
  }

  Widget _mini(String label, String value, {bool mono = false, Color color = FD.navy}) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(color: FD.paper, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: FD.ui(11, color: FD.muted)),
            Text(value, style: mono ? FD.mono(15, color: color, weight: FontWeight.w700) : FD.ui(13, color: color, weight: FontWeight.w800)),
          ]),
        ),
      );
}

/// Order detail: transaction log, invoice hold, reassign, meter photos.
class OrderDetailDialog extends StatelessWidget {
  const OrderDetailDialog(this.o, {super.key});
  final FuelOrder o;

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: FD.paper,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 720),
          child: Live<FuelOrder?>(
            Repo.i.order(o.id),
            builder: (context, live) {
              final x = live ?? o;
              return ListView(padding: const EdgeInsets.all(22), shrinkWrap: true, children: [
                Row(children: [
                  Expanded(child: Text(x.companyName, style: FD.serif(24))),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                ]),
                Text('${x.code} · ${detailOf(x)} · ${L(x.dispensedL ?? x.totalL)} · ${x.status.replaceAll('_', ' ')}',
                    style: FD.ui(13, color: FD.muted)),
                if (x.tankerCode != null) Text('${x.tankerCode} · ${x.driverName}', style: FD.ui(13, weight: FontWeight.w700)),
                const SizedBox(height: 16),
                TransactionLog(orderId: x.id),
                const SizedBox(height: 16),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (!x.atLeast('dispensing'))
                    SizedBox(
                      width: 150,
                      child: FdButton('Reassign', kind: BtnKind.outline, height: 44, radius: 12, fontSize: 13, onTap: () {
                        Navigator.pop(context);
                        if (isWide(context)) {
                          showDialog(
                            context: context,
                            builder: (_) => Dialog(
                              backgroundColor: FD.paper,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 460, maxHeight: 760),
                                child: AssignPanel(orderId: x.id, inDialog: true),
                              ),
                            ),
                          );
                        } else {
                          context.go('/o/assign/${x.id}');
                        }
                      }),
                    ),
                  if (x.driverPhone != null)
                    SizedBox(
                      width: 150,
                      child: FdButton('Call driver', kind: BtnKind.navy, height: 44, radius: 12, fontSize: 13, onTap: () => dial(x.driverPhone!)),
                    ),
                  if (x.atLeast('signed'))
                    SizedBox(
                      width: 170,
                      child: FdButton(x.invoiceHold ? 'Release invoice' : 'Hold invoice',
                          kind: BtnKind.outline, height: 44, radius: 12, fontSize: 13, onTap: () => Repo.i.holdInvoice(x, !x.invoiceHold)),
                    ),
                  if (x.atLeast('dispensing'))
                    SizedBox(
                      width: 150,
                      child: FdButton('Meter photos', kind: BtnKind.outline, height: 44, radius: 12, fontSize: 13, onTap: () async {
                        final d = await Repo.i.delivery(x.id).first;
                        if (context.mounted) showMeterPhotos(context, x, d);
                      }),
                    ),
                ]),
              ]);
            },
          ),
        ),
      );
}

const actorColors = {
  'Customer': (FD.amber, FD.navy),
  'Office': (FD.navy, FD.paper),
  'Driver': (FD.teal, FD.paper),
  'System': (FD.sand, FD.navy),
};

class ActorTag extends StatelessWidget {
  const ActorTag(this.actor, {super.key, this.width = 68});
  final String actor;
  final double width;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = actorColors[actor] ?? (FD.sand, FD.navy);
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(vertical: 3),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(actor, style: FD.ui(width < 60 ? 10 : 11, color: fg, weight: FontWeight.w700)),
    );
  }
}

class TransactionLog extends StatelessWidget {
  const TransactionLog({super.key, this.orderId, this.tankerId, this.compact = false});
  final String? orderId, tankerId;
  final bool compact;

  @override
  Widget build(BuildContext context) => Live<List<FdEvent>>(
        orderId != null ? Repo.i.orderEvents(orderId!) : Repo.i.tankerEvents(tankerId!),
        builder: (context, events) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (events.isEmpty) Text('No events yet', style: FD.ui(13, color: FD.muted)),
          for (final e in events)
            Container(
              padding: EdgeInsets.symmetric(vertical: compact ? 4 : 8),
              decoration: compact ? null : const BoxDecoration(border: Border(top: BorderSide(color: FD.sand))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: compact ? 40 : 48, child: Text(hm(e.time), style: FD.mono(compact ? 11 : 12, color: FD.muted))),
                ActorTag(e.actor, width: compact ? 58 : 68),
                const SizedBox(width: 10),
                Expanded(child: Text(e.text, style: FD.ui(compact ? 12 : 14))),
              ]),
            ),
        ]),
      );
}

// O2 / OM3 Tanker reconciliation & ledger
class LedgerScreen extends StatefulWidget {
  const LedgerScreen({super.key});

  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  String? openTanker;
  String? logOrder;

  Future<void> close(List<LedgerRow> rows) async {
    final day = Repo.dayKey();
    final csv = StringBuffer('tanker,loaded_l,dispensed_l,in_tank_l,variance_l,stops,stops_done\n');
    for (final r in rows) {
      csv.writeln('"${r.label}",${r.loadedL},${r.dispensedL},${r.inTankL ?? ''},${r.varianceL?.toStringAsFixed(1) ?? ''},${r.stops},${r.stopsDone}');
    }
    await Repo.i.closeShift(day, rows);
    await Clipboard.setData(ClipboardData(text: csv.toString()));
    if (mounted) toast(context, 'Shift $day closed · CSV copied to clipboard');
  }

  @override
  Widget build(BuildContext context) => OfficeShell(
        section: 1,
        child: OfficeData(builder: (context, orders, tankers, ledger) {
          final flagged = [...ledger.where((r) => (r.varianceL ?? 0).abs() > 10)]
            ..sort((a, b) => a.varianceL!.compareTo(b.varianceL!));
          final signed = orders.where((o) => o.atLeast('signed') && _today(o.times['signed'])).toList()
            ..sort((a, b) => (b.times['signed'] ?? 0).compareTo(a.times['signed'] ?? 0));
          final logId = logOrder ?? signed.firstOrNull?.id ?? orders.lastOrNull?.id;
          final logO = orders.where((o) => o.id == logId).firstOrNull;
          final day = DateFormat('EEE d MMM').format(DateTime.now()).toUpperCase();
          return isWide(context)
              ? _wide(context, ledger, flagged, tankers, orders, logO, day)
              : _mobile(context, ledger, flagged, tankers, day);
        }),
      );

  Widget _varianceCard(LedgerRow r, List<Tanker> tankers, {bool compact = false}) {
    final t = tankers.where((t) => t.id == r.tankerId).firstOrNull;
    return Container(
      padding: EdgeInsets.all(compact ? 14 : 18),
      decoration: BoxDecoration(color: FD.navy, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('Variance · ${r.label}', style: FD.ui(compact ? 14 : 16, color: FD.paper, weight: FontWeight.w800))),
          if (compact) Text('${_signed(r.varianceL!)} L', style: FD.serif(26, color: FD.amber)),
        ]),
        if (!compact) ...[
          const SizedBox(height: 12),
          Text('${_signed(r.varianceL!)} L', style: FD.serif(40, color: FD.amber)),
        ],
        const SizedBox(height: 10),
        Text(
          'Loaded ${L(r.loadedL)}, dispensed ${L(r.dispensedL)} to customers, tank dip reads ${L(r.inTankL!)}. '
          '${L(r.varianceL!.abs())} ${r.varianceL! < 0 ? 'unaccounted for' : 'more than expected'}.',
          style: FD.ui(compact ? 13 : 14, color: FD.line, height: 1.5),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FdButton('Call driver', height: 44, radius: 12, fontSize: 13, onTap: t == null ? null : () => dial(t.driverPhone)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FdButton('Open log', kind: BtnKind.outlineDark, height: 44, radius: 12, fontSize: 13,
                onTap: () => setState(() => openTanker = r.tankerId)),
          ),
        ]),
      ]),
    );
  }

  static String _signed(double v) => v == 0 ? '0.0' : '${v > 0 ? '+' : '−'}${v.abs().toStringAsFixed(1)}';

  (String, Color, Color) _status(LedgerRow r) {
    if (r.closed) return ('Closed', FD.navy, FD.paper);
    if (r.loadedL == 0) return ('Loading', FD.sand, FD.navy);
    final v = r.varianceL;
    if (v == null) return ('${r.stopsDone}/${r.stops} stops', FD.tealSoft, FD.navy);
    if (v.abs() > 10) return ('Check', FD.red, FD.card);
    if (v.abs() > 0.5) return ('Within tolerance', FD.tealSoft, FD.navy);
    return ('Balanced', FD.tealSoft, FD.navy);
  }

  Widget _wide(BuildContext context, List<LedgerRow> rows, List<LedgerRow> flagged, List<Tanker> tankers,
      List<FuelOrder> orders, FuelOrder? logO, String day) {
    const head = TextStyle(fontSize: 11, letterSpacing: 1, fontWeight: FontWeight.w700);
    Widget th(String t, {bool right = false}) =>
        Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14), child: Text(t, textAlign: right ? TextAlign.right : null, style: FD.mono(11, color: FD.muted, weight: FontWeight.w700).merge(head)));
    Widget td(String t, {bool right = false, bool mono = true, Color color = FD.navy, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          child: Text(t,
              textAlign: right ? TextAlign.right : null,
              style: mono
                  ? FD.mono(14, color: color, weight: bold ? FontWeight.w700 : FontWeight.w500)
                  : FD.ui(14, color: color, weight: FontWeight.w800)),
        );
    final open = openTanker == null ? null : rows.where((r) => r.tankerId == openTanker).firstOrNull;

    return ListView(padding: const EdgeInsets.fromLTRB(32, 28, 32, 32), children: [
      Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.end, spacing: 12, runSpacing: 12, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('SHIFT · $day', style: FD.mono(12, color: FD.muted, letterSpacing: 1.5)),
          const SizedBox(height: 4),
          Text('Tanker reconciliation', style: FD.serif(34)),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Text(
              'Every litre loaded at the depot must match litres dispensed to customers (NFC + meter photo) plus what returns in the tank.',
              style: FD.ui(14, color: FD.muted),
            ),
          ),
        ]),
        SizedBox(
          width: 220,
          child: FdButton('Close shift & export', kind: BtnKind.navy, height: 44, radius: 12, fontSize: 14,
              onTap: rows.isEmpty ? null : () => close(rows)),
        ),
      ]),
      const SizedBox(height: 22),
      Container(
        decoration: BoxDecoration(color: FD.card, borderRadius: BorderRadius.circular(20)),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: (MediaQuery.sizeOf(context).width - 304).clamp(760, 4000)),
            child: Table(
              columnWidths: const {0: FlexColumnWidth(2.2)},
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                TableRow(children: [
                  Padding(padding: const EdgeInsets.only(left: 8), child: th('TANKER · DRIVER')),
                  th('LOADED', right: true),
                  th('DISPENSED', right: true),
                  th('IN TANK', right: true),
                  th('VARIANCE', right: true),
                  th('STOPS'),
                  th('STATUS'),
                ]),
                for (final r in rows)
                  TableRow(
                    decoration: BoxDecoration(
                      border: const Border(top: BorderSide(color: FD.sand)),
                      color: openTanker == r.tankerId ? FD.paper : null,
                    ),
                    children: [
                      InkWell(
                        onTap: () => setState(() => openTanker = openTanker == r.tankerId ? null : r.tankerId),
                        child: Padding(padding: const EdgeInsets.only(left: 8), child: td(r.label, mono: false)),
                      ),
                      td(r.loadedL == 0 ? '—' : litresFmt.format(r.loadedL), right: true),
                      td(r.loadedL == 0 ? '—' : litresFmt.format(r.dispensedL), right: true),
                      td(r.inTankL == null ? '—' : litresFmt.format(r.inTankL), right: true),
                      td(r.varianceL == null ? '—' : _signed(r.varianceL!),
                          right: true, bold: true, color: (r.varianceL ?? 0).abs() > 10 ? FD.red : FD.navy),
                      td('${r.stopsDone} / ${r.stops}'),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Builder(builder: (_) {
                            final (s, bg, fg) = _status(r);
                            return Pill(s, bg: bg, fg: fg, size: 11);
                          }),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
      if (rows.isEmpty)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text('No tanker has loaded today yet. Drivers record loading from the driver app.', style: FD.ui(13, color: FD.muted)),
        ),
      if (open != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: FD.card, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Tanker log · ${open.label}', style: FD.ui(16, weight: FontWeight.w800)),
            const SizedBox(height: 8),
            TransactionLog(tankerId: open.tankerId),
          ]),
        ),
      ],
      const SizedBox(height: 18),
      Wrap(spacing: 18, runSpacing: 18, children: [
        LayoutBuilder(builder: (context, _) {
          final w = MediaQuery.sizeOf(context).width - 304;
          return SizedBox(
            width: flagged.isEmpty ? w : (w - 18) * 0.62,
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: FD.card, borderRadius: BorderRadius.circular(20)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text('Transaction log${logO == null ? '' : ' · ${logO.code} · ${logO.companyName}'}', style: FD.ui(16, weight: FontWeight.w800))),
                  PopupMenuButton<String>(
                    tooltip: 'Choose order',
                    color: FD.paper,
                    onSelected: (id) => setState(() => logOrder = id),
                    itemBuilder: (_) => [
                      for (final o in orders.reversed.take(30))
                        PopupMenuItem(value: o.id, child: Text('${o.code} · ${o.companyName}', style: FD.ui(13))),
                    ],
                    child: Text('Change order ▾', style: FD.ui(13, weight: FontWeight.w700)),
                  ),
                ]),
                const SizedBox(height: 8),
                if (logO != null) TransactionLog(orderId: logO.id) else Text('No orders yet', style: FD.ui(13, color: FD.muted)),
              ]),
            ),
          );
        }),
        if (flagged.isNotEmpty)
          SizedBox(
            width: (MediaQuery.sizeOf(context).width - 304 - 18) * 0.38 - 1,
            child: _varianceCard(flagged.first, tankers),
          ),
      ]),
    ]);
  }

  Widget _mobile(BuildContext context, List<LedgerRow> rows, List<LedgerRow> flagged, List<Tanker> tankers, String day) =>
      SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 16), children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('SHIFT · $day', style: FD.label()),
                Text('Reconciliation', style: FD.serif(28)),
              ]),
            ),
            SquareButton(icon: Ic.download, label: 'Close shift & export report', onTap: () => rows.isEmpty ? toast(context, 'Nothing to close yet') : close(rows)),
          ]),
          const SizedBox(height: 12),
          for (final r in flagged) ...[_varianceCard(r, tankers, compact: true), const SizedBox(height: 12)],
          Text('TANKERS · TAP TO OPEN LOG', style: FD.label()),
          const SizedBox(height: 8),
          if (rows.isEmpty) Text('No tanker has loaded today yet.', style: FD.ui(13, color: FD.muted)),
          for (final r in rows) ...[
            Material(
              color: FD.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                    color: (r.varianceL ?? 0).abs() > 10 ? FD.red : (openTanker == r.tankerId ? FD.navy : Colors.transparent),
                    width: 1.5),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => setState(() => openTanker = openTanker == r.tankerId ? null : r.tankerId),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Expanded(child: Text(r.label, style: FD.ui(14, weight: FontWeight.w800))),
                      Builder(builder: (_) {
                        final (s, bg, fg) = _status(r);
                        return Pill(s, bg: bg, fg: fg);
                      }),
                    ]),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SizedBox(
                        height: 12,
                        child: Row(children: [
                          if (r.loadedL > 0) ...[
                            Expanded(flex: (r.dispensedL / r.loadedL * 1000).round(), child: const ColoredBox(color: FD.navy)),
                            Expanded(flex: ((r.inTankL ?? (r.loadedL - r.dispensedL)) / r.loadedL * 1000).round().clamp(0, 1000), child: const ColoredBox(color: FD.amber)),
                          ],
                          Expanded(
                            flex: r.loadedL == 0
                                ? 1
                                : (1000 - (r.dispensedL / r.loadedL * 1000).round() - ((r.inTankL ?? (r.loadedL - r.dispensedL)) / r.loadedL * 1000).round()).clamp(0, 1000),
                            child: const ColoredBox(color: FD.sand),
                          ),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(children: [
                      for (final (l, v) in [
                        ('Loaded', litresFmt.format(r.loadedL)),
                        ('Out', litresFmt.format(r.dispensedL)),
                        ('In tank', r.inTankL == null ? '—' : litresFmt.format(r.inTankL)),
                        ('Var.', r.varianceL == null ? '—' : _signed(r.varianceL!)),
                      ])
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(l, style: FD.ui(11, color: FD.muted)),
                            Text(v,
                                style: FD.mono(12,
                                    weight: FontWeight.w700,
                                    color: l == 'Var.' && (r.varianceL ?? 0).abs() > 10 ? FD.red : FD.navy)),
                          ]),
                        ),
                    ]),
                    if (openTanker == r.tankerId) ...[
                      const SizedBox(height: 8),
                      Container(height: 1, color: FD.sand),
                      const SizedBox(height: 8),
                      TransactionLog(tankerId: r.tankerId, compact: true),
                    ],
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ]),
      );
}

/// Office places an order on a customer's behalf.
class OfficeOrderDialog extends StatefulWidget {
  const OfficeOrderDialog({super.key});

  @override
  State<OfficeOrderDialog> createState() => _OfficeOrderDialogState();
}

class _OfficeOrderDialogState extends State<OfficeOrderDialog> {
  Company? company;
  final selected = <String>{};
  bool call = true;
  DateTime when = DateTime.now().add(const Duration(days: 1));
  bool busy = false;

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: FD.paper,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 720),
          child: Live<List<Company>>(
            Repo.i.companies(),
            builder: (context, companies) => ListView(padding: const EdgeInsets.all(22), shrinkWrap: true, children: [
              Text('Order for a customer', style: FD.serif(24)),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: company?.id,
                decoration: const InputDecoration(labelText: 'Customer'),
                items: [for (final c in companies) DropdownMenuItem(value: c.id, child: Text(c.name))],
                onChanged: (id) => setState(() {
                  company = companies.firstWhere((c) => c.id == id);
                  selected.clear();
                }),
              ),
              const SizedBox(height: 14),
              Segmented(options: const ['Call now', 'Schedule'], index: call ? 0 : 1, onChanged: (i) => setState(() => call = i == 0)),
              if (!call) ...[
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () async {
                    final d = await showDatePicker(
                        context: context, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 60)), initialDate: when);
                    if (d == null || !context.mounted) return;
                    final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 7, minute: 0));
                    setState(() => when = DateTime(d.year, d.month, d.day, t?.hour ?? 7, t?.minute ?? 0));
                  },
                  child: Text(DateFormat('EEE d MMM · HH:mm').format(when)),
                ),
              ],
              const SizedBox(height: 14),
              if (company != null)
                Live<List<Asset>>(
                  Repo.i.assets(company!.id),
                  builder: (context, assets) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (assets.isEmpty) Text('This customer has no assets yet.', style: FD.ui(13, color: FD.muted)),
                    for (final a in assets)
                      CheckboxListTile(
                        value: selected.contains(a.id),
                        onChanged: (v) => setState(() => v == true ? selected.add(a.id) : selected.remove(a.id)),
                        title: Text(a.name, style: FD.ui(14, weight: FontWeight.w700)),
                        subtitle: Text('${fuelName(a.fuelType)} · ${a.levelPct.round()}% · top-up ${L(a.topUpL)}'),
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: FD.navy,
                        contentPadding: EdgeInsets.zero,
                      ),
                    const SizedBox(height: 14),
                    Live<List<Site>>(
                      Repo.i.sites(company!.id),
                      builder: (context, sites) => FdButton(
                        call ? 'Place call order' : 'Schedule order',
                        kind: BtnKind.navy,
                        busy: busy,
                        onTap: selected.isEmpty
                            ? null
                            : () async {
                                setState(() => busy = true);
                                final chosen = assets.where((a) => selected.contains(a.id)).toList();
                                await Repo.i.placeOrder(
                                  companyId: company!.id,
                                  companyName: company!.name,
                                  site: sites.where((s) => s.id == chosen.first.siteId).firstOrNull,
                                  mode: call ? 'call' : 'scheduled',
                                  assets: chosen,
                                  litres: {for (final a in chosen) a.id: a.topUpL},
                                  scheduledAt: call ? null : when.millisecondsSinceEpoch,
                                  slot: call ? null : DateFormat('HH:mm').format(when),
                                  actor: 'Office',
                                );
                                if (context.mounted) Navigator.pop(context);
                              },
                      ),
                    ),
                  ]),
                ),
            ]),
          ),
        ),
      );
}
