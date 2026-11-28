import 'dart:math' as math;

import 'package:firebase_database/firebase_database.dart';
import 'package:intl/intl.dart';

import 'models.dart';

/// All Realtime Database access.
///
/// Layout (rules in database.rules.json):
///   admins/{uid}                  true — may manage staff accounts (admin/index.html)
///   users/{uid}                   role, phone, name, companyId | tankerId, disabled
///   companies/{cid}               name, kind, cr, ownerUid
///   sites/{cid}/{siteId}          name, access, lat, lng
///   assets/{cid}/{assetId}        kind, name, fuelType, capacityL, levelPct, siteId, nfcTagId
///   orders/{oid}                  code, companyId, mode, status, lines/{assetId}, tankerId, times/{status}
///   deliveries/{oid}              lines/{assetId} meterStart/meterEnd/nfcVerifiedAt, signature, receivedBy
///   photos/{oid}/{assetId}        base64 JPEG of the meter (small; move to Storage on Blaze)
///   tankers/{tid}                 code, driver, compartments[], onDuty, lat/lng
///   shiftLedger/{day}/{tid}       loadedL, dispensedL, inTankL, stops, stopsDone, closed
///   events/{eid}                  time, actor, text, orderId, tankerId — append-only audit log
///   config/prices/{fuel}          BD per litre (placeholders)
///   counters/order, counters/invoice
class Repo {
  Repo._();
  static final i = Repo._();

  DatabaseReference get db => FirebaseDatabase.instance.ref();

  static String dayKey([DateTime? t]) => DateFormat('yyyy-MM-dd').format(t ?? DateTime.now());
  static int get now => DateTime.now().millisecondsSinceEpoch;

  // ---------- events ----------

  Map<String, Object?> _event(String actor, String text, {String? orderId, String? tankerId}) => {
        'time': ServerValue.timestamp,
        'actor': actor,
        'text': text,
        'orderId': orderId,
        'tankerId': tankerId,
      };

  /// Adds an event to a multi-path update map.
  void _logInto(Map<String, Object?> u, String actor, String text, {String? orderId, String? tankerId}) {
    final key = db.child('events').push().key!;
    u['events/$key'] = _event(actor, text, orderId: orderId, tankerId: tankerId);
  }

  Future<void> log(String actor, String text, {String? orderId, String? tankerId}) =>
      db.child('events').push().set(_event(actor, text, orderId: orderId, tankerId: tankerId));

  Stream<List<FdEvent>> orderEvents(String orderId) => db
      .child('events')
      .orderByChild('orderId')
      .equalTo(orderId)
      .onValue
      .map((e) => children(e.snapshot.value).map((c) => FdEvent(c.key, c.value)).toList()
        ..sort((a, b) => a.time.compareTo(b.time)));

  Stream<List<FdEvent>> tankerEvents(String tankerId) => db
      .child('events')
      .orderByChild('tankerId')
      .equalTo(tankerId)
      .limitToLast(30)
      .onValue
      .map((e) => children(e.snapshot.value).map((c) => FdEvent(c.key, c.value)).toList()
        ..sort((a, b) => a.time.compareTo(b.time)));

  // ---------- users ----------

  /// Drivers and office users, created on the admin page.
  Stream<List<AppUser>> staff() => db.child('users').onValue.map((e) => [
        for (final c in children(e.snapshot.value))
          if (c.value['role'] == 'driver' || c.value['role'] == 'office')
            AppUser(
              uid: c.key,
              role: c.value['role'] == 'office' ? Role.office : Role.driver,
              phone: '${c.value['phone'] ?? ''}',
              name: '${c.value['name'] ?? ''}',
              tankerId: c.value['tankerId'] as String?,
              disabled: c.value['disabled'] == true,
            )
      ]..sort((a, b) => a.name.compareTo(b.name)));

  Future<AppUser?> loadUser(String uid) async {
    final s = await db.child('users/$uid').get();
    if (s.value is! Map) return null;
    final m = (s.value as Map).map((k, v) => MapEntry('$k', v));
    return AppUser(
      uid: uid,
      role: Role.values.firstWhere((r) => r.name == m['role'], orElse: () => Role.customer),
      disabled: m['disabled'] == true || !Role.values.any((r) => r.name == m['role']),
      phone: '${m['phone'] ?? ''}',
      name: '${m['name'] ?? ''}',
      companyId: m['companyId'] as String?,
      tankerId: m['tankerId'] as String?,
    );
  }

