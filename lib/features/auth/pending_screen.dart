import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/member.dart';

/// Shown after signing in until an Admin approves the account.
class PendingScreen extends StatelessWidget {
  const PendingScreen({super.key, required this.me});
  final AppUser me;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.hourglass_top, size: 48, color: SssColors.accent),
                const SizedBox(height: 16),
                Text('Hi ${me.name}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                const Text(
                  'Your account is waiting for your church admin to approve it. '
                  'Once they add you to a team, your schedule will appear here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: SssColors.textMuted, height: 1.5),
                ),
                const SizedBox(height: 24),
                InfoCard(
                  child: Text('Signed in as ${me.email.isEmpty ? me.name : me.email}',
                      textAlign: TextAlign.center, style: const TextStyle(color: SssColors.textSecondary)),
                ),
                const SizedBox(height: 16),
                OutlinedButton(onPressed: authService.signOut, child: const Text('Sign out')),
              ],
            ),
          ),
        ),
      );
}
