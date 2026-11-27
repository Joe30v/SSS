# SSS – Smart Service Scheduler

A Flutter app for scheduling the church's weekly serving teams: Praise & Worship, MC / Preacher / Translator, Sound, LCD, Lighting, Runner, Live Team, Photographer and Ushers.

- **Dart + Flutter** for Android, iOS and web
- **Firebase Authentication**: Apple, Google and email sign-in
- **Cloud Firestore**: NoSQL database, with security rules that enforce each role

## What it does

| Role | Can do |
|---|---|
| **Admin** | Approve new people, set roles, positions and team sizes. Add Sundays, roster every team, auto-schedule, publish. |
| **Team Lead** | Sees and rosters **only their own team** (e.g. P&W = Band + Vocal). Auto-schedule their team. Can't publish. |
| **Member** | Sees published rosters, accepts or declines requests, taps "Can't make it", manages their blockouts. |
| **Pending** | Just signed up. Waits for an Admin to approve them. |

**Auto-scheduler** (`lib/scheduler/auto_scheduler.dart`). It's mainly automatic, and you adjust by hand when something changes at short notice.
1. Only people who can serve that position.
2. Never anyone blocked out on that date (e.g. away 12 Nov – 12 Dec).
3. Never two positions for one person on the same Sunday.
4. Whoever has served least goes first, balanced across weeks.
5. The hardest positions to fill are filled first.

It always shows a preview first, and it only fills empty slots.

**Sudden changes**: a member taps "Can't make it". Their lead sees it on the Schedule tab and taps **Find a replacement** (one tap) or picks someone by hand.

## Project structure

```
lib/
  main.dart, app.dart          start-up and the sign-in gate
  core/                        theme (SSS colours), dates, shared widgets
  models/                      AppUser, ServiceEvent, Assignment, Blockout, team set-up
  data/                        AuthService, FirestoreRepository
  scheduler/auto_scheduler.dart
  features/
    auth/      login, waiting-for-approval
    shell/     bottom navigation per role
    schedule/  my Sundays, requests, sudden changes
    services/  Sundays list, roster, assign sheet, auto-fill preview
    requests/  unread / received / sent
    profile/   blockouts, log out, delete account
    manage/    (Admin) members and team sizes
    team/      (Team Lead) my people and their availability
firestore.rules                who can read / write what
firestore.indexes.json         indexes for the queries
test/                          auto-scheduler and model tests
```

## Firestore data

```
users/{uid}                              name, email, role, leads[], positions[]
users/{uid}/blockouts/{id}               start, end ('YYYY-MM-DD'), every, unit, reason
config/teams                             limits: { positionId: { min, max } }
services/{date}                          date, published, notes, slotCounts{}
services/{date}/assignments/{pos}_{i}    memberId, status, teamId, groupId, date, published
```

Dates are stored as `'YYYY-MM-DD'` so a Sunday is the same Sunday in every time zone.

## Setup

You need [Flutter](https://docs.flutter.dev/get-started/install), the [Firebase CLI](https://firebase.google.com/docs/cli) (`npm i -g firebase-tools`) and the FlutterFire CLI (`dart pub global activate flutterfire_cli`).

```bash
git clone https://github.com/Joe30v/SSS.git
cd SSS

# 1. Generate the Android / iOS / web folders (your existing files are kept)
flutter create . --org com.yourchurch --project-name sss --platforms=android,ios,web

# 2. Get the latest compatible packages
flutter pub upgrade --major-versions

# 3. Create a Firebase project and connect it (writes lib/firebase_options.dart)
firebase login
flutterfire configure

# 4. Deploy the security rules and indexes
firebase use --add            # pick the same project
firebase deploy --only firestore

# 5. Run
flutter run
```

### Firebase Console

1. **Authentication → Sign-in method**: enable **Email/Password**, **Google** and **Apple**.
   - Apple on iOS also needs the *Sign in with Apple* capability in Xcode (Runner → Signing & Capabilities).
   - Google on Android needs your SHA-1 fingerprint in Project settings (`cd android && ./gradlew signingReport`).
2. **Firestore Database**: create it (production mode). The rules come from `firestore.rules`.

### Make yourself the first Admin

Everyone starts as **pending**. Sign in once, then in **Firestore → users → (your uid)** change `role` from `pending` to `admin`. After that you can approve everyone else from the **Manage** tab in the app.

## Before publishing to the stores

- **Privacy policy**: add your URL in `lib/features/profile/profile_screen.dart` and in both store listings.
- **Delete account** is already in Profile (Apple requires it).
- **Sign in with Apple** is already offered next to Google (Apple requires it).
- **Costs**: Google Play is a one-time $25. Apple is $99 a year, but **registered non-profits can request a fee waiver** if the app is free, so enrol under the church's name, not your own.

## Tests

```bash
flutter test
```

GitHub Actions runs `flutter analyze` and `flutter test` on every push (`.github/workflows/flutter.yml`).
