import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/background_removal_service.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/screens/profile_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/widgets/profile_photo_sheet.dart';

/// 1×1 RGBA PNGs: the "photo" the fake gallery returns and the "cutout" the
/// fake service answers with. Both carry an alpha channel, like ApyHub's PNG.
final _photo = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);
final _cutout = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _FakeService implements BackgroundRemovalService {
  _FakeService({this.error});

  final String? error;
  int calls = 0;

  @override
  Future<Uint8List> removeBackground(Uint8List image) async {
    calls++;
    if (error != null) throw BackgroundRemovalException(error!);
    expect(image, _photo);
    return _cutout;
  }
}

/// PNG stores its colour type in the IHDR chunk: 4 and 6 have an alpha channel.
bool _hasAlpha(Uint8List png) => png[25] == 4 || png[25] == 6;

Future<void> _pumpProfile(
  WidgetTester tester,
  AppState state, {
  required BackgroundRemovalService service,
  PhotoPicker? picker,
}) async {
  await tester.binding.setSurfaceSize(const Size(360, 780));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: ProfileScreen(
          backgrounds: service,
          picker: picker ?? () async => _photo,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('a sample cutout PNG carries an alpha channel', () {
    for (final png in [_photo, _cutout]) {
      expect(png.sublist(0, 4), [0x89, 0x50, 0x4e, 0x47]);
      expect(_hasAlpha(png), isTrue);
    }
  });

  testWidgets('removing the background previews the transparent cutout', (
    tester,
  ) async {
    final service = _FakeService();
    await _pumpProfile(
      tester,
      AppState(mobileMoneyEnabled: false, language: AppLanguage.en),
      service: service,
    );

    await tester.tap(find.byKey(const ValueKey('profile-photo')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('choose-photo')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('choose-photo')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('original-preview')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('remove-background')));
    await tester.pumpAndSettle();

    expect(service.calls, 1);
    expect(find.byKey(const ValueKey('cutout-preview')), findsOneWidget);
    expect(find.byKey(const ValueKey('cutout-status')), findsOneWidget);

    // The customer can still compare against the untouched original.
    await tester.tap(find.byKey(const ValueKey('toggle-original')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('original-preview')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('save-photo')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-photo-image')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed cutout keeps the original photo on screen', (
    tester,
  ) async {
    final service = _FakeService(error: 'background_removal_failed');
    await _pumpProfile(
      tester,
      AppState(mobileMoneyEnabled: false, language: AppLanguage.fr),
      service: service,
    );

    await tester.tap(find.byKey(const ValueKey('profile-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('remove-background')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('original-preview')), findsOneWidget);
    expect(find.byKey(const ValueKey('cutout-preview')), findsNothing);
    expect(find.byKey(const ValueKey('photo-error')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
