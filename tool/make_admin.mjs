// Creates (or promotes) an admin: a phone + password account with role "office"
// plus admins/{uid} = true, which unlocks admin/index.html.
// Usage: node tool/make_admin.mjs   (uses the Firebase CLI login for the database write)
// Needs Authentication → Sign-in method → Email/Password enabled in the Firebase console.
import { execSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { createInterface } from 'node:readline';

const API_KEY = 'AIzaSyBL2uPlH-105CIdiE6t3yYXCXU7YIf55SU'; // web key, lib/firebase_options.dart
const DB = 'https://fuel-drop-bh-default-rtdb.europe-west1.firebasedatabase.app';
// Keep in sync with phoneEmail() in lib/data/session.dart.
const phoneEmail = (e164) => `${e164.replace(/\D/g, '')}@phone.fueldrop.app`;

function ask(question, { hidden = false } = {}) {
  const rl = createInterface({ input: process.stdin, output: process.stdout, terminal: true });
  if (hidden) rl._writeToOutput = (s) => rl.output.write(s.startsWith(question) ? s : s.includes('\n') ? '\n' : '');
  return new Promise((done) => rl.question(question, (a) => { rl.close(); done(a.trim()); }));
}

async function identity(method, body) {
  const r = await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:${method}?key=${API_KEY}`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
  });
  const j = await r.json();
  if (!r.ok) throw new Error(j.error?.message ?? r.statusText);
  return j;
}

const digits = (await ask('Admin mobile number (8 digits, +973): ')).replace(/\D/g, '');
if (digits.length !== 8) throw new Error('Expected an 8-digit Bahrain number');
const e164 = `+973${digits}`;
const name = (await ask('Name: ')) || 'Admin';
const password = await ask('Password (min 6 chars): ', { hidden: true });
if (password.length < 6) throw new Error('Password must be at least 6 characters');
if ((await ask('Repeat password: ', { hidden: true })) !== password) throw new Error('Passwords do not match');

let uid;
try {
  uid = (await identity('signUp', { email: phoneEmail(e164), password, returnSecureToken: true })).localId;
  console.log(`Created account ${e164}`);
} catch (e) {
  if (e.message === 'CONFIGURATION_NOT_FOUND' || e.message === 'OPERATION_NOT_ALLOWED') {
    throw new Error('Enable Authentication → Sign-in method → Email/Password in the Firebase console first.');
  }
  if (e.message !== 'EMAIL_EXISTS') throw e;
  // Already registered: promote it, provided the password matches.
  uid = (await identity('signInWithPassword', { email: phoneEmail(e164), password, returnSecureToken: true })).localId;
  console.log(`Account ${e164} already exists — promoting it to admin`);
}

// Touch the CLI so it refreshes its access token, then write with admin rights.
execSync('firebase projects:list', { stdio: 'ignore' });
const token = JSON.parse(readFileSync(`${homedir()}/.config/configstore/firebase-tools.json`)).tokens.access_token;
const res = await fetch(`${DB}/.json`, {
  method: 'PATCH',
  headers: { Authorization: `Bearer ${token}` },
  body: JSON.stringify({
    [`users/${uid}/role`]: 'office',
    [`users/${uid}/name`]: name,
    [`users/${uid}/phone`]: e164,
    [`users/${uid}/disabled`]: null,
    [`admins/${uid}`]: true,
  }),
});
if (!res.ok) throw new Error(`Database write failed: ${res.status} ${await res.text()}`);
console.log(`✓ ${name} (${e164}) is an admin. Sign in to the app or the admin page with this number and password.`);
process.exit(0);
