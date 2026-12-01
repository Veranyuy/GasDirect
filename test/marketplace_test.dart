import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/auth_service.dart';
import 'package:gazdirect/data/distributor_service.dart';
import 'package:gazdirect/models/distributor.dart';
import 'package:gazdirect/models/distributor_setup.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/payment_status.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// An order fulfilled by [distributorId], ready for the dispatch flow.
Order _order({String distributorId = 'dep-buea'}) => Order(
  id: 'order-1',
  productId: 'gas-1',
  brand: 'Tradex',
  sizeKg: 12.5,
  quantity: 1,
  unitPriceFcfa: 8500,
  deliveryFeeFcfa: 800,
  zoneName: 'Molyko, Buea',
  landmark: 'Opposite the university gate',
  latitude: 4.1480,
  longitude: 9.2930,
  paymentMethod: PaymentMethod.cashOnDelivery,
  status: OrderStatus.confirmed,
  createdAt: DateTime(2026, 11, 28, 9),
  city: 'Buea',
  rawStatus: 'confirming',
  distributorId: distributorId,
);

DistributorApplication _application({String city = 'Douala'}) =>
    const DistributorApplication(
      businessName: 'Bonapriso Gas Depot',
      city: 'Douala',
      neighborhood: 'Bonapriso',
      depotAddress: 'Rue Njo-Njo, beside the bakery',
      phone: '677123456',
      registrationNumber: 'NIU-2026-114',
      brandsCarried: ['Total', 'Bocom'],
    ).copyWithCity(city);

/// The storefront every registration in this file configures: one priced
/// cylinder and one delivery zone, so the depot is ready to sell on approval.
DistributorSetup _setup() => const DistributorSetup(
  cylinders: [
    SetupCylinder(brand: 'Total', sizeKg: 12.5, refillPriceFcfa: 7900),
  ],
  zones: [SetupZone(neighborhood: 'Bonapriso', feeFcfa: 1500)],
);

