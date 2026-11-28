import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/onboarding_store.dart';
import '../l10n/auth_strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/language_toggle.dart';
import 'auth_screen.dart';

/// The app charcoal the slides settle into: the scaffold paints it edge to
/// edge, while the letterboxing that surrounds a contained picture is filled
/// from that picture's own edge (see [_EdgeMelt]), so the artwork melts into
/// the page instead of sitting in a visible frame.
const Color kOnboardingCanvas = Color(0xFF1E2226);

/// Slide 1: the supplied lady-orders / cargo-tricycle illustration that carries
/// the "ACROSS CAMEROON" headline.
const String kOnboardingHeroAsset = 'assets/images/onboarding_slide_1.png';

/// Intrinsic size of [kOnboardingHeroAsset].
const Size kOnboardingHeroSize = Size(768, 1376);

/// The baked "CONTINUE TO SIGN UP" pill on slide 1, as fractions of the
/// artwork, so the tap target lands exactly on the painted button at every
/// width. Measured from the artwork: x 48–720, y 1220–1312 of 768×1376.
const Rect kOnboardingHeroCta = Rect.fromLTRB(0.0625, 0.8866, 0.9375, 0.9535);

/// Slides 2 and 3: the tall illustrated screens.
const String kOnboardingSwapAsset = 'assets/images/onboarding_slide_2.png';
const String kOnboardingShopAsset = 'assets/images/onboarding_slide_3.png';

