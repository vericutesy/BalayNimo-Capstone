import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:balaynimo/core/l10n/app_strings.dart';
import 'package:balaynimo/core/utils/validators.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/auth/presentation/auth_providers.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await runGuarded(context, (b) => setState(() => _busy = b), () {
      return ref
          .read(authRepositoryProvider)
          .signIn(email: _email.text, password: _password.text);
    });
    // On success the router redirects automatically.
  }

  Future<void> _forgot() async {
    final err = Validators.email(_email.text);
    if (err != null) {
      showMessage(context, 'Enter your email above first.', error: true);
      return;
    }
    final ok = await runGuarded(context, (b) => setState(() => _busy = b),
        () => ref.read(authRepositoryProvider).sendPasswordReset(_email.text));
    if (ok && mounted) showMessage(context, AppStrings.resetSent);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(Icons.home_work_rounded,
                        size: 64, color: scheme.primary),
                    const SizedBox(height: 12),
                    Text(AppStrings.appName,
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .headlineLarge
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(AppStrings.tagline,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium),
                    const SizedBox(height: 32),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration:
                          const InputDecoration(labelText: AppStrings.email),
                      validator: Validators.email,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _password,
                      obscureText: _obscure,
                      autofillHints: const [AutofillHints.password],
                      decoration: InputDecoration(
                        labelText: AppStrings.password,
                        suffixIcon: IconButton(
                          icon: Icon(_obscure
                              ? Icons.visibility
                              : Icons.visibility_off),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      validator: Validators.required,
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _busy ? null : _forgot,
                        child: const Text(AppStrings.forgotPassword),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2.5))
                          : const Text(AppStrings.login),
                    ),
                    const SizedBox(height: 12),
                    if (!kIsWeb)
                      TextButton(
                        onPressed: _busy ? null : () => context.go('/register'),
                        child: const Text(AppStrings.noAccount),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