/// Accepts any valid pair, so a test can reach the signed-in owner paths
/// without a Supabase session.
class _OwnerAuth extends AuthGateway {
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

/// Small helper so the application helper stays const-friendly.
extension on DistributorApplication {
  DistributorApplication copyWithCity(String city) => DistributorApplication(
    businessName: businessName,
    city: city,
    neighborhood: neighborhood,
    depotAddress: depotAddress,
    phone: phone,
    registrationNumber: registrationNumber,
    brandsCarried: brandsCarried,
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('city marketplace', () {
    test('four cities each carry their own approved depots', () async {
      final market = MockDistributorGateway();
      final all = await market.approved();
      expect(all, hasLength(4));
      expect(all.map((depot) => depot.city).toSet(), {
        'Buea',
        'Limbe',
        'Douala',
        'Yaoundé',
      });

      final douala = await market.approved(city: 'Douala');
      expect(douala.single.businessName, 'Akwa Gas Point');
      expect(douala.single.neighborhood, 'Akwa');
      expect(douala.single.brandsCarried, contains('Tradex'));

      final yaounde = await market.approved(city: 'Yaoundé');
      expect(yaounde.single.businessName, 'Bastos Energy');
      expect(await market.approved(city: 'Garoua'), isEmpty);
    });

    test('state exposes only the selected city and its open depots', () async {
      final state = AppState(market: MockDistributorGateway(), demoMode: false);
      await state.loadMarketplace();
      expect(state.distributors.single.city, 'Buea');
      expect(state.openDistributors, hasLength(1));

      await state.setCity('Douala');
      expect(state.city, 'Douala');
      expect(state.distributors.single.businessName, 'Akwa Gas Point');
      expect(state.selectedDistributor?.city, 'Douala');
      final douala = state.distributors.single;

      await state.setCity('Yaoundé');
      expect(state.distributors.single.id, isNot(douala.id));
      final yaoundeDepots = await state.distributorsInCity('Yaoundé');
      expect(yaoundeDepots.single.city, 'Yaoundé');
    });

    test('closing a depot removes it from open depots', () async {
      final market = MockDistributorGateway(ownerDistributorId: 'dep-limbe');
      await market.setOpen('dep-limbe', false);
      expect(await market.approved(city: 'Limbe'), hasLength(1));
      final limbe = (await market.approved(city: 'Limbe')).single;
      expect(limbe.isOpen, isFalse);
    });
  });

  group('registration and approval', () {
    test('application lands pending with the platform commission', () async {
      final market = MockDistributorGateway(ownerDistributorId: null);
      final state = AppState(market: market, demoMode: false);

      final depot = await state.applyAsDistributor(
        _application(),
        setup: _setup(),
      );
      expect(depot.approvalStatus, DistributorApproval.pending);
      expect(depot.isApproved, isFalse);
      expect(depot.commissionRate, closeTo(0.05, 1e-9));
      expect(depot.city, 'Douala');
      expect(state.myDistributor?.id, depot.id);
      expect(state.isApprovedDistributor, isFalse);

      // One application per account, like the unique owner column.
      await expectLater(
        market.apply(_application(city: 'Buea'), _setup()),
        throwsA(
          isA<DistributorException>().having(
            (error) => error.failure,
            'failure',
            DistributorFailure.alreadyRegistered,
          ),
        ),
      );
    });

    test('super-admin approval opens the depot to customers', () async {
      final market = MockDistributorGateway(ownerDistributorId: null);
      final depot = (await market.apply(_application(), _setup())).depot;
      expect(await market.approved(city: 'Douala'), hasLength(1));

      final rejected = await market.setApproval(
        depot.id,
        DistributorApproval.rejected,
      );
      expect(rejected.approvalStatus, DistributorApproval.rejected);
      expect((await market.mine())!.isApproved, isFalse);

      await market.setApproval(depot.id, DistributorApproval.approved);
      final mine = await market.mine();
      expect(mine!.isApproved, isTrue);
      expect(
        (await market.approved(city: 'Douala')).map((row) => row.id),
        contains(depot.id),
      );

      // Commission is editable by the platform and billed on delivered GMV.
      final adjusted = await market.setCommission(depot.id, 0.08);
      expect(adjusted.commissionRate, closeTo(0.08, 1e-9));
    });

    test('rejected and suspended depots stay hidden from customers', () async {
      final market = MockDistributorGateway();
      await market.setApproval('dep-limbe', DistributorApproval.suspended);
      expect(await market.approved(city: 'Limbe'), isEmpty);
      expect(await market.all(), hasLength(4));

      await market.setApproval('dep-limbe', DistributorApproval.approved);
      expect(await market.approved(city: 'Limbe'), hasLength(1));
    });
  });

  group('depot profile', () {
    test('saving details updates mine and reloads the marketplace', () async {
      final market = MockDistributorGateway(ownerDistributorId: 'dep-limbe');
      // A non-default commission, so a lost write is visible.
      await market.setCommission('dep-limbe', 0.08);
      final state = AppState(
        market: market,
        auth: _OwnerAuth(),
        demoMode: true,
      );
      await state.signInAccount(
        email: 'owner@example.com',
        password: 'GazDirect-2026!',
      );
      await state.loadMarketplace();
      await state.setCity('Limbe');
      expect(state.isApprovedDistributor, isTrue);
      expect(state.distributors.single.businessName, 'Limbe Coastal Gas');

      final updated = await state.updateDistributorProfile(
        businessName: 'Limbe Shore Gas',
        neighborhood: 'Down Beach',
        depotAddress: 'Down Beach, beside the fish market',
        phone: '677451899',
        brandsCarried: ['Tradex', 'Bocom'],
      );

      // The saved row is the owner's depot, with the edited details.
      expect(updated.id, 'dep-limbe');
      expect(state.myDistributor?.id, 'dep-limbe');
      expect(state.myDistributor?.businessName, 'Limbe Shore Gas');
      expect(state.myDistributor?.neighborhood, 'Down Beach');
      expect(
        state.myDistributor?.depotAddress,
        'Down Beach, beside the fish market',
      );
      expect(state.myDistributor?.phone, contains('677451899'));
      expect(state.myDistributor?.brandsCarried, ['Tradex', 'Bocom']);

      // The customer list was reloaded, not left on the stale copy.
      expect(state.distributors.single.businessName, 'Limbe Shore Gas');

      // Verdict, commission and city stay where the platform put them.
      expect(state.myDistributor?.approvalStatus, DistributorApproval.approved);
      expect(state.myDistributor?.commissionRate, closeTo(0.08, 1e-9));
      expect(state.myDistributor?.city, 'Limbe');
      expect((await market.mine())!.businessName, 'Limbe Shore Gas');
    });
  });

  group('tenant isolation', () {
    test('an owner cannot read or write another depot', () async {
      final market = MockDistributorGateway(isPlatformAdmin: false);

      await expectLater(
        market.saveProduct(
          distributorId: 'dep-limbe',
          brand: 'Total',
          sizeKg: 12.5,
          priceFcfa: 9000,
          isAvailable: true,
        ),
        throwsA(isA<DistributorException>()),
      );
      await expectLater(
        market.saveZone(
          distributorId: 'dep-limbe',
          city: 'Limbe',
          neighborhood: 'Mile 4',
          feeFcfa: 1000,
        ),
        throwsA(isA<DistributorException>()),
      );
      await expectLater(
        market.orders('dep-limbe'),
        throwsA(isA<DistributorException>()),
      );
      await expectLater(
        market.setOpen('dep-limbe', false),
        throwsA(isA<DistributorException>()),
      );

      final own = await market.products('dep-buea');
      expect(own, isNotEmpty);
      expect(
        own.every((product) => product.distributorId == 'dep-buea'),
        isTrue,
      );
      expect(await market.orders('dep-buea'), isEmpty);
    });

    test('a rider can only ride for a depot in their own city', () async {
      final market = MockDistributorGateway(isPlatformAdmin: false);
      final rider = await market.saveRider(
        distributorId: 'dep-buea',
        name: 'Emeka O.',
        phone: '677445566',
        plate: 'SW 123 XZ',
        city: 'Buea',
        usesApp: true,
      );
      expect(rider.distributorId, 'dep-buea');
      expect(rider.city, 'Buea');

      // The same rider cannot be attached to a Douala order.
      await expectLater(
        market.assignRider(_order(distributorId: 'dep-douala'), rider),
        throwsA(isA<DistributorException>()),
      );
    });
  });

  group('catalogue and zones', () {
    test('a depot edits only its own prices, extras and fees', () async {
      final market = MockDistributorGateway(isPlatformAdmin: false);

      final product = await market.saveProduct(
        distributorId: 'dep-buea',
        brand: 'Bocom',
        sizeKg: 35,
        priceFcfa: 32000,
        isAvailable: true,
      );
      final catalogue = await market.products('dep-buea');
      expect(catalogue.any((row) => row.id == product.id), isTrue);
      expect(
        (await market.products('dep-limbe')).any((row) => row.id == product.id),
        isFalse,
      );

      final item = await market.saveShopItem(
        distributorId: 'dep-buea',
        nameEn: 'Gas Hose',
        nameFr: 'Tuyau de gaz',
        category: 'Accessories',
        priceFcfa: 2500,
        stockQty: 6,
        isAvailable: true,
      );
      final extras = await market.shopItems('dep-buea');
      expect(extras.any((row) => row.id == item.id), isTrue);

      final zone = await market.saveZone(
        distributorId: 'dep-buea',
        city: 'Buea',
        neighborhood: 'Buea Town',
        feeFcfa: 900,
      );
      final zones = await market.zones('dep-buea');
      expect(
        zones.any((row) => row.id == zone.id && row.feeFcfa == 900),
        isTrue,
      );

      final updated = await market.saveZone(
        id: zone.id,
        distributorId: 'dep-buea',
        city: 'Buea',
        neighborhood: 'Buea Town',
        feeFcfa: 1200,
      );
      expect(updated.feeFcfa, 1200);
      final afterEdit = await market.zones('dep-buea');
      expect(afterEdit.where((row) => row.id == zone.id), hasLength(1));

      await market.deleteZone(zone.id);
      expect(
        (await market.zones('dep-buea')).any((row) => row.id == zone.id),
        isFalse,
      );
    });
  });

  group('dispatch and earnings', () {
    test(
      'owner assigns a phone-call rider and completes the delivery',
      () async {
        final market = MockDistributorGateway(
          isPlatformAdmin: false,
          orders: [_order()],
        );
        final order = (await market.orders('dep-buea')).single;

        final rider = await market.saveRider(
          distributorId: 'dep-buea',
          name: 'Ibrahim S.',
          phone: '677001122',
          plate: 'SW 100 AA',
          city: 'Buea',
          usesApp: false,
        );

        final assigned = await market.assignRider(order, rider);
        expect(assigned.riderId, rider.id);
        expect(assigned.isTracked, isFalse);

        final done = await market.completeOrder(assigned);
        expect(done.status, OrderStatus.delivered);
        expect(done.paymentStatus, PaymentStatus.paid);
        expect(
          (await market.orders('dep-buea')).single.status,
          OrderStatus.delivered,
        );
      },
    );

    test(
      'platform analytics count GMV and commission per city and depot',
      () async {
        final market = MockDistributorGateway(
          isPlatformAdmin: true,
          orders: [_order()],
        );
        final order = (await market.orders('dep-buea')).single;
        final done = await market.completeOrder(order);
        expect(done.status, OrderStatus.delivered);

        final rows = await market.analytics();
        final platform = rows.firstWhere((row) => row.isPlatform);
        expect(platform.ordersCount, 1);
        expect(platform.gmvFcfa, order.totalFcfa);
        expect(platform.commissionFcfa, (order.totalFcfa * 0.05).round());

        final buea = rows.firstWhere((row) => row.isCity && row.city == 'Buea');
        expect(buea.commissionFcfa, platform.commissionFcfa);
        final depot = rows.firstWhere(
          (row) => row.isDistributor && row.distributorId == 'dep-buea',
        );
        expect(depot.gmvFcfa, order.totalFcfa);
      },
    );
  });
}
