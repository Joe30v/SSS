import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/assignment.dart';
import '../../models/catalog.dart';
import '../../models/member.dart';
import '../../models/service_event.dart';
import '../../models/team_config.dart';
import '../../scheduler/auto_scheduler.dart';
import '../roster/roster_data.dart';
import 'assign_sheet.dart';
import 'auto_preview_sheet.dart';

/// One Sunday's roster.
///  - Admin: every team; one card says what to do next (auto-fill, publish).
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
  bool _allTeams = false; // members only

  AppUser get me => widget.me;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Roster')),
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

    final teams = service.teams.where((t) {
      if (me.isLeader) return me.canEditTeam(t.id);
      return _allTeams || myTeams.contains(t.id);
    }).toList();
    final counts = countRoster(service, assignments, data.config, teams);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        Text(catalog.eventType(service.type).name.toUpperCase(),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1, color: SssColors.accent)),
        const SizedBox(height: 2),
        Text(formatLong(service.date), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Row(children: [
          _StatusPill(published: service.published),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              counts.summary,
              style: TextStyle(color: counts.declined > 0 ? SssColors.dangerText : SssColors.textMuted, fontSize: 13),
            ),
          ),
        ]),
        if (me.isLead)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Your team: ${me.leads.map((g) => groupById(g).name).join(' & ')}',
                style: TextStyle(color: SssColors.textMuted, fontSize: 13)),
          ),
        if (me.isLeader && (counts.empty > 0 || !service.published)) ...[
          const SizedBox(height: 14),
          _NextStep(
            me: me,
            empty: counts.empty,
            published: service.published,
            onAutoFill: () => _autoFill(service, assignments, data, teams.map((t) => t.id).toSet()),
            onPublish: () async {
              await repo.publishService(service.id);
              if (context.mounted) showMessage(context, 'Published · requests sent.');
            },
          ),
        ],
        if (service.notes.isNotEmpty) ...[
          const SizedBox(height: 12),
          InfoCard(child: Text(service.notes)),
        ],
        if (!me.isLeader) ...[
          const SizedBox(height: 14),
          Wrap(spacing: 8, children: [
            ChoiceChip(label: const Text('My teams'), selected: !_allTeams, onSelected: (_) => setState(() => _allTeams = false)),
            ChoiceChip(label: const Text('All teams'), selected: _allTeams, onSelected: (_) => setState(() => _allTeams = true)),
          ]),
        ],
        const SizedBox(height: 14),
        if (teams.isEmpty)
          InfoCard(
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
          color: published ? SssColors.acceptedSurface : SssColors.surface3,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          published ? 'Published' : 'Draft',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: published ? SssColors.accepted : SssColors.textSecondary),
        ),
      );
}

/// What a leader should do next on this Sunday: fill it, then (Admin) publish it.
class _NextStep extends StatelessWidget {
  const _NextStep({required this.me, required this.empty, required this.published, required this.onAutoFill, required this.onPublish});
  final AppUser me;
  final int empty;
  final bool published;
  final VoidCallback onAutoFill;
  final VoidCallback onPublish;