  Future<AppUser> createCustomer({
    required String uid,
    required String phone,
    required String kind,
    required String name,
    String? cr,
  }) async {
    final cid = db.child('companies').push().key!;
    final u = <String, Object?>{
      'users/$uid': {'role': 'customer', 'phone': phone, 'name': name, 'companyId': cid},
      'companies/$cid': {'name': name, 'kind': kind, 'cr': cr, 'ownerUid': uid, 'phone': phone},
    };
    _logInto(u, 'Customer', 'New ${kind == 'company' ? 'company' : 'customer'} account · $name');
    await db.update(u);
    return AppUser(uid: uid, role: Role.customer, phone: phone, name: name, companyId: cid);
  }

  // ---------- account: preferences, profile, deletion ----------

  /// Notification choices saved on the profile (users/{uid}/prefs). A missing key means "on".
  Stream<Map<String, bool>> prefs(String uid) => db
      .child('users/$uid/prefs')
      .onValue
      .map((e) => e.snapshot.value is Map ? (e.snapshot.value as Map).map((k, v) => MapEntry('$k', v != false)) : <String, bool>{});

  Future<void> setPref(String uid, String key, bool on) => db.child('users/$uid/prefs/$key').set(on);

  Future<String?> officePhone() async => (await db.child('config/officePhone').get()).value as String?;

  Future<void> updateName(AppUser me, String name) {
    final u = <String, Object?>{'users/${me.uid}/name': name};
    if (me.role == Role.customer && me.companyId != null) u['companies/${me.companyId}/name'] = name;
    return db.update(u);
  }

  /// Removes the customer's profile, company, sites and assets. Returns a message
  /// instead when the account still has orders in progress. Past orders and
  /// invoices are kept, because the business needs them for its records.
  Future<String?> deleteCustomer(AppUser me) async {
    final cid = me.companyId;
    if (cid != null) {
      final snap = await db.child('orders').orderByChild('companyId').equalTo(cid).get();
      final open = children(snap.value).where((e) => !FuelOrder(e.key, e.value).atLeast('signed')).length;
      if (open > 0) {
        return 'You still have $open open order${open == 1 ? '' : 's'}. '
            'Wait until ${open == 1 ? 'it is' : 'they are'} delivered, or ask the office to cancel.';
      }
    }
    final u = <String, Object?>{
      'users/${me.uid}': null,
      if (cid != null) ...{'companies/$cid': null, 'sites/$cid': null, 'assets/$cid': null},
    };
    _logInto(u, 'Customer', 'Account deleted by the customer · ${me.name}');
    await db.update(u);
    return null;
  }

  // ---------- customer: company, sites, assets ----------

  Stream<Company?> company(String cid) =>
      db.child('companies/$cid').onValue.map((e) => e.snapshot.value is Map
          ? Company(cid, (e.snapshot.value as Map).map((k, v) => MapEntry('$k', v)))
          : null);

  Stream<List<Company>> companies() => db
      .child('companies')
      .onValue
      .map((e) => children(e.snapshot.value).map((c) => Company(c.key, c.value)).toList()
        ..sort((a, b) => a.name.compareTo(b.name)));

  Stream<List<Site>> sites(String cid) => db
      .child('sites/$cid')
      .onValue
      .map((e) => children(e.snapshot.value).map((c) => Site(c.key, c.value)).toList());

  Future<String> addSite(String cid, {required String name, String access = '', double? lat, double? lng}) async {
    final ref = db.child('sites/$cid').push();
    await ref.set({'name': name, 'access': access, 'lat': lat, 'lng': lng});
    return ref.key!;
  }

  Stream<List<Asset>> assets(String cid) => db
      .child('assets/$cid')
      .onValue
      .map((e) => children(e.snapshot.value).map((c) => Asset(c.key, c.value)).toList()
        ..sort((a, b) => a.levelPct.compareTo(b.levelPct)));

  Future<void> addAsset(String cid, Map<String, Object?> asset) async {
    final key = db.child('assets/$cid').push().key!;
    final u = <String, Object?>{'assets/$cid/$key': asset};
    _logInto(u, 'Customer', 'Added ${asset['name']} · ${asset['capacityL']} L tank');
    await db.update(u);
  }

