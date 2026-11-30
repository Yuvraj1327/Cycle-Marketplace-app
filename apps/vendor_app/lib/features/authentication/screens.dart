import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/config.dart';
import '../../app/theme.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_service.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/google_button.dart';
import '../../core/widgets/step_progress.dart';
import '../../core/widgets/vendor_logo.dart';
import '../../core/widgets/vendor_widgets.dart';

String? validateEmail(String? v) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim())
    ? null
    : 'Enter a valid e-mail';
String? validatePassword(String? v) =>
    (v ?? '').length < 8 ? 'At least 8 characters' : null;

/// Shared frame for the signed-out screens: a branded gradient header (brand mark or back button, headline, subtitle)
/// above a width-capped, scrollable form area.
class _AuthScaffold extends StatelessWidget {
  const _AuthScaffold({
    required this.title,
    required this.subtitle,
    required this.children,
    this.showBack = false,
  });
  final String title, subtitle;
  final List<Widget> children;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _AuthHeader(
                  top: top,
                  title: title,
                  subtitle: subtitle,
                  showBack: showBack,
                ),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                      child: AutofillGroup(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: children,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthHeader extends StatelessWidget {
  const _AuthHeader({
    required this.top,
    required this.title,
    required this.subtitle,
    required this.showBack,
  });
  final double top;
  final String title, subtitle;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF17A05B), AppColors.primary],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Stack(
        children: [
          // Soft decorative discs give the flat gradient some depth.
          Positioned(top: -50, right: -40, child: _Disc(180, .08)),
          Positioned(bottom: -60, left: -50, child: _Disc(150, .06)),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Padding(
                padding: EdgeInsets.fromLTRB(24, top + 14, 24, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (showBack) ...[
                          IconButton(
                            tooltip: 'Back',
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.white.withValues(
                                alpha: .16,
                              ),
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.arrow_back_rounded),
                            onPressed: () => context.canPop()
                                ? context.pop()
                                : context.go('/login'),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Flexible(child: _BrandMark(compact: showBack)),
                      ],
                    ),
                    SizedBox(height: showBack ? 24 : 36),
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.4,
                              height: 1.15,
                            ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .82),
                        fontSize: 15,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Disc extends StatelessWidget {
  const _Disc(this.size, this.alpha);
  final double size, alpha;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: alpha),
      ),
    ),
  );
}

/// The Cycle Vendor logo (shared asset) next to the wordmark, designed to sit on the gradient header.
class _BrandMark extends StatelessWidget {
  const _BrandMark({this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        VendorLogo(size: compact ? 40 : 54),
        SizedBox(width: compact ? 10 : 12),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'Cycle Vendor',
              maxLines: 1,
              style: TextStyle(
                color: Colors.white,
                fontSize: compact ? 17 : 21,
                fontWeight: FontWeight.w800,
                letterSpacing: -.2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Show/hide toggle shared by every password field.
class _VisibilityToggle extends StatelessWidget {
  const _VisibilityToggle({required this.hidden, required this.onToggle});
  final bool hidden;
  final VoidCallback onToggle;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: hidden ? 'Show password' : 'Hide password',
    icon: Icon(
      hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
    ),
    onPressed: onToggle,
  );
}

/// A bottom "switch screen" row: muted question + a link-style button.
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.question,
    required this.action,
    required this.onPressed,
  });
  final String question, action;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(question, style: TextStyle(color: context.palette.muted)),
      TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
        child: Text(action),
      ),
    ],
  );
}

enum PasswordStrength { empty, weak, fair, good, strong }

/// Advisory only (the hard rule stays [validatePassword]): length plus character variety.
PasswordStrength passwordStrength(String v) {
  if (v.isEmpty) return PasswordStrength.empty;
  var score = 0;
  if (v.length >= 8) score++;
  if (v.length >= 12) score++;
  if (RegExp(r'[a-z]').hasMatch(v) && RegExp(r'[A-Z]').hasMatch(v)) score++;
  if (RegExp(r'\d').hasMatch(v)) score++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(v)) score++;
  if (v.length < 8) return PasswordStrength.weak;
  return switch (score) {
    <= 2 => PasswordStrength.fair,
    3 => PasswordStrength.good,
    _ => PasswordStrength.strong,
  };
}

