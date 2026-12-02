import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/catalog.dart';
import '../../models/team_config.dart';

/// Admin: how many people each position needs on a normal Sunday.
/// One number per position; a busy Sunday can still add more on its roster.
class TeamSizesScreen extends StatefulWidget {
  const TeamSizesScreen({super.key});

  @override
  State<TeamSizesScreen> createState() => _TeamSizesScreenState();
}

class _TeamSizesScreenState extends State<TeamSizesScreen> {
  late final List<Stream<Object?>> _streams = [repo.watchTeamConfig()];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Team sizes')),
        body: StreamsBuilder(
          streams: _streams,
          builder: (context, v) {
            final config = v[0] as TeamConfig;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                Text(
                  'How many people each position needs on a normal Sunday. '
                  'New Sundays start with these numbers. On a busy Sunday you can add more from its roster.',
                  style: TextStyle(color: SssColors.textMuted, height: 1.4),
                ),
                const SizedBox(height: 16),
                for (final t in catalog.allTeams.where((t) => t.positions.isNotEmpty)) ...[
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                        child: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      ),
                      for (final p in t.positions) _SizeRow(position: p, usual: config.usualFor(p)),
                    ]),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            );
          },
        ),
      );
}

class _SizeRow extends StatelessWidget {
  const _SizeRow({required this.position, required this.usual});
  final PositionDef position;
  final int usual;

  void _set(int n) => repo.setLimits(position.id, TeamConfig.limitsForUsual(position, n));

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: SssColors.border))),
        padding: const EdgeInsets.fromLTRB(16, 2, 6, 2),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(position.label,
                  style: TextStyle(fontWeight: FontWeight.w600, color: usual == 0 ? SssColors.textMuted : SssColors.text)),
              if (position.events != null)
                Text('Only at ${position.events!.map((e) => catalog.eventType(e).name).join(', ')}',
                    style: TextStyle(color: SssColors.textMuted, fontSize: 12)),
            ]),
          ),
          IconButton(
            tooltip: 'Fewer ${position.label}',
            onPressed: usual > 0 ? () => _set(usual - 1) : null,
            icon: const Icon(Icons.remove_circle_outline),
          ),
          SizedBox(
            width: 28,
            child: Text('$usual', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          IconButton(
            tooltip: 'More ${position.label}',
            onPressed: usual < TeamConfig.maxPeople ? () => _set(usual + 1) : null,
            color: SssColors.accent,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ]),
      );
}
