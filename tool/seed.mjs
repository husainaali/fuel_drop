// Seeds staff, tankers, prices and a few demo customers/orders.
// Usage: node tool/seed.mjs  (uses the Firebase CLI login; admin access bypasses rules)
// Demo records use ids starting with "demo_" so they are easy to delete later.
import { readFileSync } from 'node:fs';
import { homedir } from 'node:os';

const DB = 'https://fuel-drop-bh-default-rtdb.europe-west1.firebasedatabase.app';
const token = JSON.parse(readFileSync(`${homedir()}/.config/configstore/firebase-tools.json`)).tokens.access_token;
const now = Date.now(), min = 60_000;
const day = new Date().toISOString().slice(0, 10);
const at = (h, m = 0, plusDays = 0) => { const d = new Date(); d.setDate(d.getDate() + plusDays); d.setHours(h, m, 0, 0); return d.getTime(); };

const tanker = (code, driverName, driverPhone, plate, comps, onDuty, lat, lng) => ({
  code, driverName, driverPhone, plate, onDuty, state: 'idle', lat, lng, seenAt: now,
  loadedDay: onDuty ? day : null, loadedAt: onDuty ? at(6, 40) : null,
  compartments: comps.map(([fuelType, capacityL, currentL]) => ({ fuelType, capacityL, currentL, loadedL: currentL })),
});

const company = (name, phone) => ({ name, kind: 'company', ownerUid: 'demo', phone });
const asset = (kind, name, fuelType, capacityL, levelPct, siteId, siteName) => ({ kind, name, fuelType, capacityL, levelPct, siteId, siteName });

const order = (code, companyId, companyName, siteName, [lat, lng], mode, lines, extra = {}) => {
  const totalL = Object.values(lines).reduce((a, l) => a + l.requestedL, 0);
  return { code, companyId, companyName, siteName, siteLat: lat, siteLng: lng, mode, status: 'placed',
    priority: mode === 'call' ? 'high' : 'normal', createdAt: now - 20 * min, totalL, lines,
    times: { placed: now - 20 * min }, ...extra };
};
const line = (name, fuelType, requestedL) => ({ name, fuelType, requestedL, mode: 'top up to full' });

