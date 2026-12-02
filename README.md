# SSS – Smart Service Scheduler

A Flutter app for scheduling the church's weekly serving teams: Praise & Worship, MC / Preacher / Translator, Sound, LCD, Lighting, Runner, Live Team, Photographer and Ushers.

- **Dart + Flutter** for Android, iOS and web
- **Firebase Authentication**: Apple, Google and email sign-in
- **Cloud Firestore**: NoSQL database, with security rules that enforce each role

## What it does

| Role | Can do |
|---|---|
| **Admin** | **People** tab: approve sign-ups and set what each person can serve as. **Services** tab: plan the next 4 Sundays in one tap, check them, then **Publish all**. Team sizes are one number per position. |
| **Team Lead** | Sees and rosters **only their own team** (e.g. P&W = Band + Vocal). Auto-schedule their team. Can't publish. |
| **Member** | Sees published rosters, accepts or declines requests, taps "Can't make it", manages their blockouts. |
| **Pending** | Just signed up: sees how SSS works, enters their name and picks what they can serve in, then waits for an Admin to approve them. |

**Auto-scheduler** (`lib/scheduler/auto_scheduler.dart`). It's mainly automatic, and you adjust by hand when something changes at short notice.
1. Only people who can serve that position.
2. Never anyone blocked out on that date (e.g. away 12 Nov – 12 Dec).
3. Never two positions for one person on the same Sunday.
4. Whoever has served least goes first, balanced across weeks.
5. The hardest positions to fill are filled first.

It always shows a preview first, and it only fills empty slots.

**Events & roles**: Sunday Service is the default, with the standard teams. In **Services → ⚙ → Event types & roles** the Admin adds other kinds of event (Christmas Service, Youth Night…), switches teams on or off for each, and adds roles: a new team (e.g. Choir, which can have its own Team Lead), or an extra role on a standard team that only appears at that event. **Add a Sunday or event** picks the kind and the date; that roster shows only its own teams, and the auto-scheduler fills it with the same rules.

**Day & night**: the app is light from 7 am to 7 pm and dark from 7 pm to 7 am, by the phone's clock, and switches by itself. **Profile → Appearance** lets each person pick Auto, Light or Dark (saved on their phone). Text uses Atkinson Hyperlegible, a font designed to be easy to read (`assets/fonts`, SIL Open Font License).

**Sudden changes**: a member taps "Can't make it". Their lead sees it on the Schedule tab and taps **Find a replacement** (one tap) or picks someone by hand.

## Project structure

```
lib/
  main.dart, app.dart          start-up and the sign-in gate
  core/                        theme (light and dark colours), appearance (day & night), dates, shared widgets
  models/                      AppUser, ServiceEvent, Assignment, Blockout, team set-up,
                               Catalog (standard teams + the Admin's event types, teams, roles)
  data/                        AuthService, FirestoreRepository
  scheduler/auto_scheduler.dart
  features/
    auth/      login, first-time sign-up, waiting-for-approval
    shell/     bottom navigation per role
    schedule/  my Sundays, requests, sudden changes
    services/  Sundays list, roster, assign sheet, auto-fill preview
    requests/  unread / received / sent
    profile/   blockouts, log out, delete account
    manage/    (Admin) People tab, the person editor, team sizes, event types & roles
    team/      (Team Lead) my people and their availability
firestore.rules                who can read / write what
firestore.indexes.json         indexes for the queries
test/                          auto-scheduler, model, sign-up and whole-app smoke tests
```

## Firestore data

```
users/{uid}                              name, email, role, leads[], positions[],
                                         requested[], onboarded (from the sign-up)
users/{uid}/blockouts/{id}               start, end ('YYYY-MM-DD'), every, unit, reason
config/teams                             limits: { positionId: { min, max } }
config/catalog                           teams[], roles[], events[] (the Admin's additions)
services/{id}                            date, type, title, published, notes, slotCounts{}
                                         id = date for a Sunday, date_type for other events
services/{id}/assignments/{pos}_{i}      memberId, status, teamId, groupId, date, published
```

Dates are stored as `'YYYY-MM-DD'` so a Sunday is the same Sunday in every time zone.

## Setup

You need [Flutter](https://docs.flutter.dev/get-started/install), the [Firebase CLI](https://firebase.google.com/docs/cli) (`npm i -g firebase-tools`) and the FlutterFire CLI (`dart pub global activate flutterfire_cli`).

```bash
git clone https://github.com/Joe30v/SSS.git
cd SSS

# 1. Generate the Android / iOS / web folders (your existing files are kept).
#    The bundle ID becomes <org>.sss and must be unique worldwide: Apple refuses
#    com.example.* and short ones like com.sss.app are already taken.
flutter create . --org com.yourchurch --project-name sss --platforms=android,ios,web

# 2. Get the packages (pubspec.yaml pins versions that are tested on Android, iOS and web)
flutter pub get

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
   - Google on iOS: `ios/Runner/Info.plist` must list the URL scheme `app-` + your `GOOGLE_APP_ID` from `ios/Runner/GoogleService-Info.plist` with `:` changed to `-` (e.g. `app-1-1234567890-ios-abc123`) under URL types. Without it, tapping "Continue with Google" crashes the app. This repo's `Info.plist` already has the scheme for its own Firebase app; if you connect a different Firebase project, update it.
2. **Firestore Database**: create it (production mode). The rules come from `firestore.rules`.

### Make yourself the first Admin

Everyone starts as **pending**. Sign in once, then in **Firestore → users → (your uid)** change `role` from `pending` to `admin`. After that you can approve everyone else from the **People** tab in the app.

## Before publishing to the stores

- **Privacy policy**: add your URL in `lib/features/profile/profile_screen.dart` and in both store listings.
- **Delete account** is already in Profile (Apple requires it).
- **Sign in with Apple** is already offered next to Google (Apple requires it).
- **Costs**: Google Play is a one-time $25. Apple is $99 a year, but **registered non-profits can request a fee waiver** if the app is free, so enrol under the church's name, not your own.

## Tests

```bash
flutter test
```

`test/app_smoke_test.dart` runs the real app on a phone-sized screen against an in-memory Firestore (no Firebase project needed): the first-time sign-up, pending, the Admin, Team Lead and Member screens and actions, event types with their own teams and roles, and the main screens with large text. It fails on crashes, layout overflows and screens that never finish loading. `test/catalog_test.dart` covers event types and the roles added for them.

GitHub Actions runs `flutter analyze` and `flutter test` on every push (`.github/workflows/flutter.yml`).
