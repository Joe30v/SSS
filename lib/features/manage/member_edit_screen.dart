import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/member.dart';
import '../../models/team_config.dart';

/// Admin: approve someone, set their role, the teams they lead, and the
/// positions they can serve in.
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
  late final Set<String> _positions = {...widget.member.positions};
  late final _name = TextEditingController(text: widget.member.name);
  bool _saving = false;

  bool get _isSelf => widget.member.uid == widget.me.uid;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_role == Role.lead && _leads.isEmpty) {
      showMessage(context, 'Choose at least one team for this Team Lead.');
      return;
    }
    setState(() => _saving = true);
    try {
      await repo.updateMember(widget.member.copyWith(
        name: _name.text.trim().isEmpty ? widget.member.name : _name.text.trim(),
        role: _role,
        leads: _leads.toList(),
        positions: _positions.toList(),
      ));
      if (mounted) {
        showMessage(context, '${_name.text.trim()} saved.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showMessage(context, 'Couldn’t save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.member.role == Role.pending ? 'Approve member' : 'Member'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(widget.member.role == Role.pending ? 'Approve' : 'Save'),
              ),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name')),
            if (widget.member.email.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(widget.member.email, style: const TextStyle(color: SssColors.textMuted)),
            ],
            const SizedBox(height: 22),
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
            if (_isSelf)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('You can’t change your own role.', style: TextStyle(color: SssColors.textMuted, fontSize: 12)),
              ),
            if (_role == Role.lead) ...[
              const SizedBox(height: 22),
              const SectionLabel('Leads these teams'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final g in kGroups)
                  FilterChip(
                    label: Text(g.short),
                    selected: _leads.contains(g.id),
                    onSelected: (on) => setState(() => on ? _leads.add(g.id) : _leads.remove(g.id)),
                  ),
              ]),
            ],
            const SizedBox(height: 22),
            const SectionLabel('Can serve as'),
            for (final group in kQualificationGroups.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 8),
                child: Text(group.key, style: const TextStyle(color: SssColors.textSecondary, fontWeight: FontWeight.w600)),
              ),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in group.value)
                  FilterChip(
                    label: Text(kQualificationLabels[k] ?? k),
                    selected: _positions.contains(k),
                    onSelected: (on) => setState(() => on ? _positions.add(k) : _positions.remove(k)),
                  ),
              ]),
            ],
          ],
        ),
      );
}
