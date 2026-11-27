import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/assignment.dart';
import '../../models/member.dart';
import '../../models/service_event.dart';
import '../../models/team_config.dart';
import '../../scheduler/auto_scheduler.dart';
import '../roster/roster_data.dart';
import 'assign_sheet.dart';
import 'auto_preview_sheet.dart';

/// One Sunday's roster.
///  - Admin: every team, with a team filter, can publish drafts.
///  - Team Lead: only the teams they lead.
///  - Member: "My teams" first, "All teams" view-only.
class ServiceDetailScreen extends StatefulWidget {
  const ServiceDetailScreen({super.key, required this.me, required this.serviceId});
  final AppUser me;
  final String serviceId;

  @override
  State<ServiceDetailScreen> createState() => _ServiceDetailScreenState();
}

class _ServiceDetailScreenState extends State<ServiceDetailScreen> {
  late final List<Stream<Object?>> _streams = [
    repo.watchService(widget.serviceId),
    repo.watchAssignments(widget.serviceId),
    ...RosterData.streamsFor(widget.me),
  ];
  String? _filter; // 'all', 'mine' or a group id

  AppUser get me => widget.me;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Sunday Service')),
        body: StreamsBuilder(
          streams: _streams,
          builder: (context, v) {
            final service = v[0] as ServiceEvent?;
            if (service == null) return const ErrorView(error: 'This Sunday was removed.');
            final assignments = v[1] as List<Assignment>;
            final data = RosterData.fromValues(v.sublist(2));
            return _body(context, service, assignments, data);
          },
        ),
      );

  Widget _body(BuildContext context, ServiceEvent service, List<Assignment> assignments, RosterData data) {
    final bySlot = {for (final a in assignments) a.docId: a};
    final myTeams = assignments.where((a) => a.memberId == me.uid).map((a) => a.teamId).toSet();
    final filter = _filter ?? (me.isAdmin ? 'all' : 'mine');

    bool visible(TeamDef t) {
      if (me.isLead) return me.canEditTeam(t.id);
      if (filter == 'all') return true;
      if (filter == 'mine') return myTeams.contains(t.id);
      return t.groupId == filter;
    }

    final teams = kTeams.where(visible).toList();
    final editable = teams.where((t) => me.canEditTeam(t.id)).map((t) => t.id).toSet();

    var accepted = 0, declined = 0, waiting = 0, empty = 0, emptyEditable = 0;
    for (final t in teams) {
      for (final p in t.positions) {
        final n = service.slotCount(p, data.config);
        for (var i = 0; i < n; i++) {
          final a = bySlot[Assignment.docIdFor(p.id, i)];
          if (a == null) {
            empty++;
            if (editable.contains(t.id)) emptyEditable++;
          } else if (a.status == AssignmentStatus.accepted) {
            accepted++;
          } else if (a.status == AssignmentStatus.declined) {
            declined++;
          } else {
            waiting++;
          }
        }
      }
    }

    final filters = me.isLead
        ? const <(String, String)>[]
        : me.isAdmin
            ? [('all', 'All'), for (final g in kGroups) (g.id, g.short)]
            : const [('mine', 'My teams'), ('all', 'All teams')];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        Text(formatLong(service.date), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Row(children: [
          _StatusPill(published: service.published),
          const SizedBox(width: 8),
          const Text('Service 1 & 2 · one team', style: TextStyle(color: SssColors.textMuted, fontSize: 13)),
        ]),
        const SizedBox(height: 8),
        _Totals(accepted: accepted, declined: declined, waiting: waiting, empty: empty),
        if (!service.published && me.isLeader) ...[
          const SizedBox(height: 12),
          InfoCard(
            accent: true,
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Row(children: [
              Expanded(
                child: Text(
                  me.isAdmin ? 'Draft · members can’t see this roster yet.' : 'Draft · only the Admin can publish this roster.',
                  style: const TextStyle(color: SssColors.textSecondary, fontSize: 13),
                ),
              ),
              if (me.isAdmin)
                FilledButton(
                  onPressed: () async {
                    await repo.publishService(service.id);
                    if (context.mounted) showMessage(context, 'Roster published · requests sent.');
                  },
                  child: const Text('Publish'),
                ),
            ]),
          ),
        ],
        const SizedBox(height: 14),
        if (filters.isNotEmpty)
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final f in filters)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(f.$2),
                      selected: filter == f.$1,
                      onSelected: (_) => setState(() => _filter = f.$1),
                    ),
                  ),
              ],
            ),
          ),
        if (me.isLead)
          InfoCard(
            accent: true,
            padding: const EdgeInsets.all(12),
            child: Text(
              'Showing your team only: ${me.leads.map((g) => groupById(g).name).join(' & ')}. Other teams are managed by their own leads.',
              style: const TextStyle(color: SssColors.textSecondary, fontSize: 13),
            ),
          ),
        if (me.isLeader && emptyEditable > 0) ...[
          const SizedBox(height: 12),
          InfoCard(
            accent: true,
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Row(children: [
              const Icon(Icons.auto_awesome, color: SssColors.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$emptyEditable empty slot${emptyEditable == 1 ? '' : 's'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  const Text('Skips blockouts · one position per person', style: TextStyle(color: SssColors.textSecondary, fontSize: 12)),
                ]),
              ),
              FilledButton(
                onPressed: () => _autoFill(service, assignments, data, editable),
                child: const Text('Auto-fill'),
              ),
            ]),
          ),
        ],
        if (service.notes.isNotEmpty) ...[
          const SizedBox(height: 12),
          InfoCard(child: Text(service.notes)),
        ],
        const SizedBox(height: 14),
        if (teams.isEmpty)
          const InfoCard(
            child: Text('You’re not on any team this Sunday. Tap “All teams” to see the full roster.',
                style: TextStyle(color: SssColors.textMuted)),
          ),
        for (final t in teams) ...[
          _TeamCard(
            team: t,
            service: service,
            bySlot: bySlot,
            data: data,
            canEdit: me.canEditTeam(t.id),
            me: me,
            onTapSlot: (p, i) => _openAssign(service, assignments, data, p, i),
            onReplace: (p, i) => _replace(service, p, i),
          ),
          const SizedBox(height: 14),
        ],
      ],
    );
  }

  Future<void> _openAssign(ServiceEvent service, List<Assignment> assignments, RosterData data, PositionDef p, int i) async {
    await showAssignSheet(
      context,
      me: me,
      service: service,
      assignments: assignments,
      data: data,
      position: p,
      slotIndex: i,
    );
  }

  Future<void> _replace(ServiceEvent service, PositionDef p, int i) async {
    final msg = await findReplacement(me: me, serviceId: service.id, positionId: p.id, slotIndex: i);
    if (mounted) showMessage(context, msg);
  }

  Future<void> _autoFill(ServiceEvent service, List<Assignment> assignments, RosterData data, Set<String> teamIds) async {
    final plan = data.scheduler.planService(
      RosterInput(service, assignments),
      all: data.inputs(overrideService: service, overrideAssignments: assignments),
      teamIds: teamIds,
    );
    final ok = await showAutoPreview(
      context,
      title: 'Auto-fill preview',
      subtitle: formatLong(service.date),
      sections: [AutoPreviewSection(title: formatLong(service.date), plan: plan)],
      nameOf: data.nameOf,
    );
    if (ok != true || !mounted) return;
    final n = await repo.applyPlans([plan], {service.id: service}, me.uid);
    if (mounted) showMessage(context, service.published ? 'Filled $n slots · requests sent.' : 'Filled $n slots in the draft.');
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.published});
  final bool published;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: published ? const Color(0xFF1B3328) : SssColors.surface3,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          published ? 'Published' : 'Draft',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: published ? SssColors.accepted : SssColors.textSecondary),
        ),
      );
}

