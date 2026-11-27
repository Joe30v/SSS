import 'package:flutter_test/flutter_test.dart';
import 'package:sss/models/assignment.dart';
import 'package:sss/models/blockout.dart';
import 'package:sss/models/member.dart';
import 'package:sss/models/service_event.dart';
import 'package:sss/models/team_config.dart';
import 'package:sss/scheduler/auto_scheduler.dart';

AppUser person(String id, List<String> skills, {Role role = Role.member}) =>
    AppUser(uid: id, name: id, email: '$id@example.com', role: role, positions: skills);

RosterInput sunday(String date, [List<Assignment> assignments = const []]) =>
    RosterInput(ServiceEvent(id: date, date: date, published: true), assignments);

Assignment on(String date, String positionId, String memberId, {int slot = 0, AssignmentStatus status = AssignmentStatus.accepted}) {
  final f = positionById(positionId);
  return Assignment(
    serviceId: date,
    date: date,
    teamId: f.team.id,
    groupId: f.team.groupId,
    positionId: positionId,
    slotIndex: slot,
    memberId: memberId,
    status: status,
  );
}

void main() {
  const band = {'band'};

  test('never picks someone who is blocked out on that date', () {
    final s = AutoScheduler(
      members: [person('caleb', ['electric'])],
      blockouts: const [Blockout(id: 'b', memberId: 'caleb', start: '2026-11-12', end: '2026-12-12')],
      config: const TeamConfig(),
    );
    final plan = s.planService(sunday('2026-11-22'), all: [sunday('2026-11-22')], teamIds: band);
    expect(plan.picks.where((p) => p.positionId == 'electric'), isEmpty);
    final miss = plan.unfilled.firstWhere((u) => u.positionId == 'electric');
    expect(miss.reason, contains('blocked out'));
  });

  test('never gives one person two positions on the same Sunday', () {
    // Esther can play keyboard and piano, but only one per Sunday.
    final s = AutoScheduler(
      members: [person('esther', ['keyboard', 'piano'])],
      blockouts: const [],
      config: const TeamConfig(),
    );
    final plan = s.planService(sunday('2026-11-22'), all: [sunday('2026-11-22')], teamIds: band);
    expect(plan.picks.where((p) => p.memberId == 'esther').length, 1);
  });

  test('keeps people already rostered and does not double-book them', () {
    final s = AutoScheduler(
      members: [person('esther', ['keyboard', 'piano']), person('joe', ['keyboard', 'piano'])],
      blockouts: const [],
      config: const TeamConfig(),
    );
    final day = sunday('2026-11-22', [on('2026-11-22', 'piano', 'esther')]);
    final plan = s.planService(day, all: [day], teamIds: band);
    final keyboard = plan.picks.firstWhere((p) => p.positionId == 'keyboard');
    expect(keyboard.memberId, 'joe');
    expect(plan.picks.where((p) => p.positionId == 'piano'), isEmpty);
  });

  test('fills the hardest position first', () {
    // Sam is the only drummer but also plays bass; Ben plays bass only.
    final s = AutoScheduler(
      members: [person('sam', ['bass', 'drums']), person('ben', ['bass'])],
      blockouts: const [],
      config: const TeamConfig(),
    );
    final plan = s.planService(sunday('2026-11-22'), all: [sunday('2026-11-22')], teamIds: band);
    expect(plan.picks.firstWhere((p) => p.positionId == 'drums').memberId, 'sam');
    expect(plan.picks.firstWhere((p) => p.positionId == 'bass').memberId, 'ben');
  });

  test('rotates fairly across several Sundays', () {
    final s = AutoScheduler(
      members: [person('a', ['drums']), person('b', ['drums'])],
      blockouts: const [],
      config: const TeamConfig(),
    );
    final plans = s.planMany([sunday('2026-11-15'), sunday('2026-11-22'), sunday('2026-11-29'), sunday('2026-12-06')], teamIds: band);
    final drummers = [for (final p in plans) p.picks.firstWhere((x) => x.positionId == 'drums').memberId];
    expect(drummers.where((d) => d == 'a').length, 2);
    expect(drummers.where((d) => d == 'b').length, 2);
  });

  test('only fills teams the person running it can edit', () {
    final s = AutoScheduler(
      members: [person('nathan', ['sound']), person('isaac', ['drums'])],
      blockouts: const [],
      config: const TeamConfig(),
    );
    final plan = s.planService(sunday('2026-11-22'), all: [sunday('2026-11-22')], teamIds: {'sound'});
    expect(plan.picks.map((p) => p.positionId), ['sound']);
  });

  test('ignores people still waiting for approval', () {
    final s = AutoScheduler(
      members: [person('new', ['drums'], role: Role.pending)],
      blockouts: const [],
      config: const TeamConfig(),
    );
    final plan = s.planService(sunday('2026-11-22'), all: [sunday('2026-11-22')], teamIds: band);
    expect(plan.picks, isEmpty);
  });

  test('weekly repeating blockout covers the right Sundays only', () {
    const b = Blockout(id: 'x', memberId: 'm', start: '2026-11-15', end: '2026-11-15', every: 2);
    expect(b.covers('2026-11-15'), isTrue);
    expect(b.covers('2026-11-22'), isFalse);
    expect(b.covers('2026-11-29'), isTrue);
  });

  test('best replacement skips the person who declined and anyone serving', () {
    final s = AutoScheduler(
      members: [person('isaac', ['drums']), person('aaron', ['drums', 'cam']), person('tim', ['drums'])],
      blockouts: const [],
      config: const TeamConfig(),
    );
    final day = sunday('2026-11-15', [
      on('2026-11-15', 'drums', 'isaac', status: AssignmentStatus.declined),
      on('2026-11-15', 'cam1', 'aaron'),
    ]);
    final best = s.bestFor(day, all: [day], positionId: 'drums', slotIndex: 0);
    expect(best?.uid, 'tim');
  });
}
