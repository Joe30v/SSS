import '../models/assignment.dart';
import '../models/blockout.dart';
import '../models/catalog.dart';
import '../models/member.dart';
import '../models/service_event.dart';
import '../models/team_config.dart';

/// A Sunday and who is already on it.
class RosterInput {
  const RosterInput(this.service, this.assignments);
  final ServiceEvent service;
  final List<Assignment> assignments;
}

class PlannedPick {
  const PlannedPick({
    required this.serviceId,
    required this.positionId,
    required this.slotIndex,
    required this.memberId,
    required this.label,
    required this.teamShort,
    required this.reason,
  });
  final String serviceId;
  final String positionId;
  final int slotIndex;
  final String memberId;
  final String label;
  final String teamShort;
  final String reason;
}

class UnfilledSlot {
  const UnfilledSlot({
    required this.serviceId,
    required this.positionId,
    required this.slotIndex,
    required this.label,
    required this.teamShort,
    required this.reason,
  });
  final String serviceId;
  final String positionId;
  final int slotIndex;
  final String label;
  final String teamShort;
  final String reason;
}

class ServicePlan {
  const ServicePlan(this.serviceId, this.picks, this.unfilled);
  final String serviceId;
  final List<PlannedPick> picks;
  final List<UnfilledSlot> unfilled;
}

class _OpenSlot {
  _OpenSlot(this.team, this.position, this.index, this.count, this.order);
  final TeamDef team;
  final PositionDef position;
  final int index;
  final int count;
  final int order;
  int candidates = 0;
}

/// Fills empty roster slots automatically.
///
/// Rules (the same ones shown to leaders in the app):
///  1. Only people who can serve that position.
///  2. Never anyone blocked out on that date.
///  3. Never two positions for one person on the same Sunday.
///  4. Whoever has served the fewest Sundays goes first (fair rotation).
///  5. The hardest positions to fill are filled first, so the only drummer
///     isn't used up on something else.
/// It only fills empty slots: anyone already rostered is kept.
class AutoScheduler {
  AutoScheduler({
    required List<AppUser> members,
    required this.blockouts,
    required this.config,
  }) : members = members.where((m) => m.isApproved).toList();

  final List<AppUser> members;
  final List<Blockout> blockouts;
  final TeamConfig config;

  Blockout? blockedOn(String memberId, String day) {
    for (final b in blockouts) {
      if (b.memberId == memberId && b.covers(day)) return b;
    }
    return null;
  }

  /// How many other Sundays each person is on (declined requests don't count).
  Map<String, int> _load(List<RosterInput> all, String exceptServiceId) {
    final load = <String, int>{};
    for (final r in all) {
      if (r.service.id == exceptServiceId) continue;
      for (final a in r.assignments) {
        if (a.status == AssignmentStatus.declined) continue;
        load[a.memberId] = (load[a.memberId] ?? 0) + 1;
      }
    }
    return load;
  }

  int _byLoadThenName(AppUser a, AppUser b, Map<String, int> load) {
    final c = (load[a.uid] ?? 0).compareTo(load[b.uid] ?? 0);
    return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }

