import '../../core/human_error.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/logo.dart';
import '../../providers/app_provider.dart';
import '../../services/google_auth_service.dart';

/// One sign-in screen, two ways in:
/// 1) Google (real Firebase identity, when configured in the build)
/// 2) University CMS pattern — roll number + password, a local
///    on-device profile. Format-checked only; stated openly.
/// Sign-in is always optional: PaperPilot works fully offline
/// without it, and every document stays on the device either way.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _name = TextEditingController();
  final _roll = TextEditingController();
  final _password = TextEditingController();
  bool _creating = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _roll.dispose();
    _password.dispose();
    super.dispose();
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _google() async {
    setState(() => _busy = true);
    try {
      final result = await GoogleAuthService.signIn();
      if (result == null || !mounted) return;
      await context.read<AppProvider>().setGoogleProfile(
        name: result.name,
        email: result.email,
        photoUrl: result.photoUrl,
      );
      if (mounted) {
        _snack('Signed in as ${result.email}');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        _snack(
          GoogleAuthService.available
              ? humanError(
                  e,
                  fallback: 'Google sign-in failed. Please try again.',
                )
              : 'Google Sign-In needs its one-time Firebase setup, '
                    'which is still pending for this build. '
                    'The CMS sign-in below works fully right now.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cms() async {
    final app = context.read<AppProvider>();
    setState(() => _busy = true);
    final error = _creating
        ? await app.cmsSignUp(
            name: _name.text,
            rollNumber: _roll.text,
            password: _password.text,
          )
        : await app.cmsSignIn(rollNumber: _roll.text, password: _password.text);
    if (mounted) {
      setState(() => _busy = false);
      if (error != null) {
        _snack(error);
      } else {
        _snack(_creating ? 'Profile created — welcome!' : 'Welcome back!');
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    if (!_creating && !app.hasCmsProfile) _creating = true;
    return Scaffold(
      appBar: AppBar(title: const Text('Sign In')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: PaperPilotLogo(size: 64)),
            const SizedBox(height: 14),
            const Text(
              'Welcome to PaperPilot',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppTheme.obsidian,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Sign-in is optional. Your documents always stay on '
              'this device — sign-in only personalises the app.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.mutedText, height: 1.5),
            ),
            const SizedBox(height: 26),
            OutlinedButton.icon(
              onPressed: _busy ? null : _google,
              icon: const Text(
                'G',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.goldDark,
                ),
              ),
              label: const Text('Continue with Google'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 22),
            const Row(
              children: [
                Expanded(child: Divider()),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'or university CMS',
                    style: TextStyle(color: AppTheme.mutedText, fontSize: 12),
                  ),
                ),
                Expanded(child: Divider()),
              ],
            ),
            const SizedBox(height: 18),
            if (_creating) ...[
              TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  hintText: 'e.g. Umar Arif Rana',
                ),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _roll,
              decoration: const InputDecoration(
                labelText: 'Roll number',
                hintText: 'F24-BSSE-0072',
              ),
              textCapitalization: TextCapitalization.characters,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
            const SizedBox(height: 8),
            const Text(
              'CMS sign-in is a local profile on this device only. '
              'Your roll number format is checked (like F24-BSSE-0072) — '
              'there is no university server connection, so keep your '
              'password safe here.',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.mutedText,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _busy ? null : _cms,
              child: Text(
                _busy
                    ? 'Please wait…'
                    : _creating
                    ? 'Create CMS profile'
                    : 'Sign in with CMS',
              ),
            ),
            if (app.hasCmsProfile)
              TextButton(
                onPressed: () => setState(() => _creating = !_creating),
                child: Text(
                  _creating
                      ? 'Already have a profile? Sign in'
                      : 'New here? Create a CMS profile',
                ),
              ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Continue without signing in'),
            ),
          ],
        ),
      ),
    );
  }
}