class _Totals extends StatelessWidget {
  const _Totals({required this.accepted, required this.declined, required this.waiting, required this.empty});
  final int accepted, declined, waiting, empty;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 14, crossAxisAlignment: WrapCrossAlignment.center, children: [
        _count(const StatusIcon(AssignmentStatus.accepted, size: 16), accepted, SssColors.accepted),
        _count(const StatusIcon(AssignmentStatus.declined, size: 16), declined, SssColors.declined),
        _count(const StatusIcon(AssignmentStatus.pending, size: 16), waiting, SssColors.waiting),
        Text(empty == 0 ? 'All filled' : '$empty empty', style: const TextStyle(color: SssColors.textMuted, fontSize: 13)),
      ]);

  Widget _count(Widget icon, int n, Color c) => Row(mainAxisSize: MainAxisSize.min, children: [
        icon,
        const SizedBox(width: 4),
        Text('$n', style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 13)),
      ]);
}

class _TeamCard extends StatelessWidget {
  const _TeamCard({
    required this.team,
    required this.service,
    required this.bySlot,
    required this.data,
    required this.canEdit,
    required this.me,
    required this.onTapSlot,
    required this.onReplace,
  });

  final TeamDef team;
  final ServiceEvent service;
  final Map<String, Assignment> bySlot;
  final RosterData data;
  final bool canEdit;
  final AppUser me;
  final void Function(PositionDef p, int i) onTapSlot;
  final void Function(PositionDef p, int i) onReplace;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    final where = <String, List<String>>{};
    for (final a in bySlot.values) {
      where.putIfAbsent(a.memberId, () => []).add(a.label);
    }
    for (final p in team.positions) {
      final limits = data.config.limitsFor(p);
      final count = service.slotCount(p, data.config);
      if (team.positions.length > 1 || limits.max > 1) {
        rows.add(Container(
          color: SssColors.surface2,
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          constraints: const BoxConstraints(minHeight: 40),
          child: Row(children: [
            Text(p.label.toUpperCase(),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: SssColors.textSecondary, letterSpacing: 0.6)),
            if (limits.max > 1) ...[
              const SizedBox(width: 8),
              Text('${limits.min}–${limits.max} people', style: const TextStyle(fontSize: 11, color: SssColors.textMuted)),
            ],
            const Spacer(),
            if (canEdit && count > limits.min)
              IconButton(
                tooltip: 'Remove a slot',
                icon: const Icon(Icons.remove, size: 18),
                onPressed: () async {
                  final last = bySlot[Assignment.docIdFor(p.id, count - 1)];
                  if (last != null) await repo.clearSlot(service.id, p.id, count - 1);
                  await repo.setSlotCount(service.id, p.id, count - 1);
                },
              ),
            if (canEdit && count < limits.max)
              IconButton(
                tooltip: 'Add a slot',
                icon: const Icon(Icons.add, size: 18, color: SssColors.accent),
                onPressed: () => repo.setSlotCount(service.id, p.id, count + 1),
              ),
          ]),
        ));
      }
      for (var i = 0; i < count; i++) {
        final a = bySlot[Assignment.docIdFor(p.id, i)];
        final numbered = p.numbering != SlotNumbering.none && (p.numbering == SlotNumbering.always || count > 1);
        final warnings = <String>[];
        if (a != null) {
          if (data.scheduler.blockedOn(a.memberId, service.date) != null) warnings.add('Blocked out this date');
          final others = (where[a.memberId] ?? const []).where((l) => l != a.label).toList();
          if (others.isNotEmpty) warnings.add('Also on ${others.join(', ')}');
        }
        rows.add(ListTile(
          shape: const Border(top: BorderSide(color: SssColors.border)),
          enabled: true,
          onTap: canEdit ? () => onTapSlot(p, i) : null,
          leading: a == null
              ? Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: SssColors.borderStrong)),
                )
              : Initials(data.membersById[a.memberId]?.initials ?? '?', you: a.memberId == me.uid),
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (numbered)
              Text(p.slotLabel(i, count),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: SssColors.textMuted)),
            Text(
              a == null
                  ? (canEdit ? 'Empty · tap to assign' : 'Not filled yet')
                  : '${data.nameOf(a.memberId)}${a.memberId == me.uid ? ' (you)' : ''}',
              style: TextStyle(color: a == null ? SssColors.textMuted : SssColors.text),
            ),
          ]),
          subtitle: warnings.isEmpty ? null : Text(warnings.join(' · '), style: const TextStyle(color: SssColors.waiting, fontSize: 12)),
          trailing: a == null ? null : StatusIcon(a.status),
        ));
        if (a != null && canEdit && a.status == AssignmentStatus.declined) {
          rows.add(Padding(
            padding: const EdgeInsets.fromLTRB(68, 0, 16, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(onPressed: () => onReplace(p, i), child: const Text('Find a replacement')),
            ),
          ));
        }
      }
    }

    final counts = <AssignmentStatus, int>{};
    var empty = 0;
    for (final p in team.positions) {
      for (var i = 0; i < service.slotCount(p, data.config); i++) {
        final a = bySlot[Assignment.docIdFor(p.id, i)];
        if (a == null) {
          empty++;
        } else {
          counts[a.status] = (counts[a.status] ?? 0) + 1;
        }
      }
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(team.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              if (!canEdit && me.isLeader)
                const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.lock_outline, size: 14, color: SssColors.textMuted),
                  SizedBox(width: 4),
                  Text('View only', style: TextStyle(fontSize: 11, color: SssColors.textMuted)),
                ]),
            ]),
            const SizedBox(height: 6),
            _Totals(
              accepted: counts[AssignmentStatus.accepted] ?? 0,
              declined: counts[AssignmentStatus.declined] ?? 0,
              waiting: counts[AssignmentStatus.pending] ?? 0,
              empty: empty,
            ),
          ]),
        ),
        ...rows,
      ]),
    );
  }
}
