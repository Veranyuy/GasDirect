import 'dart:async';

import 'package:flutter/material.dart';

import '../data/onboarding_store.dart';
import '../l10n/gaz_strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/language_toggle.dart';
import 'auth_screen.dart';
import 'main_shell.dart';
import 'onboarding_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1900), _openNext);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// The language choice is offered on the first screen; switching keeps the
  /// splash up for another beat so the pill does not get swept away mid-tap.
  void _chooseLanguage(AppLanguage next) {
    GazScope.of(context).setLanguage(next);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1200), _openNext);
  }

  /// First launch opens the carousel, a seen-but-undecided install opens the
  /// account screen, and everyone else goes straight home.
  Future<void> _openNext() async {
    if (_navigated || !mounted) return;
    // A recovery link can put the set-password screen on top while the splash
    // is still up; do not replace it with the launch route.
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    _navigated = true;
    _timer?.cancel();
    GazScope.of(context).load();
    final route = await resolveLaunchRoute();
    if (!mounted) return;
    final next = switch (route) {
      LaunchRoute.onboarding => const OnboardingScreen(),
      LaunchRoute.auth => const AuthScreen(),
      LaunchRoute.home => const MainShell(),
    };
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, _, _) => next,
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);

    return Scaffold(
      backgroundColor: AppColors.flame,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openNext,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 190,
                height: 190,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    for (final size in [188.0, 148.0, 110.0])
                      Container(
                        width: size,
                        height: size,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.09),
                          ),
                        ),
                      ),
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.local_fire_department_rounded,
                        color: AppColors.white,
                        size: 46,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              const               Text(
                'GazDirect',
                style: TextStyle(
                  color: AppColors.white,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 26),
              LanguageToggle(
                language: state.language,
                onChanged: _chooseLanguage,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
