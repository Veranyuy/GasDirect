import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/onboarding_store.dart';
import '../l10n/auth_strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/gas_cylinder.dart';
import 'auth_screen.dart';

/// Night palette shared by the three slides. The navy is sampled from the
/// artwork's own sky, so the illustration melts into the page instead of
/// sitting in a frame.
const Color kOnboardingNavy = Color(0xFF2D333A);
const Color kOnboardingDeep = Color(0xFF191E25);
const Color kOnboardingMuted = Color(0xFFA9B3C0);

/// The supplied illustration, cropped out of its phone mock-up.
const String kOnboardingHeroAsset =
    'assets/images/onboarding/onboarding_slide_1.png';

/// Intrinsic size of [kOnboardingHeroAsset].
const Size kOnboardingHeroSize = Size(586, 713);

/// The baked "CONTINUE TO SIGN UP" pill, as fractions of the artwork, so the
/// tap target lands exactly on the painted button at every width.
const Rect kOnboardingHeroCta = Rect.fromLTRB(0.0648, 0.8640, 0.9061, 0.9593);

/// Three-slide first launch: the illustrated hero, the 1-to-1 swap story and
/// the shop / cash-on-delivery story. Shown once, then remembered.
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
    final t = AuthStrings(GazScope.of(context).language);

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
              _HeroSlide(onContinue: _finish),
              _StorySlide(
                title: t.slideSwapTitle,
                body: t.slideSwapBody,
                art: _SwapArt(strings: t),
                buttonKey: 'onboarding-next',
                buttonLabel: t.next,
                onPressed: _next,
              ),
              _StorySlide(
                title: t.slideShopTitle,
                body: t.slideShopBody,
                art: _ShopArt(strings: t),
                buttonKey: 'onboarding-get-started',
                buttonLabel: t.getStarted,
                onPressed: _next,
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

/// Slide 1: the artwork is the page. Its baked CTA is the tap target.
class _HeroSlide extends StatelessWidget {
  const _HeroSlide({required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final t = AuthStrings(GazScope.of(context).language);
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = width *
            kOnboardingHeroSize.height /
            kOnboardingHeroSize.width;
        // The baked CTA ends ~4% above the artwork's bottom edge; keep that
        // clear of the gesture bar and of the top bar on very short screens.
        final top = math.max(
          76.0,
          constraints.maxHeight - bottomInset - 10 - height,
        );

        return Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: top,
              height: height,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Image.asset(
                      kOnboardingHeroAsset,
                      key: const ValueKey('onboarding-hero'),
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.medium,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const _HeroFallback(),
                    ),
                  ),
                  // Feather the artwork's top edge into the sky above it.
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 20,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              kOnboardingNavy,
                              kOnboardingNavy.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: width * kOnboardingHeroCta.left,
                    top: height * kOnboardingHeroCta.top,
                    width: width *
                        (kOnboardingHeroCta.right - kOnboardingHeroCta.left),
                    height: height *
                        (kOnboardingHeroCta.bottom - kOnboardingHeroCta.top),
                    child: Semantics(
                      button: true,
                      label: t.continueToSignUp,
                      child: GestureDetector(
                        key: const ValueKey('onboarding-continue'),
                        behavior: HitTestBehavior.opaque,
                        onTap: onContinue,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Shown only if the asset cannot be decoded, so a broken bundle never leaves
/// a blank first launch.
class _HeroFallback extends StatelessWidget {
  const _HeroFallback();

  @override
  Widget build(BuildContext context) {
    final t = AuthStrings(GazScope.of(context).language);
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
                t.continueToSignUp,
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

class _StorySlide extends StatelessWidget {
  const _StorySlide({
    required this.title,
    required this.body,
    required this.art,
    required this.buttonKey,
    required this.buttonLabel,
    required this.onPressed,
  });

  final String title;
  final String body;
  final Widget art;
  final String buttonKey;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.viewPaddingOf(context).top;

    return Padding(
      padding: EdgeInsets.fromLTRB(22, topInset + 58, 22, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Center(
              child: FittedBox(fit: BoxFit.scaleDown, child: art),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 22,
              height: 1.18,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            body,
            style: const TextStyle(
              color: kOnboardingMuted,
              fontSize: 13.5,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton(
              key: ValueKey(buttonKey),
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.flame,
                foregroundColor: AppColors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    buttonLabel,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward_rounded, size: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Slide 2 artwork: an empty cylinder swapped for a sealed one, with the Smart
/// Gas gauge underneath. Drawn with the same widget as Home and checkout.
class _SwapArt extends StatelessWidget {
  const _SwapArt({required this.strings});

  final AuthStrings strings;

  @override
  Widget build(BuildContext context) {
    const empty = Color(0xFF7C93AF);
    const full = Color(0xFFFF7A3D);

    return _ArtCard(
      child: Stack(
        children: [
          Positioned(
            left: -50,
            top: -70,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.flame.withValues(alpha: 0.34),
                    AppColors.flame.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 16,
            left: 16,
            child: _Chip(
              icon: Icons.swap_horiz_rounded,
              label: strings.oneToOneSwap,
            ),
          ),
          const Positioned(
            top: 16,
            right: 16,
            child: _Chip(icon: Icons.speed_rounded, label: '68%'),
          ),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Opacity(
                  opacity: 0.45,
                  child: GasCylinder(color: empty, height: 104),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 32, left: 4, right: 4),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: const BoxDecoration(
                      color: AppColors.flame,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x66FF5A1F),
                          blurRadius: 18,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.swap_horiz_rounded,
                      size: 22,
                      color: AppColors.white,
                    ),
                  ),
                ),
                const GasCylinder(color: full, height: 122),
              ],
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      '68%',
                      style: TextStyle(
                        color: AppColors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        '~19 days',
                        style: TextStyle(
                          color: kOnboardingMuted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: SizedBox(
                    height: 7,
                    child: Row(
                      // Stretch so the empty boxes paint their full height.
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 68,
                          child: const ColoredBox(color: AppColors.flame),
                        ),
                        Expanded(
                          flex: 32,
                          child: ColoredBox(
                            color: AppColors.white.withValues(alpha: 0.12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Slide 3 artwork: the extras shelf plus the cash-on-delivery handover.
class _ShopArt extends StatelessWidget {
  const _ShopArt({required this.strings});

  final AuthStrings strings;

  @override
  Widget build(BuildContext context) {
    return _ArtCard(
      child: Stack(
        children: [
          Positioned(
            right: -60,
            top: -80,
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF3D7BFF).withValues(alpha: 0.26),
                    const Color(0xFF3D7BFF).withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          const Positioned(
            top: 14,
            right: 16,
            child: _Chip(
              icon: Icons.electric_rickshaw_rounded,
              label: 'Buea · Limbe',
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 58, 16, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: const [
                _ShelfTile(
                  icon: Icons.propane_tank_outlined,
                  tint: AppColors.flame,
                ),
                _ShelfTile(icon: Icons.build_rounded, tint: Color(0xFF6AA6FF)),
                _ShelfTile(
                  icon: Icons.blender_outlined,
                  tint: Color(0xFF59C191),
                ),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 18,
            child: Container(
              height: 62,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: AppColors.white.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppColors.white.withValues(alpha: 0.08),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(
                      color: AppColors.cashGreen,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.payments_outlined,
                      size: 18,
                      color: AppColors.cashGreenDeep,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      strings.cashOnDelivery,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 17,
                    color: AppColors.cashGreenDeep,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ArtCard extends StatelessWidget {
  const _ArtCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 340,
      height: 300,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.white.withValues(alpha: 0.08)),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2B3542), Color(0xFF141920)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x59000000),
            blurRadius: 30,
            offset: Offset(0, 16),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _ShelfTile extends StatelessWidget {
  const _ShelfTile({required this.icon, required this.tint});

  final IconData icon;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 92,
      height: 104,
      decoration: BoxDecoration(
        color: AppColors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.white.withValues(alpha: 0.07)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 22, color: tint),
          ),
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 5,
            decoration: BoxDecoration(
              color: AppColors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 5),
          Container(
            width: 24,
            height: 5,
            decoration: BoxDecoration(
              color: AppColors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.white.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.flame),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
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
