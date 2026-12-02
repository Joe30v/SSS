import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/appearance.dart';
import 'core/theme.dart';
import 'data/deps.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/onboarding_screen.dart';
import 'features/auth/pending_screen.dart';
import 'features/shell/home_shell.dart';
import 'models/catalog.dart';
import 'models/member.dart';

class SssApp extends StatefulWidget {
  const SssApp({super.key});

  @override
  State<SssApp> createState() => _SssAppState();
}

/// Applies Profile → Appearance: light by day and dark by night (or always one),
/// switching by itself at 7 am and 7 pm.
class _SssAppState extends State<SssApp> with WidgetsBindingObserver {
  Timer? _nextSwitch;

  @override
  void initState() {
    super.initState();
    SssColors.use(SssPalette.of(appearance.brightness));
    appearance.addListener(_update);
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  @override
  void dispose() {
    _nextSwitch?.cancel();
    appearance.removeListener(_update);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Timers don't run while the phone is asleep, so check the clock on return.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _update();
  }

  /// One timer, for the next 7 am or 7 pm.
  void _schedule() {
    _nextSwitch?.cancel();
    if (appearance.choice != Appearance.auto) return;
    final now = appearance.now();
    _nextSwitch = Timer(nextSwitchAfter(now).difference(now) + const Duration(seconds: 1), _update);
  }

  void _update() {
    _schedule();
    final palette = SssPalette.of(appearance.brightness);
    if (identical(palette, SssColors.palette)) return;
    SssColors.use(palette);
    setState(() {});
    // Screens read SssColors while they build, so redraw every one of them.
    // They keep their state: open pages, scroll position, half-typed text.
    void redraw(Element e) {
      e.markNeedsBuild();
      e.visitChildren(redraw);
    }

    (context as Element).visitChildren(redraw);
  }

  @override
  Widget build(BuildContext context) {
    final palette = SssColors.palette;
    return MaterialApp(
      title: 'SSS – Smart Service Scheduler',
      debugShowCheckedModeBanner: false,
      theme: buildSssTheme(palette),
      // Status-bar icons that show up on this look, even on screens with no app bar.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.brightness == Brightness.light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
        child: child!,
      ),
      home: const AuthGate(),
    );
  }
}

/// Signed out → Login. New → the first-time sign-up, then Pending until an
/// Admin approves them. Otherwise → the app.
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
  late Future<void> _ensure = repo.ensureUserDoc(widget.user, name: authService.takeNewAccountName());
  late final Stream<AppUser?> _me = repo.watchUser(widget.user.uid);
  StreamSubscription<Catalog>? _catalogSub;

  @override
  void initState() {
    super.initState();
    // The Admin's event types, teams and roles. If they can't be read (e.g.
    // offline), the app keeps using the standard Sunday set-up.
    _catalogSub = repo.watchCatalog().listen((c) => setState(() => catalog = c), onError: (Object _) {});
  }

  @override
  void dispose() {
    _catalogSub?.cancel();
    catalog = Catalog.builtIn;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: _ensure,
        builder: (context, done) {
          if (done.connectionState != ConnectionState.done) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          if (done.hasError) {
            return _GateMessage(
              'Couldn’t set up your profile. Check your internet connection and try again.',
              onRetry: () => setState(() => _ensure = repo.ensureUserDoc(widget.user)),
            );
          }
          return StreamBuilder<AppUser?>(
            stream: _me,
            builder: (context, snap) {
              if (snap.hasError) return _GateMessage('Couldn’t load your profile.\n${snap.error}');
              if (snap.connectionState == ConnectionState.waiting) {
                return const Scaffold(body: Center(child: CircularProgressIndicator()));
              }
              final me = snap.data;
              if (me == null) {
                return const _GateMessage('Your profile was removed. Sign out, then sign in again to ask for access.');
              }
              if (!me.isApproved) return me.onboarded ? PendingScreen(me: me) : OnboardingScreen(me: me);
              return HomeShell(me: me);
            },
          );
        },
      );
}

/// A problem with the signed-in person's profile. Always offers a way out.
class _GateMessage extends StatelessWidget {
  const _GateMessage(this.text, {this.onRetry});
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.5)),
                const SizedBox(height: 24),
                if (onRetry != null) ...[
                  FilledButton(onPressed: onRetry, child: const Text('Try again')),
                  const SizedBox(height: 12),
                ],
                OutlinedButton(onPressed: authService.signOut, child: const Text('Sign out')),
              ],
            ),
          ),
        ),
      );
}
