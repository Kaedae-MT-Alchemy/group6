import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/app_config.dart';
import '../../core/backend.dart';
import '../../core/result.dart';
import '../../repositories/auth_repository.dart';
import '../../state/auth_controller.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;
  String? _notice;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  String get _nextRoute {
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map && args['next'] is String) {
      final next = args['next'] as String;
      if (next.isNotEmpty && next.startsWith('/')) return next;
    }
    // Also support /login?next=… via route name parsing.
    final name = ModalRoute.of(context)?.settings.name ?? '';
    final q = name.indexOf('?next=');
    if (q >= 0) {
      final next = Uri.decodeComponent(name.substring(q + 6));
      if (next.startsWith('/')) return next;
    }
    return '';
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    final controller = ref.read(authControllerProvider);
    if (!controller.isConfigured) {
      setState(() {
        _busy = false;
        _error =
            'Backend is not configured. Set SUPABASE_URL and SUPABASE_ANON_KEY, then rebuild. See README → Setup.';
      });
      return;
    }
    final Result<UserProfile> result = await controller.signIn(
      email: _email.text,
      password: _password.text,
    );
    if (!mounted) return;
    result.when(
      success: (profile) {
        setState(() {
          _busy = false;
          _notice = 'Signed in as ${profile.displayName}';
        });
        final next = _nextRoute;
        final route = next.isNotEmpty ? next : profile.homeRoute;
        Navigator.pushNamedAndRemoveUntil(context, route, (r) => false);
      },
      failure: (f) {
        setState(() {
          _busy = false;
          _error = f.message;
        });
      },
    );
  }

  Future<void> _forgotPassword() async {
    final controller = TextEditingController(text: _email.text);
    final key = GlobalKey<FormState>();
    if (!ref.read(authControllerProvider).isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Password reset needs backend configuration. See README.')),
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Reset password'),
        content: Form(
          key: key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Enter your account email. A reset link is sent only if the email service is configured on the server.',
                style: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: controller,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email address *',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Email address is required';
                  }
                  if (!RegExp(r'^[\w\.\-]+@([\w\-]+\.)+[\w\-]{2,4}$')
                      .hasMatch(v.trim())) {
                    return 'Invalid email format';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (!key.currentState!.validate()) return;
              final res = await ref
                  .read(authControllerProvider)
                  .sendPasswordReset(controller.text.trim());
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              res.when(
                success: (_) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text(
                            'If that account exists, a reset link was sent to ${controller.text.trim()}.')),
                  );
                },
                failure: (f) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(f.message)));
                },
              );
            },
            child: const Text('Send reset link'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final narrow = isMobile(context);
    final configured = Backend.isConfigured;

    return Container(
      width: double.infinity,
      color: AppColors.bg,
      padding: const EdgeInsets.symmetric(vertical: 56),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 940),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: AppColors.border),
              boxShadow: [
                BoxShadow(
                  color: AppColors.deepBlue.withValues(alpha: .08),
                  blurRadius: 40,
                  offset: const Offset(0, 18),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: narrow
                ? Column(children: [_visual(), _form(configured)])
                : IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 6, child: _visual()),
                        Expanded(flex: 6, child: _form(configured)),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    ).animate().fadeIn(duration: 460.ms);
  }

  Widget _visual() {
    return Container(
      padding: const EdgeInsets.all(34),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF3E2E6B), AppColors.purple],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('WELCOME BACK',
              style: TextStyle(
                  color: AppColors.softYellow,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                  fontSize: 12)),
          const SizedBox(height: 16),
          Text(
            'Continue your learning journey',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(color: Colors.white, fontSize: 28),
          ),
          const SizedBox(height: 16),
          Text(
            'Sign in to access courses, certificates, your orders — or your organization dashboard.',
            style: TextStyle(
                color: Colors.white.withValues(alpha: .85),
                fontSize: 14.5,
                height: 1.65),
          ),
          const SizedBox(height: 26),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  Backend.isConfigured ? 'Your account' : 'Setup required',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 14),
                ),
                const SizedBox(height: 10),
                Text(
                  Backend.isConfigured
                      ? 'Roles (learner, employer, administrator) are assigned server-side and cannot be chosen here.'
                      : 'Set SUPABASE_URL and SUPABASE_ANON_KEY to enable sign-in. No password is accepted until the backend is configured.',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          const Spacer(),
          GhostButton(
            label: 'Create an account',
            compact: true,
            onPressed: () =>
                Navigator.pushReplacementNamed(context, '/register'),
          ),
        ],
      ),
    );
  }

  Widget _form(bool configured) {
    return Padding(
      padding: const EdgeInsets.all(34),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('Sign in',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Access your MT Alchemy account.',
                style: TextStyle(fontSize: 14)),
            if (!configured) ...[
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.softYellow.withValues(alpha: .25),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.warning),
                ),
                child: const Text(
                  'Backend not configured — sign-in is unavailable. Configure Supabase (README → Setup) to enable real authentication.',
                  style: TextStyle(fontSize: 13, height: 1.5),
                ),
              ),
            ],
            const SizedBox(height: 24),
            const Text('Email address',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
            const SizedBox(height: 8),
            TextFormField(
              controller: _email,
              enabled: configured && !_busy,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                hintText: 'you@example.com',
                prefixIcon: Icon(Icons.mail_outline_rounded),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Email address is required';
                }
                if (!RegExp(r'^[\w\.\-]+@([\w\-]+\.)+[\w\-]{2,4}$')
                    .hasMatch(v.trim())) {
                  return 'Invalid email format';
                }
                return null;
              },
            ),
            const SizedBox(height: 18),
            const Text('Password',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
            const SizedBox(height: 8),
            TextFormField(
              controller: _password,
              enabled: configured && !_busy,
              obscureText: _obscure,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                hintText: 'Enter your password',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(_obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined),
                ),
              ),
              validator: (v) {
                if (v == null || v.isEmpty) return 'Password is required';
                if (v.length < 8) return 'Use at least 8 characters';
                return null;
              },
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Spacer(),
                TextButton(
                  onPressed: configured && !_busy ? _forgotPassword : null,
                  child: const Text('Forgot password?'),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(color: AppColors.danger, fontSize: 13),
              ),
            ],
            if (_notice != null) ...[
              const SizedBox(height: 8),
              Text(
                _notice!,
                style: const TextStyle(color: AppColors.success, fontSize: 13),
              ),
            ],
            const SizedBox(height: 14),
            PrimaryButton(
              label: _busy ? 'Signing in…' : 'Sign in',
              icon: Icons.login_rounded,
              wide: true,
              onPressed: configured && !_busy ? _submit : null,
            ),
            const SizedBox(height: 16),
            Center(
              child: TextButton(
                onPressed: () =>
                    Navigator.pushReplacementNamed(context, '/register'),
                child: const Text('New here? Create an account'),
              ),
            ),
            if (AppConfig.appEnv != 'production') ...[
              const SizedBox(height: 8),
              const Center(
                child: Text(
                  'Roles are loaded from the server after sign-in.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
