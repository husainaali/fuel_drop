import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../router.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/signature_pad.dart';

Future<void> dial(String phone, {bool sms = false}) => launchUrl(Uri.parse('${sms ? 'sms' : 'tel'}:$phone'));

String hm(int? ms) => ms == null ? '—' : DateFormat('HH:mm').format(DateTime.fromMillisecondsSinceEpoch(ms));

// C5 Live tracking
class TrackScreen extends StatelessWidget {
  const TrackScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: PhoneFrame(
          child: Live<FuelOrder?>(
            Repo.i.order(orderId),
            builder: (context, o) {
              if (o == null) return const Center(child: Text('Order not found'));
              return Live<Tanker?>(
                o.tankerId == null ? Stream.value(null) : Repo.i.tanker(o.tankerId!),
                builder: (context, t) => _TrackBody(o: o, t: t),
              );
            },
          ),
        ),
      );
}

class _TrackBody extends StatelessWidget {
  const _TrackBody({required this.o, this.t});
  final FuelOrder o;
  final Tanker? t;

  @override
  Widget build(BuildContext context) {
    final hasSite = o.siteLat != null;
    final hasTanker = t?.lat != null;
    int? eta;
    if (hasSite && hasTanker && o.atLeast('en_route') && !o.atLeast('dispensing')) {
      eta = etaMinutes(distanceKm(t!.lat!, t!.lng!, o.siteLat!, o.siteLng!));
    }
    final arriving = eta != null
        ? hm(DateTime.now().add(Duration(minutes: eta)).millisecondsSinceEpoch)
        : o.scheduledAt != null && !o.atLeast('dispensing')
            ? '${DateFormat('EEE').format(DateTime.fromMillisecondsSinceEpoch(o.scheduledAt!))} ${o.slot ?? hm(o.scheduledAt)}'
            : o.atLeast('dispensing')
                ? 'On site'
                : 'ASAP';

    final steps = <(String, String, int?)>[
      (o.status == 'placed' ? 'Waiting for the office to confirm' : 'Order confirmed by office', 'approved', o.times['approved']),
      (o.tankerCode == null ? 'Tanker assigned' : 'Tanker ${o.tankerCode} assigned', 'assigned', o.times['assigned']),
      ('Loaded at depot', 'loaded', o.times['loaded']),
      ('On the way to ${o.siteName.isEmpty ? 'site' : o.siteName}', 'en_route', o.times['en_route']),
      ('Dispensing · NFC verified', 'dispensing', o.times['dispensing']),
      ('Signed & invoiced', 'invoiced', o.times['invoiced']),
    ];
    final current = steps.indexWhere((s) => !o.atLeast(s.$2));

    return Column(children: [
      SizedBox(
        height: 360,
        child: Stack(children: [
          Positioned.fill(child: _RouteMap(o: o, t: t)),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 20,
            left: 20,
            child: SquareButton(icon: Ic.back, label: 'Back', filled: true, dark: true, onTap: () => context.go('/c')),
          ),
          Positioned(
            left: 20,
            bottom: 20,
            child: _MapChip(label: 'ARRIVING', value: arriving, bg: FD.paper),
          ),
          if (eta != null)
            Positioned(right: 20, bottom: 20, child: _MapChip(label: 'ETA', value: '$eta min', bg: FD.amber)),
        ]),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 24), children: [
          if (t != null)
            Row(children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: FD.navy, borderRadius: BorderRadius.circular(16)),
                child: Text(_initials(t!.driverName), style: FD.serif(18, color: FD.paper)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${t!.driverName} · ${t!.code}', style: FD.ui(16, weight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('${fuelName(o.mainFuel)} ${L(t!.litresOf(o.mainFuel))} on board · plate ${t!.plate}',
                      style: FD.ui(12, color: FD.muted)),
                ]),
              ),
              SquareButton(icon: Ic.message, label: 'Message driver', onTap: () => dial(t!.driverPhone, sms: true)),
              const SizedBox(width: 8),
              SquareButton(icon: Ic.phone, label: 'Call driver', filled: true, onTap: () => dial(t!.driverPhone)),
            ])
          else
            Row(children: [
              Text(o.code, style: FD.mono(14, weight: FontWeight.w700)),
              const SizedBox(width: 10),
              Expanded(child: Text('${o.assetSummary} · ${L(o.totalL)}', style: FD.ui(13, color: FD.muted))),
            ]),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
            decoration: BoxDecoration(color: FD.card, borderRadius: BorderRadius.circular(22)),
            child: Column(children: [
              for (var i = 0; i < steps.length; i++)
                _Step(
                  text: steps[i].$1,
                  time: hm(steps[i].$3),
                  state: current == -1 || i < current ? 'done' : (i == current ? 'now' : 'next'),
                  last: i == steps.length - 1,
                ),
            ]),
          ),
          const SizedBox(height: 16),
          if (o.atLeast('signed'))
            FdButton('View delivery receipt', kind: BtnKind.navy, trailingIcon: Ic.arrow, onTap: () => context.go('/c/receipt/${o.id}')),
        ]),
      ),
    ]);
  }

  static String _initials(String n) =>
      n.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
}

