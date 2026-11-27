import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/auth_strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'main_shell.dart';

/// The breath between "signed in" and Home. Holds long enough to feel
/// deliberate, short enough not to be in the way, and warms the order load.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    this.prepareDuration = const Duration(milliseconds: 1700),
  });

  /// How long the "preparing your home" state is shown.
  final Duration prepareDuration;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);
  Timer? _timer;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.prepareDuration, _openHome);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  void _openHome() {
    if (_left || !mounted) return;
    _left = true;
    _timer?.cancel();
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, _, _) => const MainShell(),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = AuthStrings(state.language);
    final name = state.customerName;

    return Scaffold(
      key: const ValueKey('welcome-screen'),
      backgroundColor: AppColors.ink,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _pulse,
                builder: (context, _) {
                  final glow = 0.10 + _pulse.value * 0.12;
                  return Container(
                    width: 132,
                    height: 132,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.flame.withValues(alpha: glow),
                          AppColors.flame.withValues(alpha: 0),
                        ],
                      ),
                    ),
                    child: Container(
                      width: 76,
                      height: 76,
                      decoration: const BoxDecoration(
                        color: AppColors.flame,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.local_fire_department_rounded,
                        color: AppColors.white,
                        size: 40,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 22),
              Text(
                t.welcome(name),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 8),
              if (state.isAdmin)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _Badge(
                    icon: Icons.shield_outlined,
                    label: t.adminUnlocked,
                    tint: AppColors.flame,
                  ),
                )
              else if (state.sessionMode == 'guest')
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _Badge(
                    icon: Icons.person_outline_rounded,
                    label: t.guestSession,
                    tint: AppColors.inkFaint,
                  ),
                ),
              Text(
                t.preparingHome,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF9AA3B0),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: 168,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: widget.prepareDuration,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 5,
                      backgroundColor: AppColors.white.withValues(alpha: 0.12),
                      valueColor: const AlwaysStoppedAnimation(
                        AppColors.flame,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.label, required this.tint});

  final IconData icon;
  final String label;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tint.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: tint),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: tint,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
