import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/dates.dart';
import '../../data/deps.dart';
import '../../models/catalog.dart';
import '../../models/member.dart';

/// Admin: approve a sign-up, or change what someone can serve as and their role.
class MemberEditScreen extends StatefulWidget {
  const MemberEditScreen({super.key, required this.member, required this.me});
  final AppUser member;
  final AppUser me;

  @override
  State<MemberEditScreen> createState() => _MemberEditScreenState();
}

class _MemberEditScreenState extends State<MemberEditScreen> {
  late Role _role = widget.member.role == Role.pending ? Role.member : widget.member.role;
  late final Set<String> _leads = {...widget.member.leads};
  // A new sign-up starts with what they asked to serve as, for the Admin to check.
  late final Set<String> _positions = {
    ...widget.member.positions,
    if (widget.member.role == Role.pending) ...widget.member.requested,
  };
  late final _name = TextEditingController(text: widget.member.name);
  bool _saving = false;

  bool get _isSelf => widget.member.uid == widget.me.uid;
  bool get _isNew => widget.member.role == Role.pending;
  String get _shownName => _name.text.trim().isEmpty ? widget.member.name : _name.text.trim();

  String get _signUpNote {
    final m = widget.member;
    final when = m.joined == null ? '' : ' on ${formatShort(dayKey(m.joined!))}';
    if (!m.onboarded) return '${m.name} signed in$when but hasn’t finished signing up yet. You can still approve them.';
    final asked = m.requested.isEmpty ? 'didn’t pick what they serve' : 'asked to serve as ${m.requested.map(catalog.skillLabel).join(', ')}';
    return '${m.name} signed up$when and $asked. Check their positions, choose a role, then approve.';
  }

  static String _roleHelp(Role r) => switch (r) {
        Role.lead => 'Serves, and also rosters the teams they lead. Only an Admin publishes.',
        Role.admin => 'Can do everything: people, team sizes, every roster and publishing.',
        _ => 'Serves when rostered and answers their requests.',
      };

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_role == Role.lead && _leads.isEmpty) {
      showMessage(context, 'Choose the team this Team Lead leads.');
      return;
    }
    setState(() => _saving = true);
    try {
      await repo.updateMember(widget.member.copyWith(
        name: _shownName,
        role: _role,
        leads: _leads.toList(),
        positions: _positions.toList(),
      ));
      if (mounted) {
        showMessage(context, _isNew ? '$_shownName approved.' : '$_shownName saved.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showMessage(context, 'Couldn’t save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove() async {
    final name = widget.member.name;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(_isNew ? 'Turn down $name?' : 'Remove $name?'),
        content: Text(_isNew
            ? 'They won’t get access. If they sign in again, they’ll be back in this list.'
            : 'They lose access to SSS and come off every upcoming Sunday. They can sign up again later.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: SssColors.declined),
            onPressed: () => Navigator.pop(c, true),
            child: Text(_isNew ? 'Turn down' : 'Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await repo.removeMember(widget.member.uid);
      if (mounted) {
        showMessage(context, '$name removed.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        showMessage(context, 'Couldn’t remove: $e');
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(_isNew ? 'New sign-up' : 'Edit person')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name')),
            if (widget.member.email.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(widget.member.email, style: TextStyle(color: SssColors.textMuted)),
            ],
            if (_isNew) ...[
              const SizedBox(height: 16),
              InfoCard(
                accent: true,
                child: Text(_signUpNote, style: TextStyle(color: SssColors.textSecondary, height: 1.45)),
              ),
            ],
            const SizedBox(height: 24),
            const SectionLabel('Can serve as'),
            Text('Tap everything they can do. The auto-scheduler only picks people for these.',
                style: TextStyle(color: SssColors.textMuted, fontSize: 13)),
            for (final group in catalog.qualificationGroups.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 8),
                child: Text(group.key, style: TextStyle(color: SssColors.textSecondary, fontWeight: FontWeight.w600)),
              ),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in group.value)
                  FilterChip(
                    label: Text(catalog.skillLabel(k)),
                    selected: _positions.contains(k),
                    onSelected: (on) => setState(() => on ? _positions.add(k) : _positions.remove(k)),
                  ),
              ]),
            ],
            const SizedBox(height: 28),
            const SectionLabel('Role'),
            SegmentedButton<Role>(
              segments: const [
                ButtonSegment(value: Role.member, label: Text('Member')),
                ButtonSegment(value: Role.lead, label: Text('Team Lead')),
                ButtonSegment(value: Role.admin, label: Text('Admin')),
              ],
              selected: {_role},
              showSelectedIcon: false,
              // Admins can't demote themselves (so the church never loses its last Admin by accident).
              onSelectionChanged: _isSelf ? null : (s) => setState(() => _role = s.first),
            ),
            const SizedBox(height: 8),
            Text(
              _isSelf ? 'You can’t change your own role.' : _roleHelp(_role),
              style: TextStyle(color: SssColors.textMuted, fontSize: 13),
            ),
            if (_role == Role.lead) ...[
              const SizedBox(height: 22),
              const SectionLabel('Leads'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final g in catalog.groups)
                  FilterChip(
                    label: Text(g.short),
                    selected: _leads.contains(g.id),
                    onSelected: (on) => setState(() => on ? _leads.add(g.id) : _leads.remove(g.id)),
                  ),
              ]),
            ],
            if (!_isSelf) ...[
              const SizedBox(height: 32),
              Center(
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: SssColors.dangerText),
                  onPressed: _saving ? null : _remove,
                  child: Text(_isNew ? 'Turn down this sign-up' : 'Remove from SSS'),
                ),
              ),
            ],
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_isNew ? 'Approve' : 'Save'),
            ),
          ),
        ),
      );
}