class _MapChip extends StatelessWidget {
  const _MapChip({required this.label, required this.value, required this.bg});
  final String label, value;
  final Color bg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: FD.ui(11, color: bg == FD.amber ? FD.navy : FD.muted, weight: FontWeight.w800)),
          Text(value, style: FD.mono(value.length > 8 ? 18 : 26, weight: FontWeight.w700)),
        ]),
      );
}

class _Step extends StatelessWidget {
  const _Step({required this.text, required this.time, required this.state, required this.last});
  final String text, time, state;
  final bool last;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 18,
            child: Column(children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: state == 'done' ? FD.navy : (state == 'now' ? FD.amber : null),
                  border: state == 'next' ? Border.all(color: FD.grey, width: 2) : null,
                  boxShadow: state == 'now' ? const [BoxShadow(color: Color(0xFFF6DDB1), spreadRadius: 4)] : null,
                ),
              ),
              if (!last)
                Expanded(
                  child: state == 'done'
                      ? Container(width: 2, color: FD.navy)
                      : CustomPaint(size: const Size(2, double.infinity), painter: _VDash()),
                ),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Text(text,
                      style: FD.ui(14,
                          color: state == 'next' ? FD.muted : FD.navy,
                          weight: state == 'now' ? FontWeight.w800 : (state == 'done' ? FontWeight.w600 : FontWeight.w500))),
                ),
                Text(time, style: FD.mono(12, color: FD.muted)),
              ]),
            ),
          ),
        ]),
      );
}

class _VDash extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = FD.grey
      ..strokeWidth = 2;
    for (var y = 0.0; y < size.height; y += 8) {
      canvas.drawLine(Offset(1, y), Offset(1, y + 4), p);
    }
  }

  @override
  bool shouldRepaint(_VDash old) => false;
}

/// Dark map with the site pin, tanker and the route between them.
class _RouteMap extends StatelessWidget {
  const _RouteMap({required this.o, this.t});
  final FuelOrder o;
  final Tanker? t;