  // ---------- orders ----------

  Stream<List<FuelOrder>> _orders(Query q) =>
      q.onValue.map((e) => children(e.snapshot.value).map((c) => FuelOrder(c.key, c.value)).toList()
        ..sort((a, b) => a.dueAt.compareTo(b.dueAt)));

  Stream<List<FuelOrder>> customerOrders(String cid) =>
      _orders(db.child('orders').orderByChild('companyId').equalTo(cid));

  Stream<List<FuelOrder>> tankerOrders(String tid) =>
      _orders(db.child('orders').orderByChild('tankerId').equalTo(tid));

  Stream<List<FuelOrder>> allOrders() => _orders(db.child('orders'));

  Stream<FuelOrder?> order(String oid) => db
      .child('orders/$oid')
      .onValue
      .map((e) => e.snapshot.value is Map ? FuelOrder(oid, (e.snapshot.value as Map).map((k, v) => MapEntry('$k', v))) : null);

  Future<int> _next(String counter, int start) async {
    final r = await db.child('counters/$counter').runTransaction((v) {
      final n = (v is int ? v : start) + 1;
      return Transaction.success(n);
    });
    return r.snapshot.value as int;
  }

  Future<String> placeOrder({
    required String companyId,
    required String companyName,
    required Site? site,
    required String mode,
    required List<Asset> assets,
    required Map<String, double> litres,
    int? scheduledAt,
    String? slot,
    String? recurrence,
    String actor = 'Customer',
    String priority = 'normal',
  }) async {
    final code = 'FD-${await _next('order', 20430)}';
    final ref = db.child('orders').push();
    final total = assets.fold(0.0, (a, x) => a + (litres[x.id] ?? 0));
    final u = <String, Object?>{
      'orders/${ref.key}': {
        'code': code,
        'companyId': companyId,
        'companyName': companyName,
        'siteName': site?.name ?? '',
        'siteLat': site?.lat,
        'siteLng': site?.lng,
        'mode': mode,
        'status': 'placed',
        'priority': mode == 'call' && priority == 'normal' ? 'high' : priority,
        'createdAt': ServerValue.timestamp,
        'scheduledAt': scheduledAt,
        'slot': slot,
        'recurrence': recurrence,
        'totalL': total,
        'times': {'placed': ServerValue.timestamp},
        'lines': {
          for (final a in assets)
            a.id: {
              'name': a.name,
              'fuelType': a.fuelType,
              'requestedL': litres[a.id] ?? 0,
              'mode': (litres[a.id] ?? 0) >= a.topUpL ? 'top up to full' : 'fixed amount',
            }
        },
      },
    };
    final what = assets.length == 1 ? assets.first.name : '${assets.length} assets';
    _logInto(u, actor,
        'Placed ${mode == 'call' ? 'call' : 'scheduled'} order · $what · ${NumberFormat('#,##0').format(total)} L',
        orderId: ref.key);
    await db.update(u);
    return ref.key!;
  }

  Future<void> assign(FuelOrder o, Tanker t, {bool insertNext = true}) async {
    final u = <String, Object?>{
      'orders/${o.id}/status': 'assigned',
      'orders/${o.id}/tankerId': t.id,
      'orders/${o.id}/tankerCode': t.code,
      'orders/${o.id}/driverName': t.driverName,
      'orders/${o.id}/driverPhone': t.driverPhone,
      'orders/${o.id}/stopOrder': insertNext ? 0 : now,
      'orders/${o.id}/times/approved': o.times['approved'] ?? ServerValue.timestamp,
      'orders/${o.id}/times/assigned': ServerValue.timestamp,
    };
    if (!o.atLeast('approved')) {
      _logInto(u, 'Office', 'Approved · priority ${o.priority}', orderId: o.id);
    }
    _logInto(u, 'Office', 'Assigned to ${t.code} · driver ${t.driverName}', orderId: o.id, tankerId: t.id);
    // A tanker that already loaded today carries the new order as "loaded".
    if (t.loadedDay == dayKey()) u['orders/${o.id}/status'] = 'loaded';
    await db.update(u);
    await db.child('shiftLedger/${dayKey()}/${t.id}/stops').set(ServerValue.increment(1));
  }