const data = {
  config: {
    prices: { jayyid91: 0.140, mumtaz95: 0.200, super98: 0.235, diesel: 0.180 }, // BD/L placeholders
    officePhone: '+97336000003',
  },
  counters: { order: 20446 },
  staff: {
    '+97336000002': { role: 'driver', name: 'Yousif A.', tankerId: 'tk07' },
    '+97336000003': { role: 'office', name: 'Operations desk' },
    '+97336000011': { role: 'driver', name: 'Faisal', tankerId: 'tk01' },
    '+97336000013': { role: 'driver', name: 'Ravi', tankerId: 'tk03' },
    '+97336000015': { role: 'driver', name: 'Ahmed', tankerId: 'tk05' },
  },
  tankers: {
    tk01: tanker('TK-01', 'Faisal', '+97336000011', '41188', [['diesel', 9000, 3150], ['mumtaz95', 4000, 0]], false, 26.142, 50.628),
    tk03: tanker('TK-03', 'Ravi', '+97336000013', '41190', [['diesel', 9000, 7900]], true, 26.205, 50.55),
    tk05: tanker('TK-05', 'Ahmed', '+97336000015', '41201', [['diesel', 6000, 1642]], true, 26.17, 50.49),
    tk07: tanker('TK-07', 'Yousif A.', '+97336000002', '41203', [['diesel', 9000, 0], ['mumtaz95', 4000, 0]], false, 26.142, 50.628),
  },
  companies: {
    demo_riffa: company('Riffa Clinic', '+97317000001'),
    demo_seef: company('Seef Tower FM', '+97317000002'),
    demo_boat: company('Muharraq Boat Club', '+97317000003'),
    demo_hamala: company('Hamala Farms', '+97317000004'),
  },
  sites: {
    demo_riffa: { s1: { name: 'East Riffa, Bldg 210', access: '24h', lat: 26.13, lng: 50.565 } },
    demo_seef: { s1: { name: 'Seef Tower, B2 plant room', access: '06:00–22:00', lat: 26.235, lng: 50.535 } },
    demo_boat: { s1: { name: 'Muharraq Marina, Pier 2', access: '06:00–20:00', lat: 26.262, lng: 50.625 } },
    demo_hamala: { s1: { name: 'Hamala Farms, pump house', access: '05:00–18:00', lat: 26.168, lng: 50.468 } },
  },
  assets: {
    demo_riffa: { a1: asset('generator', 'Standby generator', 'diesel', 400, 55, 's1', 'East Riffa, Bldg 210') },
    demo_seef: {
      a1: asset('generator', 'Generator G-A', 'diesel', 500, 40, 's1', 'Seef Tower, B2 plant room'),
      a2: asset('generator', 'Generator G-B', 'diesel', 500, 40, 's1', 'Seef Tower, B2 plant room'),
    },
    demo_boat: {
      a1: asset('boat', 'Pearl', 'mumtaz95', 300, 40, 's1', 'Muharraq Marina, Pier 2'),
      a2: asset('boat', 'Dana', 'mumtaz95', 300, 40, 's1', 'Muharraq Marina, Pier 2'),
      a3: asset('boat', 'Fairuz', 'mumtaz95', 300, 40, 's1', 'Muharraq Marina, Pier 2'),
    },
    demo_hamala: { a1: asset('machine', 'Water pumps', 'diesel', 600, 30, 's1', 'Hamala Farms, pump house') },
  },
  orders: {
    demo_o1: order('FD-20441', 'demo_riffa', 'Riffa Clinic', 'East Riffa, Bldg 210', [26.13, 50.565], 'call',
      { a1: line('Standby generator', 'diesel', 180) }, { priority: 'critical', createdAt: now - 6 * min, times: { placed: now - 6 * min } }),
    demo_o2: order('FD-20442', 'demo_seef', 'Seef Tower FM', 'Seef Tower, B2 plant room', [26.235, 50.535], 'call',
      { a1: line('Generator G-A', 'diesel', 300), a2: line('Generator G-B', 'diesel', 300) }),
    demo_o3: order('FD-20443', 'demo_boat', 'Muharraq Boat Club', 'Muharraq Marina, Pier 2', [26.262, 50.625], 'scheduled',
      { a1: line('Pearl', 'mumtaz95', 180), a2: line('Dana', 'mumtaz95', 180), a3: line('Fairuz', 'mumtaz95', 180) },
      { scheduledAt: at(7, 0, 1), slot: '06–08', recurrence: 'monthly' }),
    demo_o4: order('FD-20444', 'demo_hamala', 'Hamala Farms', 'Hamala Farms, pump house', [26.168, 50.468], 'call',
      { a1: line('Water pumps', 'diesel', 420) },
      { status: 'en_route', tankerId: 'tk05', tankerCode: 'TK-05', driverName: 'Ahmed', driverPhone: '+97336000015',
        createdAt: now - 95 * min, times: { placed: now - 95 * min, approved: now - 92 * min, assigned: now - 90 * min, loaded: now - 90 * min, en_route: now - 70 * min } }),
  },
  shiftLedger: {
    [day]: {
      tk03: { label: 'TK-03 · Ravi', loadedL: 9000, dispensedL: 1100, inTankL: 7895, stops: 5, stopsDone: 1 },
      tk05: { label: 'TK-05 · Ahmed', loadedL: 6000, dispensedL: 4320, inTankL: 1642, stops: 6, stopsDone: 4 },
    },
  },
};

const res = await fetch(`${DB}/.json`, { method: 'PATCH', headers: { Authorization: `Bearer ${token}` }, body: JSON.stringify(data) });
console.log(res.status, (await res.text()).slice(0, 120));

// A few audit events so the logs are not empty.
const ev = (time, actor, text, orderId, tankerId) =>
  fetch(`${DB}/events.json`, { method: 'POST', headers: { Authorization: `Bearer ${token}` }, body: JSON.stringify({ time, actor, text, orderId, tankerId }) });
await ev(now - 95 * min, 'Customer', 'Placed call order · Water pumps · 420 L', 'demo_o4');
await ev(now - 92 * min, 'Office', 'Approved · priority high', 'demo_o4');
await ev(now - 90 * min, 'Office', 'Assigned to TK-05 · driver Ahmed', 'demo_o4', 'tk05');
await ev(now - 70 * min, 'Driver', 'On the way to Hamala Farms', 'demo_o4', 'tk05');
await ev(now - 30 * min, 'Driver', 'Tank dip · 1,642 L in tank', null, 'tk05');
await ev(now - 6 * min, 'Customer', 'Placed call order · Standby generator · 180 L', 'demo_o1');
console.log('seeded');
