import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'data/deps.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/pending_screen.dart';
import 'features/shell/home_shell.dart';
import 'models/member.dart';

class SssApp extends StatelessWidget {
  const SssApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'SSS – Smart Service Scheduler',
        debugShowCheckedModeBanner: false,
        theme: buildSssTheme(),
        home: const AuthGate(),
      );
}

/// Signed out → Login. Signed in but not approved → Pending. Otherwise → the app.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
        stream: authService.authStateChanges(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          final user = snap.data;
          if (user == null) return const LoginScreen();
          return _ProfileGate(key: ValueKey(user.uid), user: user);
        },
      );
}

class _ProfileGate extends StatefulWidget {
  const _ProfileGate({super.key, required this.user});
  final User user;

  @override
  State<_ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<_ProfileGate> {
  late final Future<void> _ensure = repo.ensureUserDoc(widget.user);
  late final Stream<AppUser?> _me = repo.watchUser(widget.user.uid);

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: _ensure,
        builder: (context, done) {
          if (done.connectionState != ConnectionState.done) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return StreamBuilder<AppUser?>(
            stream: _me,
            builder: (context, snap) {
              final me = snap.data;
              if (me == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
              if (!me.isApproved) return PendingScreen(me: me);
              return HomeShell(me: me);
            },
          );
        },
      );
}
