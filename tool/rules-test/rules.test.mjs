// Tests for firestore.rules, run against the local Firestore emulator. Nothing
// here touches the real database.
//
//   npm --prefix tool/rules-test install   (once)
//   npm --prefix tool/rules-test test

import { after, before, beforeEach, describe, test } from 'node:test';
import { readFileSync } from 'node:fs';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  deleteDoc,
  deleteField,
  doc,
  getDoc,
  serverTimestamp,
  setDoc,
  updateDoc,
} from 'firebase/firestore';

const HOUR = 3600 * 1000;

// Midnight starting today's Malaysian day, as the app stores it, and the ID
// the app gives that day's record.
function malaysiaMidnight(daysAgo = 0) {
  const my = new Date(Date.now() + 8 * HOUR);
  return new Date(Date.UTC(my.getUTCFullYear(), my.getUTCMonth(), my.getUTCDate() - daysAgo) - 8 * HOUR);
}
function idFor(midnight) {
  return new Date(midnight.getTime() + 8 * HOUR).toISOString().slice(0, 10);
}

const today = malaysiaMidnight();
const yesterday = malaysiaMidnight(1);
const todayId = idFor(today);
const yesterdayId = idFor(yesterday);

// A check-in as the app writes it.
function checkIn(overrides = {}) {
  return {
    date: Timestamp.fromDate(today),
    checkInTime: '08:12 AM',
    checkOutTime: null,
    status: 'Present',
    faceImagePath: 'web',
    locationCoords: '1.465184,110.427999',
    locationAddress: 'Main office',
    checkInAt: serverTimestamp(),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

// A check-out as the app writes it.
function checkOut(overrides = {}) {
  return {
    checkOutTime: '05:31 PM',
    checkOutAt: serverTimestamp(),
    faceImagePath: 'web',
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-mams',
    firestore: { rules: readFileSync('firestore.rules', 'utf8') },
  });
});

after(async () => {
  await env?.cleanup();
});

// Profiles: a staff member, an admin, the demo staff and demo admin.
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/staff'), { role: 'staff', name: 'Aina', department: 'IT', staffId: '1001' });
    await setDoc(doc(db, 'users/admin'), { role: 'admin', name: 'Boss' });
    await setDoc(doc(db, 'users/demoStaff'), { role: 'staff', name: 'Demo', demo: true });
    await setDoc(doc(db, 'users/demoAdmin'), { role: 'admin', name: 'Demo admin', demo: true });
  });
});

const as = (uid) => env.authenticatedContext(uid).firestore();
const record = (db, uid, id) => doc(db, `users/${uid}/attendance/${id}`);

async function seed(path, data) {
  await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), path), data));
}

describe('staff check-in', () => {
  test('today, stamped by the server, is saved', async () => {
    await assertSucceeds(setDoc(record(as('staff'), 'staff', todayId), checkIn()));
  });

  test("with the phone's own time is refused", async () => {
    const db = as('staff');
    await assertFails(setDoc(record(db, 'staff', todayId), checkIn({ checkInAt: Timestamp.now() })));
    await assertFails(setDoc(record(db, 'staff', todayId), checkIn({ createdAt: Timestamp.now() })));
  });

  test('for a past day is refused', async () => {
    const data = checkIn({ date: Timestamp.fromDate(yesterday) });
    await assertFails(setDoc(record(as('staff'), 'staff', yesterdayId), data));
  });

  test('for tomorrow is refused', async () => {
    const tomorrow = malaysiaMidnight(-1);
    const data = checkIn({ date: Timestamp.fromDate(tomorrow) });
    await assertFails(setDoc(record(as('staff'), 'staff', idFor(tomorrow)), data));
  });

  test("under another ID than the day's is refused", async () => {
    await assertFails(setDoc(record(as('staff'), 'staff', 'random-id'), checkIn()));
  });

  test('twice on one day is refused', async () => {
    const db = as('staff');
    await assertSucceeds(setDoc(record(db, 'staff', todayId), checkIn()));
    await assertFails(setDoc(record(db, 'staff', todayId), checkIn()));
  });

  test('with a check-out already filled in is refused', async () => {
    await assertFails(setDoc(record(as('staff'), 'staff', todayId), checkIn({ checkOutTime: '05:30 PM' })));
  });

  test('posing as an admin entry is refused', async () => {
    const data = checkIn({ manual: true, markedBy: 'admin' });
    await assertFails(setDoc(record(as('staff'), 'staff', todayId), data));
  });

  test('marked as demo is refused', async () => {
    await assertFails(setDoc(record(as('staff'), 'staff', todayId), checkIn({ demo: true })));
  });

  test('without a face scan is saved, tagged', async () => {
    const data = checkIn({ faceImagePath: 'not-checked', faceSkipped: true });
    await assertSucceeds(setDoc(record(as('staff'), 'staff', todayId), data));
  });

  test("into someone else's records is refused", async () => {
    await assertFails(setDoc(record(as('staff'), 'admin', todayId), checkIn()));
  });

  test('without a profile (deleted or never created) is refused', async () => {
    await assertFails(setDoc(record(as('stranger'), 'stranger', todayId), checkIn()));
  });
});

