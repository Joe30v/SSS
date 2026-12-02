// Drives the real app, screen by screen, for each role, against an in-memory
// Firestore and a fake sign-in. Catches crashes, bad casts, layout overflows
// and screens that never finish loading — things `flutter analyze` can't see.
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sss/app.dart';
import 'package:sss/core/appearance.dart';
import 'package:sss/core/dates.dart';
import 'package:sss/core/theme.dart';
import 'package:sss/data/auth_service.dart';
import 'package:sss/data/deps.dart';
import 'package:sss/data/firestore_repository.dart';

final s1 = nextSundayOnOrAfter(DateTime.now().add(const Duration(days: 1))); // published
final s2 = dayKey(parseDay(s1).add(const Duration(days: 7))); // draft

const people = {
  'admin': {'name': 'Ada Admin', 'email': 'ada@x.com', 'role': 'admin', 'leads': <String>[], 'positions': ['drums']},
  'lead': {'name': 'Lee Lead', 'email': 'lee@x.com', 'role': 'lead', 'leads': ['pw'], 'positions': ['vocal']},
  'mem': {'name': 'Mo Member', 'email': 'mo@x.com', 'role': 'member', 'leads': <String>[], 'positions': ['drums', 'vocal']},
  'mem2': {'name': 'Max Member', 'email': 'max@x.com', 'role': 'member', 'leads': <String>[], 'positions': ['sound', 'vocal']},
  'pend': {
    'name': 'Pat Pending', 'email': 'pat@x.com', 'role': 'pending', 'leads': <String>[], 'positions': <String>[],
    'requested': ['acoustic', 'vocal'], 'onboarded': true,
  },
};

/// Only in [seedEvents]: Grace leads the Choir, a team the Admin added.
const choirLead = {'name': 'Grace Choir', 'email': 'grace@x.com', 'role': 'lead', 'leads': ['choir'], 'positions': ['choir_singer']};
final xmas = '${s2}_christmas';

/// The Admin has added a Choir team, a Candle Lighter in the Band for Christmas
/// only, and a Christmas Service event on [s2].
Future<void> seedEvents(FakeFirebaseFirestore db) async {
  await db.doc('config/catalog').set({
    'teams': [
      {'id': 'choir', 'name': 'Choir'},
    ],
    'roles': [
      {'id': 'choir_singer', 'label': 'Choir', 'teamId': 'choir', 'min': 2, 'max': 6},
      {'id': 'candle', 'label': 'Candle Lighter', 'teamId': 'band', 'min': 1, 'max': 1, 'events': ['christmas']},
    ],
    'events': [
      {'id': 'christmas', 'name': 'Christmas Service', 'teamIds': ['band', 'choir']},
    ],
  });
  await db.doc('users/choirlead').set(choirLead);
  await db.doc('users/mem').update({'positions': ['drums', 'vocal', 'choir_singer']});
  await db.doc('services/$xmas').set({
    'date': s2, 'type': 'christmas', 'title': 'Christmas Service', 'published': false, 'notes': '', 'slotCounts': {},
  });
}

Map<String, dynamic> slot(String service, String pos, String team, String group, String member, String status, bool published) => {
      'serviceId': service,
      'date': service,
      'teamId': team,
      'groupId': group,
      'positionId': pos,
      'slotIndex': 0,
      'memberId': member,
      'status': status,
      'published': published,
    };

Future<FakeFirebaseFirestore> seed() async {
  final db = FakeFirebaseFirestore();
  for (final e in people.entries) {
    await db.doc('users/${e.key}').set(e.value);
  }
  await db.doc('users/mem2/blockouts/b1').set({'start': s2, 'end': s2, 'every': 0, 'unit': 'week', 'reason': 'Away'});
  await db.doc('services/$s1').set({'date': s1, 'title': 'Sunday Service', 'published': true, 'notes': '', 'slotCounts': {}});
  await db.doc('services/$s2').set({'date': s2, 'title': 'Sunday Service', 'published': false, 'notes': '', 'slotCounts': {}});
  await db.doc('services/$s1/assignments/drums_0').set(slot(s1, 'drums', 'band', 'pw', 'mem', 'pending', true));
  await db.doc('services/$s1/assignments/sound_0').set(slot(s1, 'sound', 'sound', 'sound', 'mem2', 'declined', true));
  return db;
}

