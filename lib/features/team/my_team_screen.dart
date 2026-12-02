import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/catalog.dart';
import '../../models/member.dart';
import '../../models/team_config.dart';
import '../roster/roster_data.dart';
import '../services/service_detail_screen.dart';

/// Team Lead: the people in your teams and whether they're free next Sunday.
class MyTeamScreen extends StatefulWidget {
  const MyTeamScreen({super.key, required this.me});
  final AppUser me;

  @override
  State<MyTeamScreen> createState() => _MyTeamScreenState();
}

class _MyTeamScreenState extends State<MyTeamScreen> {
  late final List<Stream<Object?>> _streams = RosterData.streamsFor(widget.me);

  @override
  Widget build(BuildContext context) => StreamsBuilder(
        streams: _streams,
        builder: (context, v) {
          final me = widget.me;
          final data = RosterData.fromValues(v);
          final teamIds = me.editableTeamIds;
          final skills = {
            for (final t in catalog.allTeams.where((t) => teamIds.contains(t.id)))
              for (final p in t.positions) p.qualification,
          };
          // The next Sunday or event that one of your teams serves at.
          final next = data.services
              .where((s) => s.date.compareTo(todayKey()) > 0 && s.teams.any((t) => teamIds.contains(t.id)))
              .firstOrNull;
          final onNext = <String, List<String>>{};
          if (next != null) {
            for (final a in data.recent.where((a) => a.serviceId == next.id)) {
              onNext.putIfAbsent(a.memberId, () => []).add(a.label);
            }
          }
          final people = data.members.where((m) => m.isApproved && m.positions.any(skills.contains)).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              const Text('My team', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
              Text('You lead ${me.leads.map((g) => groupById(g).name).join(' & ')}', style: TextStyle(color: SssColors.textMuted)),
              const SizedBox(height: 16),
              if (next != null)
                Card(
                  color: SssColors.accentSurface,
                  child: ListTile(
                    title: Text('Roster for ${formatLong(next.date)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => ServiceDetailScreen(me: me, serviceId: next.id),
                    )),
                  ),
                ),
              const SizedBox(height: 16),
              SectionLabel(next == null ? 'People' : 'People · availability on ${formatShort(next.date)}'),
              if (people.isEmpty)
                InfoCard(
                  child: Text('No one is set up for your team’s positions yet. Ask the Admin to set them up in People.',
                      style: TextStyle(color: SssColors.textMuted)),
                )
              else
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [
                    for (final m in people)
                      ListTile(
                        leading: Initials(m.initials, you: m.uid == me.uid),
                        title: Text('${m.name}${m.uid == me.uid ? ' (you)' : ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(m.positions.where(skills.contains).map(catalog.skillLabel).join(' · ')),
                        trailing: next == null ? null : _availability(data, m, next.date, onNext[m.uid]),
                      ),
                  ]),
                ),
              const SizedBox(height: 12),
              Text('Only the Admin can add people, change their positions or change team sizes.',
                  style: TextStyle(color: SssColors.textMuted, fontSize: 13)),
            ],
          );
        },
      );

  Widget _availability(RosterData data, AppUser m, String day, List<String>? on) {
    final (text, color) = on != null
        ? ('On ${on.join(', ')}', SssColors.accent)
        : data.scheduler.blockedOn(m.uid, day) != null
            ? ('Blocked out', SssColors.dangerText)
            : ('Free', SssColors.textMuted);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 120),
      child: Text(text, textAlign: TextAlign.right, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}
