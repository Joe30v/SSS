import 'package:flutter/material.dart';

import '../../core/appearance.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/auth_service.dart';
import '../../data/deps.dart';
import '../../models/blockout.dart';
import '../../models/catalog.dart';
import '../../models/member.dart';
import '../../models/team_config.dart';
import 'blockout_form_screen.dart';

/// Your details, blockouts, and the account options the app stores require
/// (privacy policy, log out, delete account).
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.me});
  final AppUser me;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final Stream<List<Blockout>> _blockouts = repo.watchMyBlockouts(widget.me.uid);

  String get _roleHelp => switch (widget.me.role) {
        Role.admin => 'You approve people, roster every team, set team sizes and publish rosters.',
        Role.lead => 'You lead ${widget.me.leads.map((g) => groupById(g).name).join(' & ')}. '
            'You only see and roster your own team; only the Admin can publish.',
        Role.member => 'You see published rosters, answer your requests and set your blockouts.',
        Role.pending => 'Waiting for your church admin to approve your account.',
      };

  Future<void> _deleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text('This removes your profile and blockouts and deletes your sign-in. It can’t be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: SssColors.declined),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      // Check first: if Firebase is going to refuse, nothing has been deleted yet.
      await authService.ensureRecentSignIn();
    } catch (e) {
      if (mounted) showMessage(context, authErrorMessage(e));
      return;
    }
    var dataDeleted = false;
    try {
      await repo.deleteMyData(widget.me.uid);
      dataDeleted = true;
      await authService.deleteCurrentUser();
    } catch (e) {
      if (mounted) showMessage(context, authErrorMessage(e));
      // Don't leave them signed in to an account with no profile.
      if (dataDeleted) await authService.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    final skills = me.positions.map(catalog.skillLabel).join(' · ');
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        Center(child: Initials(me.initials, size: 84)),
        const SizedBox(height: 10),
        Text(me.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        if (skills.isNotEmpty)
          Text(skills, textAlign: TextAlign.center, style: TextStyle(color: SssColors.textMuted)),
        const SizedBox(height: 8),
        Center(
          child: Chip(
            label: Text(me.isLead ? 'Team Lead · ${me.leadsLabel}' : roleLabel(me.role)),
            backgroundColor: SssColors.accent,
            labelStyle: TextStyle(color: SssColors.onAccent, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 16),
        InfoCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SectionLabel('What you can do'),
            Text(_roleHelp, style: TextStyle(color: SssColors.textSecondary, height: 1.45)),
          ]),
        ),
        const SizedBox(height: 22),
        const SectionLabel('Appearance'),
        ListenableBuilder(
          listenable: appearance,
          builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SegmentedButton<Appearance>(
              segments: const [
                ButtonSegment(value: Appearance.auto, icon: Icon(Icons.brightness_auto_outlined), label: Text('Auto')),
                ButtonSegment(value: Appearance.light, icon: Icon(Icons.light_mode_outlined), label: Text('Light')),
                ButtonSegment(value: Appearance.dark, icon: Icon(Icons.dark_mode_outlined), label: Text('Dark')),
              ],
              selected: {appearance.choice},
              showSelectedIcon: false,
              onSelectionChanged: (s) => appearance.choose(s.first),
            ),
            const SizedBox(height: 8),
            Text(appearance.explanation, style: TextStyle(color: SssColors.textMuted, fontSize: 13, height: 1.4)),
          ]),
        ),
        const SizedBox(height: 22),
        Row(children: [
          const Expanded(child: SectionLabel('My blockouts')),
          FilledButton.tonal(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BlockoutFormScreen(uid: me.uid))),
            child: const Text('+ Add blockout'),
          ),
        ]),
        const SizedBox(height: 8),
        StreamBuilder<List<Blockout>>(
          stream: _blockouts,
          builder: (context, snap) {
            final list = snap.data ?? const <Blockout>[];
            if (list.isEmpty) {
              return InfoCard(
                child: Text('No blockouts yet. Add the dates you can’t serve.', style: TextStyle(color: SssColors.textMuted)),
              );
            }
            return Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (final b in list)
                  ListTile(
                    title: Text(b.rangeLabel, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${b.repeatLabel} · ${b.reason.isEmpty ? 'No reason given' : b.reason}'),
                    trailing: IconButton(
                      tooltip: 'Delete blockout',
                      icon: Icon(Icons.delete_outline, color: SssColors.dangerText),
                      onPressed: () => repo.deleteBlockout(me.uid, b.id),
                    ),
                  ),
              ]),
            );
          },
        ),
        const SizedBox(height: 22),
        const SectionLabel('Account'),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            ListTile(
              title: const Text('Privacy policy'),
              trailing: const Icon(Icons.open_in_new, size: 18),
              // TODO: open your church's privacy policy URL (required by both app stores).
              onTap: () => showMessage(context, 'Add your privacy policy link in profile_screen.dart.'),
            ),
            ListTile(title: const Text('Log out'), onTap: authService.signOut),
            ListTile(
              title: Text('Delete account', style: TextStyle(color: SssColors.dangerText, fontWeight: FontWeight.w600)),
              onTap: _deleteAccount,
            ),
          ]),
        ),
      ],
    );
  }
}