/// 9 pm unless a test says otherwise, so Auto gives the dark look.
DateTime Function() clock = () => DateTime(2026, 12, 1, 21);

Future<FakeFirebaseFirestore> start(WidgetTester tester, String? uid, {bool events = false}) async {
  SharedPreferences.setMockInitialValues({});
  appearance.now = () => clock();
  await appearance.load(); // Auto

  // A phone-sized screen, so overflows show up as test failures.
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final db = await seed();
  if (events) await seedEvents(db);
  final who = uid == 'choirlead' ? choirLead : people[uid];
  final user = uid == null ? null : MockUser(uid: uid, email: who!['email'] as String, displayName: who['name'] as String);
  repo = FirestoreRepository(db);
  authService = AuthService(MockFirebaseAuth(signedIn: user != null, mockUser: user));
  await tester.pumpWidget(const SssApp());
  await settle(tester);
  return db;
}

/// Lets streams deliver and animations finish, then checks nothing is stuck loading.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'a screen is still loading');
}

Future<void> tapTab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
  await settle(tester);
}

/// The scrolling page on top: the first vertical scrollable you can touch
/// (not a text field's, and not one on a screen underneath).
ScrollPosition _page(WidgetTester tester) => find
    .byType(Scrollable)
    .hitTestable()
    .evaluate()
    .map((e) => (e as StatefulElement).state as ScrollableState)
    .firstWhere((s) => s.position.axis == Axis.vertical)
    .position;

/// Scrolls the page in small steps (down, then back up) until [f] is on screen
/// and tappable. Pumping after each step lets a long list re-measure itself.
Future<void> scrollTo(WidgetTester tester, Finder f) async {
  for (final step in [200.0, -200.0]) {
    for (var i = 0; i < 60 && f.hitTestable().evaluate().isEmpty; i++) {
      final position = _page(tester);
      final target = (position.pixels + step).clamp(position.minScrollExtent, position.maxScrollExtent);
      if (target == position.pixels) break;
      position.jumpTo(target);
      await tester.pump();
    }
  }
  expect(f.hitTestable(), findsAtLeastNWidgets(1), reason: 'could not scroll to $f');
}

Future<void> tapTooltip(WidgetTester tester, String tooltip) async {
  final f = find.byTooltip(tooltip);
  await scrollTo(tester, f);
  await tester.tap(f.first);
  await settle(tester);
}

Future<void> tapText(WidgetTester tester, String text) async {
  final f = find.text(text);
  await scrollTo(tester, f);
  await tester.tap(f.first);
  await settle(tester);
}

/// Lets any snackbar time out so no timers are left when the test ends.
Future<void> finish(WidgetTester tester) => tester.pump(const Duration(seconds: 10));

