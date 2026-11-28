// Fills ONE customer account with orders in every status, schedules and past invoices, for screen recording.
// Usage: node tool/seed_customer_demo.mjs --phone=39000101        (QA Marine Co, password FdCust#101)
//        node tool/seed_customer_demo.mjs --phone=39000101 --reset  delete this demo data first, then seed again
//        node tool/seed_customer_demo.mjs --phone=39000101 --clean  delete this demo data only
// Options: --tanker=tq2  the tanker used for assigned / loaded / en route / dispensing orders.
//          Default tq2 (QA Driver Ali), so the tq1 driver route used for the driver recording stays unchanged.
// Needs the Firebase CLI login (same as tool/seed.mjs). Demo ids start with "custdemo_".
//
// What the customer sees:
//   Home:       active banners (en route, dispensing, assigned), assets, schedules count
//   Schedules:  one weekly order and one monthly order
//   History:    3 invoiced orders (past days) with signed receipts, 1 just signed today
//   Waiting:    placed and approved orders
import { execSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { homedir } from 'node:os';

const DB = 'https://fuel-drop-bh-default-rtdb.europe-west1.firebasedatabase.app';
const arg = (k) => process.argv.find((a) => a.startsWith(`--${k}=`))?.split('=')[1];
const digits = (arg('phone') ?? '39000101').replace(/\D/g, '').replace(/^973/, '');
const e164 = `+973${digits}`;
const tid = arg('tanker') ?? 'tq2';
const reset = process.argv.includes('--reset'), clean = process.argv.includes('--clean');

execSync('firebase projects:list', { stdio: 'ignore' }); // refreshes the CLI access token
const token = JSON.parse(readFileSync(`${homedir()}/.config/configstore/firebase-tools.json`)).tokens.access_token;
const call = (path, method, body) =>
  fetch(`${DB}/${path}`, { method, headers: { Authorization: `Bearer ${token}` }, body: body === undefined ? undefined : JSON.stringify(body) });
const get = async (path) => (await call(path, 'GET')).json();

const users = (await get(`users.json?orderBy="phone"&equalTo="${e164}"`)) ?? {};
const [uid, user] = Object.entries(users)[0] ?? [];
if (!user || user.role !== 'customer' || !user.companyId) {
  throw new Error(`No customer account with phone ${e164}. Create it in the app, or run tool/seed_qa.mjs for the QA customers.`);
}
const cid = user.companyId;
const companyName = user.name;

const keys = ['inv1', 'inv2', 'inv3', 'signed', 'disp', 'enroute', 'loaded', 'assigned', 'sched_w', 'sched_m', 'approved', 'placed'];
const ids = keys.map((k) => `custdemo_${k}`);
async function wipe() {
  for (const id of ids) {
    for (const p of ['orders', 'deliveries', 'photos']) await call(`${p}/${id}.json`, 'DELETE');
    const ev = await get(`events.json?orderBy="orderId"&equalTo="${id}"`);
    for (const e of Object.keys(ev ?? {})) await call(`events/${e}.json`, 'DELETE');
  }
  console.log('removed demo orders');
}
if (reset || clean) await wipe();
if (clean) process.exit(0);

const T = await get(`tankers/${tid}.json`);
if (!T) throw new Error(`Tanker "${tid}" not found. Use --tanker=<id> (see the admin page).`);

// Site and assets: use what the customer already has, otherwise create two.
let sites = (await get(`sites/${cid}.json`)) ?? {};
let assets = (await get(`assets/${cid}.json`)) ?? {};
const patch = {};
if (!Object.keys(sites).length) {
  sites = { s1: { name: 'Muharraq Marina, Pier 2', access: '06:00–20:00', lat: 26.262, lng: 50.625 } };
  patch[`sites/${cid}`] = sites;
}
if (!Object.keys(assets).length) {
  const [sid, s] = Object.entries(sites)[0];
  assets = {
    a1: { kind: 'generator', name: 'Main generator', fuelType: 'diesel', capacityL: 500, levelPct: 35, siteId: sid, siteName: s.name },
    a2: { kind: 'boat', name: 'Pearl', fuelType: 'mumtaz95', capacityL: 300, levelPct: 40, siteId: sid, siteName: s.name },
  };
  patch[`assets/${cid}`] = assets;
}
const assetList = Object.entries(assets).slice(0, 3);
const [sid0, site0] = Object.entries(sites)[0];
const lat = site0.lat ?? 26.2, lng = site0.lng ?? 50.55;

const now = Date.now(), min = 60_000, day = 24 * 60 * min;
const at = (h, m = 0, plusDays = 0) => { const d = new Date(); d.setDate(d.getDate() + plusDays); d.setHours(h, m, 0, 0); return d.getTime(); };
const topUp = (a) => Math.max(50, Math.round((a.capacityL * (100 - (a.levelPct ?? 50))) / 100 / 10) * 10);
const lines = (n) => Object.fromEntries(assetList.slice(0, n).map(([id, a]) => [id, { name: a.name, fuelType: a.fuelType, requestedL: topUp(a), mode: 'top up to full' }]));
const flow = ['placed', 'approved', 'assigned', 'loaded', 'en_route', 'dispensing', 'signed', 'invoiced'];

let n = 20600;
const orders = {}, deliveries = {}, events = [];
const sig = '70,620 150,400 240,640 330,380 420,620 520,400;540,560 700,540 900,360';
function make(key, until, ageMin, nLines, extra = {}, withTanker = true) {
  const id = `custdemo_${key}`;
  const code = `FD-${++n}`;
  const ls = lines(nLines);
  const total = Object.values(ls).reduce((a, l) => a + l.requestedL, 0);
  const t0 = now - ageMin * min;
  const upto = flow.indexOf(until);
  const times = {};
  flow.slice(0, upto + 1).forEach((s, i) => { times[s] = t0 + i * 7 * min; });
  orders[id] = {
    code, companyId: cid, companyName, siteName: site0.name, siteLat: lat, siteLng: lng, mode: 'call', status: until,
    priority: 'normal', createdAt: t0, totalL: total, lines: ls, times,
    ...(withTanker && upto >= 2 ? { tankerId: tid, tankerCode: T.code ?? tid, driverName: T.driverName ?? 'Driver', driverPhone: T.driverPhone ?? '' } : {}),
    ...extra,
  };
  if (upto >= 6) { // signed or invoiced: add the delivery record the receipt screen reads
    let m = 8000 + Math.round(Math.random() * 3000);
    const dl = {};
    for (const [aid, l] of Object.entries(ls)) {
      dl[aid] = { name: l.name, requestedL: l.requestedL, meterStart: m, meterEnd: m + l.requestedL, nfcVerifiedAt: times.signed - 10 * min, nfcManual: false, photo: false };
      m += l.requestedL + 30;
    }
    deliveries[id] = { lines: dl, receivedBy: user.name, signature: sig, signedAt: times.signed };
    orders[id].dispensedL = total;
  }
  if (until === 'invoiced') orders[id].invoiceNo = `INV-${code.slice(3)}`;
  events.push({ time: t0, actor: 'Customer', text: `Placed ${extra.mode === 'scheduled' ? 'scheduled' : 'call'} order · ${total} L`, orderId: id });
  if (upto >= 1) events.push({ time: times.approved, actor: 'Office', text: 'Approved', orderId: id });
  if (upto >= 2 && withTanker) events.push({ time: times.assigned, actor: 'Office', text: `Assigned to ${T.code ?? tid}`, orderId: id, tankerId: tid });
  if (upto >= 6) events.push({ time: times.signed, actor: 'Customer', text: `Signed · ${total} L received`, orderId: id, tankerId: tid });
  return id;
}

// History: invoiced on earlier days.
make('inv1', 'invoiced', 12 * 24 * 60, 2);
make('inv2', 'invoiced', 6 * 24 * 60, 1);
make('inv3', 'invoiced', 2 * 24 * 60 + 90, 2);
// Today.
make('signed', 'signed', 150, 1, { invoiceHold: false });
make('disp', 'dispensing', 75, Math.min(2, assetList.length));
make('enroute', 'en_route', 55, 1, { priority: 'high' });
make('loaded', 'loaded', 40, 1);
make('assigned', 'assigned', 25, 1);
// Schedules (future).
make('sched_w', 'assigned', 60, 1, { mode: 'scheduled', scheduledAt: at(7, 0, 1), slot: '06–08', recurrence: 'weekly' });
make('sched_m', 'approved', 50, Math.min(2, assetList.length), { mode: 'scheduled', scheduledAt: at(8, 0, 5), slot: '08–10', recurrence: 'monthly' }, false);
// Waiting for the office.
make('approved', 'approved', 15, 1, {}, false);
make('placed', 'placed', 4, 1, { priority: 'critical' }, false);

// The en-route tanker is shown on the customer's live map: put it near the site.
patch[`tankers/${tid}/lat`] = lat - 0.012;
patch[`tankers/${tid}/lng`] = lng + 0.014;
patch[`tankers/${tid}/seenAt`] = now;
patch[`tankers/${tid}/state`] = 'en_route';
patch.orders = orders;
patch.deliveries = deliveries;

const res = await call('.json', 'PATCH', patch);
if (!res.ok) throw new Error(`Database write failed: ${res.status} ${await res.text()}`);
for (const e of events) await call('events.json', 'POST', e);
console.log(`seeded ${Object.keys(orders).length} orders for ${companyName} (${e164}) using tanker ${T.code ?? tid}.`);
