import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/assignment.dart';
import '../../models/member.dart';
import '../../models/team_config.dart';
import '../roster/roster_data.dart';

/// Unread (waiting for your answer), Received (all your requests) and,
/// for leaders, Sent (people in your teams who haven't said yes).
class RequestsScreen extends StatefulWidget {
  const RequestsScreen({super.key, required this.me});
  final AppUser me;

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> {
  late final List<Stream<Object?>> _streams = [
    repo.watchMyAssignments(widget.me.uid),
    widget.me.isLeader ? repo.watchAssignmentsFrom(todayKey()) : Stream.value(const <Assignment>[]),
    widget.me.isLeader ? repo.watchMembers() : Stream.value(const <AppUser>[]),
  ];
  int _tab = 0;

  @override
  Widget build(BuildContext context) => StreamsBuilder(
        streams: _streams,
        builder: (context, v) {
          final me = widget.me;
          final today = todayKey();
          final mine = List<Assignment>.from(v[0] as List<Assignment>)..sort((a, b) => b.date.compareTo(a.date));
          final names = {for (final m in v[2] as List<AppUser>) m.uid: m.name};
          final unread = mine.where((a) => a.status == AssignmentStatus.pending && a.date.compareTo(today) >= 0).toList();
          final sent = (v[1] as List<Assignment>)
              .where((a) => a.memberId != me.uid && a.status != AssignmentStatus.accepted && me.canEditTeam(a.teamId))
              .toList()
            ..sort((a, b) => a.date.compareTo(b.date));
          final list = switch (_tab) { 0 => unread, 1 => mine, _ => sent };
          final emptyText = switch (_tab) {
            0 => 'No unread requests. You’re all caught up.',
            1 => 'No requests yet.',
            _ => me.isLeader ? 'Everyone has replied to your requests.' : 'Only leaders send requests.',
          };

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              const Text('Requests', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              SegmentedButton<int>(
                segments: [
                  ButtonSegment(value: 0, label: Text('Unread ${unread.length}')),
                  const ButtonSegment(value: 1, label: Text('Received')),
                  if (me.isLeader) const ButtonSegment(value: 2, label: Text('Sent')),
                ],
                selected: {_tab},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => _tab = s.first),
              ),
              const SizedBox(height: 14),
              if (list.isEmpty)
                InfoCard(child: Text(emptyText, textAlign: TextAlign.center, style: const TextStyle(color: SssColors.textMuted))),
              for (final a in list) ...[
                _RequestTile(me: me, a: a, sent: _tab == 2, name: names[a.memberId] ?? '', today: today),
                const SizedBox(height: 10),
              ],
            ],
          );
        },
      );
}

class _RequestTile extends StatelessWidget {
  const _RequestTile({required this.me, required this.a, required this.sent, required this.name, required this.today});
  final AppUser me;
  final Assignment a;
  final bool sent;
  final String name;
  final String today;

  Future<void> _cantMakeIt(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Can’t make it?'),
        content: Text('Your team lead will be told you can’t serve as ${a.label} on ${formatLong(a.date)}, so they can find a replacement.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('I can’t make it')),
        ],
      ),
    );
    if (ok == true) await repo.respond(a, AssignmentStatus.declined);
  }

  @override
  Widget build(BuildContext context) {
    final future = a.date.compareTo(today) >= 0;
    final statusText = switch (a.status) {
      AssignmentStatus.accepted => 'Accepted',
      AssignmentStatus.declined => 'Declined',
      AssignmentStatus.pending => 'Waiting',
    };
    return InfoCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(sent ? name : '${formatLong(a.date)} request', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 2),
              Text(
                sent ? '${a.label} · ${teamById(a.teamId).short} · ${formatShort(a.date)}' : '${a.label} · ${teamById(a.teamId).name}',
                style: const TextStyle(color: SssColors.textMuted, fontSize: 13),
              ),
            ]),
          ),
          StatusIcon(a.status, size: 18),
          const SizedBox(width: 6),
          Text(statusText, style: const TextStyle(fontSize: 12, color: SssColors.textSecondary)),
        ]),
        if (!sent && a.status == AssignmentStatus.pending && future) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => repo.respond(a, AssignmentStatus.declined), child: const Text('Decline'))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(onPressed: () => repo.respond(a, AssignmentStatus.accepted), child: const Text('Accept'))),
          ]),
        ],
        if (!sent && a.status == AssignmentStatus.accepted && future) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: SssColors.dangerText, side: const BorderSide(color: SssColors.dangerBorder)),
              onPressed: () => _cantMakeIt(context),
              child: const Text('Can’t make it'),
            ),
          ),
        ],
        if (sent && a.status == AssignmentStatus.declined) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: () async {
                final msg = await findReplacement(me: me, serviceId: a.serviceId, positionId: a.positionId, slotIndex: a.slotIndex);
                if (context.mounted) showMessage(context, msg);
              },
              child: const Text('Find a replacement'),
            ),
          ),
        ],
      ]),
    );
  }
}