  @override
  Widget build(BuildContext context) {
    final site = o.siteLat == null ? null : LatLng(o.siteLat!, o.siteLng!);
    final truck = t?.lat == null ? null : LatLng(t!.lat!, t!.lng!);
    final pts = [?site, ?truck];
    if (pts.isEmpty) {
      return ColoredBox(
        color: FD.navy,
        child: Center(child: FdLogo(width: 110, color: FD.paper.withValues(alpha: 0.25), stroke: 8)),
      );
    }
    return FlutterMap(
      options: MapOptions(
        initialCenter: pts.first,
        initialZoom: 13,
        initialCameraFit: pts.length == 2
            ? CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.fromLTRB(60, 110, 60, 90))
            : null,
        backgroundColor: FD.navy,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
          subdomains: const ['a', 'b', 'c', 'd'],
          retinaMode: RetinaMode.isHighDensity(context),
          userAgentPackageName: 'bh.fueldrop.fuel_drop',
        ),
        if (pts.length == 2)
          PolylineLayer(polylines: [
            Polyline(points: pts, color: FD.amber, strokeWidth: 5, pattern: const StrokePattern.dotted(spacingFactor: 2)),
          ]),
        MarkerLayer(markers: [
          if (site != null)
            Marker(
              point: site,
              width: 48,
              height: 40,
              alignment: Alignment.topCenter,
              child: const FdLogo(width: 48, color: FD.paper, stroke: 12),
            ),
          if (truck != null)
            Marker(
              point: truck,
              width: 36,
              height: 36,
              child: Container(
                decoration: const BoxDecoration(color: FD.amber, shape: BoxShape.circle),
                child: const Center(child: FdIcon(Ic.truck, size: 20, stroke: 2)),
              ),
            ),
        ]),
        const SimpleAttributionWidget(source: Text('OpenStreetMap · CARTO')),
      ],
    );
  }
}

// C6 Delivery receipt
class ReceiptScreen extends StatelessWidget {
  const ReceiptScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: FD.navy,
        body: PhoneFrame(
          bg: FD.navy,
          child: SafeArea(
            child: Live<FuelOrder?>(
              Repo.i.order(orderId),
              builder: (context, o) => o == null
                  ? const SizedBox()
                  : Live<Delivery>(
                      Repo.i.delivery(orderId),
                      builder: (context, d) => Live<Map<String, double>>(
                        Repo.i.prices(),
                        builder: (context, prices) => _Receipt(o: o, d: d, prices: prices),
                      ),
                    ),
            ),
          ),
        ),
      );
}

class _Receipt extends StatelessWidget {
  const _Receipt({required this.o, required this.d, required this.prices});
  final FuelOrder o;
  final Delivery d;
  final Map<String, double> prices;

