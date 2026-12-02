import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/catalog.dart';
import '../../models/member.dart';
import 'member_edit_screen.dart';

/// Admin only ("People" tab): new sign-ups to approve, then everyone on the
/// team. Tap anyone to set what they can serve as.
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key, required this.me});
  final AppUser me;

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  late final List<Stream<Object?>> _streams = [repo.watchMembers()];
  String _search = '';

  /// Only show a search box once the list is long enough to need one.
  static const _searchFrom = 10;

  int _byName(AppUser a, AppUser b) => a.name.toLowerCase().compareTo(b.name.toLowerCase());

  @override
  Widget build(BuildContext context) => StreamsBuilder(
        streams: _streams,
        builder: (context, v) {
          final everyone = v[0] as List<AppUser>;
          final waiting = everyone.where((m) => !m.isApproved).toList()..sort(_byName);
          final team = everyone.where((m) => m.isApproved).toList()..sort(_byName);
          final q = _search.trim().toLowerCase();
          final shown = team.where((m) => q.isEmpty || m.name.toLowerCase().contains(q) || m.email.toLowerCase().contains(q));
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              const Text('People', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
              Text('Tap someone to set what they can serve as.', style: TextStyle(color: SssColors.textMuted)),
              const SizedBox(height: 20),
              if (waiting.isNotEmpty) ...[
                SectionLabel('Waiting for approval · ${waiting.length}', color: SssColors.waiting),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [for (final m in waiting) _tile(m)]),
                ),
                const SizedBox(height: 22),
              ],
              SectionLabel('Team · ${team.length}'),
              if (team.length >= _searchFrom) ...[
                TextField(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search by name or email'),
                  onChanged: (s) => setState(() => _search = s),
                ),
                const SizedBox(height: 12),
              ],
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(children: [for (final m in shown) _tile(m)]),
              ),
              if (waiting.isEmpty && team.length <= 1) ...[
                const SizedBox(height: 16),
                InfoCard(
                  child: Text(
                    'New people download SSS and sign up. They appear here for you to approve.',
                    style: TextStyle(color: SssColors.textMuted),
                  ),
                ),
              ],
            ],
          );
        },
      );

  Widget _tile(AppUser m) {
    final you = m.uid == widget.me.uid;
    final (String sub, Color color) = !m.isApproved
        ? (
            !m.onboarded
                ? 'Still signing up${m.email.isEmpty ? '' : ' · ${m.email}'}'
                : m.requested.isEmpty
                    ? 'Didn’t pick what they serve'
                    : 'Asked to serve: ${m.requested.map(catalog.skillLabel).join(' · ')}',
            SssColors.textMuted
          )
        : m.positions.isEmpty
            ? ('Nothing to serve as yet · tap to set up', SssColors.waiting)
            : (m.positions.map(catalog.skillLabel).join(' · '), SssColors.textMuted);
    return ListTile(
      leading: Initials(m.initials, you: you),
      title: Text('${m.name}${you ? ' (you)' : ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color)),
      trailing: m.isAdmin || m.isLead ? _RoleBadge(m) : Icon(Icons.chevron_right, color: SssColors.textMuted),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MemberEditScreen(member: m, me: widget.me))),
    );
  }
}

/// Only Admins and Team Leads get a badge; everyone else is a member.
class _RoleBadge extends StatelessWidget {
  const _RoleBadge(this.m);
  final AppUser m;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(maxWidth: 120),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: m.isAdmin ? SssColors.accent : SssColors.accentPill,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          m.isAdmin ? 'Admin' : 'Lead · ${m.leadsLabel}',
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: m.isAdmin ? SssColors.onAccent : SssColors.accentText),
        ),
      );
}
