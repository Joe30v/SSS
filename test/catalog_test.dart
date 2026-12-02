import 'package:flutter_test/flutter_test.dart';
import 'package:sss/models/catalog.dart';
import 'package:sss/models/member.dart';
import 'package:sss/models/service_event.dart';
import 'package:sss/models/team_config.dart';
import 'package:sss/scheduler/auto_scheduler.dart';

final christmas = Catalog.fromMap({
  'teams': [
    {'id': 'choir', 'name': 'Choir'},
  ],
  'roles': [
    {'id': 'choir_singer', 'label': 'Choir', 'teamId': 'choir', 'min': 2, 'max': 6},
    {'id': 'candle', 'label': 'Candle Lighter', 'teamId': 'band', 'events': ['christmas', 'easter']},
  ],
  'events': [
    {'id': 'christmas', 'name': 'Christmas Service', 'teamIds': ['band', 'choir']},
  ],
});

void main() {
  tearDown(() => catalog = Catalog.builtIn);

  test('Sunday Service is the default and keeps the standard teams', () {
    final sunday = christmas.teamsFor(EventType.sunday);
    expect(sunday.map((t) => t.id), kTeams.map((t) => t.id));
    expect(sunday.first.positions.map((p) => p.id), isNot(contains('candle')), reason: 'Candle Lighter is Christmas only');
  });

  test('an event has only its own teams, with the roles added for it', () {
    final teams = christmas.teamsFor('christmas');
    expect(teams.map((t) => t.id), ['band', 'choir']);
    expect(teams.first.positions.last.label, 'Candle Lighter');
    expect(christmas.groupById('choir').name, 'Choir', reason: 'a new team can have its own Team Lead');
    expect(christmas.qualificationGroups['Event roles'], ['choir_singer', 'candle']);
  });

  test('removing a role from one event keeps it at the others', () {
    final c = christmas.withoutRole('candle', 'christmas');
    expect(c.teamsFor('christmas').first.positions.map((p) => p.id), isNot(contains('candle')));
    expect(c.roles.singleWhere((r) => r.id == 'candle').events, ['easter']);
    expect(c.withoutRole('choir_singer', 'christmas').roles.map((r) => r.id), ['candle']);
  });

  test('saving an event type keeps Sunday on the standard set unless it was changed', () {
    final c = Catalog().withEventType(const EventType(id: 'youth', name: 'Youth Night', teamIds: ['band']));
    expect(c.toMap()['events'], [
      {'id': 'youth', 'name': 'Youth Night', 'teamIds': ['band']},
    ]);
    expect(c.eventTypes.map((e) => e.name), ['Sunday Service', 'Youth Night']);
  });

  test('ids are unique and safe; unknown ones don’t crash', () {
    expect(uniqueId('Communion Server', {}), 'communion_server');
    expect(uniqueId('Choir', {'choir'}), 'choir_2');
    expect(positionById('gone_role').position.label, 'Gone role');
    expect(teamById('gone').name, 'Gone');
  });

  test('the auto-scheduler fills an event’s own roles, and nothing else', () {
    catalog = christmas;
    final s = AutoScheduler(
      members: [
        for (final id in ['a', 'b', 'c']) AppUser(uid: id, name: id, email: '', role: Role.member, positions: const ['choir_singer']),
        const AppUser(uid: 'd', name: 'd', email: '', role: Role.member, positions: ['candle', 'drums']),
      ],
      blockouts: const [],
      config: const TeamConfig(),
    );
    const day = ServiceEvent(id: '2030-12-25_christmas', date: '2030-12-25', type: 'christmas');
    final plan = s.planService(const RosterInput(day, []), all: const [], teamIds: {'band', 'choir'});
    final picked = {for (final p in plan.picks) '${p.positionId}_${p.slotIndex}': p.memberId};
    expect(picked['choir_singer_0'], isNotNull);
    expect(picked['choir_singer_1'], isNotNull);
    expect(picked.keys.where((k) => k.startsWith('usher')), isEmpty, reason: 'no Ushers at this event');
    expect({picked['candle_0'], picked['drums_0']}, contains('d'), reason: 'd fills one of the two, never both');
    expect(picked.values.where((m) => m == 'd'), hasLength(1));
  });
}