class _StrengthMeter extends StatelessWidget {
  const _StrengthMeter(this.password);
  final String password;
  @override
  Widget build(BuildContext context) {
    final level = passwordStrength(password);
    if (level == PasswordStrength.empty) return const SizedBox.shrink();
    final (label, color, filled) = switch (level) {
      PasswordStrength.weak => ('Too short', AppColors.danger, 1),
      PasswordStrength.fair => ('Fair', AppColors.warning, 2),
      PasswordStrength.good => ('Good', AppColors.info, 3),
      _ => ('Strong', AppColors.success, 4),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 8, left: 2, right: 2),
      child: Semantics(
        label: 'Password strength: $label',
        excludeSemantics: true,
        child: Row(
          children: [
            for (var i = 0; i < 4; i++) ...[
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 4,
                  decoration: BoxDecoration(
                    color: i < filled ? color : context.palette.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              if (i < 3) const SizedBox(width: 4),
            ],
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small reassurance line under the primary action.
class _TrustNote extends StatelessWidget {
  const _TrustNote(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.lock_outline, size: 14, color: context.palette.muted),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.palette.muted, fontSize: 12.5),
          ),
        ),
      ],
    ),
  );
}

class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Center(
        child: auth.status == AuthStatus.error
            ? Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.wifi_off_rounded,
                      color: Colors.white,
                      size: 48,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      auth.message ?? 'Could not connect.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.primary,
                        minimumSize: const Size(160, 48),
                      ),
                      onPressed: () =>
                          ref.read(authControllerProvider.notifier).retry(),
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              )
            : const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  VendorLogo(size: 104),
                  SizedBox(height: 16),
                  Text(
                    'Cycle Vendor',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text('Business app', style: TextStyle(color: Colors.white70)),
                  SizedBox(height: 28),
                  SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 3,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Shown instead of crashing when the build has no Supabase configuration.
class ConfigErrorScreen extends StatelessWidget {
  const ConfigErrorScreen({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Padding(
      padding: EdgeInsets.all(28),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.settings_suggest_outlined,
              size: 56,
              color: AppColors.warning,
            ),
            SizedBox(height: 14),
            Text(
              'App not configured',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 8),
            Text(
              'This build was made without SUPABASE_URL and SUPABASE_ANON_KEY.\nRebuild with --dart-define=SUPABASE_URL=… --dart-define=SUPABASE_ANON_KEY=… (and API_BASE_URL).',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    ),
  );
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController(), _password = TextEditingController();
  bool _busy = false, _hide = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .signIn(_email.text, _password.text);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Google signs in an existing account. The business role/approval gate is the same `/auth/me` check as a password sign-in.
  Future<void> _google() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).signInWithGoogle();
    } on AuthCancelled {
      // the user dismissed the Google chooser: not an error
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = ref.watch(authControllerProvider).message;
    return _AuthScaffold(
      title: 'Sign in to your business',
      subtitle: 'Manage products, orders and service bookings.',
      children: [
        if (notice != null) StatusBanner(notice),
        if (_error != null)
          StatusBanner(
            _error!,
            color: AppColors.danger,
            icon: Icons.error_outline,
          ),
        Form(
          key: _form,
          child: Column(
            children: [
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                enableSuggestions: false,
                autofillHints: const [
                  AutofillHints.username,
                  AutofillHints.email,
                ],
                decoration: const InputDecoration(
                  labelText: 'E-mail',
                  prefixIcon: Icon(Icons.mail_outline),
                ),
                validator: validateEmail,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                obscureText: _hide,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: _VisibilityToggle(
                    hidden: _hide,
                    onToggle: () => setState(() => _hide = !_hide),
                  ),
                ),
                validator: (v) =>
                    (v ?? '').isEmpty ? 'Enter your password' : null,
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _busy ? null : () => context.push('/forgot-password'),
            child: const Text('Forgot password?'),
          ),
        ),
        const SizedBox(height: 4),
        AppButton(label: 'Sign in', busy: _busy, onPressed: _submit),
        if (AppConfig.googleSignInSupported) ...[
          const OrDivider(),
          GoogleSignInButton(onPressed: _busy ? null : _google),
        ],
        const SizedBox(height: 20),
        _SwitchRow(
          question: 'New business?',
          action: 'Create a vendor account',
          onPressed: () => context.push('/register'),
        ),
      ],
    );
  }
}

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});
  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _email = TextEditingController(),
      _phone = TextEditingController(),
      _password = TextEditingController(),
      _confirm = TextEditingController();
  bool _busy = false, _hide = true, _hideConfirm = true;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final signedIn = await ref
          .read(authControllerProvider.notifier)
          .signUp(
            email: _email.text,
            password: _password.text,
            fullName: _name.text,
            phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
          );
      if (!signedIn && mounted) {
        showSnack(
          context,
          'Account created. Confirm your e-mail, then sign in.',
        );
        context.go('/login');
      }
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _password.addListener(() => setState(() {})); // drives the strength meter
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(
    showBack: true,
    title: 'Create a vendor account',
    subtitle:
        'Start with your login. Next you will submit your business details for verification.',
    children: [
      const Padding(
        padding: EdgeInsets.only(bottom: 22),
        child: StepProgress(step: 1, total: 2, label: 'Your login'),
      ),
      if (_error != null)
        StatusBanner(
          _error!,
          color: AppColors.danger,
          icon: Icons.error_outline,
        ),
      Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              decoration: const InputDecoration(
                labelText: 'Your full name',
                prefixIcon: Icon(Icons.person_outline),
              ),
              validator: (v) =>
                  (v ?? '').trim().length < 2 ? 'Enter your name' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'E-mail',
                prefixIcon: Icon(Icons.mail_outline),
              ),
              validator: validateEmail,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.telephoneNumber],
              decoration: const InputDecoration(
                labelText: 'Mobile number (optional)',
                hintText: '+919876543210',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ||
                      RegExp(r'^\+?[0-9]{7,15}$').hasMatch(v!.trim())
                  ? null
                  : 'Enter 7-15 digits',
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              obscureText: _hide,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: 'Password',
                helperText: 'At least 8 characters',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: _VisibilityToggle(
                  hidden: _hide,
                  onToggle: () => setState(() => _hide = !_hide),
                ),
              ),
              validator: validatePassword,
            ),
            _StrengthMeter(_password.text),
            const SizedBox(height: 14),
            TextFormField(
              controller: _confirm,
              obscureText: _hideConfirm,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'Confirm password',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: _VisibilityToggle(
                  hidden: _hideConfirm,
                  onToggle: () => setState(() => _hideConfirm = !_hideConfirm),
                ),
              ),
              validator: (v) =>
                  v == _password.text ? null : 'Passwords do not match',
            ),
          ],
        ),
      ),
      const SizedBox(height: 24),
      AppButton(label: 'Create account', busy: _busy, onPressed: _submit),
      const _TrustNote('Your details are only used to verify your business.'),
      const SizedBox(height: 12),
      _SwitchRow(
        question: 'Already registered?',
        action: 'Sign in',
        onPressed: () =>
            context.canPop() ? context.pop() : context.go('/login'),
      ),
    ],
  );
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _busy = false, _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    // After a send the form is replaced by the confirmation panel (currentState is null): "Resend" skips validation, the address was already valid.
    if (_busy || !(_form.currentState?.validate() ?? true)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authServiceProvider).sendPasswordReset(_email.text);
      if (mounted) setState(() => _sent = true);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(
    showBack: true,
    title: _sent ? 'Check your inbox' : 'Reset your password',
    subtitle: _sent
        ? 'If an account exists for ${_email.text.trim()}, a reset link is on its way. It may take a minute to arrive.'
        : 'Enter the e-mail you registered with and we will send you a link to choose a new password.',
    children: [
      if (_error != null)
        StatusBanner(
          _error!,
          color: AppColors.danger,
          icon: Icons.error_outline,
        ),
      if (_sent) ...[
        const StatusBanner(
          'Reset link sent. Check your spam folder if you do not see it.',
          color: AppColors.success,
          icon: Icons.mark_email_read_outlined,
        ),
        const SizedBox(height: 8),
        AppButton(
          label: 'Back to sign in',
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/login'),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: _busy ? null : _send,
          child: Text(_busy ? 'Sending…' : 'Resend link'),
        ),
      ] else ...[
        Form(
          key: _form,
          child: TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            autofillHints: const [AutofillHints.email],
            onFieldSubmitted: (_) => _send(),
            decoration: const InputDecoration(
              labelText: 'E-mail',
              prefixIcon: Icon(Icons.mail_outline),
            ),
            validator: validateEmail,
          ),
        ),
        const SizedBox(height: 20),
        AppButton(label: 'Send reset link', busy: _busy, onPressed: _send),
        const SizedBox(height: 4),
        TextButton(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/login'),
          child: const Text('Back to sign in'),
        ),
      ],
    ],
  );
}

String get supportHint => AppConfig.supportEmail.isNotEmpty
    ? ' Contact ${AppConfig.supportEmail}.'
    : '';
