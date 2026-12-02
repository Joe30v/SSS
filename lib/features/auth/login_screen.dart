import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/auth_service.dart';
import '../../data/deps.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _showEmail = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<Object?> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) showMessage(context, authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitEmail() async {
    if (!_form.currentState!.validate()) return;
    await _run(() => _register
        ? authService.registerWithEmail(_name.text, _email.text, _password.text)
        : authService.signInWithEmail(_email.text, _password.text));
  }

  Future<void> _forgot() async {
    if (_email.text.trim().isEmpty) {
      showMessage(context, 'Type your email first, then tap “Forgot password”.');
      return;
    }
    await _run(() async {
      await authService.sendPasswordReset(_email.text);
      if (mounted) showMessage(context, 'Password reset email sent.');
      return null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 56, 24, 32),
          children: [
            Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: SssColors.accent, borderRadius: BorderRadius.circular(18)),
              child: Text('SSS', style: TextStyle(color: SssColors.onAccent, fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 18),
            const Text('Smart Service Scheduler', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, height: 1.1)),
            const SizedBox(height: 12),
            Text(
              'See when you’re serving, answer requests and tell your leaders when you’re away.',
              style: TextStyle(fontSize: 16, color: SssColors.textMuted, height: 1.5),
            ),
            const SizedBox(height: 40),
            FilledButton.icon(
              onPressed: _busy ? null : () => _run(authService.signInWithApple),
              style: FilledButton.styleFrom(backgroundColor: SssColors.text, foregroundColor: SssColors.bg, minimumSize: const Size.fromHeight(52)),
              icon: const Icon(Icons.apple),
              label: const Text('Continue with Apple'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _run(authService.signInWithGoogle),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: const Icon(Icons.g_mobiledata, size: 28),
              label: const Text('Continue with Google'),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _busy ? null : () => setState(() => _showEmail = !_showEmail),
              child: Text(_showEmail ? 'Hide email sign-in' : 'Sign in with email'),
            ),
            if (_showEmail) _emailForm(),
            const SizedBox(height: 16),
            Text(
              'Your church admin approves new accounts before you can see the roster. By continuing you agree to the privacy policy.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: SssColors.textMuted, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emailForm() => Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            if (_register) ...[
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Your name'),
                textInputAction: TextInputAction.next,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter your name' : null,
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _email,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              validator: (v) => (v == null || !v.contains('@')) ? 'Enter a valid email' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _password,
              decoration: const InputDecoration(labelText: 'Password'),
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submitEmail(),
              validator: (v) => (v == null || v.length < 6) ? 'At least 6 characters' : null,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _submitEmail,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: Text(_register ? 'Create account' : 'Sign in'),
            ),
            // Wrap, not Row: with large text sizes the two links don't fit side by side.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: _busy ? null : () => setState(() => _register = !_register),
                  child: Text(_register ? 'I already have an account' : 'Create an account'),
                ),
                if (!_register) TextButton(onPressed: _busy ? null : _forgot, child: const Text('Forgot password')),
              ],
            ),
          ],
        ),
      );
}
