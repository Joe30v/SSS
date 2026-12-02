import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/catalog.dart';
import '../../models/member.dart';

/// First-time sign-up, right after someone signs in for the first time:
///  1. how SSS works, 2. their name, 3. what they can serve in, 4. check and send.
/// Then they wait for an Admin, who sees what they asked for when approving.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.me});
  final AppUser me;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _steps = 4;
  int _step = 0;
  late final TextEditingController _first;
  late final TextEditingController _last;
  late final Set<String> _picked = {...widget.me.requested};
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    // Start from the name we already have, unless it's just their email.
    final name = widget.me.name.trim();
    final parts = name.contains('@') || name == 'New member' ? <String>[] : name.split(RegExp(r'\s+'));
    _first = TextEditingController(text: parts.isEmpty ? '' : parts.first);
    _last = TextEditingController(text: parts.length > 1 ? parts.sublist(1).join(' ') : '');
    _first.addListener(_changed);
    _last.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  String get _fullName => '${_first.text.trim()} ${_last.text.trim()}'.trim();
  bool get _canGo => _step != 1 || _first.text.trim().isNotEmpty;

  void _go(int step) => setState(() => _step = step);

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      // The app moves on to "Waiting for approval" by itself once this is saved.
      await repo.submitSignUp(widget.me.uid, name: _fullName, requested: _picked.toList());
    } catch (e) {
      if (mounted) {
        showMessage(context, 'Couldn’t send: $e');
        setState(() => _sending = false);
      }
    }
  }

  String get _buttonText => switch (_step) {
        0 => 'Get started',
        1 => 'Continue',
        2 => _picked.isEmpty ? 'Continue' : 'Continue · ${_picked.length} selected',
        _ => 'Send to my church admin',
      };

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 20, 0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(children: [
                  if (_step > 0)
                    IconButton(tooltip: 'Back', onPressed: () => _go(_step - 1), icon: const Icon(Icons.arrow_back))
                  else
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Text('SSS', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: SssColors.accent)),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Step ${_step + 1} of $_steps',
                        textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: SssColors.textMuted)),
                  ),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Semantics(
                label: 'Sign-up progress, step ${_step + 1} of $_steps',
                child: Row(children: [
                  for (var i = 0; i < _steps; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: i <= _step ? SssColors.accent : SssColors.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ]),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                children: switch (_step) {
                  0 => _how(),
                  1 => _name(),
                  2 => _serve(),
                  _ => _check(),
                },
              ),
            ),
          ]),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: !_canGo || _sending ? null : (_step < _steps - 1 ? () => _go(_step + 1) : _send),
                child: Text(_sending ? 'Sending…' : _buttonText),
              ),
              if (_step == 2) TextButton(onPressed: () => _go(3), child: const Text('Skip for now')),
            ]),
          ),
        ),
      );

  static Widget _title(String title, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.15)),
          const SizedBox(height: 8),
          Text(text, style: TextStyle(color: SssColors.textMuted, height: 1.45)),
        ]),
      );

  static Widget _numbered(String n, String title, String? text) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: SssColors.accentSurface,
            child: Text(n, style: TextStyle(color: SssColors.accent, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontWeight: text == null ? FontWeight.w400 : FontWeight.w700, height: 1.4)),
              if (text != null) ...[
                const SizedBox(height: 2),
                Text(text, style: TextStyle(color: SssColors.textSecondary, fontSize: 13, height: 1.45)),
              ],
            ]),
          ),
        ]),
      );

  List<Widget> _how() => [
        _title('Welcome to SSS',
            'Smart Service Scheduler plans who serves each Sunday, so you always know when you’re on. Here’s how it works.'),
        _numbered('1', 'Leaders roster you',
            'Each Sunday’s roster is filled automatically and fairly, so the same people don’t serve every week.'),
        _numbered('2', 'You get a request',
            'When you’re put on a Sunday, tap Accept or Decline. Your schedule shows every date you’re serving.'),
        _numbered('3', 'Away? Add a blockout', 'Add the dates you can’t serve and you won’t be rostered on them.'),
        _numbered('4', 'Something came up?', 'Tap “Can’t make it”. Your team lead is told straight away and finds a replacement.'),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: authService.signOut,
            child: Text('Not ${widget.me.email.isEmpty ? 'you' : widget.me.email}? Sign out'),
          ),
        ),
      ];

  List<Widget> _name() => [
        _title('What’s your name?', 'This is how your leaders and team will see you on the roster.'),
        TextField(
          controller: _first,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.givenName],
          decoration: const InputDecoration(labelText: 'First name'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _last,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.familyName],
          decoration: const InputDecoration(labelText: 'Last name'),
        ),
        const SizedBox(height: 20),
        const SectionLabel('How you’ll appear'),
        InfoCard(
          child: Row(children: [
            Initials(_initials, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_fullName.isEmpty ? 'Your name' : _fullName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                Text('New member', style: TextStyle(color: SssColors.textMuted, fontSize: 13)),
              ]),
            ),
          ]),
        ),
      ];

  String get _initials {
    final parts = _fullName.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts[1][0] : '')).toUpperCase();
  }

  List<Widget> _serve() => [
        _title('What can you serve in?', 'Pick everything you can do. Your church admin checks this before you’re put on a roster.'),
        for (final group in catalog.qualificationGroups.entries) ...[
          SectionLabel(group.key),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in group.value)
              FilterChip(
                label: Text(catalog.skillLabel(k)),
                selected: _picked.contains(k),
                onSelected: (on) => setState(() => on ? _picked.add(k) : _picked.remove(k)),
              ),
          ]),
          const SizedBox(height: 18),
        ],
        Text('Not sure yet? You can skip this. The admin can add positions for you later.',
            style: TextStyle(color: SssColors.textMuted, fontSize: 13)),
      ];

  List<Widget> _check() => [
        _title('You’re all set, ${_first.text.trim().isEmpty ? 'friend' : _first.text.trim()}',
            'Check your details, then send them to your church admin.'),
        InfoCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Initials(_initials, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Text(_fullName.isEmpty ? 'Your name' : _fullName,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              ),
              TextButton(onPressed: () => _go(1), child: const Text('Edit name')),
            ]),
            const Divider(height: 24),
            Row(children: [
              const Expanded(child: SectionLabel('Wants to serve as')),
              TextButton(onPressed: () => _go(2), child: const Text('Edit')),
            ]),
            if (_picked.isEmpty)
              Text('Not chosen yet · the admin will help you pick', style: TextStyle(color: SssColors.textMuted))
            else
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in _picked) Chip(label: Text(catalog.skillLabel(k))),
              ]),
          ]),
        ),
        const SizedBox(height: 24),
        const SectionLabel('What happens next'),
        _numbered('1', 'Your church admin checks your details and confirms what you’ll serve in.', null),
        _numbered('2', 'You start getting requests for Sundays. Accept or decline them here.', null),
        _numbered('3', 'Add blockouts any time you’re away, from your Profile.', null),
      ];
}
