import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/member.dart';
import '../../models/service_event.dart';
import '../roster/roster_data.dart';
import 'auto_preview_sheet.dart';
import 'service_detail_screen.dart';

/// List of upcoming Sundays. Leaders see drafts and can auto-schedule the next
/// four Sundays in one go; the Admin can add Sundays.
class ServicesScreen extends StatefulWidget {
  const ServicesScreen({super.key, required this.me});
  final AppUser me;

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  late final List<Stream<Object?>> _streams = RosterData.streamsFor(widget.me);
  static const _weeks = 4;

  Future<void> _addSunday(List<ServiceEvent> services) async {
    final last = services.isEmpty ? null : services.last.date;
    final next = last == null
        ? nextSundayOnOrAfter(DateTime.now())
        : nextSundayOnOrAfter(parseDay(last).add(const Duration(days: 1)));
    await repo.createService(next);
    if (mounted) showMessage(context, 'Added ${formatLong(next)} as a draft.');
  }

  Future<void> _autoSchedule(RosterData data) async {
    final me = widget.me;
    final upcoming = data.services.take(_weeks).toList();
    if (upcoming.isEmpty) {
      showMessage(context, 'Add some Sundays first.');
      return;
    }
    final ids = upcoming.map((s) => s.id).toSet();
    final inputs = data.inputs();
    final targets = inputs.where((r) => ids.contains(r.service.id)).toList();
    final plans = data.scheduler.planMany(targets, teamIds: me.editableTeamIds);
    final byId = {for (final s in upcoming) s.id: s};
    final apply = await showAutoPreview(
      context,
      title: 'Auto-schedule preview',
      subtitle: '${me.isAdmin ? 'All teams' : '${me.leadsLabel} only'} · ${upcoming.length} Sundays',
      sections: [
        for (final p in plans) AutoPreviewSection(title: formatLong(byId[p.serviceId]!.date), plan: p),
      ],
      nameOf: data.nameOf,
    );
    if (apply != true || !mounted) return;
    final n = await repo.applyPlans(plans, byId, me.uid);
    if (mounted) showMessage(context, 'Scheduled $n slots. Requests go out for published Sundays.');
  }

  @override
  Widget build(BuildContext context) => StreamsBuilder(
        streams: _streams,
        builder: (context, v) {
          final me = widget.me;
          final data = RosterData.fromValues(v);
          final mineByService = <String, List<String>>{};
          for (final a in data.recent.where((a) => a.memberId == me.uid)) {
            mineByService.putIfAbsent(a.serviceId, () => []).add(a.label);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              Row(children: [
                const Expanded(child: Text('Services', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800))),
                if (me.isAdmin)
                  FilledButton.tonalIcon(
                    onPressed: () => _addSunday(data.services),
                    icon: const Icon(Icons.add),
                    label: const Text('Add Sunday'),
                  ),
              ]),
              const Text('Every Sunday · Service 1 & 2 share one team', style: TextStyle(color: SssColors.textMuted)),
              const SizedBox(height: 16),
              if (me.isLeader) ...[
                InfoCard(
                  accent: true,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Row(children: [
                      Icon(Icons.auto_awesome, color: SssColors.accent),
                      SizedBox(width: 10),
                      Expanded(child: Text('Auto-schedule the next $_weeks Sundays', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                    ]),
                    const SizedBox(height: 6),
                    Text(
                      '${me.isAdmin ? 'All teams' : '${me.leadsLabel} only'}. Skips blockouts, one position per person, fair rotation. You see a preview first.',
                      style: const TextStyle(color: SssColors.textSecondary, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: () => _autoSchedule(data), child: const Text('Auto-schedule')),
                  ]),
                ),
                const SizedBox(height: 16),
              ],
              if (data.services.isEmpty)
                InfoCard(
                  child: Text(
                    me.isAdmin ? 'No Sundays yet. Tap “Add Sunday” to create the first one.' : 'No Sundays published yet.',
                    style: const TextStyle(color: SssColors.textMuted),
                  ),
                )
              else
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [
                    for (final s in data.services)
                      _ServiceTile(
                        service: s,
                        filled: data.recent.where((a) => a.serviceId == s.id).length,
                        mine: mineByService[s.id] ?? const [],
                        showCount: me.isLeader,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => ServiceDetailScreen(me: me, serviceId: s.id),
                        )),
                      ),
                  ]),
                ),
            ],
          );
        },
      );
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.service, required this.filled, required this.mine, required this.showCount, required this.onTap});
  final ServiceEvent service;
  final int filled;
  final List<String> mine;
  final bool showCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: SssColors.border))),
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
                Row(children: [
                  Text(formatLong(service.date), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  if (!service.published) ...[
                    const SizedBox(width: 8),
                    const _Pill('Draft'),
                  ],
                ]),
                if (showCount) Text('$filled people rostered', style: const TextStyle(color: SssColors.textMuted, fontSize: 12)),
                if (mine.isNotEmpty)
                  Text('You: ${mine.join(', ')}', style: const TextStyle(color: SssColors.accent, fontSize: 12, fontWeight: FontWeight.w600)),
              ]),
            ),
            const Icon(Icons.chevron_right, color: SssColors.textMuted),
          ]),
        ),
      );
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: SssColors.surface3, borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: SssColors.textSecondary)),
      );
}