  /// Simple auto-dispatch: each unassigned order goes to the on-duty tanker
  /// with enough of its fuel and the fewest open stops.
  Future<int> autoAssign(List<FuelOrder> orders, List<Tanker> tankers) async {
    final open = <String, int>{
      for (final t in tankers) t.id: orders.where((o) => o.tankerId == t.id && !o.atLeast('signed')).length
    };
    var n = 0;
    for (final o in orders.where((o) => o.tankerId == null)) {
      final fit = tankers.where((t) => t.onDuty && t.litresOf(o.mainFuel) >= o.totalL).toList()
        ..sort((a, b) => open[a.id]!.compareTo(open[b.id]!));
      if (fit.isEmpty) continue;
      await assign(o, fit.first, insertNext: o.isCall);
      open[fit.first.id] = open[fit.first.id]! + 1;
      n++;
    }
    return n;
  }

  Future<void> setStatus(FuelOrder o, String status, {required String actor, required String text}) {
    final u = <String, Object?>{
      'orders/${o.id}/status': status,
      'orders/${o.id}/times/$status': ServerValue.timestamp,
    };
    _logInto(u, actor, text, orderId: o.id, tankerId: o.tankerId);
    return db.update(u);
  }

  Future<void> holdInvoice(FuelOrder o, bool hold) {
    final u = <String, Object?>{'orders/${o.id}/invoiceHold': hold};
    _logInto(u, 'Office', hold ? 'Invoice held for review' : 'Invoice released', orderId: o.id, tankerId: o.tankerId);
    return db.update(u);
  }

  Future<void> rate(FuelOrder o, int stars) => db.child('orders/${o.id}/rating').set(stars);

  // ---------- tankers ----------

  Stream<List<Tanker>> tankers() => db
      .child('tankers')
      .onValue
      .map((e) => children(e.snapshot.value).map((c) => Tanker(c.key, c.value)).toList()
        ..sort((a, b) => a.code.compareTo(b.code)));

  Stream<Tanker?> tanker(String tid) => db
      .child('tankers/$tid')
      .onValue
      .map((e) => e.snapshot.value is Map ? Tanker(tid, (e.snapshot.value as Map).map((k, v) => MapEntry('$k', v))) : null);

  Future<void> setOnDuty(Tanker t, bool on) {
    final u = <String, Object?>{'tankers/${t.id}/onDuty': on};
    _logInto(u, 'Driver', on ? 'On duty' : 'Off duty', tankerId: t.id);
    return db.update(u);
  }

  Future<void> publishLocation(String tid, double lat, double lng) =>
      db.child('tankers/$tid').update({'lat': lat, 'lng': lng, 'seenAt': ServerValue.timestamp});

  /// Driver records litres loaded per compartment at the depot.
  Future<void> loadTanker(Tanker t, List<double> litres, List<FuelOrder> assigned) async {
    final total = litres.fold(0.0, (a, b) => a + b);
    final u = <String, Object?>{
      'tankers/${t.id}/loadedAt': ServerValue.timestamp,
      'tankers/${t.id}/loadedDay': dayKey(),
      'tankers/${t.id}/state': 'loaded',
      'shiftLedger/${dayKey()}/${t.id}/label': '${t.code} · ${t.driverName}',
      'shiftLedger/${dayKey()}/${t.id}/loadedL': total,
      'shiftLedger/${dayKey()}/${t.id}/stops': assigned.length,
    };
    for (var i = 0; i < t.compartments.length; i++) {
      u['tankers/${t.id}/compartments/$i/currentL'] = litres[i];
      u['tankers/${t.id}/compartments/$i/loadedL'] = litres[i];
    }
    for (final o in assigned.where((o) => o.status == 'assigned')) {
      u['orders/${o.id}/status'] = 'loaded';
      u['orders/${o.id}/times/loaded'] = ServerValue.timestamp;
    }
    final parts = [
      for (var i = 0; i < t.compartments.length; i++)
        'C${i + 1} ${fuelShort(t.compartments[i].fuelType)} ${NumberFormat('#,##0').format(litres[i])} L'
    ];
    _logInto(u, 'Driver', 'Loaded at depot · ${parts.join(' · ')}', tankerId: t.id);
    await db.update(u);
  }