describe('staff check-out', () => {
  beforeEach(async () => {
    await seed(`users/staff/attendance/${todayId}`, {
      date: Timestamp.fromDate(today),
      checkInTime: '09:12 AM',
      checkOutTime: null,
      status: 'Late',
      faceImagePath: 'web',
      checkInAt: Timestamp.fromDate(new Date(today.getTime() + 9.2 * HOUR)),
    });
  });

  test('stamped by the server is saved', async () => {
    await assertSucceeds(updateDoc(record(as('staff'), 'staff', todayId), checkOut()));
  });

  test("with the phone's own time is refused", async () => {
    await assertFails(updateDoc(record(as('staff'), 'staff', todayId), checkOut({ checkOutAt: Timestamp.now() })));
  });

  test('a second time is refused', async () => {
    const db = as('staff');
    await assertSucceeds(updateDoc(record(db, 'staff', todayId), checkOut()));
    await assertFails(updateDoc(record(db, 'staff', todayId), checkOut()));
  });

  test('changing the check-in, status or date is refused', async () => {
    const ref = record(as('staff'), 'staff', todayId);
    await assertFails(updateDoc(ref, checkOut({ checkInTime: '08:00 AM' })));
    await assertFails(updateDoc(ref, checkOut({ checkInAt: serverTimestamp() })));
    await assertFails(updateDoc(ref, checkOut({ status: 'Present' })));
    await assertFails(updateDoc(ref, checkOut({ date: Timestamp.fromDate(yesterday) })));
    await assertFails(updateDoc(ref, checkOut({ manual: true })));
  });

  test('without a face scan is saved, and the tag stays', async () => {
    const ref = record(as('staff'), 'staff', todayId);
    await assertSucceeds(updateDoc(ref, checkOut({ faceImagePath: 'not-checked', faceSkipped: true })));
    await seed(`users/staff/attendance/${todayId}`, {
      date: Timestamp.fromDate(today),
      checkInTime: '08:12 AM',
      status: 'Present',
      faceSkipped: true,
    });
    await assertFails(updateDoc(ref, checkOut({ faceSkipped: false })));
    await assertFails(updateDoc(ref, checkOut({ faceSkipped: deleteField() })));
  });
});