/// Intrinsic size of both tall slides.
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
      backgroundColor: kOnboardingCanvas,
      body: Stack(
        children: [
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

/// One illustrated page. The artwork is contained over the scaffold's own
/// charcoal, never cropped, and the pill painted into it stays the tap target
/// because the hit area is mapped onto the picture's real bounds.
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

  /// Intrinsic size of [asset]; places [cta] on screen once the art is
  /// contained.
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
        // The whole picture, scaled to the narrower axis and centred, so the
        // full width of the artwork survives even on a 360px phone.
        final slide = constraints.biggest;
        final art = _containRect(slide, artSize);
        final target = Rect.fromLTRB(
          art.left + cta.left * art.width,
          art.top + cta.top * art.height,
          art.left + cta.right * art.width,
          art.top + cta.bottom * art.height,
        );

        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned.fill(
              child: _EdgeMelt(
                asset: asset,
                art: art,
                slide: slide,
                keyPrefix: imageKey,
              ),
            ),
            Positioned.fromRect(
              rect: art,
              child: Image.asset(
                asset,
                key: ValueKey(imageKey),
                fit: BoxFit.contain,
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

/// Continues a contained picture's own edge into the bands the letterboxing
/// leaves behind — above and below on a tall phone, left and right when the
/// window is wider than the artwork — so its colour, glow and grain carry out
/// of the frame instead of meeting a flat plate at a hard line.
class _EdgeMelt extends StatelessWidget {
  const _EdgeMelt({
    required this.asset,
    required this.art,
    required this.slide,
    required this.keyPrefix,
  });

  final String asset;

  /// Where the contained picture landed, in slide coordinates.
  final Rect art;

  final Size slide;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    // Contain letterboxes one axis only, so the bands never meet at a corner:
    // the empty pair is skipped and the live pair runs the full length of the
    // picture.
    final bands = <_MeltEdge, Rect>{
      _MeltEdge.top: Rect.fromLTWH(art.left, 0, art.width, art.top),
      _MeltEdge.bottom: Rect.fromLTWH(
        art.left,
        art.bottom,
        art.width,
        slide.height - art.bottom,
      ),
      _MeltEdge.left: Rect.fromLTWH(0, art.top, art.left, art.height),
      _MeltEdge.right: Rect.fromLTWH(
        art.right,
        art.top,
        slide.width - art.right,
        art.height,
      ),
    };

    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        for (final MapEntry(key: edge, value: band) in bands.entries)
          if ((edge.horizontal ? band.width : band.height) > 0.5)
            Positioned.fromRect(
              rect: band,
              child: _EdgeStrip(
                key: ValueKey('$keyPrefix-melt-${edge.name}'),
                asset: asset,
                art: art,
                edge: edge,
              ),
            ),
      ],
    );
  }
}

/// One side of the picture: the direction its melt band leaves in.
enum _MeltEdge {
  top,
  bottom,
  left,
  right;

  /// True for the side bands, whose thickness is their width.
  bool get horizontal => this == left || this == right;

  /// The screen edge the band runs out to; the melt is opaque there and clear
  /// on the picture's own edge.
  Alignment get canvasSide => switch (this) {
    top => Alignment.topCenter,
    bottom => Alignment.bottomCenter,
    left => Alignment.centerLeft,
    right => Alignment.centerRight,
  };

  /// The picture's edge, where the band has to meet the artwork exactly.
  Alignment get pictureSide => switch (this) {
    top => Alignment.bottomCenter,
    bottom => Alignment.topCenter,
    left => Alignment.centerRight,
    right => Alignment.centerLeft,
  };
}

/// The picture's rim, mirrored and stretched to fill the band the letterboxing
/// left. The line on the seam is the artwork's own outermost row or column, so
/// the join is invisible; the stretch turns the rest into a soft wash of that
/// edge, and a linear fade settles it into the page.
class _EdgeStrip extends StatelessWidget {
  const _EdgeStrip({
    super.key,
    required this.asset,
    required this.art,
    required this.edge,
  });

  final String asset;
  final Rect art;
  final _MeltEdge edge;

  /// How much of the picture's edge is spread across the band, in logical
  /// pixels. Only the rim itself: a wider slice would drag the content painted
  /// into the artwork up into the band, so keep this narrower than the closest
  /// thing the artwork draws to its edge (slide one's pill sits ~64px above
  /// its bottom edge).
  static const double _sample = 4;

  @override
  Widget build(BuildContext context) {
    final horizontal = edge.horizontal;

    return LayoutBuilder(
      builder: (context, constraints) {
        final band = constraints.biggest;
        final thickness = horizontal ? band.width : band.height;
        final stretch = thickness / math.min(thickness, _sample);
        final width = horizontal ? art.width * stretch : art.width;
        final height = horizontal ? art.height : art.height * stretch;

        // The strip is longer than the band in the melt direction and pushed
        // so the seam lands on the artwork's own rim; mirrored, that rim is the
        // strip's outermost edge, so no other part of the picture shows.
        final offset = switch (edge) {
          _MeltEdge.top => thickness - height,
          _MeltEdge.bottom => 0.0,
          _MeltEdge.left => thickness - width,
          _MeltEdge.right => 0.0,
        };

        return ClipRect(
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                left: horizontal ? offset : 0,
                top: horizontal ? 0 : offset,
                width: width,
                height: height,
                child: Transform.flip(
                  flipX: horizontal,
                  flipY: !horizontal,
                  // Bilinear, not the mipmapped 'medium': a mip level averages
                  // pixels, so the stretched edge comes out duller than the
                  // picture it has to meet and leaves the very line this
                  // removes.
                  child: Image.asset(
                    asset,
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.low,
                    gaplessPlayback: true,
                  ),
                ),
              ),
              // Painted over the strip: the melt is strongest where it meets
              // the picture and settles into the page colour out at the screen
              // edge. Linear across the whole band, because a stop in the
              // middle would kink the gradient there and read as the seam it is
              // meant to hide.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: edge.canvasSide,
                      end: edge.pictureSide,
                      colors: [
                        kOnboardingCanvas,
                        kOnboardingCanvas.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Where artwork of [art] lands inside [box] with `BoxFit.contain` and
/// `Alignment.center`: fully visible, letterboxed along the longer axis.
Rect _containRect(Size box, Size art) {
  if (art.width <= 0 || art.height <= 0) return Offset.zero & box;
  final scale = math.min(box.width / art.width, box.height / art.height);
  final width = art.width * scale;
  final height = art.height * scale;
  return Rect.fromLTWH(
    (box.width - width) / 2,
    (box.height - height) / 2,
    width,
    height,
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
      color: kOnboardingCanvas,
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
