import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/catalog.dart';
import '../../models/member.dart';
import '../../models/service_event.dart';
import '../../scheduler/auto_scheduler.dart';
import '../manage/event_types_screen.dart';
import '../manage/team_sizes_screen.dart';
import '../roster/roster_data.dart';
import 'add_event_sheet.dart';
import 'auto_preview_sheet.dart';
import 'service_detail_screen.dart';

/// Upcoming Sundays and special events.
///  - Admin: plan the next 4 Sundays in one go (missing ones are added), then
///    publish all the drafts in one go. Add other events (Christmas, Youth
///    Night…) one at a time; each kind has its own teams.
///  - Team Lead: auto-schedule their own team on the Sundays the Admin added.
///  - Member: published Sundays, with their own positions highlighted.
class ServicesScreen extends StatefulWidget {
  const ServicesScreen({super.key, required this.me});
  final AppUser me;

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  late final List<Stream<Object?>> _streams = RosterData.streamsFor(widget.me);
  static const _weeks = 4;
  bool _busy = false;

  AppUser get me => widget.me;

  Future<void> _addEvent(List<ServiceEvent> services) async {
    final id = await showAddEventSheet(context, services: services);
    if (id == null || !mounted) return;
    showMessage(context, 'Added as a draft.');
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ServiceDetailScreen(me: me, serviceId: id)));
  }

  void _open(Widget screen) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  /// The Sundays to plan. The Admin gets the next 4 on the calendar (any that
  /// don't exist yet are added when the plan is saved); a Team Lead gets the
  /// next 4 the Admin has added.
  List<ServiceEvent> _targets(RosterData data) {
    if (!me.isAdmin) return data.services.take(_weeks).toList();
    final existing = {for (final s in data.services) if (s.isSunday) s.id: s};
    final first = parseDay(nextSundayOnOrAfter(DateTime.now()));
    final days = [for (var i = 0; i < _weeks; i++) dayKey(first.add(Duration(days: 7 * i)))];
    return [for (final day in days) existing[day] ?? ServiceEvent(id: day, date: day)];
  }

  Future<void> _plan(RosterData data) async {
    final targets = _targets(data);
    if (targets.isEmpty) {
      showMessage(context, 'The Admin hasn’t added any Sundays yet.');
      return;
    }
    final listed = data.services.map((s) => s.id).toSet();
    final added = targets.where((s) => !listed.contains(s.id)).toList();
    final known = {for (final r in data.inputs()) r.service.id: r};
    final plans = data.scheduler.planMany(
      [for (final s in targets) known[s.id] ?? RosterInput(s, const [])],
      teamIds: me.editableTeamIds,
    );
    final byId = {for (final s in targets) s.id: s};
    final ok = await showAutoPreview(
      context,
      title: me.isAdmin ? 'Plan the next $_weeks Sundays' : 'Auto-schedule preview',
      subtitle: '${me.isAdmin ? 'All teams' : '${me.leadsLabel} only'} · ${targets.length} Sundays'
          '${added.isEmpty ? '' : ' (${added.length} new)'}',
      sections: [
        for (final p in plans)
          if (byId[p.serviceId]! case final s)
            AutoPreviewSection(
              title: s.isSunday ? formatLong(s.date) : '${catalog.eventType(s.type).name} · ${formatShort(s.date)}',
              plan: p,
            ),
      ],
      nameOf: data.nameOf,
      emptyAction: added.isEmpty ? null : 'Just add the ${added.length == 1 ? 'Sunday' : '${added.length} Sundays'}',
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      for (final s in added) {
        await repo.createService(s.id);
      }
      final n = await repo.applyPlans(plans, byId, me.uid);
      if (!mounted) return;
      showMessage(
        context,
        n > 0
            ? 'Filled $n slots.${me.isAdmin ? ' Check the drafts, then publish.' : ''}'
            : 'Added ${added.length} Sundays. Set up what people can serve as in People to fill them.',
      );
    } catch (e) {
      if (mounted) showMessage(context, 'Couldn’t save the plan: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publishAll(List<ServiceEvent> drafts) async {
    final n = drafts.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Publish $n Sunday${n == 1 ? '' : 's'}?'),
        content: Text('${drafts.map((s) => formatShort(s.date)).join(', ')}.\n\n'
            'Members can then see ${n == 1 ? 'it' : 'them'}, and everyone rostered gets a request to accept.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Publish')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      for (final s in drafts) {
        await repo.publishService(s.id);
      }
      if (mounted) showMessage(context, 'Published $n Sunday${n == 1 ? '' : 's'} · requests sent.');
    } catch (e) {
      if (mounted) showMessage(context, 'Couldn’t publish: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamsBuilder(
        streams: _streams,
        builder: (context, v) {
          final data = RosterData.fromValues(v);
          final mineByService = <String, List<String>>{};
          for (final a in data.recent.where((a) => a.memberId == me.uid)) {
            mineByService.putIfAbsent(a.serviceId, () => []).add(a.label);
          }
          final drafts = data.services.where((s) => !s.published).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              Row(children: [
                const Expanded(child: Text('Services', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800))),
                if (me.isAdmin)
                  PopupMenuButton<Widget>(
                    tooltip: 'Set up teams and events',
                    icon: const Icon(Icons.tune),
                    onSelected: _open,
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: TeamSizesScreen(), child: Text('Team sizes')),
                      PopupMenuItem(value: EventTypesScreen(), child: Text('Event types & roles')),
                    ],
                  ),
              ]),
              Text('Sundays and special events', style: TextStyle(color: SssColors.textMuted)),
              const SizedBox(height: 16),
              if (me.isLeader) ...[
                _PlanCard(
                  me: me,
                  weeks: _weeks,
                  drafts: me.isAdmin ? drafts.length : 0,
                  busy: _busy,
                  onPlan: () => _plan(data),
                  onPublishAll: () => _publishAll(drafts),
                ),
                const SizedBox(height: 16),
              ],
              if (data.services.isEmpty)
                InfoCard(
                  child: Text(
                    me.isAdmin
                        ? 'No Sundays yet. Tap “Plan the next $_weeks Sundays” to add them.'
                        : me.isLead
                            ? 'The Admin hasn’t added any Sundays yet.'
                            : 'No Sundays published yet.',
                    style: TextStyle(color: SssColors.textMuted),
                  ),
                )
              else
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [
                    for (final s in data.services)
                      _ServiceTile(
                        service: s,
                        counts: me.isLeader
                            ? countRoster(s, data.recent, data.config, s.teams.where((t) => me.canEditTeam(t.id)))
                            : null,
                        mine: mineByService[s.id] ?? const [],
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => ServiceDetailScreen(me: me, serviceId: s.id),
                        )),
                      ),
                  ]),
                ),
              if (me.isAdmin) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _addEvent(data.services),
                    icon: const Icon(Icons.add),
                    label: const Text('Add a Sunday or event'),
                  ),
                ),
              ],
            ],
          );
        },
      );
}

