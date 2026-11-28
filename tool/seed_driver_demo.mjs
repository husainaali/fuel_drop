// Fills ONE driver's tanker with orders in every status, for screen recording.
// Usage: node tool/seed_driver_demo.mjs --tanker=tq1          (tq1 = QA Driver Dana; pick the tanker id of your driver)
//        node tool/seed_driver_demo.mjs --tanker=tq1 --reset  delete this demo data first, then seed again
//        node tool/seed_driver_demo.mjs --tanker=tq1 --clean  delete this demo data only
// Needs the Firebase CLI login (same as tool/seed.mjs). Demo ids start with "drvdemo_" so they are easy to find.
//
// What the driver sees (the driver app lists orders whose tankerId is this tanker):
//   done today:  2 x invoiced (with meter readings + signature), 1 x signed (invoice held by office)
//   open:        dispensing, en_route, loaded, assigned, and a scheduled weekly order for tomorrow
//   not shown to the driver (no tanker yet): placed, approved. They appear on the office dashboard only.
import { execSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { homedir } from 'node:os';

const DB = 'https://fuel-drop-bh-default-rtdb.europe-west1.firebasedatabase.app';
const arg = (k) => process.argv.find((a) => a.startsWith(`--${k}=`))?.split('=')[1];
const tid = arg('tanker') ?? 'tq1';
const reset = process.argv.includes('--reset'), clean = process.argv.includes('--clean');

execSync('firebase projects:list', { stdio: 'ignore' }); // refreshes the CLI access token
const token = JSON.parse(readFileSync(`${homedir()}/.config/configstore/firebase-tools.json`)).tokens.access_token;
const call = (path, method, body) =>
  fetch(`${DB}/${path}`, { method, headers: { Authorization: `Bearer ${token}` }, body: body === undefined ? undefined : JSON.stringify(body) });

const T = await (await call(`tankers/${tid}.json`, 'GET')).json();
if (!T) throw new Error(`Tanker "${tid}" not found. Check the id on the admin page, or use --tanker=tq1.`);

const ids = ['inv1', 'inv2', 'signed', 'disp', 'enroute', 'loaded', 'assigned', 'sched', 'approved', 'placed'].map((k) => `drvdemo_${k}`);
const day = (() => { const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; })();

async function wipe() {
  for (const id of ids) {
    for (const p of ['orders', 'deliveries', 'photos']) await call(`${p}/${id}.json`, 'DELETE');
    const ev = await (await call(`events.json?orderBy="orderId"&equalTo="${id}"`, 'GET')).json();
    for (const e of Object.keys(ev ?? {})) await call(`events/${e}.json`, 'DELETE');
  }
  await call(`shiftLedger/${day}/${tid}.json`, 'DELETE');
  console.log('removed demo orders');
}
if (reset || clean) await wipe();
if (clean) process.exit(0);

const now = Date.now(), min = 60_000, hr = 60 * min;
const at = (h, m = 0, plusDays = 0) => { const d = new Date(); d.setDate(d.getDate() + plusDays); d.setHours(h, m, 0, 0); return d.getTime(); };
const code = T.code ?? tid, driverName = T.driverName ?? 'Driver', driverPhone = T.driverPhone ?? '';

// Same customers, sites and assets as tool/seed.mjs (safe to write again).
const asset = (kind, name, fuelType, capacityL, levelPct, siteId, siteName) => ({ kind, name, fuelType, capacityL, levelPct, siteId, siteName });
const sites = {
  demo_riffa: ['East Riffa, Bldg 210', 26.13, 50.565],
  demo_seef: ['Seef Tower, B2 plant room', 26.235, 50.535],
  demo_boat: ['Muharraq Marina, Pier 2', 26.262, 50.625],
  demo_hamala: ['Hamala Farms, pump house', 26.168, 50.468],
};
const companyNames = { demo_riffa: 'Riffa Clinic', demo_seef: 'Seef Tower FM', demo_boat: 'Muharraq Boat Club', demo_hamala: 'Hamala Farms' };

const line = (name, fuelType, requestedL) => ({ name, fuelType, requestedL, mode: 'top up to full' });
const statusFlow = ['placed', 'approved', 'assigned', 'loaded', 'en_route', 'dispensing', 'signed', 'invoiced'];

// o(): builds an order. `until` = last status reached; `startMin` = minutes ago it was placed.
let n = 20500;
const orders = {}, deliveries = {}, events = [];
function o(key, cid, lines, until, startMin, extra = {}, assigned = true) {
  const [siteName, lat, lng] = sites[cid];
  const codeNo = `FD-${++n}`;
  const total = Object.values(lines).reduce((a, l) => a + l.requestedL, 0);
  const upto = statusFlow.indexOf(until);
  const t0 = now - startMin * min;
  const times = {};
  statusFlow.slice(0, upto + 1).forEach((s, i) => { times[s] = t0 + i * 6 * min; });
  orders[`drvdemo_${key}`] = {
    code: codeNo, companyId: cid, companyName: companyNames[cid], siteName, siteLat: lat, siteLng: lng,
    mode: 'call', status: until, priority: 'normal', createdAt: t0, totalL: total, lines, times,
    ...(assigned && upto >= 2 ? { tankerId: tid, tankerCode: code, driverName, driverPhone } : {}),
    ...extra,
  };
  return { id: `drvdemo_${key}`, codeNo, times, siteName, lines, total };
}
// Real-looking signature strokes (normalised 0-1000, see widgets/signature_pad.dart).
const sig = '80,640 160,420 240,620 320,380 400,600 520,420;540,560 700,540 880,380';
// A finished delivery: meters, NFC tick, signature.
function delivered(r, receivedBy, signedAt, meterStart0) {
  const ls = {};
  let m = meterStart0;
  for (const [aid, l] of Object.entries(r.lines)) {
    ls[aid] = { name: l.name, requestedL: l.requestedL, meterStart: m, meterEnd: m + l.requestedL, nfcVerifiedAt: signedAt - 12 * min, nfcManual: false, photo: false };
    m += l.requestedL + 40;
  }
  deliveries[r.id] = { lines: ls, receivedBy, signature: sig, signedAt };
}

// 1-2: finished today, invoiced (driver "done" list).
const a = o('inv1', 'demo_riffa', { a1: line('Standby generator', 'diesel', 180) }, 'invoiced', 300);
orders[a.id].dispensedL = 180; orders[a.id].invoiceNo = `INV-${a.codeNo.slice(3)}`; orders[a.id].stopOrder = 1;
delivered(a, 'Mr. Hassan', a.times.signed, 10500);
const b = o('inv2', 'demo_seef', { a1: line('Generator G-A', 'diesel', 300), a2: line('Generator G-B', 'diesel', 300) }, 'invoiced', 230);
orders[b.id].dispensedL = 600; orders[b.id].invoiceNo = `INV-${b.codeNo.slice(3)}`; orders[b.id].stopOrder = 2;
delivered(b, 'Engineer Salman', b.times.signed, 10900);
// 3: signed, invoice on hold by the office.
const c = o('signed', 'demo_boat', { a1: line('Pearl', 'mumtaz95', 180), a2: line('Dana', 'mumtaz95', 180) }, 'signed', 150, { dispensedL: 360, invoiceHold: true, stopOrder: 3 });
delivered(c, 'Capt. Isa', c.times.signed, 5200);
// 4: dispensing now (NFC scanned, meter start entered, meter end still empty).
const d = o('disp', 'demo_hamala', { a1: line('Water pumps', 'diesel', 420) }, 'dispensing', 80, { stopOrder: 4 });
deliveries[d.id] = { lines: { a1: { name: 'Water pumps', requestedL: 420, meterStart: 12000, nfcVerifiedAt: now - 3 * min, nfcManual: false, photo: false } } };
// 5: on the way.
o('enroute', 'demo_riffa', { a1: line('Standby generator', 'diesel', 220) }, 'en_route', 55, { stopOrder: 5, priority: 'high' });
// 6: loaded, not started.
o('loaded', 'demo_seef', { a1: line('Generator G-A', 'diesel', 250) }, 'loaded', 40, { stopOrder: 6 });
// 7: assigned only.
o('assigned', 'demo_hamala', { a1: line('Water pumps', 'diesel', 300) }, 'assigned', 25, { stopOrder: 7 });
// 8: scheduled weekly for tomorrow morning.
o('sched', 'demo_boat', { a1: line('Pearl', 'mumtaz95', 180), a2: line('Dana', 'mumtaz95', 180), a3: line('Fairuz', 'mumtaz95', 180) }, 'assigned', 20,
  { mode: 'scheduled', scheduledAt: at(7, 0, 1), slot: '06–08', recurrence: 'weekly', stopOrder: 8 });
// 9-10: office-only statuses (no tanker yet).
o('approved', 'demo_riffa', { a1: line('Standby generator', 'diesel', 150) }, 'approved', 12, {}, false);
o('placed', 'demo_seef', { a1: line('Generator G-B', 'diesel', 200) }, 'placed', 5, { priority: 'critical' }, false);

// Audit events.
const ev = (time, actor, text, orderId) => events.push({ time, actor, text, orderId, tankerId: tid });
ev(at(6, 40), 'Driver', 'On duty', null);
ev(at(6, 55), 'Driver', 'Loaded at depot · diesel 7,000 L', null);
for (const r of [a, b, c]) {
  ev(r.times.assigned, 'Office', `Assigned to ${code} · driver ${driverName}`, r.id);
  ev(r.times.en_route, 'Driver', `On the way to ${r.siteName}`, r.id);
  ev(r.times.signed, 'Customer', `Signed · ${r.total} L received`, r.id);
}
ev(orders.drvdemo_disp.times.dispensing, 'Driver', 'NFC tag Water pumps verified · dispensing', 'drvdemo_disp');

const patch = {
  companies: Object.fromEntries(Object.entries(companyNames).map(([k, v], i) => [k, { name: v, kind: 'company', ownerUid: 'demo', phone: `+9731700000${i + 1}` }])),
  sites: Object.fromEntries(Object.entries(sites).map(([k, [name, lat, lng]]) => [k, { s1: { name, access: '24h', lat, lng } }])),
  assets: {
    demo_riffa: { a1: asset('generator', 'Standby generator', 'diesel', 400, 55, 's1', sites.demo_riffa[0]) },
    demo_seef: {
      a1: asset('generator', 'Generator G-A', 'diesel', 500, 40, 's1', sites.demo_seef[0]),
      a2: asset('generator', 'Generator G-B', 'diesel', 500, 40, 's1', sites.demo_seef[0]),
    },
    demo_boat: {
      a1: asset('boat', 'Pearl', 'mumtaz95', 300, 40, 's1', sites.demo_boat[0]),
      a2: asset('boat', 'Dana', 'mumtaz95', 300, 40, 's1', sites.demo_boat[0]),
      a3: asset('boat', 'Fairuz', 'mumtaz95', 300, 40, 's1', sites.demo_boat[0]),
    },
    demo_hamala: { a1: asset('machine', 'Water pumps', 'diesel', 600, 30, 's1', sites.demo_hamala[0]) },
  },
  orders, deliveries,
  // The tanker is on duty and loaded today, so the driver app opens straight on the route.
  [`tankers/${tid}/onDuty`]: true,
  [`tankers/${tid}/loadedDay`]: day,
  [`tankers/${tid}/loadedAt`]: at(6, 55),
  [`tankers/${tid}/state`]: 'on_site',
  [`shiftLedger/${day}/${tid}`]: { label: `${code} · ${driverName}`, loadedL: 7000, dispensedL: 1140, inTankL: null, stops: 8, stopsDone: 3 },
};
// Tanker stock: keep the real compartments, make sure there is diesel to dispense.
const comps = (T.compartments ?? [{ fuelType: 'diesel', capacityL: 9000 }]).map((x) => ({ ...x }));
const arr = Array.isArray(comps) ? comps : Object.values(comps);
arr.forEach((x) => { if (x.fuelType === 'diesel') { x.currentL = 5860; x.loadedL = 7000; } else { x.currentL = 1500; x.loadedL = 1800; } });
patch[`tankers/${tid}/compartments`] = arr;

const res = await call('.json', 'PATCH', patch);
if (!res.ok) throw new Error(`Database write failed: ${res.status} ${await res.text()}`);
for (const e of events) await call('events.json', 'POST', e);
console.log(`seeded ${Object.keys(orders).length} orders on ${code} (${tid}). Open the driver app and pull to refresh.`);
