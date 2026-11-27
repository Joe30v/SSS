import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/assignment.dart';
import '../../models/member.dart';
import '../../models/team_config.dart';
import '../roster/roster_data.dart';
import '../services/service_detail_screen.dart';

/// Home: requests waiting for you, your upcoming Sundays, and — for leaders —
/// "Sudden changes" (people in your teams who can't make it).
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key, required this.me});
  final AppUser me;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  late final List<Stream<Object?>> _streams = [
    repo.watchMyAssignments(widget.me.uid),
    widget.me.isLeader ? repo.watchAssignmentsFrom(todayKey()) : Stream.value(const <Assignment>[]),
    widget.me.isLeader ? repo.watchMembers() : Stream.value(const <AppUser>[]),
  ];

  @override
  Widget build(BuildContext context) => StreamsBuilder(
        streams: _streams,
        builder: (context, v) {
          final me = widget.me;
          final today = todayKey();
          final mine = (v[0] as List<Assignment>).where((a) => a.date.compareTo(today) >= 0).toList();
          final names = {for (final m in v[2] as List<AppUser>) m.uid: m.name};
          final changes = (v[1] as List<Assignment>)
              .where((a) => a.status == AssignmentStatus.declined && me.canEditTeam(a.teamId))
              .toList()
            ..sort((a, b) => a.date.compareTo(b.date));
          final pending = mine.where((a) => a.status == AssignmentStatus.pending).toList();
          final upcoming = mine.where((a) => a.status != AssignmentStatus.declined).toList();
          final firstName = me.name.split(' ').first;

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              Text('Hi, $firstName', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(
                pending.isEmpty
                    ? 'You’re all caught up.'
                    : 'You have ${pending.length} request${pending.length == 1 ? '' : 's'} waiting for an answer.',
                style: const TextStyle(color: SssColors.textMuted),
              ),
              const SizedBox(height: 20),
              if (changes.isNotEmpty) ...[
                SectionLabel('Sudden changes · ${changes.length}', color: SssColors.dangerText),
                for (final a in changes) ...[_ChangeCard(me: me, a: a, name: names[a.memberId] ?? 'Someone'), const SizedBox(height: 10)],
                const SizedBox(height: 10),
              ],
              if (pending.isNotEmpty) ...[
                const SectionLabel('Needs your answer'),
                for (final a in pending) ...[_RequestCard(a: a), const SizedBox(height: 10)],
                const SizedBox(height: 10),
              ],
              const SectionLabel('Upcoming'),
              if (upcoming.isEmpty)
                const InfoCard(child: Text('You’re not on any upcoming Sunday yet.', style: TextStyle(color: SssColors.textMuted)))
              else
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [
                    for (final a in upcoming)
                      ListTile(
                        leading: _DateBadge(a.date),
                        title: Text(a.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('${formatLong(a.date)} · ${teamById(a.teamId).short}'),
                        trailing: StatusIcon(a.status),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => ServiceDetailScreen(me: me, serviceId: a.serviceId),
                        )),
                      ),
                  ]),
                ),
            ],
          );
        },
      );
}

class _DateBadge extends StatelessWidget {
  const _DateBadge(this.day);
  final String day;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 40,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('${parseDay(day).day}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text(monthShort(day).toUpperCase(), style: const TextStyle(fontSize: 11, color: SssColors.textMuted)),
        ]),
      );
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.a});
  final Assignment a;

  @override
  Widget build(BuildContext context) => InfoCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(a.label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text('${formatLong(a.date)} · ${teamById(a.teamId).short}', style: const TextStyle(color: SssColors.textMuted)),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => repo.respond(a, AssignmentStatus.declined),
                child: const Text('Decline'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: () => repo.respond(a, AssignmentStatus.accepted),
                child: const Text('Accept'),
              ),
            ),
          ]),
        ]),
      );
}

class _ChangeCard extends StatefulWidget {
  const _ChangeCard({required this.me, required this.a, required this.name});
  final AppUser me;
  final Assignment a;
  final String name;

  @override
  State<_ChangeCard> createState() => _ChangeCardState();
}

class _ChangeCardState extends State<_ChangeCard> {
  bool _busy = false;

  Future<void> _replace() async {
    setState(() => _busy = true);
    try {
      final msg = await findReplacement(
        me: widget.me,
        serviceId: widget.a.serviceId,
        positionId: widget.a.positionId,
        slotIndex: widget.a.slotIndex,
      );
      if (mounted) showMessage(context, msg);
    } catch (e) {
      if (mounted) showMessage(context, 'Couldn’t find a replacement: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: SssColors.surface1,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: SssColors.dangerBorder),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${widget.name} can’t make it', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text('${a.label} · ${teamById(a.teamId).short} · ${formatLong(a.date)}', style: const TextStyle(color: SssColors.textMuted)),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 8, children: [
          FilledButton(onPressed: _busy ? null : _replace, child: Text(_busy ? 'Finding…' : 'Find a replacement')),
          OutlinedButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ServiceDetailScreen(me: widget.me, serviceId: a.serviceId),
            )),
            child: const Text('Pick someone'),
          ),
        ]),
      ]),
    );
  }
}