describe('past days', () => {
  beforeEach(async () => {
    await seed(`users/staff/attendance/${yesterdayId}`, {
      date: Timestamp.fromDate(yesterday),
      checkInTime: '09:40 AM',
      checkOutTime: null,
      status: 'Late',
    });
  });

  test("staff can't check out of yesterday or change it", async () => {
    const ref = record(as('staff'), 'staff', yesterdayId);
    await assertFails(updateDoc(ref, checkOut()));
    await assertFails(updateDoc(ref, { status: 'Present' }));
  });

  test("staff can't delete a record", async () => {
    await assertFails(deleteDoc(record(as('staff'), 'staff', yesterdayId)));
  });

  test('an admin can correct and delete one', async () => {
    const ref = record(as('admin'), 'staff', yesterdayId);
    await assertSucceeds(updateDoc(ref, { status: 'Present', manual: true, markedBy: 'admin' }));
    await assertSucceeds(deleteDoc(ref));
  });

  test('an admin can enter a missed day by hand', async () => {
    const twoDaysAgo = malaysiaMidnight(2);
    await assertSucceeds(
      setDoc(record(as('admin'), 'staff', 'any-id'), {
        date: Timestamp.fromDate(twoDaysAgo),
        checkInTime: '08:30 AM',
        status: 'Present',
        manual: true,
        markedBy: 'admin',
      }),
    );
  });
});

describe('profiles', () => {
  test("staff can't change their own name, department or role", async () => {
    const ref = doc(as('staff'), 'users/staff');
    await assertFails(updateDoc(ref, { name: 'Someone else' }));
    await assertFails(updateDoc(ref, { department: 'Finance' }));
    await assertFails(updateDoc(ref, { role: 'admin' }));
  });

  test('an admin can', async () => {
    await assertSucceeds(updateDoc(doc(as('admin'), 'users/staff'), { name: 'Aina B.', department: 'HR' }));
  });
});

describe('public demo', () => {
  test('demo staff can fill in past demo days', async () => {
    const data = { ...checkIn({ date: Timestamp.fromDate(yesterday) }), demo: true };
    await assertSucceeds(setDoc(record(as('demoStaff'), 'demoStaff', `demo-${yesterdayId}`), data));
  });

  test("demo staff can't write a record that isn't marked demo", async () => {
    await assertFails(setDoc(record(as('demoStaff'), 'demoStaff', todayId), checkIn()));
  });

  test("the demo admin can't touch real staff", async () => {
    await assertFails(setDoc(record(as('demoAdmin'), 'staff', todayId), { ...checkIn(), demo: true }));
    await assertFails(updateDoc(doc(as('demoAdmin'), 'users/staff'), { name: 'x' }));
  });
});

describe('office settings', () => {
  const settings = (overrides = {}) => ({
    name: 'Main office',
    lat: 1.4652,
    lng: 110.428,
    radius: 150,
    hours: { 1: { start: 510, end: 1050 }, 7: null },
    holidays: [{ date: '2026-12-25', name: 'Christmas Day' }],
    updatedAt: serverTimestamp(),
    updatedBy: 'admin',
    ...overrides,
  });

  test('everyone signed in can read them', async () => {
    await seed('settings/office', { name: 'Main office' });
    await assertSucceeds(getDoc(doc(as('staff'), 'settings/office')));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'settings/office')));
  });

  test('only an admin changes the office', async () => {
    await assertSucceeds(setDoc(doc(as('admin'), 'settings/office'), settings()));
    await assertFails(setDoc(doc(as('staff'), 'settings/office'), settings()));
    await assertFails(setDoc(doc(as('demoAdmin'), 'settings/office'), settings()));
  });

  test("the demo admin changes only the demo's copy", async () => {
    await assertSucceeds(setDoc(doc(as('demoAdmin'), 'settings/demo'), settings()));
    await assertFails(setDoc(doc(as('demoStaff'), 'settings/demo'), settings()));
  });

  test('nonsense is refused', async () => {
    const ref = doc(as('admin'), 'settings/office');
    await assertFails(setDoc(ref, settings({ radius: 5 })));
    await assertFails(setDoc(ref, settings({ radius: 100000 })));
    await assertFails(setDoc(ref, settings({ lat: 200 })));
    await assertFails(setDoc(ref, settings({ name: '' })));
    await assertFails(setDoc(ref, settings({ hours: { 8: null } })));
    await assertFails(setDoc(ref, settings({ extra: true })));
    await assertFails(setDoc(ref, settings({ updatedAt: Timestamp.now() })));
  });
});
