import 'package:flutter/material.dart';

import '../data/admin_service.dart';
import '../l10n/admin_strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'admin_panel_screen.dart';

/// The single door to every admin surface. Customers never see a button that
/// calls this: it is reached by long-pressing the logo, or by the `/admin`
/// route.
Future<void> openAdminPanel(BuildContext context) async {
  final state = GazScope.of(context);
  if (state.isAdmin) {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/admin/panel'),
        builder: (_) => const AdminPanelScreen(),
      ),
    );
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/admin'),
      builder: (_) => const AdminSignInScreen(),
    ),
  );
}

class AdminSignInScreen extends StatefulWidget {
  const AdminSignInScreen({super.key});

  @override
  State<AdminSignInScreen> createState() => _AdminSignInScreenState();
}

class _AdminSignInScreenState extends State<AdminSignInScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _busy = false;
  String? _formError;
  AdminAuthError? _authError;

  @override
  void initState() {
    super.initState();
    // A remembered Supabase session that is still an admin skips the form.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (GazScope.of(context).isAdmin) _openPanel();
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _openPanel() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/admin/panel'),
        builder: (_) => const AdminPanelScreen(),
      ),
    );
  }

  Future<void> _submit() async {
    if (_busy) return;
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty) {
      setState(() => _formError = AdminStrings(GazScope.of(context).language).emailRequired);
      return;
    }
    if (password.isEmpty) {
      setState(() => _formError = AdminStrings(GazScope.of(context).language).passwordRequired);
      return;
    }

    setState(() {
      _busy = true;
      _formError = null;
      _authError = null;
    });
    try {
      await GazScope.of(context).adminSignIn(email, password);
      if (!mounted) return;
      _openPanel();
    } on AdminAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _authError = error.error;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _authError = AdminAuthError.offline;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final s = AdminStrings(state.language);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.canvas,
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: state.t.back,
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: const BoxDecoration(
                      color: AppColors.ink,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.shield_outlined,
                      color: AppColors.white,
                      size: 26,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  s.signInTitle,
                  textAlign: TextAlign.center,
                  style: AppText.screenTitle.copyWith(fontSize: 22),
                ),
                const SizedBox(height: 6),
                Text(
                  s.signInSubtitle,
                  textAlign: TextAlign.center,
                  style: AppText.label.copyWith(height: 1.4),
                ),
                const SizedBox(height: 22),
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
                      TextField(
                        key: const ValueKey('admin-email'),
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        onChanged: (_) {
                          if (_formError != null || _authError != null) {
                            setState(() {
                              _formError = null;
                              _authError = null;
                            });
                          }
                        },
                        decoration: InputDecoration(
                          labelText: s.email,
                          hintText: s.emailHint,
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('admin-password'),
                        controller: _password,
                        enabled: !_busy,
                        obscureText: true,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        onChanged: (_) {
                          if (_formError != null || _authError != null) {
                            setState(() {
                              _formError = null;
                              _authError = null;
                            });
                          }
                        },
                        decoration: InputDecoration(
                          labelText: s.password,
                          errorText: _formError,
                          isDense: true,
                        ),
                      ),
                      if (_authError != null) ...[
                        const SizedBox(height: 14),
                        _SignInError(error: _authError!, strings: s),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 50,
                        child: FilledButton(
                          key: const ValueKey('admin-sign-in'),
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
                              : Text(s.signIn),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  s.accessHint,
                  textAlign: TextAlign.center,
                  style: AppText.label.copyWith(fontSize: 11.5, height: 1.45),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SignInError extends StatelessWidget {
  const _SignInError({required this.error, required this.strings});

  final AdminAuthError error;
  final AdminStrings strings;

  @override
  Widget build(BuildContext context) {
    final refused = error == AdminAuthError.unauthorized;
    final title = switch (error) {
      AdminAuthError.unauthorized => strings.unauthorized,
      AdminAuthError.invalidCredentials => strings.invalidCredentials,
      AdminAuthError.emailNotConfirmed => strings.emailNotConfirmed,
      AdminAuthError.offline => strings.offline,
    };

    return Container(
      key: const ValueKey('admin-sign-in-error'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: refused ? const Color(0xFFFDECEC) : const Color(0xFFFFF4D6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: refused ? const Color(0xFFF3C4C4) : const Color(0xFFF1D99B),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                refused ? Icons.block_rounded : Icons.error_outline_rounded,
                size: 16,
                color: refused ? const Color(0xFFA32424) : const Color(0xFF8A5A00),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: refused
                        ? const Color(0xFFA32424)
                        : const Color(0xFF6B4600),
                  ),
                ),
              ),
            ],
          ),
          if (refused) ...[
            const SizedBox(height: 6),
            Text(
              strings.unauthorizedBody,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: Color(0xFF7A2A2A),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
