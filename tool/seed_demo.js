// Creates or resets the public demo: two sign-in accounts (demo-staff and
// demo-admin), five more sample staff, and a little leave history.
//
// Run from the project folder, signed in to the Firebase CLI as a project
// owner (`firebase login`):
//
//   node tool/seed_demo.js
//
// It uses the Firebase CLI's own sign-in, so no service-account key is
// needed or stored. Safe to run again: it resets the demo profiles, balances
// and leave history, and keeps attendance (removing any day recorded twice). Daily attendance and waiting
// leave requests are filled in by the app itself (lib/services/demo_data.dart).
// Never touches real staff: everything it writes is under demo profiles.

const fs = require('fs');
const os = require('os');
const path = require('path');

const PROJECT = 'mams-3c84e';
const PASSWORD = 'MamsDemo2026';
const DB = `https://firestore.googleapis.com/v1/projects/${PROJECT}/databases/(default)/documents`;
const AUTH = `https://identitytoolkit.googleapis.com/v1/projects/${PROJECT}`;

// The Firebase CLI's public OAuth client (the same one `firebase login` uses).
const CLI_CLIENT_ID = '563584335869-fgrhgmd47bqnekij5i8b5pr03ho849e6.apps.googleusercontent.com';
const CLI_CLIENT_SECRET = 'j9iVZfS8kkCEFUPaAeJV0sAi';

const ACCOUNTS = [
  { loginId: 'demo-admin', email: 'demo.admin@example.com', role: 'admin', name: 'Demo Admin' },
  { loginId: 'demo-staff', email: 'demo.staff@example.com', role: 'staff', name: 'Aina Rahman',
    department: 'Software', position: 'Flutter Developer', joined: '2024-03-04' },
];

// Sample staff with no sign-in account; they exist only as profiles.
const SAMPLE_STAFF = [
  { uid: 'demo-staff-daniel', name: 'Daniel Lim', staffId: 'D-1002', department: 'Design', position: 'UI Designer', joined: '2023-08-14' },
  { uid: 'demo-staff-nurul', name: 'Nurul Huda', staffId: 'D-1003', department: 'Human Resources', position: 'HR Executive', joined: '2022-01-10' },
  { uid: 'demo-staff-jason', name: 'Jason Ting', staffId: 'D-1004', department: 'Software', position: 'Backend Developer', joined: '2024-06-03' },
  { uid: 'demo-staff-siti', name: 'Siti Aminah', staffId: 'D-1005', department: 'Finance', position: 'Accountant', joined: '2021-11-01' },
  { uid: 'demo-staff-kelvin', name: 'Kelvin Wong', staffId: 'D-1006', department: 'Support', position: 'IT Support', joined: '2025-02-17' },
];

async function accessToken() {
  const file = path.join(os.homedir(), '.config', 'configstore', 'firebase-tools.json');
  if (!fs.existsSync(file)) throw new Error('Run `firebase login` first.');
  const refresh = JSON.parse(fs.readFileSync(file, 'utf8')).tokens?.refresh_token;
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'refresh_token', refresh_token: refresh,
      client_id: CLI_CLIENT_ID, client_secret: CLI_CLIENT_SECRET,
    }),
  });
  const json = await res.json();
  if (!json.access_token) throw new Error('Could not use the Firebase CLI sign-in: ' + JSON.stringify(json));
  return json.access_token;
}

