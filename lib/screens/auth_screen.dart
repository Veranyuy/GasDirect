import 'package:flutter/material.dart';

import '../data/auth_service.dart';
import '../l10n/auth_strings.dart';
import '../l10n/legal_strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/payment_phone.dart';
import '../widgets/forgot_password_dialog.dart';
import '../widgets/language_toggle.dart';
import '../widgets/legal_links.dart';
import 'welcome_screen.dart';

/// Sign up, log in, or walk in as a guest.
///
/// Guest ordering is the launch default, so the account form never blocks a
/// customer: the guest door is always one tap away. An admin email that signs
/// in here unlocks the Admin Panel entry on the profile tab.
class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    this.welcomeDelay = const Duration(milliseconds: 1700),
  });

  /// Passed to [WelcomeScreen]; tests shorten it.
  final Duration welcomeDelay;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

enum _Mode { signUp, signIn }

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();

  _Mode _mode = _Mode.signUp;
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _switchMode(_Mode mode) {
    if (_mode == mode || _busy) return;
    setState(() {
      _mode = mode;
      _error = null;
    });
  }

  static bool _looksLikeEmail(String value) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value);

  /// First problem with the form, or null.
  String? _validate(AuthStrings t) {
    if (!_looksLikeEmail(_email.text.trim())) return t.emailInvalid;
    if (_password.text.length < 6) return t.passwordShort;
    if (_mode == _Mode.signIn) return null;
    if (_name.text.trim().length < 2) return t.nameRequired;
    if (!PaymentPhone.isCameroonNumber(_phone.text)) return t.phoneInvalid;
    return null;
  }

  Future<void> _submit() async {
    if (_busy) return;
    final state = GazScope.of(context);
    final t = AuthStrings(state.language);
    final problem = _validate(t);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      if (_mode == _Mode.signUp) {
        final account = await state.signUpAccount(
          name: _name.text,
          phone: _phone.text,
          email: _email.text.trim(),
          password: _password.text,
        );
        if (account.emailConfirmationPending) {
          if (!mounted) return;
          setState(() {
            _busy = false;
            _mode = _Mode.signIn;
          });
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(t.confirmationSent)));
          return;
        }
      } else {
        await state.signInAccount(
          email: _email.text.trim(),
          password: _password.text,
        );
      }
      if (!mounted) return;
      setState(() => _busy = false);
      _openHome();
    } on AuthFailureException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = t.authError(error.failure);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = t.errorGeneric;
      });
    }
  }

  Future<void> _continueAsGuest() async {
    if (_busy) return;
    setState(() => _busy = true);
    final state = GazScope.of(context);
    await state.continueAsGuest();
    if (!mounted) return;
    setState(() => _busy = false);
    _openHome();
  }

  /// Emails a reset link, then says where to look for it.
  Future<void> _forgotPassword() async {
    final state = GazScope.of(context);
    final t = AuthStrings(state.language);
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => ForgotPasswordDialog(initialEmail: _email.text.trim()),
    );
    if (sent != true || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t.resetLinkSent)));
  }

  void _openHome() {
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 320),
        pageBuilder: (_, _, _) =>
            WelcomeScreen(prepareDuration: widget.welcomeDelay),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = AuthStrings(state.language);
    final signingUp = _mode == _Mode.signUp;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          color: AppColors.flame,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.local_fire_department_rounded,
                          color: AppColors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'GazDirect',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      LanguageToggle(
                        language: state.language,
                        onChanged: state.setLanguage,
                      ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  Text(
                    signingUp ? t.signUpTitle : t.signInTitle,
                    style: AppText.screenTitle.copyWith(fontSize: 24),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    signingUp ? t.signUpSubtitle : t.signInSubtitle,
                    style: AppText.label.copyWith(height: 1.45),
                  ),
                  const SizedBox(height: 20),
                  _ModeSwitch(
                    mode: _mode,
                    strings: t,
                    onChanged: _switchMode,
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.line),
                      boxShadow: softShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (signingUp) ...[
                          _Field(
                            fieldKey: 'auth-name',
                            controller: _name,
                            label: t.nameLabel,
                            hint: t.nameHint,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            enabled: !_busy,
                            onChanged: () => _clearError(),
                          ),
                          const SizedBox(height: 12),
                          _Field(
                            fieldKey: 'auth-phone',
                            controller: _phone,
                            label: t.phoneLabel,
                            hint: t.phoneHint,
                            prefix: '+237 ',
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.next,
                            enabled: !_busy,
                            onChanged: () => _clearError(),
                          ),
                          const SizedBox(height: 12),
                        ],
                        _Field(
                          fieldKey: 'auth-email',
                          controller: _email,
                          label: t.emailLabel,
                          hint: t.emailHint,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          enabled: !_busy,
                          onChanged: () => _clearError(),
                        ),
                        const SizedBox(height: 12),
                        _Field(
                          fieldKey: 'auth-password',
                          controller: _password,
                          label: t.passwordLabel,
                          hint: t.passwordHint,
                          obscure: _obscure,
                          enabled: !_busy,
                          textInputAction: TextInputAction.done,
                          onSubmitted: _submit,
                          onChanged: () => _clearError(),
                          suffix: IconButton(
                            key: const ValueKey('auth-password-toggle'),
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                            tooltip: t.passwordLabel,
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 18,
                              color: AppColors.inkFaint,
                            ),
                          ),
                        ),
                        if (!signingUp) ...[
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              key: const ValueKey('auth-forgot-password'),
                              onPressed: _busy ? null : _forgotPassword,
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.flame,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                minimumSize: const Size(0, 36),
                                textStyle: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              child: Text(t.forgotPassword),
                            ),
                          ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          _ErrorBanner(message: _error!),
                        ],
                        const SizedBox(height: 18),
                        SizedBox(
                          height: 52,
                          child: FilledButton(
                            key: const ValueKey('auth-submit'),
                            onPressed: _busy ? null : _submit,
                            child: _busy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: AppColors.white,
                                    ),
                                  )
                                : Text(
                                    signingUp ? t.createAccount : t.logIn,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // A new account accepts the privacy, terms and refund
                  // policies; each is one tap away before signing up.
                  if (signingUp) ...[
                    const SizedBox(height: 14),
                    LegalConsentLinks(
                      keyPrefix: 'auth-legal',
                      intro: LegalStrings(state.language).consentSignUp,
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Expanded(child: Divider(color: AppColors.line)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          t.orDivider,
                          style: AppText.label.copyWith(fontSize: 11),
                        ),
                      ),
                      const Expanded(child: Divider(color: AppColors.line)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      key: const ValueKey('auth-guest'),
                      onPressed: _busy ? null : _continueAsGuest,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink,
                        backgroundColor: AppColors.white,
                        side: const BorderSide(color: AppColors.line),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(
                        Icons.person_outline_rounded,
                        size: 18,
                      ),
                      label: Text(
                        t.continueAsGuest,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    t.guestNote,
                    textAlign: TextAlign.center,
                    style: AppText.label.copyWith(
                      fontSize: 11,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.shield_outlined,
                          size: 13,
                          color: AppColors.inkFaint,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          t.staffHint,
                          style: AppText.label.copyWith(
                            fontSize: 10.5,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }
}

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({
    required this.mode,
    required this.strings,
    required this.onChanged,
  });

  final _Mode mode;
  final AuthStrings strings;
  final ValueChanged<_Mode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFEDF0F3),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: _tab(
              key: 'auth-mode-signup',
              label: strings.signUpTab,
              selected: mode == _Mode.signUp,
              onTap: () => onChanged(_Mode.signUp),
            ),
          ),
          Expanded(
            child: _tab(
              key: 'auth-mode-login',
              label: strings.logInTab,
              selected: mode == _Mode.signIn,
              onTap: () => onChanged(_Mode.signIn),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tab({
    required String key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? AppColors.white : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      elevation: selected ? 0 : 0,
      child: InkWell(
        key: ValueKey(key),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: selected
                ? Border.all(color: AppColors.line)
                : Border.all(color: Colors.transparent),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? AppColors.ink : AppColors.inkMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.fieldKey,
    required this.controller,
    required this.label,
    required this.hint,
    this.prefix,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = true,
    this.enabled = true,
    this.onChanged,
    this.onSubmitted,
    this.suffix,
  });

  final String fieldKey;
  final TextEditingController controller;
  final String label;
  final String hint;
  final String? prefix;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final bool autocorrect;
  final bool enabled;
  final VoidCallback? onChanged;
  final Future<void> Function()? onSubmitted;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: ValueKey(fieldKey),
      controller: controller,
      enabled: enabled,
      obscureText: obscure,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      autocorrect: autocorrect,
      onChanged: (_) => onChanged?.call(),
      onSubmitted: (_) => onSubmitted?.call(),
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.ink,
      ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixText: prefix,
        isDense: true,
        suffixIcon: suffix,
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('auth-error'),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF3C4C4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.error_outline_rounded,
              size: 15,
              color: Color(0xFFA32424),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: Color(0xFF8C2020),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