  @override
  Widget build(BuildContext context) {
    // The button gets its own full-width line, so it never squeezes the text
    // (or runs off the card) with large text sizes on the phone.
    Widget row(IconData icon, String title, String detail, Widget? button) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: SssColors.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(detail, style: TextStyle(color: SssColors.textSecondary, fontSize: 13)),
              ]),
            ),
          ]),
          if (button != null) ...[const SizedBox(height: 10), button],
        ]);

    return InfoCard(
      accent: true,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (empty > 0)
          row(
            Icons.auto_awesome,
            '$empty empty slot${empty == 1 ? '' : 's'}',
            'Picks free people fairly. Preview first.',
            FilledButton(onPressed: onAutoFill, child: const Text('Auto-fill')),
          ),
        if (empty > 0 && !published) const Divider(height: 24),
        if (!published)
          row(
            Icons.visibility_off_outlined,
            'Draft',
            me.isAdmin ? 'Members can’t see it until you publish.' : 'Only the Admin can publish it.',
            me.isAdmin
                ? (empty > 0
                    ? OutlinedButton(onPressed: onPublish, child: const Text('Publish'))
                    : FilledButton(onPressed: onPublish, child: const Text('Publish')))
                : null,
          ),
      ]),
    );
  }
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
    final where = <String, List<String>>{};
    for (final a in bySlot.values) {
      where.putIfAbsent(a.memberId, () => []).add(a.label);
    }
    final counts = countRoster(service, bySlot.values, data.config, [team]);
    final rows = <Widget>[];
    for (final p in team.positions) {
      final limits = data.config.limitsFor(p);
      final count = service.slotCount(p, data.config);
      // Only positions that can change size get a header, with − / +.
      if (canEdit && limits.min < limits.max) {
        rows.add(_SizeHeader(
          label: p.label,
          count: count,
          onRemove: count > limits.min
              ? () async {
                  if (bySlot.containsKey(Assignment.docIdFor(p.id, count - 1))) {
                    await repo.clearSlot(service.id, p.id, count - 1);
                  }
                  await repo.setSlotCount(service.id, p.id, count - 1);
                }
              : null,
          onAdd: count < limits.max ? () => repo.setSlotCount(service.id, p.id, count + 1) : null,
        ));
      }
      for (var i = 0; i < count; i++) {
        final a = bySlot[Assignment.docIdFor(p.id, i)];
        final warnings = <String>[];
        if (a != null) {
          if (data.scheduler.blockedOn(a.memberId, service.date) != null) warnings.add('Blocked out this date');
          final others = (where[a.memberId] ?? const []).where((l) => l != a.label).toList();
          if (others.isNotEmpty) warnings.add('Also on ${others.join(', ')}');
        }
        final you = a?.memberId == me.uid;
        rows.add(ListTile(
          shape: Border(top: BorderSide(color: SssColors.border)),
          onTap: canEdit ? () => onTapSlot(p, i) : null,
          minLeadingWidth: 96,
          leading: SizedBox(
            width: 96,
            child: Text(p.slotLabel(i, count),
                maxLines: 2, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: SssColors.textMuted)),
          ),
          title: Text(
            a == null ? (canEdit ? 'Tap to assign' : 'Not filled yet') : '${data.nameOf(a.memberId)}${you ? ' (you)' : ''}',
            style: TextStyle(
              color: a == null ? SssColors.textMuted : (you ? SssColors.accent : SssColors.text),
              fontWeight: a == null ? FontWeight.w400 : FontWeight.w600,
            ),
          ),
          subtitle: warnings.isEmpty ? null : Text(warnings.join(' · '), style: TextStyle(color: SssColors.waiting, fontSize: 12)),
          trailing: a != null
              ? StatusIcon(a.status)
              : canEdit
                  ? Icon(Icons.add_circle_outline, color: SssColors.textMuted, size: 20)
                  : null,
        ));
        if (a != null && canEdit && a.status == AssignmentStatus.declined) {
          rows.add(Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Align(
              alignment: Alignment.centerRight,
              child: FilledButton(onPressed: () => onReplace(p, i), child: const Text('Find a replacement')),
            ),
          ));
        }
      }
    }

    final full = counts.empty == 0 && counts.declined == 0;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Row(children: [
            Expanded(child: Text(team.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
            Text(
              '${counts.filled}/${counts.slots}',
              style: TextStyle(fontWeight: FontWeight.w700, color: full ? SssColors.accepted : SssColors.textMuted),
            ),
          ]),
        ),
        ...rows,
      ]),
    );
  }
}

/// "FL · 3 people   − +" above a position whose size can change this Sunday.
class _SizeHeader extends StatelessWidget {
  const _SizeHeader({required this.label, required this.count, required this.onRemove, required this.onAdd});
  final String label;
  final int count;
  final VoidCallback? onRemove;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => Container(
        color: SssColors.surface2,
        padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(children: [
          Expanded(
            child: Text('$label · $count ${count == 1 ? 'person' : 'people'}',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: SssColors.textSecondary)),
          ),
          IconButton(
            tooltip: 'Remove a slot',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove, size: 18),
            onPressed: onRemove,
          ),
          IconButton(
            tooltip: 'Add a slot',
            visualDensity: VisualDensity.compact,
            color: SssColors.accent,
            icon: const Icon(Icons.add, size: 18),
            onPressed: onAdd,
          ),
        ]),
      );
}
