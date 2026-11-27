import '../../core/dates.dart';
import '../../data/deps.dart';
import '../../models/assignment.dart';
import '../../models/blockout.dart';
import '../../models/member.dart';
import '../../models/service_event.dart';
import '../../models/team_config.dart';
import '../../scheduler/auto_scheduler.dart';

/// Everything a leader needs to schedule: people, blockouts, team sizes,
/// and recent / upcoming rosters (for fair rotation).
class RosterData {
  RosterData({
    required this.members,
    required this.blockouts,
    required this.config,
    required this.recent,
    required this.services,
  }) : membersById = {for (final m in members) m.uid: m};

  final List<AppUser> members;
  final Map<String, AppUser> membersById;
  final List<Blockout> blockouts;
  final TeamConfig config;

  /// Assignments from about 5 weeks ago onwards, across all Sundays.
  final List<Assignment> recent;
  final List<ServiceEvent> services;

  AutoScheduler get scheduler => AutoScheduler(members: members, blockouts: blockouts, config: config);

  String nameOf(String uid) => membersById[uid]?.name ?? 'Removed member';

  /// Every known Sunday with its roster. [override] replaces one Sunday's
  /// roster with fresher data (the screen you're on).
  List<RosterInput> inputs({ServiceEvent? overrideService, List<Assignment>? overrideAssignments}) {
    final byService = <String, List<Assignment>>{};
    for (final a in recent) {
      byService.putIfAbsent(a.serviceId, () => []).add(a);
    }
    final list = [
      for (final s in services)
        if (s.id != overrideService?.id) RosterInput(s, byService[s.id] ?? const []),
    ];
    // Past Sundays still count towards rotation even though they aren't listed.
    final listed = services.map((s) => s.id).toSet();
    for (final e in byService.entries) {
      if (listed.contains(e.key) || e.key == overrideService?.id) continue;
      final first = e.value.first;
      list.add(RosterInput(ServiceEvent(id: e.key, date: first.date, published: true), e.value));
    }
    if (overrideService != null) list.add(RosterInput(overrideService, overrideAssignments ?? const []));
    return list;
  }

  /// Loads the data once (for one-off actions like "Find a replacement").
  static Future<RosterData> load() async {
    final from = dayKey(DateTime.now().subtract(const Duration(days: 35)));
    final results = await Future.wait<Object?>([
      repo.watchMembers().first,
      repo.watchAllBlockouts().first,
      repo.watchTeamConfig().first,
      repo.watchAssignmentsFrom(from).first,
      repo.watchServices(includeDrafts: true).first,
    ]);
    return RosterData(
      members: results[0] as List<AppUser>,
      blockouts: results[1] as List<Blockout>,
      config: results[2] as TeamConfig,
      recent: results[3] as List<Assignment>,
      services: results[4] as List<ServiceEvent>,
    );
  }

  /// Live streams for leaders. Members get empty lists for the parts the
  /// security rules don't let them read.
  static List<Stream<Object?>> streamsFor(AppUser me) {
    final from = dayKey(DateTime.now().subtract(const Duration(days: 35)));
    return [
      repo.watchMembers(),
      me.isLeader ? repo.watchAllBlockouts() : Stream.value(const <Blockout>[]),
      repo.watchTeamConfig(),
      me.isLeader ? repo.watchAssignmentsFrom(from) : Stream.value(const <Assignment>[]),
      repo.watchServices(includeDrafts: me.isLeader),
    ];
  }

  static RosterData fromValues(List<Object?> v) => RosterData(
        members: v[0] as List<AppUser>,
        blockouts: v[1] as List<Blockout>,
        config: v[2] as TeamConfig,
        recent: v[3] as List<Assignment>,
        services: v[4] as List<ServiceEvent>,
      );
}

/// One tap: pick the best free person for a slot and send them a request.
/// Returns a message to show the user.
Future<String> findReplacement({
  required AppUser me,
  required String serviceId,
  required String positionId,
  required int slotIndex,
}) async {
  final data = await RosterData.load();
  final service = data.services.firstWhere((s) => s.id == serviceId);
  final current = await repo.watchAssignments(serviceId).first;
  final best = data.scheduler.bestFor(
    RosterInput(service, current),
    all: data.inputs(overrideService: service, overrideAssignments: current),
    positionId: positionId,
    slotIndex: slotIndex,
  );
  final label = positionById(positionId).position.label;
  if (best == null) return 'No one is free for $label on ${formatShort(service.date)}.';
  await repo.assign(service: service, positionId: positionId, slotIndex: slotIndex, memberId: best.uid, byUid: me.uid);
  return 'Asked ${best.name} to cover $label on ${formatShort(service.date)}.';
}
