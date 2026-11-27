import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/config/brand_images.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/gas_product.dart';
import 'package:gazdirect/screens/home_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/widgets/cylinder_art.dart';
import 'package:gazdirect/widgets/gas_cylinder.dart';

/// Pretends the asset bundle is empty, so the image path fails exactly like a
/// deleted or unreadable file does on a device.
class _MissingAssets extends AssetBundle {

  @override
  Future<ByteData> load(String key) =>
      Future<ByteData>.error(FlutterError('Unable to load asset: $key'));
}

const _tradex = GasProduct(
  id: 'tradex-12-5',
  brand: 'Tradex',
  sizeKg: 12.5,
  priceFcfa: 7900,
  accentValue: 0xFF1C6DD0,
  cylinderValue: 0xFF1C6DD0,
);

const _unknownBrand = GasProduct(
  id: 'shell-12-5',
  brand: 'Shell',
  sizeKg: 12.5,
  priceFcfa: 7900,
  accentValue: 0xFF1C6DD0,
  cylinderValue: 0xFF1C6DD0,
);

Future<void> _pumpAt(
  WidgetTester tester,
  AppState state,
  Widget screen,
  Size size,
) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('brand image mapping', () {
    test('resolves known brands regardless of case, spaces or punctuation', () {
      expect(
        BrandImages.assetFor('Tradex'),
        'assets/images/cylinders/tradex.png',
      );
      expect(BrandImages.assetFor('Bocom'), 'assets/images/cylinders/bocom.png');
      expect(BrandImages.assetFor('BOCOM'), 'assets/images/cylinders/bocom.png');
      expect(BrandImages.assetFor('Total'), 'assets/images/cylinders/total.png');
      expect(
        BrandImages.assetFor('TotalEnergies'),
        'assets/images/cylinders/total.png',
      );
      expect(
        BrandImages.assetFor('Total Energies'),
        'assets/images/cylinders/total.png',
      );
    });

    test('brands no longer in the catalogue have no image', () {
      expect(BrandImages.assetFor('SCTM'), isNull);
      expect(BrandImages.assetFor('Oryx'), isNull);
    });

    test('unknown brands have no image so the vector cylinder is used', () {
      expect(BrandImages.assetFor('Shell'), isNull);
      expect(BrandImages.assetFor(''), isNull);
    });

    test('every catalogue brand ships a real, decodable image', () async {
      for (final product in demoProducts) {
        final asset = BrandImages.assetFor(product.brand);
        expect(asset, isNotNull, reason: 'no image mapped for ${product.brand}');
        final bytes = await rootBundle.load(asset!);
        expect(
          bytes.lengthInBytes,
          greaterThan(1000),
          reason: '$asset is bundled but empty',
        );
      }
    });
  });

  testWidgets(
      'home cylinder cards render the photos and keep their box at 360 px',
      (tester) async {
    final state = AppState();
    await _pumpAt(
      tester,
      state,
      const Scaffold(body: HomeScreen()),
      const Size(360, 740),
    );

    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.broken_image), findsNothing);
    expect(find.byType(Image), findsWidgets);
    // Real files are bundled now, so no card falls back to the drawing.
    expect(find.byType(GasCylinder), findsNothing);

    // The photo keeps a stable, undistorted footprint inside the card.
    final art = find.byType(CylinderArt).first;
    final artSize = tester.getSize(art);
    expect(
      artSize.width / artSize.height,
      closeTo(GasCylinder.aspectRatio, 0.01),
    );
    expect(artSize.height, lessThanOrEqualTo(82));
    expect(artSize.height, greaterThan(60));

    expect(find.text('Tradex (12.5 KG)'), findsWidgets);
    expect(find.text('Swap Refill'), findsWidgets);
    expect(tester.takeException(), isNull);

    state.setLanguage(AppLanguage.fr);
    await tester.pumpAndSettle();
    expect(find.text('Échanger'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing or unmapped image falls back to the drawn cylinder',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Mapped brand, but the bundle cannot supply the file.
                DefaultAssetBundle(
                  bundle: _MissingAssets(),
                  child: const CylinderArt(product: _tradex, height: 82),
                ),
                // Brand with no mapping at all.
                const CylinderArt(product: _unknownBrand, height: 82),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Both paths degrade to the vector cylinder, with no broken-image icon.
    expect(find.byType(GasCylinder), findsNWidgets(2));
    expect(find.byIcon(Icons.broken_image), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