  /// Plans one Sunday. [all] is every Sunday you know about (for fair rotation).
  /// [teamIds] limits it to the teams the person running it can edit.
  ServicePlan planService(RosterInput target, {required List<RosterInput> all, required Set<String> teamIds}) {
    final day = target.service.date;
    final used = {for (final a in target.assignments) a.memberId};
    final taken = {for (final a in target.assignments) a.docId};
    final load = _load(all, target.service.id);

    final open = <_OpenSlot>[];
    var order = 0;
    // Only the teams and positions used at this kind of event.
    for (final team in target.service.teams) {
      for (final p in team.positions) {
        final count = target.service.slotCount(p, config);
        for (var i = 0; i < count; i++) {
          order++;
          if (!teamIds.contains(team.id)) continue;
          if (taken.contains(Assignment.docIdFor(p.id, i))) continue;
          open.add(_OpenSlot(team, p, i, count, order));
        }
      }
    }

    List<AppUser> eligible(_OpenSlot s) => members
        .where((m) => m.canServe(s.position) && !used.contains(m.uid) && blockedOn(m.uid, day) == null)
        .toList();

    for (final s in open) {
      s.candidates = eligible(s).length;
    }
    open.sort((a, b) => a.candidates != b.candidates ? a.candidates.compareTo(b.candidates) : a.order.compareTo(b.order));

    final picks = <PlannedPick>[];
    final unfilled = <UnfilledSlot>[];
    for (final s in open) {
      final label = s.position.slotLabel(s.index, s.count);
      final options = eligible(s)..sort((a, b) => _byLoadThenName(a, b, load));
      if (options.isNotEmpty) {
        final m = options.first;
        final before = load[m.uid] ?? 0;
        used.add(m.uid);
        load[m.uid] = before + 1;
        picks.add(PlannedPick(
          serviceId: target.service.id,
          positionId: s.position.id,
          slotIndex: s.index,
          memberId: m.uid,
          label: label,
          teamShort: s.team.short,
          reason: before == 0 ? 'Available · not on any other Sunday yet' : 'Available · on $before other Sunday${before == 1 ? '' : 's'}',
        ));
      } else {
        unfilled.add(UnfilledSlot(
          serviceId: target.service.id,
          positionId: s.position.id,
          slotIndex: s.index,
          label: label,
          teamShort: s.team.short,
          reason: _whyUnfilled(s.position, day, used),
        ));
      }
    }
    int pos(String id, int i) => _orderOf(id, i);
    picks.sort((a, b) => pos(a.positionId, a.slotIndex).compareTo(pos(b.positionId, b.slotIndex)));
    unfilled.sort((a, b) => pos(a.positionId, a.slotIndex).compareTo(pos(b.positionId, b.slotIndex)));
    return ServicePlan(target.service.id, picks, unfilled);
  }

  /// Plans several Sundays in date order. Each Sunday's picks count towards
  /// the next one's rotation, so the same people don't serve every week.
  List<ServicePlan> planMany(List<RosterInput> services, {required Set<String> teamIds}) {
    final working = [for (final r in services) RosterInput(r.service, List.of(r.assignments))]
      ..sort((a, b) => a.service.date.compareTo(b.service.date));
    final plans = <ServicePlan>[];
    for (var k = 0; k < working.length; k++) {
      final target = working[k];
      final plan = planService(target, all: working, teamIds: teamIds);
      plans.add(plan);
      final found = <Assignment>[
        for (final p in plan.picks)
          Assignment(
            serviceId: target.service.id,
            date: target.service.date,
            teamId: positionById(p.positionId).team.id,
            groupId: positionById(p.positionId).team.groupId,
            positionId: p.positionId,
            slotIndex: p.slotIndex,
            memberId: p.memberId,
          ),
      ];
      working[k] = RosterInput(target.service, [...target.assignments, ...found]);
    }
    return plans;
  }

  /// Best free person for one slot (for "Find a replacement" and "Auto-pick").
  AppUser? bestFor(RosterInput target, {required List<RosterInput> all, required String positionId, required int slotIndex}) {
    final p = positionById(positionId).position;
    final current = target.assignments.where((a) => a.positionId == positionId && a.slotIndex == slotIndex);
    final currentId = current.isEmpty ? null : current.first.memberId;
    final used = {for (final a in target.assignments) a.memberId};
    final load = _load(all, target.service.id);
    final options = members
        .where((m) => m.canServe(p) && !used.contains(m.uid) && m.uid != currentId && blockedOn(m.uid, target.service.date) == null)
        .toList()
      ..sort((a, b) => _byLoadThenName(a, b, load));
    return options.isEmpty ? null : options.first;
  }

  String _whyUnfilled(PositionDef p, String day, Set<String> used) {
    final qualified = members.where((m) => m.canServe(p)).toList();
    if (qualified.isEmpty) return 'No one is set up for this position yet.';
    final reasons = <String>[];
    for (final m in qualified) {
      final b = blockedOn(m.uid, day);
      if (b != null) {
        reasons.add('${m.name} is blocked out');
      } else if (used.contains(m.uid)) {
        reasons.add('${m.name} is already serving');
      }
    }
    final more = reasons.length > 2 ? '; +${reasons.length - 2} more' : '';
    return 'No one free. ${reasons.take(2).join('; ')}$more.';
  }

  static int _orderOf(String positionId, int slotIndex) {
    var n = 0;
    for (final t in catalog.allTeams) {
      for (final p in t.positions) {
        if (p.id == positionId) return n * 100 + slotIndex;
        n++;
      }
    }
    return 1 << 30;
  }
}
