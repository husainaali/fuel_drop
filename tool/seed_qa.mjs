// Creates the QA test accounts and baseline data used by TEST_SCENARIOS.md.
// Usage: node tool/seed_qa.mjs            create / refresh everything (safe to re-run)
//        node tool/seed_qa.mjs --reset    same, plus delete QA orders, events and today's QA ledger first
// Needs the Firebase CLI login (database writes) and Email/Password sign-in enabled (see tool/make_admin.mjs).
// All QA records use ids starting with "qa_" / "tq", and phones 3900 0xxx, so they are easy to find and delete.
import { execSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { homedir } from 'node:os';

const API_KEY = 'AIzaSyBL2uPlH-105CIdiE6t3yYXCXU7YIf55SU'; // web key, lib/firebase_options.dart
const DB = 'https://fuel-drop-bh-default-rtdb.europe-west1.firebasedatabase.app';
// Keep in sync with phoneEmail() in lib/data/session.dart.
const phoneEmail = (e164) => `${e164.replace(/\D/g, '')}@phone.fueldrop.app`;
const reset = process.argv.includes('--reset');

// phone (8 digits), name, role, password, extras
const accounts = [
  ['39000001', 'QA Admin', 'admin', 'FdAdmin#01', {}],
  ['39000002', 'QA Office Sara', 'office', 'FdOffice#02', {}],
  ['39000003', 'QA Office Khalid', 'office', 'FdOffice#03', {}],
  ['39000011', 'QA Driver Dana', 'driver', 'FdDriver#11', { tankerId: 'tq1' }],
  ['39000012', 'QA Driver Ali', 'driver', 'FdDriver#12', { tankerId: 'tq2' }],
  ['39000013', 'QA Driver Nawaf', 'driver', 'FdDriver#13', {}],
  ['39000014', 'QA Driver Temp', 'driver', 'FdDriver#14', {}],
  ['39000101', 'QA Marine Co', 'customer', 'FdCust#101', { companyId: 'qa_marine', kind: 'company', cr: 'CR 900101-1' }],
  ['39000102', 'QA Omar', 'customer', 'FdCust#102', { companyId: 'qa_omar', kind: 'individual' }],
  ['39000103', 'QA Farm Co', 'customer', 'FdCust#103', { companyId: 'qa_farm', kind: 'company', cr: 'CR 900103-1' }],
];

async function identity(method, body) {
  const r = await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:${method}?key=${API_KEY}`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
  });
  const j = await r.json();
  if (!r.ok) throw new Error(j.error?.message ?? r.statusText);
  return j;
}

async function uidFor(e164, password) {
  const body = { email: phoneEmail(e164), password, returnSecureToken: true };
  try {
    return (await identity('signUp', body)).localId;
  } catch (e) {
    if (e.message === 'OPERATION_NOT_ALLOWED' || e.message === 'CONFIGURATION_NOT_FOUND') {
      throw new Error('Enable Authentication → Sign-in method → Email/Password in the Firebase console first.');
    }
    if (e.message !== 'EMAIL_EXISTS') throw e;
    try {
      return (await identity('signInWithPassword', body)).localId;
    } catch {
      throw new Error(`${e164} already exists with a different password. Change it in the Firebase console or delete that account.`);
    }
  }
}

execSync('firebase projects:list', { stdio: 'ignore' }); // refreshes the CLI access token
const token = JSON.parse(readFileSync(`${homedir()}/.config/configstore/firebase-tools.json`)).tokens.access_token;
const call = (path, method, body) =>
  fetch(`${DB}/${path}`, { method, headers: { Authorization: `Bearer ${token}` }, body: body === undefined ? undefined : JSON.stringify(body) });

const now = Date.now();
const day = new Date().toISOString().slice(0, 10);
const comp = (fuelType, capacityL) => ({ fuelType, capacityL, currentL: 0, loadedL: 0 });
const tanker = (code, driverName, driverPhone, plate, comps, onDuty, currentL = {}) => ({
  code, driverName, driverPhone, plate, onDuty, state: 'idle', lat: 26.142, lng: 50.628, seenAt: now,
  compartments: comps.map(([f, c], i) => ({ ...comp(f, c), currentL: currentL[i] ?? 0 })),
});
const asset = (kind, name, fuelType, capacityL, levelPct, siteId, siteName) => ({ kind, name, fuelType, capacityL, levelPct, siteId, siteName });

const patch = {
  config: {
    prices: { jayyid91: 0.140, mumtaz95: 0.200, super98: 0.235, diesel: 0.180 },
    officePhone: '+97339000002',
  },
  tankers: {
    // QA-01: empty, off duty. Dana goes on duty and records loading in the driver scenarios.
    tq1: tanker('QA-01', 'QA Driver Dana', '+97339000011', '90001', [['diesel', 9000], ['mumtaz95', 4000]], false),
    // QA-02: on duty but nearly empty (150 L diesel), so big orders do not fit it.
    tq2: tanker('QA-02', 'QA Driver Ali', '+97339000012', '90002', [['diesel', 6000]], true, { 0: 150 }),
    // QA-03: no driver yet. Used to test assigning a tanker from the admin page.
    tq3: tanker('QA-03', '', '', '90003', [['diesel', 3000]], false),
  },
  companies: {
    qa_marine: { name: 'QA Marine Co', kind: 'company', cr: 'CR 900101-1', phone: '+97339000101' },
    qa_omar: { name: 'QA Omar', kind: 'individual', phone: '+97339000102' },
    qa_farm: { name: 'QA Farm Co', kind: 'company', cr: 'CR 900103-1', phone: '+97339000103' },
  },
  sites: {
    qa_marine: { s1: { name: 'QA Marina, Pier 2', access: '06:00–20:00', lat: 26.262, lng: 50.625 } },
    qa_farm: { s1: { name: 'QA Farm, pump house', access: '05:00–18:00', lat: 26.168, lng: 50.468 } },
  },
  assets: {
    qa_marine: {
      a1: asset('boat', 'Pearl', 'mumtaz95', 300, 40, 's1', 'QA Marina, Pier 2'),
      a2: asset('boat', 'Dana', 'mumtaz95', 300, 40, 's1', 'QA Marina, Pier 2'),
      a3: asset('generator', 'Dock generator', 'diesel', 500, 25, 's1', 'QA Marina, Pier 2'),
    },
    qa_farm: {
      a1: asset('machine', 'Water pumps', 'diesel', 600, 10, 's1', 'QA Farm, pump house'),
      a2: asset('generator', 'Farm generator', 'diesel', 500, 90, 's1', 'QA Farm, pump house'),
    },
  },
};

// Account creation + profiles.
const out = [];
for (const [digits, name, role, password, x] of accounts) {
  const e164 = `+973${digits}`;
  const uid = await uidFor(e164, password);
  patch[`users/${uid}`] = {
    role: role === 'admin' ? 'office' : role, name, phone: e164, disabled: null,
    tankerId: x.tankerId ?? null, companyId: x.companyId ?? null,
  };
  if (role === 'admin') patch[`admins/${uid}`] = true;
  if (x.companyId) patch.companies[x.companyId].ownerUid = uid;
  out.push([role, name, digits, password]);
}

if (reset) {
  for (const cid of ['qa_marine', 'qa_omar', 'qa_farm']) {
    const r = await call(`orders.json?orderBy="companyId"&equalTo="${cid}"`, 'GET');
    const ids = Object.keys((await r.json()) ?? {});
    for (const id of ids) {
      for (const p of ['orders', 'deliveries', 'photos']) await call(`${p}/${id}.json`, 'DELETE');
      const ev = await (await call(`events.json?orderBy="orderId"&equalTo="${id}"`, 'GET')).json();
      for (const e of Object.keys(ev ?? {})) await call(`events/${e}.json`, 'DELETE');
    }
    console.log(`reset ${cid}: removed ${ids.length} order(s)`);
  }
  for (const t of ['tq1', 'tq2', 'tq3']) {
    await call(`shiftLedger/${day}/${t}.json`, 'DELETE');
    const ev = await (await call(`events.json?orderBy="tankerId"&equalTo="${t}"`, 'GET')).json();
    for (const e of Object.keys(ev ?? {})) await call(`events/${e}.json`, 'DELETE');
  }
  // Remove customer-created extras (sites/assets) so the baseline is exact.
  for (const k of ['sites', 'assets']) for (const cid of ['qa_marine', 'qa_omar', 'qa_farm']) await call(`${k}/${cid}.json`, 'DELETE');
}

const res = await call('.json', 'PATCH', patch);
if (!res.ok) throw new Error(`Database write failed: ${res.status} ${await res.text()}`);
console.log(`✓ QA data ${reset ? 'reset' : 'seeded'}\n`);
for (const [role, name, d, pw] of out) console.log(`${role.padEnd(9)} ${name.padEnd(18)} ${d}  ${pw}`);
process.exit(0);
