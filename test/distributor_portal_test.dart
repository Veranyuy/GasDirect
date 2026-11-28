import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/auth_service.dart';
import 'package:gazdirect/data/distributor_service.dart';
import 'package:gazdirect/models/distributor.dart';
import 'package:gazdirect/screens/distributor_portal_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Accepts any valid pair, so the portal opens as a signed-in depot owner
/// without a Supabase session.
class _OwnerAuth implements AuthGateway {
  String? signedIn;

  @override
  Future<AuthAccount> signIn({
    required String email,
    required String password,
  }) async {
    signedIn = email.trim().toLowerCase();
    return AuthAccount(email: signedIn!);
  }

  @override
  Future<AuthAccount> signUp({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async {
    signedIn = email.trim().toLowerCase();
    return AuthAccount(email: signedIn!);
  }

  @override
  Future<void> signOut() async => signedIn = null;

  @override
  Future<AccountProfile> accountProfile() async => AccountProfile.empty;

  @override
  Future<void> savePreferredCity(String city) async {}
}

/// The Limbe depot sold through the mock gateway, owned by this session.
Future<AppState> _ownerState() async {
  final state = AppState(
    market: MockDistributorGateway(ownerDistributorId: 'dep-limbe'),
    auth: _OwnerAuth(),
    demoMode: true,
  );
  await state.signInAccount(
    email: 'owner@example.com',
    password: 'GazDirect-2026!',
  );
  await state.loadMarketplace();
  return state;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the portal edits the depot name and phone in place',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = await _ownerState();
    await tester.pumpWidget(
      GazScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: DistributorPortalScreen(distributor: state.myDistributor!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Limbe Coastal Gas'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('portal-edit-profile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-business')), findsOneWidget);

    // The form opens on the stored details, so only the edits are typed.
    expect(
      tester.widget<TextField>(
        find.byKey(const ValueKey('profile-business')),
      ).controller?.text,
      'Limbe Coastal Gas',
    );

    await tester.enterText(
      find.byKey(const ValueKey('profile-business')),
      'Limbe Shore Gas',
    );
    await tester.enterText(
      find.byKey(const ValueKey('profile-phone')),
      '677451899',
    );
    await tester.tap(find.byKey(const ValueKey('profile-save')));
    await tester.pumpAndSettle();

    // The app bar follows the saved row, and the owner is told it stuck.
    expect(find.text('Limbe Shore Gas'), findsOneWidget);
    expect(find.text('Limbe Coastal Gas'), findsNothing);
    expect(find.text('Depot details updated'), findsOneWidget);

    final saved = state.myDistributor!;
    expect(saved.businessName, 'Limbe Shore Gas');
    expect(saved.phone, contains('677451899'));
    // Only the editable details moved.
    expect(saved.approvalStatus, DistributorApproval.approved);
    expect(saved.commissionRate, closeTo(0.05, 1e-9));
    expect(saved.city, 'Limbe');
    expect(tester.takeException(), isNull);
  });
}