  /// Driver dips the tank at end of shift: measured litres left.
  Future<void> tankDip(Tanker t, double litres) {
    final u = <String, Object?>{'shiftLedger/${dayKey()}/${t.id}/inTankL': litres};
    _logInto(u, 'Driver', 'Tank dip · ${NumberFormat('#,##0').format(litres)} L in tank', tankerId: t.id);
    return db.update(u);
  }

  // ---------- delivery (driver) ----------

  Stream<Delivery> delivery(String oid) => db
      .child('deliveries/$oid')
      .onValue
      .map((e) => Delivery(oid, e.snapshot.value is Map ? (e.snapshot.value as Map).map((k, v) => MapEntry('$k', v)) : {}));

  Future<void> nfcVerified(FuelOrder o, OrderLine line, {required bool manual}) {
    final u = <String, Object?>{
      'deliveries/${o.id}/lines/${line.assetId}/name': line.name,
      'deliveries/${o.id}/lines/${line.assetId}/requestedL': line.requestedL,
      'deliveries/${o.id}/lines/${line.assetId}/nfcVerifiedAt': ServerValue.timestamp,
      'deliveries/${o.id}/lines/${line.assetId}/nfcManual': manual,
    };
    _logInto(u, 'Driver',
        manual ? 'Tag ${line.name} NOT scanned · confirmed manually' : 'NFC tag ${line.name} verified · dispensing',
        orderId: o.id, tankerId: o.tankerId);
    return db.update(u);
  }

  Future<void> meterStart(FuelOrder o, OrderLine line, double value) =>
      db.child('deliveries/${o.id}/lines/${line.assetId}').update({'meterStart': value, 'name': line.name, 'requestedL': line.requestedL});

  Future<void> meterEnd(FuelOrder o, OrderLine line, double start, double end, String? photoB64) {
    final u = <String, Object?>{
      'deliveries/${o.id}/lines/${line.assetId}/meterStart': start,
      'deliveries/${o.id}/lines/${line.assetId}/meterEnd': end,
      'deliveries/${o.id}/lines/${line.assetId}/photo': photoB64 != null,
    };
    if (photoB64 != null) u['photos/${o.id}/${line.assetId}'] = photoB64;
    _logInto(u, 'Driver', '${line.name} · ${(end - start).toStringAsFixed(1)} L dispensed',
        orderId: o.id, tankerId: o.tankerId);
    return db.update(u);
  }

  Future<String?> photo(String oid, String assetId) async =>
      (await db.child('photos/$oid/$assetId').get()).value as String?;

  /// Customer sign-off: closes the stop, drafts the invoice, updates the ledger,
  /// tanker stock and asset levels, and books the next recurring visit.
  Future<void> signOff({
    required FuelOrder o,
    required Delivery d,
    required Tanker t,
    required String receivedBy,
    required String signature,
    required List<Asset> assets,
  }) async {
    final total = d.dispensedL;
    // Derived from the order code so sign-off works offline (no server transaction).
    final inv = 'INV-${o.code.replaceFirst('FD-', '')}';
    final u = <String, Object?>{
      'deliveries/${o.id}/receivedBy': receivedBy,
      'deliveries/${o.id}/signature': signature,
      'deliveries/${o.id}/signedAt': ServerValue.timestamp,
      'orders/${o.id}/status': 'invoiced',
      'orders/${o.id}/dispensedL': double.parse(total.toStringAsFixed(1)),
      'orders/${o.id}/invoiceNo': inv,
      'orders/${o.id}/times/signed': ServerValue.timestamp,
      'orders/${o.id}/times/invoiced': ServerValue.timestamp,
      'shiftLedger/${dayKey()}/${t.id}/dispensedL': ServerValue.increment(total),
      'shiftLedger/${dayKey()}/${t.id}/stopsDone': ServerValue.increment(1),
      'shiftLedger/${dayKey()}/${t.id}/label': '${t.code} · ${t.driverName}',
      'tankers/${t.id}/state': 'idle',
    };
    // Draw the fuel from the first compartment(s) holding it.
    final byFuel = <String, double>{};
    for (final l in d.lines) {
      final fuel = o.lines.firstWhere((x) => x.assetId == l.assetId, orElse: () => o.lines.first).fuelType;
      byFuel[fuel] = (byFuel[fuel] ?? 0) + l.dispensedL;
    }
    for (var i = 0; i < t.compartments.length; i++) {
      final c = t.compartments[i];
      final take = math.min(byFuel[c.fuelType] ?? 0, c.currentL);
      if (take > 0) {
        u['tankers/${t.id}/compartments/$i/currentL'] = double.parse((c.currentL - take).toStringAsFixed(1));
        byFuel[c.fuelType] = byFuel[c.fuelType]! - take;
      }
    }
    for (final l in d.lines) {
      final a = assets.where((a) => a.id == l.assetId).firstOrNull;
      if (a == null || a.capacityL <= 0) continue;
      final pct = math.min(100.0, a.levelPct + l.dispensedL / a.capacityL * 100);
      u['assets/${o.companyId}/${a.id}/levelPct'] = pct.roundToDouble();
    }
    _logInto(u, 'Customer', 'Signed by $receivedBy · ${total.toStringAsFixed(1)} L received', orderId: o.id, tankerId: t.id);
    _logInto(u, 'System', 'Invoice $inv drafted · receipt sent', orderId: o.id, tankerId: t.id);

    if (o.recurrence != null && o.scheduledAt != null) {
      final prev = DateTime.fromMillisecondsSinceEpoch(o.scheduledAt!);
      final next = o.recurrence == 'monthly'
          ? DateTime(prev.year, prev.month + 1, prev.day, prev.hour)
          : prev.add(const Duration(days: 7));
      final ref = db.child('orders').push();
      final code = await _next('order', 20430)
          .timeout(const Duration(seconds: 3))
          .then((n) => 'FD-$n')
          .catchError((_) => 'FD-${ref.key!.substring(ref.key!.length - 5).toUpperCase()}');
      u['orders/${ref.key}'] = {
        'code': code,
        'companyId': o.companyId,
        'companyName': o.companyName,
        'siteName': o.siteName,
        'siteLat': o.siteLat,
        'siteLng': o.siteLng,
        'mode': 'scheduled',
        'status': 'placed',
        'priority': 'normal',
        'createdAt': ServerValue.timestamp,
        'scheduledAt': next.millisecondsSinceEpoch,
        'slot': o.slot,
        'recurrence': o.recurrence,
        'totalL': o.totalL,
        'times': {'placed': ServerValue.timestamp},
        'lines': {
          for (final l in o.lines)
            l.assetId: {'name': l.name, 'fuelType': l.fuelType, 'requestedL': l.requestedL, 'mode': l.mode}
        },
      };
      _logInto(u, 'System', 'Next ${o.recurrence} visit booked · $code', orderId: ref.key);
    }
    await db.update(u);
  }

  // ---------- ledger ----------

  Stream<List<LedgerRow>> ledger(String day) => db
      .child('shiftLedger/$day')
      .onValue
      .map((e) => children(e.snapshot.value).map((c) => LedgerRow(c.key, c.value)).toList()
        ..sort((a, b) => a.label.compareTo(b.label)));

  Future<void> closeShift(String day, List<LedgerRow> rows) {
    final u = <String, Object?>{for (final r in rows) 'shiftLedger/$day/${r.tankerId}/closed': true};
    _logInto(u, 'Office', 'Shift $day closed · ${rows.length} tankers');
    return db.update(u);
  }

  // ---------- prices ----------

  Stream<Map<String, double>> prices() => db.child('config/prices').onValue.map((e) {
        final v = e.snapshot.value;
        if (v is! Map) return {};
        return v.map((k, v) => MapEntry('$k', (v as num).toDouble()));
      });
}

String fuelShort(String id) => switch (id) {
      'jayyid91' => 'Jayyid',
      'mumtaz95' => 'Mumtaz',
      'super98' => 'Super',
      _ => 'Diesel',
    };

final litresFmt = NumberFormat('#,##0');
final litres1Fmt = NumberFormat('#,##0.0');
String L(num v) => '${litresFmt.format(v)} L';

/// Great-circle distance in km.
double distanceKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * math.pi / 180, dLng = (lng2 - lng1) * math.pi / 180;
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1 * math.pi / 180) * math.cos(lat2 * math.pi / 180) * math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

/// Rough road ETA in minutes for a loaded tanker (35 km/h avg, ×1.3 road factor).
int etaMinutes(double km) => (km * 1.3 / 35 * 60).round().clamp(1, 600);