void main() {
  testWidgets('new member: creates an account, then the 4-step sign-up, then waits', (tester) async {
    final db = await start(tester, null);
    expect(find.text('Smart Service Scheduler'), findsOneWidget);
    await tapText(tester, 'Sign in with email');
    await tapText(tester, 'Create an account');
    await tester.enterText(find.widgetWithText(TextFormField, 'Your name'), 'Sam Smith');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'sam@x.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'secret123');
    await tapText(tester, 'Create account');

    // 1 · How SSS works
    expect(find.text('Welcome to SSS'), findsOneWidget);
    expect(find.text('Step 1 of 4'), findsOneWidget);
    await tapText(tester, 'Get started');
    // 2 · Name, filled in from the account
    expect(find.text('What’s your name?'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Sam'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Smith'), findsOneWidget);
    await tapText(tester, 'Continue');
    // 3 · What you serve
    await tapText(tester, 'Drums');
    await tapText(tester, 'Vocals');
    await tapText(tester, 'Continue · 2 selected');
    // 4 · Check and send
    expect(find.text('You’re all set, Sam'), findsOneWidget);
    await tapText(tester, 'Send to my church admin');

    expect(find.text('Hi Sam Smith'), findsOneWidget);
    expect(find.text('You asked to serve as Drums · Vocals'), findsOneWidget);
    final profile = (await db.collection('users').where('email', isEqualTo: 'sam@x.com').get()).docs.single.data();
    expect(profile, containsPair('name', 'Sam Smith'));
    expect(profile, containsPair('role', 'pending'));
    expect(profile, containsPair('onboarded', true));
    expect(profile['requested'], ['drums', 'vocal']);
  });

  testWidgets('pending person waits for approval and can change their answers', (tester) async {
    final db = await start(tester, 'pend');
    expect(find.text('Hi Pat Pending'), findsOneWidget);
    expect(find.text('You asked to serve as Acoustic · Vocals'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tapText(tester, 'Change my answers');
    expect(find.text('Welcome to SSS'), findsOneWidget);
    expect((await db.doc('users/pend').get())['onboarded'], isFalse);
  });

  testWidgets('admin: sudden change, add Sunday, auto-fill, publish, approve, team sizes, blockout', (tester) async {
    final db = await start(tester, 'admin');
    expect(find.text('Hi, Ada'), findsOneWidget);
    expect(find.text('Max Member can’t make it'), findsOneWidget);
    await tapText(tester, 'Find a replacement'); // Max is the only Sound person
    expect(find.textContaining('No one is free for Sound'), findsOneWidget);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('1')), findsOneWidget,
        reason: 'People shows how many sign-ups are waiting');

    await tapTab(tester, 'Services');
    expect(find.text(formatLong(s1)), findsOneWidget);
    expect(find.text('1 draft · members can’t see it yet'), findsOneWidget);
    await tapText(tester, 'Add a Sunday or event');
    await tapText(tester, 'Add as a draft');
    final s3 = dayKey(parseDay(s2).add(const Duration(days: 7)));
    expect((await db.doc('services/$s3').get()).exists, isTrue);
    expect(find.text(formatLong(s3)), findsOneWidget, reason: 'it opens the new Sunday’s roster');
    await tester.pageBack();
    await settle(tester);

    await tapText(tester, formatLong(s2));
    expect(find.text('Members can’t see it until you publish.'), findsOneWidget);
    await tapText(tester, 'Auto-fill');
    await tapText(tester, find.textContaining(RegExp(r'^Roster \d')).evaluate().map((e) => (e.widget as Text).data!).first);
    final filled = await db.collection('services/$s2/assignments').get();
    expect(filled.docs, isNotEmpty);
    expect(filled.docs.where((d) => d['memberId'] == 'mem2'), isEmpty, reason: 'Max is blocked out on $s2');
    final ids = filled.docs.map((d) => d['memberId']).toList();
    expect(ids.toSet().length, ids.length, reason: 'one position per person');

    await tapText(tester, 'Publish');
    expect((await db.doc('services/$s2').get())['published'], isTrue);
    expect((await db.collection('services/$s2/assignments').where('published', isEqualTo: false).get()).docs, isEmpty);
    await tester.pageBack();
    await settle(tester);

    await tapTooltip(tester, 'Set up teams and events');
    await tapText(tester, 'Team sizes');
    await tapTooltip(tester, 'More FL');
    await tapTooltip(tester, 'Fewer Piano');
    final limits = (await db.doc('config/teams').get())['limits'] as Map;
    expect(limits['fl'], {'min': 4, 'max': 8});
    expect(limits['piano'], {'min': 0, 'max': 1});
    await tester.pageBack();
    await settle(tester);

    await tapTab(tester, 'Requests');
    await tapTab(tester, 'People');
    expect(find.text('Waiting for approval · 1'.toUpperCase()), findsOneWidget);
    expect(find.text('Asked to serve: Acoustic · Vocals'), findsOneWidget);
    await tapText(tester, 'Pat Pending');
    expect(find.textContaining('asked to serve as Acoustic, Vocals'), findsOneWidget);
    await tapText(tester, 'Drums');
    await tapText(tester, 'Approve');
    final pat = await db.doc('users/pend').get();
    expect(pat['role'], 'member');
    expect(pat['positions'], unorderedEquals(['acoustic', 'vocal', 'drums']), reason: 'starts from what they asked for');
    expect(find.text('Waiting for approval · 1'.toUpperCase()), findsNothing);

    await tapTab(tester, 'Profile');
    await tapText(tester, '+ Add blockout');
    await tapText(tester, 'Save');
    expect((await db.collection('users/admin/blockouts').get()).docs, hasLength(1));
    await finish(tester);
  });

  testWidgets('admin: plan the next 4 Sundays adds the missing ones, then publish all', (tester) async {
    final db = await start(tester, 'admin');
    final first = parseDay(nextSundayOnOrAfter(DateTime.now()));
    final days = [for (var i = 0; i < 4; i++) dayKey(first.add(Duration(days: 7 * i)))];
    await tapTab(tester, 'Services');
    await tapText(tester, 'Plan the next 4 Sundays');
    expect(find.textContaining('new)'), findsOneWidget, reason: 'the preview says how many Sundays are new');
    await tapText(tester, find.textContaining(RegExp(r'^Roster \d')).evaluate().map((e) => (e.widget as Text).data!).first);
    for (final d in days) {
      expect((await db.doc('services/$d').get()).exists, isTrue, reason: '$d should have been added');
    }
    expect((await db.collectionGroup('assignments').get()).docs.length, greaterThan(2));

    await tapText(tester, 'Publish all');
    await tapText(tester, 'Publish');
    final services = await db.collection('services').get();
    expect(services.docs.where((d) => d['published'] != true), isEmpty);
    await finish(tester);
  });

  testWidgets('admin: turn down a sign-up and remove someone', (tester) async {
    final db = await start(tester, 'admin');
    await tapTab(tester, 'People');
    await tapText(tester, 'Pat Pending');
    await tapText(tester, 'Turn down this sign-up');
    await tapText(tester, 'Turn down');
    expect((await db.doc('users/pend').get()).exists, isFalse);
    await finish(tester); // let the "removed" message go, it sits over the bottom of the next page

    await tapText(tester, 'Max Member');
    await tapText(tester, 'Remove from SSS');
    await tapText(tester, 'Remove');
    expect((await db.doc('users/mem2').get()).exists, isFalse);
    expect((await db.doc('services/$s1/assignments/sound_0').get()).exists, isFalse,
        reason: 'they come off upcoming Sundays');
    expect(find.text('Max Member'), findsNothing);
    await finish(tester);
  });

  testWidgets('admin screens fit with large text on the phone', (tester) async {
    // iPhone Settings → Display → Text Size, near the largest non-accessibility size.
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, 'admin');
    await tapTab(tester, 'Services');
    await scrollTo(tester, find.text('Publish all'));
    await tapText(tester, formatLong(s2));
    await scrollTo(tester, find.text('Auto-fill'));
    await scrollTo(tester, find.text('Publish'));
    await tester.pageBack();
    await settle(tester);
    await tapTooltip(tester, 'Set up teams and events');
    await tapText(tester, 'Team sizes');
    await tester.pageBack();
    await settle(tester);
    await tapTab(tester, 'People');
    await tapText(tester, 'Pat Pending');
    await scrollTo(tester, find.text('Turn down this sign-up'));
    await finish(tester);
  });

  testWidgets('admin: a new event type with a new team and role, then an event that uses it', (tester) async {
    final db = await start(tester, 'admin');
    await tapTab(tester, 'Services');
    await tapTooltip(tester, 'Set up teams and events');
    await tapText(tester, 'Event types & roles');
    expect(find.text('Sunday Service'), findsOneWidget);
    await tapText(tester, 'New event type');
    await tester.enterText(find.widgetWithText(TextField, 'Event name'), 'Youth Night');
    await tapText(tester, 'Add a role');
    await tester.enterText(find.widgetWithText(TextField, 'Role name'), 'Games Host');
    await tapText(tester, '+ New team');
    await tester.enterText(find.widgetWithText(TextField, 'New team name'), 'Games');
    await tapTooltip(tester, 'More · At most');
    await tapText(tester, 'Mo Member');
    await tapText(tester, 'Add role');
    expect(find.text('Games Host'), findsWidgets); // under "Roles added" and in the Games team's row
    await tapText(tester, 'Create event type');

    final saved = (await db.doc('config/catalog').get()).data()!;
    expect(saved['teams'], [
      {'id': 'games', 'name': 'Games'},
    ]);
    expect(saved['roles'], [
      {'id': 'games_host', 'label': 'Games Host', 'teamId': 'games', 'min': 1, 'max': 2},
    ]);
    expect(saved['events'], [
      {'id': 'youth_night', 'name': 'Youth Night', 'teamIds': ['band', 'vocal', 'sound', 'lcd', 'games']},
    ]);
    expect((await db.doc('users/mem').get())['positions'], contains('games_host'));
    expect(find.text('Youth Night'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);

    await tapText(tester, 'Add a Sunday or event');
    await tapText(tester, 'Youth Night');
    await tapText(tester, 'Add as a draft');
    final id = (await db.collection('services').where('type', isEqualTo: 'youth_night').get()).docs.single.id;
    expect(find.text('YOUTH NIGHT'), findsOneWidget);
    await scrollTo(tester, find.text('Games')); // the last team on this roster
    expect(find.text('Usher · Welcome Team'), findsNothing, reason: 'Ushers aren’t on at Youth Night');
    await tapText(tester, 'Auto-fill');
    await tapText(tester, find.textContaining(RegExp(r'^Roster \d')).evaluate().map((e) => (e.widget as Text).data!).first);
    expect((await db.doc('services/$id/assignments/games_host_0').get())['memberId'], 'mem');
    await finish(tester);
  });

  testWidgets('events: each roster has its own teams; a Choir lead sees only Choir', (tester) async {
    await start(tester, 'admin', events: true);
    await tapTab(tester, 'Services');
    expect(find.text('Christmas Service'), findsOneWidget);
    await tapText(tester, formatLong(s1)); // a normal Sunday
    expect(find.text('Candle Lighter'), findsNothing, reason: 'only added for Christmas');
    expect(find.text('Choir'), findsNothing);
    await tester.pageBack();
    await settle(tester);
    await tapText(tester, 'Christmas Service');
    expect(find.text('CHRISTMAS SERVICE'), findsOneWidget);
    expect(find.text('Candle Lighter'), findsOneWidget);
    await scrollTo(tester, find.text('Choir'));
    expect(find.text('Sound System'), findsNothing);
    await tester.pageBack();
    await settle(tester);
    await tapTooltip(tester, 'Set up teams and events');
    await tapText(tester, 'Team sizes');
    await scrollTo(tester, find.text('Only at Christmas Service'));
    await finish(tester);
  });

  testWidgets('events: the Choir lead rosters only Choir', (tester) async {
    final db = await start(tester, 'choirlead', events: true);
    await tapTab(tester, 'Services');
    await tapText(tester, 'Christmas Service');
    expect(find.text('Your team: Choir'), findsOneWidget);
    expect(find.text('Praise & Worship · Band'), findsNothing);
    await tapText(tester, 'Auto-fill');
    await tapText(tester, find.textContaining(RegExp(r'^Roster \d')).evaluate().map((e) => (e.widget as Text).data!).first);
    final filled = await db.collection('services/$xmas/assignments').get();
    expect(filled.docs.map((d) => d['groupId']).toSet(), {'choir'});
    expect(filled.docs.map((d) => d['memberId']), containsAll(['mem', 'choirlead']));
    await finish(tester);
  });

  testWidgets('sign-up and event screens fit with large text on the phone', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, 'pend');
    await tapText(tester, 'Change my answers');
    await tapText(tester, 'Get started');
    await tapText(tester, 'Continue');
    await scrollTo(tester, find.text('Usher'));
    await tapText(tester, 'Continue · 2 selected');
    await scrollTo(tester, find.text('Add blockouts any time you’re away, from your Profile.'));
    await finish(tester);
  });

  testWidgets('event set-up screens fit with large text on the phone', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, 'admin', events: true);
    await tapTab(tester, 'Services');
    await tapText(tester, 'Add a Sunday or event');
    await scrollTo(tester, find.text('Add as a draft'));
    await tester.tapAt(const Offset(10, 10)); // close the sheet
    await settle(tester);
    await tapTooltip(tester, 'Set up teams and events');
    await tapText(tester, 'Event types & roles');
    await tapText(tester, 'Christmas Service');
    await scrollTo(tester, find.text('Add a role'));
    await tapText(tester, 'Add a role');
    await tapText(tester, '+ New team');
    await scrollTo(tester, find.text('Add role'));
    await finish(tester);
  });

  testWidgets('appearance: Auto switches to dark at 7 pm by itself; Profile can fix it', (tester) async {
    var now = DateTime(2026, 12, 1, 18, 59, 30);
    clock = () => now;
    addTearDown(() => clock = () => DateTime(2026, 12, 1, 21));
    await start(tester, 'mem');
    Color muted(String text) => tester.widget<Text>(find.text(text)).style!.color!;
    expect(SssColors.palette, SssPalette.light);
    expect(Theme.of(tester.element(find.byType(NavigationBar))).brightness, Brightness.light);
    expect(muted('You have 1 request waiting for an answer.'), SssPalette.light.textMuted);

    now = DateTime(2026, 12, 1, 19, 0, 1);
    await tester.pump(const Duration(seconds: 31));
    await settle(tester);
    expect(SssColors.palette, SssPalette.dark);
    expect(Theme.of(tester.element(find.byType(NavigationBar))).brightness, Brightness.dark);
    expect(muted('You have 1 request waiting for an answer.'), SssPalette.dark.textMuted,
        reason: 'screens that were already open are redrawn in the new colours');

    await tapTab(tester, 'Profile');
    expect(find.text('Light from 7 am, dark from 7 pm, by your phone’s clock. Dark until 7 am.'), findsOneWidget);
    await tapText(tester, 'Light');
    expect(SssColors.palette, SssPalette.light);
    expect(find.text('Always light. Choose Auto to switch with the time of day.'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('appearance'), 'light', reason: 'remembered on this phone');
    await finish(tester);
  });

  testWidgets('team lead: sees and edits only their own team', (tester) async {
    final db = await start(tester, 'lead');
    expect(find.text('Max Member can’t make it'), findsNothing, reason: 'Sound is not their team');
    await tapTab(tester, 'Services');
    expect(find.text('Team sizes'), findsNothing, reason: 'Admin only');
    await tapText(tester, 'Auto-schedule the next 4 Sundays');
    expect(find.textContaining('P&W only'), findsOneWidget);
    await tapText(tester, 'Cancel');
    await tapTab(tester, 'Requests');
    await tapTab(tester, 'Team');
    expect(find.text('Mo Member'), findsOneWidget);
    await tapText(tester, 'Roster for ${formatLong(s1)}');
    expect(find.text('Praise & Worship · Band'), findsOneWidget);
    expect(find.text('Sound System'), findsNothing);
    // First empty Vocal slot (SL): three people can sing, so there's an auto-pick.
    await scrollTo(tester, find.text('Praise & Worship · Vocal'));
    final vocal = find.ancestor(of: find.text('Praise & Worship · Vocal'), matching: find.byType(Card));
    final sl = find.descendant(of: vocal, matching: find.text('Tap to assign')).first;
    await scrollTo(tester, sl);
    await tester.tap(sl);
    await settle(tester);
    await tapText(tester, find.textContaining('Auto-pick: ').evaluate().map((e) => (e.widget as Text).data!).first);
    final assigned = await db.collection('services/$s1/assignments').where('groupId', isEqualTo: 'pw').get();
    expect(assigned.docs, hasLength(2));
    await tester.pageBack();
    await settle(tester);
    await tapTab(tester, 'Profile');
    await finish(tester);
  });

  testWidgets('member: accepts, sees their Sundays, then can’t make it', (tester) async {
    final db = await start(tester, 'mem');
    final ref = db.doc('services/$s1/assignments/drums_0');
    expect(find.text('Needs your answer'.toUpperCase()), findsOneWidget);
    await tapText(tester, 'Accept');
    expect((await ref.get())['status'], 'accepted');

    await tapTab(tester, 'Services');
    expect(find.text(formatLong(s2)), findsNothing, reason: 'drafts are hidden from members');
    expect(find.text('You: Drums'), findsOneWidget);
    await tapText(tester, formatLong(s1));
    expect(find.text('Praise & Worship · Band'), findsOneWidget);
    await tapText(tester, 'All teams');
    await scrollTo(tester, find.text('Sound System'));
    expect(find.text('Sound System'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);

    await tapTab(tester, 'Requests');
    await tapText(tester, 'Received');
    await tapText(tester, 'Can’t make it');
    await tapText(tester, 'I can’t make it');
    expect((await ref.get())['status'], 'declined');
    await tapTab(tester, 'Profile');
    await finish(tester);
  });

  testWidgets('a removed profile offers a way out instead of spinning', (tester) async {
    final db = await start(tester, 'mem');
    await db.doc('users/mem').delete();
    await settle(tester);
    expect(find.textContaining('Your profile was removed'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
  });
}