/// The leader's main buttons: plan, then (Admin) publish.
class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.me,
    required this.weeks,
    required this.drafts,
    required this.busy,
    required this.onPlan,
    required this.onPublishAll,
  });
  final AppUser me;
  final int weeks;
  final int drafts;
  final bool busy;
  final VoidCallback onPlan;
  final VoidCallback onPublishAll;

  @override
  Widget build(BuildContext context) => InfoCard(
        accent: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            me.isAdmin
                ? 'Fills every empty slot fairly and skips blockouts. Any missing Sundays are added. You see a preview first.'
                : 'Fills the empty ${me.leadsLabel} slots fairly and skips blockouts. You see a preview first.',
            style: TextStyle(color: SssColors.textSecondary, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: busy ? null : onPlan,
            icon: const Icon(Icons.auto_awesome),
            label: Text(me.isAdmin ? 'Plan the next $weeks Sundays' : 'Auto-schedule the next $weeks Sundays'),
          ),
          if (drafts > 0) ...[
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Text(
              '$drafts draft${drafts == 1 ? '' : 's'} · members can’t see ${drafts == 1 ? 'it' : 'them'} yet',
              style: TextStyle(color: SssColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: busy ? null : onPublishAll, child: const Text('Publish all')),
          ],
        ]),
      );
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.service, required this.counts, required this.mine, required this.onTap});
  final ServiceEvent service;

  /// For leaders: how full the teams they can edit are.
  final RosterCounts? counts;
  final List<String> mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = counts;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: SssColors.border))),
        child: Row(children: [
          Container(
            width: 4,
            height: 48,
            decoration: BoxDecoration(
              color: mine.isNotEmpty ? SssColors.accent : SssColors.border,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(formatLong(service.date), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                if (!service.isSunday) _Pill(catalog.eventType(service.type).name, accent: true),
                if (!service.published) const _Pill('Draft'),
              ]),
              if (c != null)
                Text(
                  c.summary,
                  style: TextStyle(color: c.declined > 0 ? SssColors.dangerText : SssColors.textMuted, fontSize: 12),
                ),
              if (mine.isNotEmpty)
                Text('You: ${mine.join(', ')}', style: TextStyle(color: SssColors.accent, fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
          ),
          Icon(Icons.chevron_right, color: SssColors.textMuted),
        ]),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.accent = false});
  final String text;
  final bool accent;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: accent ? SssColors.accentSurface : SssColors.surface3,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(text,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: accent ? SssColors.accent : SssColors.textSecondary)),
      );
}
