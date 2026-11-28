// Plain models over Realtime Database maps. Paths are documented in data/repo.dart.

Map<String, dynamic> _map(Object? v) =>
    v is Map ? v.map((k, v) => MapEntry(k.toString(), v)) : <String, dynamic>{};

double _d(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
int _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
String? _s(Object? v) => v?.toString();

/// Children of a snapshot value as (key, map) pairs, ignoring non-map entries.
List<MapEntry<String, Map<String, dynamic>>> children(Object? v) {
  final out = <MapEntry<String, Map<String, dynamic>>>[];
  if (v is Map) {
    v.forEach((k, val) {
      if (val is Map) out.add(MapEntry(k.toString(), _map(val)));
    });
  } else if (v is List) {
    for (var i = 0; i < v.length; i++) {
      if (v[i] is Map) out.add(MapEntry('$i', _map(v[i])));
    }
  }
  return out;
}

enum Role { customer, driver, office }

class AppUser {
  final String uid;
  final Role role;
  final String phone;
  final String name;
  final String? companyId;
  final String? tankerId;
  final bool disabled; // set by an admin; the app signs the user out
  AppUser({
    required this.uid,
    required this.role,
    required this.phone,
    required this.name,
    this.companyId,
    this.tankerId,
    this.disabled = false,
  });
}

class Company {
  final String id;
  final String name;
  final String kind; // company | individual
  final String? cr;
  Company(this.id, Map<String, dynamic> m)
      : name = _s(m['name']) ?? '',
        kind = _s(m['kind']) ?? 'company',
        cr = _s(m['cr']);
}

class Site {
  final String id;
  final String name;
  final String access;
  final double? lat, lng;
  Site(this.id, Map<String, dynamic> m)
      : name = _s(m['name']) ?? '',
        access = _s(m['access']) ?? '',
        lat = m['lat'] == null ? null : _d(m['lat']),
        lng = m['lng'] == null ? null : _d(m['lng']);
}

const assetKinds = {
  'vehicle': 'Vehicle',
  'boat': 'Boat',
  'generator': 'Generator',
  'machine': 'Machine',
  'tank': 'Storage tank',
  'other': 'Other',
};

class Asset {
  final String id;
  final String kind;
  final String name;
  final String fuelType;
  final double capacityL;
  final double levelPct;
  final String siteId;
  final String siteName;
  final String? nfcTagId;
  Asset(this.id, Map<String, dynamic> m)
      : kind = _s(m['kind']) ?? 'other',
        name = _s(m['name']) ?? '',
        fuelType = _s(m['fuelType']) ?? 'diesel',
        capacityL = _d(m['capacityL']),
        levelPct = _d(m['levelPct']),
        siteId = _s(m['siteId']) ?? '',
        siteName = _s(m['siteName']) ?? '',
        nfcTagId = _s(m['nfcTagId']);

  /// Litres needed to top up to full.
  double get topUpL => (capacityL * (100 - levelPct) / 100).roundToDouble();
}

/// Order status flow from the brief.
const orderFlow = ['placed', 'approved', 'assigned', 'loaded', 'en_route', 'dispensing', 'signed', 'invoiced'];

class OrderLine {
  final String assetId;
  final String name;
  final String fuelType;
  final double requestedL;
  final String mode; // top up to full | fixed amount
  OrderLine(this.assetId, Map<String, dynamic> m)
      : name = _s(m['name']) ?? '',
        fuelType = _s(m['fuelType']) ?? 'diesel',
        requestedL = _d(m['requestedL']),
        mode = _s(m['mode']) ?? 'top up to full';
}

class FuelOrder {
  final String id;
  final String code;
  final String companyId;
  final String companyName;
  final String siteName;
  final String mode; // call | scheduled
  final String status;
  final int createdAt;
  final int? scheduledAt;
  final String? slot;
  final String? recurrence; // weekly | monthly
  final String priority;
  final String? tankerId;
  final String? tankerCode;
  final String? driverName;
  final String? driverPhone;
  final double totalL;
  final double? dispensedL;
  final List<OrderLine> lines;
  final int? stopOrder;
  final bool invoiceHold;
  final String? invoiceNo;
  final int? rating;
  final double? siteLat, siteLng;
  final Map<String, int> times; // status -> epoch ms
  FuelOrder(this.id, Map<String, dynamic> m)
      : code = _s(m['code']) ?? id,
        companyId = _s(m['companyId']) ?? '',
        companyName = _s(m['companyName']) ?? '',
        siteName = _s(m['siteName']) ?? '',
        mode = _s(m['mode']) ?? 'call',
        status = _s(m['status']) ?? 'placed',
        createdAt = _i(m['createdAt']),
        scheduledAt = m['scheduledAt'] == null ? null : _i(m['scheduledAt']),
        slot = _s(m['slot']),
        recurrence = _s(m['recurrence']),
        priority = _s(m['priority']) ?? 'normal',
        tankerId = _s(m['tankerId']),
        tankerCode = _s(m['tankerCode']),
        driverName = _s(m['driverName']),
        driverPhone = _s(m['driverPhone']),
        totalL = _d(m['totalL']),
        dispensedL = m['dispensedL'] == null ? null : _d(m['dispensedL']),
        lines = children(m['lines']).map((e) => OrderLine(e.key, e.value)).toList(),
        stopOrder = m['stopOrder'] == null ? null : _i(m['stopOrder']),
        invoiceHold = m['invoiceHold'] == true,
        invoiceNo = _s(m['invoiceNo']),
        rating = m['rating'] == null ? null : _i(m['rating']),
        siteLat = m['siteLat'] == null ? null : _d(m['siteLat']),
        siteLng = m['siteLng'] == null ? null : _d(m['siteLng']),
        times = _map(m['times']).map((k, v) => MapEntry(k, _i(v)));

  bool get isCall => mode == 'call';
  int get step => orderFlow.indexOf(status);
  bool atLeast(String s) => step >= orderFlow.indexOf(s);
  String get mainFuel => lines.isEmpty ? 'diesel' : lines.first.fuelType;

  /// Sort key: calls first (ASAP), then by scheduled time.
  int get dueAt => scheduledAt ?? createdAt;

  String get assetSummary {
    if (lines.isEmpty) return '';
    return lines.length == 1 ? lines.first.name : '${lines.length} assets';
  }
}

class Compartment {
  final String fuelType;
  final double capacityL;
  final double currentL;
  final double loadedL;
  Compartment(Map<String, dynamic> m)
      : fuelType = _s(m['fuelType']) ?? 'diesel',
        capacityL = _d(m['capacityL']),
        currentL = _d(m['currentL']),
        loadedL = _d(m['loadedL']);
}

class Tanker {
  final String id;
  final String code;
  final String driverName;
  final String driverPhone;
  final String plate;
  final bool onDuty;
  final String state; // idle | loading | en_route | on_site
  final List<Compartment> compartments;
  final int? loadedAt;
  final String? loadedDay;
  final double? lat, lng;
  final int? seenAt;
  Tanker(this.id, Map<String, dynamic> m)
      : code = _s(m['code']) ?? id,
        driverName = _s(m['driverName']) ?? '',
        driverPhone = _s(m['driverPhone']) ?? '',
        plate = _s(m['plate']) ?? '',
        onDuty = m['onDuty'] == true,
        state = _s(m['state']) ?? 'idle',
        compartments = children(m['compartments']).map((e) => Compartment(e.value)).toList(),
        loadedAt = m['loadedAt'] == null ? null : _i(m['loadedAt']),
        loadedDay = _s(m['loadedDay']),
        lat = m['lat'] == null ? null : _d(m['lat']),
        lng = m['lng'] == null ? null : _d(m['lng']),
        seenAt = m['seenAt'] == null ? null : _i(m['seenAt']);

  double litresOf(String fuel) =>
      compartments.where((c) => c.fuelType == fuel).fold(0.0, (a, c) => a + c.currentL);
  double get totalL => compartments.fold(0.0, (a, c) => a + c.currentL);
  double get capacityL => compartments.fold(0.0, (a, c) => a + c.capacityL);
  double get fillPct => capacityL == 0 ? 0 : totalL / capacityL * 100;
}

class DeliveryLine {
  final String assetId;
  final String name;
  final double requestedL;
  final double? meterStart, meterEnd;
  final int? nfcVerifiedAt;
  final bool nfcManual;
  final bool photo;
  DeliveryLine(this.assetId, Map<String, dynamic> m)
      : name = _s(m['name']) ?? '',
        requestedL = _d(m['requestedL']),
        meterStart = m['meterStart'] == null ? null : _d(m['meterStart']),
        meterEnd = m['meterEnd'] == null ? null : _d(m['meterEnd']),
        nfcVerifiedAt = m['nfcVerifiedAt'] == null ? null : _i(m['nfcVerifiedAt']),
        nfcManual = m['nfcManual'] == true,
        photo = m['photo'] == true;

  double get dispensedL => (meterStart != null && meterEnd != null) ? meterEnd! - meterStart! : 0;
  bool get done => meterEnd != null;
}

class Delivery {
  final String orderId;
  final List<DeliveryLine> lines;
  final String? receivedBy;
  final String? signature; // normalised strokes, see widgets/signature_pad.dart
  final int? signedAt;
  Delivery(this.orderId, Map<String, dynamic> m)
      : lines = children(m['lines']).map((e) => DeliveryLine(e.key, e.value)).toList()
          ..sort((a, b) => (a.meterStart ?? 1e12).compareTo(b.meterStart ?? 1e12)),
        receivedBy = _s(m['receivedBy']),
        signature = _s(m['signature']),
        signedAt = m['signedAt'] == null ? null : _i(m['signedAt']);

  double get dispensedL => lines.fold(0.0, (a, l) => a + l.dispensedL);
}

class LedgerRow {
  final String tankerId;
  final String label;
  final double loadedL;
  final double dispensedL;
  final double? inTankL; // measured dip; null until the driver dips the tank
  final int stops, stopsDone;
  final bool closed;
  LedgerRow(this.tankerId, Map<String, dynamic> m)
      : label = _s(m['label']) ?? tankerId,
        loadedL = _d(m['loadedL']),
        dispensedL = _d(m['dispensedL']),
        inTankL = m['inTankL'] == null ? null : _d(m['inTankL']),
        stops = _i(m['stops']),
        stopsDone = _i(m['stopsDone']),
        closed = m['closed'] == true;

  /// loaded − dispensed − in tank. Negative = litres unaccounted for.
  double? get varianceL => inTankL == null ? null : -(loadedL - dispensedL - inTankL!);
}

class FdEvent {
  final String id;
  final int time;
  final String actor; // Customer | Office | Driver | System
  final String text;
  final String? orderId;
  final String? tankerId;
  FdEvent(this.id, Map<String, dynamic> m)
      : time = _i(m['time']),
        actor = _s(m['actor']) ?? 'System',
        text = _s(m['text']) ?? '',
        orderId = _s(m['orderId']),
        tankerId = _s(m['tankerId']);
}
