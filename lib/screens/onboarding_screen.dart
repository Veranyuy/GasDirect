import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/onboarding_store.dart';
import '../l10n/auth_strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/language_toggle.dart';
import 'auth_screen.dart';

/// Night palette shared by the three slides. The navy is sampled from the
/// artwork's own sky, so the illustration melts into the page instead of
/// sitting in a frame.
const Color kOnboardingNavy = Color(0xFF2D333A);
const Color kOnboardingDeep = Color(0xFF191E25);
const Color kOnboardingMuted = Color(0xFFA9B3C0);

/// Slide 1: the supplied lady-orders / cargo-tricycle illustration, cropped out
/// of its phone mock-up.
const String kOnboardingHeroAsset = 'assets/images/onboarding_slide_1.png';

/// Intrinsic size of [kOnboardingHeroAsset].
const Size kOnboardingHeroSize = Size(586, 713);

/// The baked "CONTINUE TO SIGN UP" pill on slide 1, as fractions of the
/// artwork, so the tap target lands exactly on the painted button at every
/// width.
const Rect kOnboardingHeroCta = Rect.fromLTRB(0.0648, 0.8640, 0.9061, 0.9593);

/// Slides 2 and 3: the tall 9:16 illustrated screens.
const String kOnboardingSwapAsset = 'assets/images/onboarding_slide_2.png';
const String kOnboardingShopAsset = 'assets/images/onboarding_slide_3.png';

/// Intrinsic size of both tall slides. The painted dots and "Skip" row is
/// trimmed off the top: the app draws its own, and a painted copy would sit
/// half-cropped at the edge on a 9:19 phone.
const Size kOnboardingTallSize = Size(768, 1306);

/// The baked "NEXT" / "GET STARTED" pill on slides 2 and 3, as fractions of
/// [kOnboardingTallSize].
const Rect kOnboardingTallCta = Rect.fromLTRB(0.0638, 0.8800, 0.9128, 0.9487);

/// Three-slide first launch: the illustrated hero, the safe-swap story and the
/// extras / cash-on-delivery story. Shown once, then remembered.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pages = PageController();
  int _index = 0;
  bool _leaving = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_leaving) return;
    _leaving = true;
    await OnboardingStore.markSeen();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 320),
        pageBuilder: (_, _, _) => const AuthScreen(),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  void _next() {
    if (_index >= 2) {
      _finish();
      return;
    }
    _pages.nextPage(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = AuthStrings(state.language);

    return Scaffold(
      backgroundColor: kOnboardingNavy,
      body: Stack(
        children: [
          const Positioned.fill(child: _NightBackdrop()),
          PageView(
            key: const ValueKey('onboarding-carousel'),
            controller: _pages,
            onPageChanged: (index) => setState(() => _index = index),
            children: [
              _ArtSlide(
                asset: kOnboardingHeroAsset,
                artSize: kOnboardingHeroSize,
                cta: kOnboardingHeroCta,
                imageKey: 'onboarding-hero',
                buttonKey: 'onboarding-continue',
                buttonLabel: t.continueToSignUp,
                onPressed: _finish,
              ),
              _ArtSlide(
                asset: kOnboardingSwapAsset,
                artSize: kOnboardingTallSize,
                cta: kOnboardingTallCta,
                imageKey: 'onboarding-hero-2',
                buttonKey: 'onboarding-next',
                buttonLabel: t.next,
                onPressed: _next,
              ),
              _ArtSlide(
                asset: kOnboardingShopAsset,
                artSize: kOnboardingTallSize,
                cta: kOnboardingTallCta,
                imageKey: 'onboarding-hero-3',
                buttonKey: 'onboarding-get-started',
                buttonLabel: t.getStarted,
                onPressed: _finish,
              ),
            ],
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 12, 0),
                child: Row(
                  children: [
                    _PageDots(index: _index, count: 3),
                    const Spacer(),
                    LanguageToggle(
                      language: state.language,
                      onChanged: state.setLanguage,
                    ),
                    const SizedBox(width: 6),
                    _SkipButton(label: t.skip, onTap: _finish),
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

/// One illustrated page. The artwork fills the screen edge to edge and the pill
/// painted into it is the tap target, so the hit area follows the picture even
/// when [BoxFit.cover] crops it.
class _ArtSlide extends StatelessWidget {
  const _ArtSlide({
    required this.asset,
    required this.artSize,
    required this.cta,
    required this.imageKey,
    required this.buttonKey,
    required this.buttonLabel,
    required this.onPressed,
  });

  final String asset;

  /// Intrinsic size of [asset]; places [cta] on screen once the art is cropped.
  final Size artSize;

  /// The pill painted into the artwork, as fractions of the artwork.
  final Rect cta;

  final String imageKey;
  final String buttonKey;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final box = constraints.biggest;
        final target =
            _coverRect(box, artSize, cta).intersect(Offset.zero & box);

        return Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                asset,
                key: ValueKey(imageKey),
                fit: BoxFit.cover,
                alignment: Alignment.center,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => _ArtFallback(label: buttonLabel),
              ),
            ),
            Positioned.fromRect(
              rect: target,
              child: Semantics(
                button: true,
                label: buttonLabel,
                child: GestureDetector(
                  key: ValueKey(buttonKey),
                  behavior: HitTestBehavior.opaque,
                  onTap: onPressed,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Where [fractions] — a rect in 0..1 artwork space — lands once the artwork is
/// cropped to fill [box] with [BoxFit.cover] and centred.
Rect _coverRect(Size box, Size art, Rect fractions) {
  final scale = math.max(box.width / art.width, box.height / art.height);
  final left = (box.width - art.width * scale) / 2;
  final top = (box.height - art.height * scale) / 2;
  return Rect.fromLTRB(
    left + fractions.left * art.width * scale,
    top + fractions.top * art.height * scale,
    left + fractions.right * art.width * scale,
    top + fractions.bottom * art.height * scale,
  );
}

/// Shown only if an asset cannot be decoded, so a broken bundle never leaves a
/// blank first launch.
class _ArtFallback extends StatelessWidget {
  const _ArtFallback({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: kOnboardingDeep,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.local_fire_department_rounded,
                color: AppColors.flame,
                size: 44,
              ),
              const SizedBox(height: 12),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.index, required this.count});

  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            margin: const EdgeInsets.only(right: 6),
            width: i == index ? 20 : 7,
            height: 7,
            decoration: BoxDecoration(
              color: i == index
                  ? AppColors.flame
                  : AppColors.white.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
      ],
    );
  }
}

class _SkipButton extends StatelessWidget {
  const _SkipButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      key: const ValueKey('onboarding-skip'),
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.white,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class _NightBackdrop extends StatelessWidget {
  const _NightBackdrop();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [kOnboardingDeep, kOnboardingNavy],
        ),
      ),
    );
  }
}