  @override
  Widget build(BuildContext context) {
    final total = o.dispensedL ?? d.dispensedL;
    final charge = d.lines.fold(0.0, (s, l) {
      final fuel = o.lines.where((x) => x.assetId == l.assetId).firstOrNull?.fuelType ?? o.mainFuel;
      return s + l.dispensedL * (prices[fuel] ?? 0);
    });
    final photos = d.lines.where((l) => l.photo).length;
    final allNfc = d.lines.every((l) => l.nfcVerifiedAt != null && !l.nfcManual);

    return ListView(padding: const EdgeInsets.fromLTRB(18, 20, 18, 24), children: [
      Row(children: [
        SquareButton(icon: Ic.back, label: 'Back', dark: true, onTap: () => context.go('/c/track/${o.id}')),
        const SizedBox(width: 12),
        Text('ORDER ${o.code}', style: FD.mono(12, color: FD.paper, letterSpacing: 1.5)),
      ]),
      const SizedBox(height: 16),
      Container(
        decoration: BoxDecoration(color: FD.paper, borderRadius: BorderRadius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(color: allNfc ? FD.teal : FD.amber, shape: BoxShape.circle),
                  child: const Center(child: FdIcon(Ic.tick, size: 14, color: FD.paper, stroke: 3)),
                ),
                const SizedBox(width: 8),
                Text(allNfc ? 'Delivered & verified' : 'Delivered', style: FD.ui(14, color: allNfc ? FD.teal : FD.brown, weight: FontWeight.w800)),
              ]),
              const SizedBox(height: 6),
              Text('${litres1Fmt.format(total)} L', style: FD.serif(44, height: 1)),
              const SizedBox(height: 6),
              Text(
                '${fuelName(o.mainFuel)} · ${o.siteName} · ${d.signedAt == null ? '' : DateFormat('EEE d MMM, HH:mm').format(DateTime.fromMillisecondsSinceEpoch(d.signedAt!))}',
                style: FD.ui(13, color: FD.muted),
              ),
            ]),
          ),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: DashedLine()),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            child: Column(children: [
              for (final l in d.lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l.name, style: FD.ui(14, weight: FontWeight.w800)),
                        Text('METER ${_m(l.meterStart)} → ${_m(l.meterEnd)}', style: FD.mono(11, color: FD.muted)),
                      ]),
                    ),
                    l.nfcManual
                        ? const Pill('MANUAL', bg: Colors.transparent, fg: FD.brown, border: FD.brown)
                        : const Pill('NFC ✓', bg: Colors.transparent, fg: FD.teal, border: FD.teal),
                    SizedBox(
                      width: 80,
                      child: Text('${l.dispensedL.toStringAsFixed(1)} L',
                          textAlign: TextAlign.right, style: FD.mono(15, weight: FontWeight.w700)),
                    ),
                  ]),
                ),
            ]),
          ),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: DashedLine()),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('SIGNED BY', style: FD.ui(11, color: FD.muted, weight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  if (d.signature != null) SignatureView(d.signature!, width: 120, height: 36),
                  Text(d.receivedBy ?? '—', style: FD.ui(12)),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('PROOF', style: FD.ui(11, color: FD.muted, weight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  InkWell(
                    onTap: photos == 0 ? null : () => showMeterPhotos(context, o, d),
                    child: Container(
                      height: 52,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: FD.sand, borderRadius: BorderRadius.circular(10)),
                      child: Text(photos == 0 ? 'No meter photos' : 'Meter photos ×$photos',
                          style: FD.ui(11, color: FD.muted, weight: FontWeight.w700)),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
          Container(
            color: FD.amber,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(children: [
              Expanded(child: Text('Charged to company credit', style: FD.ui(14, weight: FontWeight.w800))),
              Text(prices.isEmpty ? 'BD —' : 'BD ${charge.toStringAsFixed(3)}', style: FD.mono(18, weight: FontWeight.w700)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      Text('Rate ${o.driverName?.split(' ').first ?? 'the driver'}\'s delivery',
          style: FD.ui(14, color: FD.paper, weight: FontWeight.w700)),
      const SizedBox(height: 10),
      Row(children: [
        for (var s = 1; s <= 5; s++) ...[
          Material(
            color: (o.rating ?? 0) >= s ? FD.amber : Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: (o.rating ?? 0) >= s ? BorderSide.none : const BorderSide(color: FD.nightLine, width: 1.5),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => Repo.i.rate(o, s),
              child: SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: Text('★', style: TextStyle(fontSize: 22, color: (o.rating ?? 0) >= s ? FD.navy : FD.paper)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ]),
      const SizedBox(height: 24),
      Row(children: [
        Expanded(
          child: FdButton('Invoice ${o.invoiceNo ?? ''}',
              kind: BtnKind.outlineDark,
              height: 52,
              radius: 16,
              fontSize: 14,
              onTap: () => toast(context, 'Invoice ${o.invoiceNo} is with the office. PDF download comes with billing setup.')),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FdButton('Done', kind: BtnKind.paper, height: 52, radius: 16, fontSize: 14, onTap: () => context.go('/c')),
        ),
      ]),
    ]);
  }

  static String _m(double? v) => v == null ? '—' : v.toStringAsFixed(1).padLeft(7, '0');
}

/// Shows each meter photo of an order (used by receipt and office ledger).
Future<void> showMeterPhotos(BuildContext context, FuelOrder o, Delivery d) => showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: FD.paper,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
          child: ListView(padding: const EdgeInsets.all(18), shrinkWrap: true, children: [
            Text('Meter photos · ${o.code}', style: FD.serif(20)),
            const SizedBox(height: 12),
            for (final l in d.lines.where((l) => l.photo)) ...[
              Text('${l.name} · ${l.dispensedL.toStringAsFixed(1)} L entered', style: FD.ui(13, weight: FontWeight.w700)),
              const SizedBox(height: 6),
              FutureBuilder<String?>(
                future: Repo.i.photo(o.id, l.assetId),
                builder: (_, s) => s.data == null
                    ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
                    : ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(base64Decode(s.data!))),
              ),
              const SizedBox(height: 14),
            ],
          ]),
        ),
      ),
    );