let TOKEN;
async function api(method, url, body) {
  const res = await fetch(url, {
    method,
    headers: { authorization: `Bearer ${TOKEN}`, 'content-type': 'application/json', 'x-goog-user-project': PROJECT },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  if (!res.ok) throw new Error(`${method} ${url} -> ${res.status} ${text.slice(0, 300)}`);
  return text ? JSON.parse(text) : {};
}

// Plain JS values -> Firestore REST values.
function value(v) {
  if (v === null || v === undefined) return { nullValue: null };
  if (typeof v === 'boolean') return { booleanValue: v };
  if (typeof v === 'number') return Number.isInteger(v) ? { integerValue: String(v) } : { doubleValue: v };
  if (v instanceof Date) return { timestampValue: v.toISOString() };
  if (Array.isArray(v)) return { arrayValue: { values: v.map(value) } };
  if (typeof v === 'object') return { mapValue: { fields: fields(v) } };
  return { stringValue: String(v) };
}
function fields(obj) {
  return Object.fromEntries(Object.entries(obj).map(([k, v]) => [k, value(v)]));
}
const setDoc = (docPath, data) => api('PATCH', `${DB}/${docPath}`, { fields: fields(data) });

// Creates the sign-in account, or resets its password if it exists.
async function ensureAuthUser(email, password, displayName) {
  const found = await api('POST', `${AUTH}/accounts:lookup`, { email: [email] });
  if (found.users?.length) {
    const uid = found.users[0].localId;
    await api('POST', `${AUTH}/accounts:update`, { localId: uid, password, displayName, disableUser: false });
    return uid;
  }
  const created = await api('POST', `${AUTH}/accounts`, { email, password, displayName, emailVerified: true });
  return created.localId;
}

async function deleteLeaveHistory(uid) {
  const list = await api('GET', `${DB}/users/${uid}/leaveRequests?pageSize=300`).catch(() => ({}));
  for (const doc of list.documents ?? []) {
    const attachments = await api('GET', `https://firestore.googleapis.com/v1/${doc.name}/attachments`).catch(() => ({}));
    for (const a of attachments.documents ?? []) await api('DELETE', `https://firestore.googleapis.com/v1/${a.name}`);
    await api('DELETE', `https://firestore.googleapis.com/v1/${doc.name}`);
  }
}

// Removes repeated attendance for the same Malaysian day (from visitors
// filling in the demo at the same moment, or from another time zone), keeping
// the most complete record, dated at Malaysian midnight like the app writes.
async function removeDuplicateAttendance(uid) {
  const list = await api('GET', `${DB}/users/${uid}/attendance?pageSize=300`).catch(() => ({}));
  const MY = 8 * 3600 * 1000;
  const byDay = new Map();
  for (const doc of list.documents ?? []) {
    const ts = doc.fields?.date?.timestampValue;
    if (!ts) continue;
    const day = new Date(Date.parse(ts) + MY).toISOString().slice(0, 10);
    if (!byDay.has(day)) byDay.set(day, []);
    byDay.get(day).push(doc);
  }
  let removed = 0;
  for (const [day, docs] of byDay) {
    const midnight = new Date(Date.parse(`${day}T00:00:00Z`) - MY).toISOString().replace('.000Z', 'Z');
    const score = (d) => (d.fields?.checkOutTime?.stringValue ? 2 : 0) + (d.name.includes('/demo-') ? 1 : 0);
    docs.sort((a, b) => score(b) - score(a));
    for (const extra of docs.slice(1)) {
      await api('DELETE', `https://firestore.googleapis.com/v1/${extra.name}`);
      removed++;
    }
    const keep = docs[0];
    if (Date.parse(keep.fields.date.timestampValue) !== Date.parse(midnight)) {
      await api('PATCH', `https://firestore.googleapis.com/v1/${keep.name}?updateMask.fieldPaths=date`,
        { fields: { date: { timestampValue: midnight } } });
      removed++;
    }
  }
  return removed;
}

// Local time without a zone, the way the app writes dates ("2026-12-08T00:00:00.000").
const pad = (n, w = 2) => String(n).padStart(w, '0');
const iso = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T`
  + `${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}.${pad(d.getMilliseconds(), 3)}`;
const daysFromNow = (n) => { const d = new Date(); d.setHours(0, 0, 0, 0); d.setDate(d.getDate() + n); return d; };

function staffProfile(s, email) {
  return {
    name: s.name, displayName: s.name, staffId: s.staffId, email,
    department: s.department, position: s.position, role: 'staff', status: 'Active',
    createdAt: s.joined + 'T09:00:00.000', joinDate: s.joined + 'T09:00:00.000',
    leaveBalances: { Annual: 8, Compassionate: 3 }, demo: true,
  };
}

async function leave(uid, staffName, id, { type, start, end, reason, status, applied }) {
  await setDoc(`users/${uid}/leaveRequests/${id}`, {
    staffId: uid, staffName, leaveType: type, startDate: iso(start), endDate: iso(end), reason,
    status, isRead: true, appliedDate: iso(applied), createdAt: iso(applied),
    updatedAt: status === 'Pending' ? null : iso(new Date(applied.getTime() + 3600e3 * 20)),
    approvedDate: status === 'Approved' ? iso(new Date(applied.getTime() + 3600e3 * 20)) : null,
    adminComment: null, attachmentId: null, attachmentName: null, demo: true,
  });
}

(async () => {
  TOKEN = await accessToken();

  for (const a of ACCOUNTS) {
    const uid = await ensureAuthUser(a.email, PASSWORD, a.name);
    const profile = a.role === 'admin'
      ? { name: a.name, displayName: a.name, adminId: a.loginId, email: a.email, role: 'admin', status: 'Active', demo: true }
      : staffProfile({ ...a, staffId: a.loginId }, a.email);
    await setDoc(`users/${uid}`, profile);
    await setDoc(`loginIds/${a.loginId}`, { email: a.email, uid, role: a.role, demo: true });
    a.uid = uid;
    console.log(`account   ${a.loginId.padEnd(12)} ${a.email}  (uid ${uid})`);
  }

  for (const s of SAMPLE_STAFF) {
    const email = `${s.uid.replace('demo-staff-', '')}.demo@example.com`;
    await setDoc(`users/${s.uid}`, staffProfile(s, email));
    console.log(`profile   ${s.staffId.padEnd(12)} ${s.name}`);
  }

  // Leave history: reset, then add a few decided requests. The app keeps
  // two requests waiting for the demo admin.
  const aina = ACCOUNTS.find((a) => a.loginId === 'demo-staff');
  for (const uid of [aina.uid, ...SAMPLE_STAFF.map((s) => s.uid)]) await deleteLeaveHistory(uid);

  await leave(aina.uid, aina.name, 'demo-aina-1', {
    type: 'Annual Leave', start: daysFromNow(-24), end: daysFromNow(-23),
    reason: 'Gawai Dayak at my family\'s longhouse.', status: 'Approved', applied: daysFromNow(-35),
  });
  await leave(aina.uid, aina.name, 'demo-aina-2', {
    type: 'Annual Leave', start: daysFromNow(-6), end: daysFromNow(-6),
    reason: 'Dentist appointment.', status: 'Rejected', applied: daysFromNow(-9),
  });
  await leave('demo-staff-siti', 'Siti Aminah', 'demo-siti-1', {
    type: 'Annual Leave', start: daysFromNow(-1), end: daysFromNow(2),
    reason: 'Holiday in Kuching with family.', status: 'Approved', applied: daysFromNow(-12),
  });
  await leave('demo-staff-daniel', 'Daniel Lim', 'demo-daniel-1', {
    type: 'Compassionate Leave', start: daysFromNow(-15), end: daysFromNow(-15),
    reason: 'Funeral of my grandfather.', status: 'Approved', applied: daysFromNow(-16),
  });
  console.log('leave     history reset');

  let removed = 0;
  for (const uid of [aina.uid, ...SAMPLE_STAFF.map((s) => s.uid)]) removed += await removeDuplicateAttendance(uid);
  console.log(`attendance ${removed} repeated or misdated day(s) fixed`);
  // The demo office's own settings (the real office's are never touched):
  // usual hours and a few fixed-date public holidays, so the calendars show
  // one. The demo admin can change them in Settings.
  const year = new Date().getFullYear();
  const hours = { start: 510, end: 1050 };
  await setDoc('settings/demo', {
    name: 'Main office',
    lat: 1.465184,
    lng: 110.4279995,
    radius: 150,
    hours: { 1: hours, 2: hours, 3: hours, 4: hours, 5: hours, 6: { start: 510, end: 750 }, 7: null },
    holidays: [
      [`${year}-05-01`, 'Labour Day'],
      [`${year}-08-31`, 'National Day'],
      [`${year}-09-16`, 'Malaysia Day'],
      [`${year}-12-25`, 'Christmas Day'],
      [`${year + 1}-01-01`, "New Year's Day"],
    ].map(([date, name]) => ({ date, name })),
    updatedAt: new Date(),
    updatedBy: 'Demo setup',
  });
  console.log('settings  demo office hours and holidays reset');

  console.log(`\nDone. Demo password for both accounts: ${PASSWORD}`);
})().catch((e) => { console.error(e.message || e); process.exit(1); });
