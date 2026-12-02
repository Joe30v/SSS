import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/catalog.dart';
import '../../models/member.dart';

/// Shown after signing in until an Admin approves the account.
class PendingScreen extends StatelessWidget {
  const PendingScreen({super.key, required this.me});
  final AppUser me;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          // Centred, but scrolls if large text makes it taller than the screen.
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - 48),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(Icons.hourglass_top, size: 48, color: SssColors.accent),
                    const SizedBox(height: 16),
                    Text('Hi ${me.name}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(
                      'Your account is waiting for your church admin to approve it. '
                      'Once they add you to a team, your schedule will appear here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: SssColors.textMuted, height: 1.5),
                    ),
                    const SizedBox(height: 24),
                    InfoCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text('Signed in as ${me.email.isEmpty ? me.name : me.email}',
                            textAlign: TextAlign.center, style: TextStyle(color: SssColors.textSecondary)),
                        const SizedBox(height: 6),
                        Text(
                          me.requested.isEmpty
                              ? 'You didn’t pick what you serve yet. The admin will help you.'
                              : 'You asked to serve as ${me.requested.map(catalog.skillLabel).join(' · ')}',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: SssColors.textMuted, fontSize: 13),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 8),
                    TextButton(onPressed: () => repo.reopenSignUp(me.uid), child: const Text('Change my answers')),
                    const SizedBox(height: 16),
                    OutlinedButton(onPressed: authService.signOut, child: const Text('Sign out')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
