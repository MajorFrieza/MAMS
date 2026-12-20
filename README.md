# MAMS: Mutiara Attendance Management System

[![Deploy web demo](https://github.com/MajorFrieza/MAMS/actions/workflows/deploy-web.yml/badge.svg)](https://github.com/MajorFrieza/MAMS/actions/workflows/deploy-web.yml)

**Live demo:** <https://majorfrieza.github.io/MAMS/>. On the sign-in screen, tap **Demo staff** or **Demo admin** to explore with sample staff and records. No sign-up is needed.

![A tour of the app: signing in, the staff Clock in screen, the attendance calendar, leave, profile, the admin overview, the monthly report, leave approvals, a staff member's calendar, marking attendance by hand, office settings, dark mode, and Bahasa Melayu](docs/demo.gif)

Staff check in and out on their phone with a face scan, and only within range of the office. Check-ins after the start time are marked Late automatically. Staff apply for leave with an optional medical certificate. Admins see the day's attendance live, approve leave, correct attendance by hand, and manage staff accounts.

The app is built with Flutter and runs on Android and in the browser from one codebase. Accounts and data use Firebase Authentication and Cloud Firestore.

## Features

### For staff

- Sign in with a Staff ID and password. The role comes from the profile an admin created, never from the sign-in screen.
- Check in and out with a face scan. The camera opens in a popup and confirms by itself once it sees a face.
- Never stuck: if the phone's camera or face scan doesn't work, the popup says what to do in plain words. If trying again still fails, staff can check in without the scan; the admin sees it marked "face not checked".
- Check-in only works within 150 m of the office, using the phone's GPS. The check allows for the phone's reported GPS accuracy, up to 50 m. On Android, a fake-location app is refused.
- Check-ins after 8:30 AM (Malaysian time) are marked Late, going by the server's clock, so changing the phone's time changes nothing. Hours are Monday to Friday 8:30 AM – 5:30 PM, Saturday 8:30 AM – 12:30 PM, and closed on Sunday.
- See this month's days present and late check-ins, the last week's notifications, and recent attendance.
- A month calendar of their attendance: each day coloured on time, late, on leave or absent, with the month's totals, hours worked, and the times of any day they tap.
- Apply for Annual or Compassionate leave, with an optional PDF or photo such as a medical certificate. Photos are shrunk on the phone before upload.
- Follow each request from Pending to Approved or Rejected, with balances that show days left and days used this year.
- Get notified in the app when a request is decided or a check-in was late.
- View the staff profile, the office's working hours and the next public holidays.

### For admins

- Watch today's attendance live: who is present, late, on leave or absent, with a chart for the week.
- Download a monthly report as a PDF or a spreadsheet (CSV, opens in Excel or Google Sheets): days on time, late, on leave and absent, attendance rate and hours worked per staff member, then every day's check-in and check-out.
- Open any staff member's attendance calendar from the Staff list, and correct any day from it.
- Run the office from Settings: its name, its location (typed in, or taken from where the admin is standing), the check-in range, opening hours for each day, and public holidays. Holidays show on every calendar and never count as absences. In the demo, Settings changes only the demo office.
- Approve or reject leave. Approving takes the days off the staff member's balance in the same step, and only if the request is still pending and the balance covers it.
- Open any attachment, including PDFs, in the app.
- See which check-ins had no face scan ("face not checked" in Today's check-ins).
- Mark or correct a staff member's attendance by hand (for a broken phone or camera), for today or up to 90 days back. Records entered by hand are flagged with who marked them.
- Add staff accounts, edit names, departments and leave balances, send password reset emails, and remove staff with all their records.

### Across the app

- One layout for phones, tablets and desktop browsers: a floating tab bar on phones, and a sidebar with two-column pages on wider screens.
- Check-in also works in the browser, including on iPhone with the site added to the Home Screen. It uses the browser's camera and location, with the same face scan and office range check as the Android app.
- A public demo with its own sample staff, kept apart from real staff by the database rules.
- English and Bahasa Melayu, including dates, the date picker and the monthly report. It follows the phone's language until someone picks one (on the sign-in page, in the header, or in the ⋮ menu on a phone), and remembers the choice on that device.
- Light and dark mode. It follows the phone's setting until someone picks one (the sun or moon button, or the ⋮ menu on a phone), and remembers the choice on that device.

## Screenshots

Taken from the live demo, using the demo accounts.

**Sign in.** One card in the centre of the screen, with one-tap demo accounts.

![Sign in card centred on a dark background with a faint MAMS logo, a Try the demo box and a Bahasa Melayu button](docs/screenshots/login.png)

**Clock in.** The live clock, today's hours and check-in status, with this month's numbers and recent attendance.

![Staff Clock in page with a live clock, a Done for today card with the check-in and check-out times, monthly stats, notifications and recent attendance](docs/screenshots/staff-clock.png)

**Leave.** Balances, a new application, and the status of past requests.

![Staff leave page with Annual and Compassionate balances, an application form and a list of requests](docs/screenshots/staff-leave.png)

**Profile.** The staff card and the office's working hours.

![Staff profile card beside the working hours for each day](docs/screenshots/staff-profile.png)

**Attendance overview.** Today's numbers, the week's chart, the live list of check-ins, and the monthly report button.

![Admin overview with staff, present, late and on-leave counts, a weekly bar chart and today's check-ins](docs/screenshots/admin-overview.png)

**Leave approvals.** Each request with its dates, reason and what the balance will be after approval.

![Admin leave approvals with two pending requests and Approve and Reject buttons](docs/screenshots/admin-approvals.png)

**Monthly report.** Pick a month and download it as a PDF or a spreadsheet.

![Monthly report dialog with a month picker and Download PDF and Download spreadsheet buttons](docs/screenshots/monthly-report.png)

**Attendance calendar.** Each staff member's month at a glance, with the chosen day's times and an Edit this day button.

![Staff attendance calendar for December with on-time, late and leave days coloured, the month's totals and the details of one day](docs/screenshots/staff-calendar.png)

**Mark attendance.** Tap anyone in Today's check-ins to record or correct their day by hand.

![Mark attendance dialog with date, check-in and check-out times, status and a note](docs/screenshots/mark-attendance.png)

**Settings.** The office's name, location and check-in range, opening hours for each day, and public holidays.

![Admin settings with the office name, location and check-in range, office hours for each day, and a list of public holidays](docs/screenshots/admin-settings.png)

**Staff accounts.** Every account with its ID, department, email and leave balances.

![Admin staff list with names, IDs, departments, emails and balances](docs/screenshots/admin-staff.png)

**Dark mode.** The same screens on a warm dark palette; the gold and the status colours stay recognisable.

![Admin overview in dark mode with dark cards, gold bars in the weekly chart and green Present tags](docs/screenshots/dark-mode.png)

**Bahasa Melayu.** The admin overview after switching language.

![Admin overview in Bahasa Melayu, with Hadir and Lewat tags and Malay day names](docs/screenshots/malay.png)

**On a phone.** Clock in, leave and profile for staff; overview and approvals for admins.

![Five phone screenshots: Clock in, leave, profile, admin overview and leave approvals](docs/screenshots/phones.png)

## Try the demo

| Role  | Staff or Admin ID | Password       |
| ----- | ----------------- | -------------- |
| Staff | `demo-staff`      | `MamsDemo2026` |
| Admin | `demo-admin`      | `MamsDemo2026` |

To see the leave flow from both sides, open the demo in two browser windows (one normal, one private or incognito):

1. Sign in as the demo staff member and apply for leave.
2. Sign in as the demo admin in the other window and approve or reject it in **Approvals**.
3. Back in the staff window, see the decision in the bell's notifications and the new balance.

The demo accounts are shared, so other visitors may see your test requests. The demo admin only sees the six demo staff and can't add, reset or remove accounts. The demo skips the office location check, so you can try the face scan from anywhere: allow the camera when the browser asks.

## Technology stack

- **App:** Flutter 3.35 and Dart, for Android and the web
- **Accounts:** Firebase Authentication (email and password, signed in with a Staff ID)
- **Data:** Cloud Firestore, with live listeners for attendance, leave and staff
- **Face check-in:** camera, with Google ML Kit face detection in the Android app and Google MediaPipe in the browser
- **Location:** geolocator and geocoding
- **Attachments:** file_picker, image (resizing) and printing (PDF viewer)
- **Design:** Material 3 with Space Grotesk and Manrope, bundled with the app, and Lucide icons
- **Hosting and CI:** GitHub Actions analyzes, tests and deploys the web version to GitHub Pages

## Local setup

### Requirements

- The Flutter SDK (3.35 or later)
- An Android device or emulator, or Chrome for the web version
- Node.js and the Firebase CLI, only to deploy rules or reset the demo

### Run the app

Open a terminal in the project folder:

```powershell
flutter pub get
flutter run              # on a connected Android device or emulator
flutter run -d chrome    # in the browser
```

The app connects to the Firebase project `mams-3c84e`, so it uses the same accounts and data on every platform and needs an internet connection. Never commit service-account keys or other private credentials.

### Test

```powershell
flutter analyze
flutter test
```

The database rules have their own tests (`tool/rules-test/rules.test.mjs`), which run against the Firestore emulator on your computer and never touch real data. They need Java 25 or newer and the Firebase CLI:

```powershell
npm --prefix tool/rules-test install   # once
npm --prefix tool/rules-test test
```

On Windows the emulator sometimes keeps running after the tests finish. If the next run says the port is taken, close the leftover `java` process.

GitHub Actions runs all three on every push to `main` and only deploys when they pass (`.github/workflows/deploy-web.yml`).

### Office settings

An admin sets the office's name, location, check-in range, hours and public holidays in the console's Settings tab; they are stored in `settings/office`. Until they are saved, the app uses the defaults in `lib/config/app_config.dart` (and 8:30 AM to 5:30 PM, Saturday to 12:30 PM). The easiest way to set the location is to stand in the office and tap "Use this device's location".

### Demo data

`node tool/seed_demo.js` creates or resets the demo accounts, the sample staff and their leave history. It signs in with your Firebase CLI login (`firebase login`), so no key file is needed. It is safe to run again and never touches real staff.

### Deploy the database rules

The rules live in `firestore.rules` and the indexes in `firestore.indexes.json`. After changing them:

```powershell
firebase deploy --only firestore:rules,firestore:indexes --project mams-3c84e
```

## Technical decisions

- **No server code:** The project runs on Firebase's free Spark plan, which does not allow Cloud Functions or Cloud Storage. All data access goes through Firestore security rules. Staff can only write their own attendance and leave, can't change their role, balances or ID, and can only mark a decided request as read. Only an admin approves leave, removes records, or marks attendance by hand.
- **Approving leave is one transaction:** It re-reads the request and the balance, checks the request is still pending and the balance covers it, then updates both together. Two admins approving at once can't spend the same days twice.
- **Staff ID sign-in without exposing the staff list:** `loginIds/{id}` maps an ID to its email. Anyone can read one ID (the sign-in screen needs it before the user is signed in), but nobody except an admin can list them.
- **Attachments stored in Firestore:** Without Cloud Storage, each file is kept as bytes in its own document, at most about 900 KB. Photos are resized on the phone first, and the request and its file are written in one batch.
- **A demo that is safe to make public:** Demo profiles and their records carry `demo: true`. The rules treat the demo admin as a different role: it can only query and change demo records, and can't create, reset or remove accounts. Real staff can't mark their data as demo, and demo staff can't unmark it.
- **A demo that stays current without a server:** When a demo account signs in, the app fills in that month's missing attendance, keeps two leave requests waiting, and tops up used-up balances (`lib/services/demo_data.dart`). Records are generated from the staff member and the date, so every visitor sees the same history, and only the first visitor of the day writes.
- **Times the phone can't fake:** A check-in or check-out stores the server's time (`checkInAt`, `checkOutAt`), which the rules require, and the app shows that time and works out Late from it. Staff can only write today's record, under one fixed ID per Malaysian day (`2026-12-09`), so a day can't be recorded twice. A check-out can only add the check-out once; it can't change the check-in, the status or the date, and past days can't be changed at all. Corrections go through an admin, which is marked on the record. Staff can't edit their own profile.
- **One set of month rules for the calendar and the report:** `lib/services/attendance_month.dart` decides what each day was (on time, late, leave, absent, closed) and adds up the month, with no Firebase code, so it is unit-tested. The calendars and both report formats use it, so they always agree. Absences count only once a day has passed, and days before a staff member joined don't count. The spreadsheet guards against cells that a spreadsheet would run as formulas.
- **A fallback that can't be abused quietly:** Checking in without a face scan still needs the office range check, and tags the record `faceSkipped`. The rules let staff add that tag but never remove it, so the admin always sees it.
- **Face detection in the browser:** The browser version uses Google MediaPipe's face detector, which runs on the phone itself; no picture leaves the device. Its files are served with the app (`web/mediapipe`) rather than from a public CDN, which was slow from Malaysia, and load only when the face scan opens.
- **Malaysian time without a timezone library:** Office hours and lateness use `malaysiaNow()` (UTC+8). Loading full timezone data blocked the UI thread on start-up and froze the app on some phones.
- **Two languages that can't drift apart:** Text is written in English in the code as `tr('Check in')`, and `lib/services/strings_ms.dart` holds the Malay. A test reads the source and fails the build if any text has no translation, or a translation has different placeholders. Only what is shown is translated: statuses and leave types are stored in English, so records mean the same whichever language wrote them.
- **Dark mode without rewriting every screen:** Screens use named colours (`MamsColors.card`, `MamsColors.mutedText`) rather than hard-coded ones, so each name now reads from a light or a dark palette. Switching rebuilds every widget in place, so nothing on screen resets: an open form or tab stays as it was.
- **Safe web routing:** On the web, anyone can type a deep link or reload a page. Each console checks who is signed in and their role before showing anything, and sends everyone else back to sign-in.

## Current scope and limits

- The office range check runs in the app. The rules can't confirm where a phone really is, so a modified app could still send a false location. Each record keeps the coordinates the phone reported.
- Face check-in uses face *detection*: it confirms a live face is in front of the camera, but does not recognise whose face it is. The office geofence and the staff member's own sign-in are what tie a check-in to a person.
- One deployment serves one office. Changing the office hours also changes how past days show (for example, which were late).
- Notifications appear in the app; there are no push notifications.
- Leave types are Annual and Compassionate, counted in calendar days.
