import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/member.dart';
import '../../models/team_config.dart';
import 'member_edit_screen.dart';

/// Admin only: approve people, set roles and positions, and team sizes.
class ManageScreen extends StatefulWidget {
  const ManageScreen({super.key, required this.me});
  final AppUser me;

  @override
  State<ManageScreen> createState() => _ManageScreenState();
}

class _ManageScreenState extends State<ManageScreen> {
  late final List<Stream<Object?>> _streams = [repo.watchMembers(), repo.watchTeamConfig()];
  int _tab = 0;
  String _search = '';

  @override
  Widget build(BuildContext context) => StreamsBuilder(
        streams: _streams,
        builder: (context, v) {
          final members = v[0] as List<AppUser>;
          final config = v[1] as TeamConfig;
          final pending = members.where((m) => !m.isApproved).length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              const Text('Manage', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              SegmentedButton<int>(
                segments: [
                  ButtonSegment(value: 0, label: Text('Members ${members.length}')),
                  const ButtonSegment(value: 1, label: Text('Team sizes')),
                ],
                selected: {_tab},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => _tab = s.first),
              ),
              const SizedBox(height: 14),
              if (_tab == 0) ..._members(members, pending) else ..._sizes(config),
            ],
          );
        },
      );

  List<Widget> _members(List<AppUser> members, int pending) {
    final q = _search.trim().toLowerCase();
    final shown = members.where((m) => q.isEmpty || m.name.toLowerCase().contains(q) || m.email.toLowerCase().contains(q)).toList()
      ..sort((a, b) {
        // Waiting-for-approval first, then by name.
        final pa = a.isApproved ? 1 : 0, pb = b.isApproved ? 1 : 0;
        return pa != pb ? pa.compareTo(pb) : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return [
      TextField(
        decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search by name or email'),
        onChanged: (s) => setState(() => _search = s),
      ),
      if (pending > 0) ...[
        const SizedBox(height: 12),
        InfoCard(
          accent: true,
          child: Text('$pending ${pending == 1 ? 'person is' : 'people are'} waiting for approval. Tap them to choose a role.',
              style: const TextStyle(color: SssColors.textSecondary)),
        ),
      ],
      const SizedBox(height: 12),
      Card(
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (final m in shown)
            ListTile(
              leading: Initials(m.initials, you: m.uid == widget.me.uid),
              title: Text('${m.name}${m.uid == widget.me.uid ? ' (you)' : ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                m.positions.isEmpty ? (m.email.isEmpty ? 'No positions yet' : m.email) : m.positions.map((k) => kQualificationLabels[k] ?? k).join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: _RoleBadge(m),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MemberEditScreen(member: m, me: widget.me))),
            ),
        ]),
      ),
    ];
  }

  List<Widget> _sizes(TeamConfig config) => [
        const Text('Set the smallest and largest number of people for each position. New Sundays start with the default.',
            style: TextStyle(color: SssColors.textMuted, fontSize: 13)),
        const SizedBox(height: 12),
        for (final t in kTeams) ...[
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              for (final p in t.positions) _SizeRow(position: p, limits: config.limitsFor(p)),
            ]),
          ),
          const SizedBox(height: 12),
        ],
      ];
}

class _RoleBadge extends StatelessWidget {
  const _RoleBadge(this.m);
  final AppUser m;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (m.role) {
      Role.admin => (SssColors.accent, SssColors.bg),
      Role.lead => (SssColors.accentBorder, const Color(0xFFB4C0FF)),
      Role.member => (SssColors.surface2, SssColors.textMuted),
      Role.pending => (const Color(0xFF2A2618), SssColors.waiting),
    };
    final text = switch (m.role) {
      Role.pending => 'Approve',
      Role.lead => 'Lead · ${m.leadsLabel}',
      _ => roleLabel(m.role),
    };
    return Container(
      constraints: const BoxConstraints(maxWidth: 130),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(text, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

class _SizeRow extends StatelessWidget {
  const _SizeRow({required this.position, required this.limits});
  final PositionDef position;
  final PositionLimits limits;

  void _set(int min, int max) => repo.setLimits(position.id, PositionLimits(min, max));

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: SssColors.border))),
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
        child: Row(children: [
          Expanded(child: Text(position.label, style: const TextStyle(fontWeight: FontWeight.w600))),
          _Stepper(
            label: 'MIN',
            value: limits.min,
            onDown: limits.min > 0 ? () => _set(limits.min - 1, limits.max) : null,
            onUp: limits.min < limits.max ? () => _set(limits.min + 1, limits.max) : null,
          ),
          const SizedBox(width: 8),
          _Stepper(
            label: 'MAX',
            value: limits.max,
            onDown: limits.max > 1 && limits.max > limits.min ? () => _set(limits.min, limits.max - 1) : null,
            onUp: limits.max < 20 ? () => _set(limits.min, limits.max + 1) : null,
          ),
        ]),
      );
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.label, required this.value, required this.onDown, required this.onUp});
  final String label;
  final int value;
  final VoidCallback? onDown;
  final VoidCallback? onUp;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: SssColors.textMuted)),
        Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(visualDensity: VisualDensity.compact, tooltip: 'Lower $label', onPressed: onDown, icon: const Icon(Icons.remove, size: 18)),
          SizedBox(width: 20, child: Text('$value', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800))),
          IconButton(visualDensity: VisualDensity.compact, tooltip: 'Raise $label', onPressed: onUp, icon: const Icon(Icons.add, size: 18)),
        ]),
      ]);
}
