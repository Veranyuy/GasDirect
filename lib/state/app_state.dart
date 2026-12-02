import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../config/launch_flags.dart';

import '../data/admin_service.dart';
import '../data/auth_service.dart';
import '../data/city_prefs.dart';
import '../data/customer_profile.dart';
import '../data/distributor_service.dart';
import '../data/dispatch_service.dart';
import '../data/gas_repository.dart';
import '../data/location_service.dart';
import '../data/offline_cache.dart';
import '../data/onboarding_store.dart';
import '../data/order_feed.dart';
import '../data/payment_prefs.dart';
import '../data/payment_service.dart';
import '../data/push_service.dart';
import '../data/refill_reminder_store.dart';
import '../data/rider_service.dart';
import '../data/rider_tracking_service.dart';
import '../data/support_service.dart';
import '../data/usage_survey_store.dart';
import '../l10n/gaz_strings.dart';
import '../models/admin_user.dart';
import '../models/cash_reconciliation.dart';
import '../models/delivery_zone.dart';
import '../models/depot_listing.dart';
import '../models/distributor.dart';
import '../models/distributor_setup.dart';
import '../models/gas_product.dart';
import '../models/order.dart';
import '../models/order_alert.dart';
import '../models/order_review.dart';
import '../models/payment_method.dart';
import '../models/payment_status.dart';
import '../models/refill_reminder.dart';
import '../models/rider.dart';
import '../models/shop_item.dart';
import '../models/support_ticket.dart';
import '../models/usage_survey.dart';
import '../utils/depot_ranking.dart';
import '../utils/payment_phone.dart';
import '../utils/pinned_address.dart';

const String kDefaultLandmark = "Bong's Hostel, 2nd floor, black gate";
const String kDefaultZoneName = 'Molyko, Buea';
const String kDefaultCity = 'Buea';
const double kDefaultLatitude = 4.148;
const double kDefaultLongitude = 9.293;

/// Single source of truth for the order flow. Mirrors Supabase snapshots and
/// applies realtime status/rider fixes pushed by [OrderFeed].
class AppState extends ChangeNotifier {
  AppState({
    GasRepository? repository,
    OrderFeed? feed,
    DispatchGateway? dispatch,
    PaymentGateway? payments,
    AdminGateway? admin,
    AuthGateway? auth,
    RiderGateway? riders,
    DistributorGateway? market,
    SupportGateway? support,
    PushGateway? push,
    LocationService? locationService,
    RiderTracker? riderTracker,
    bool? mobileMoneyEnabled,
    bool? demoMode,
    DateTime Function()? clock,
    this.language = AppLanguage.en,
    this.networkTimeout = const Duration(seconds: 15),
    this.orderTimeout = const Duration(seconds: 25),
  }) : _demoMode = demoMode ?? kDebugMode,
       mobileMoneyEnabled = mobileMoneyEnabled ?? kEnableMobileMoney,
       _clock = clock ?? DateTime.now,
       _paymentMethod = (mobileMoneyEnabled ?? kEnableMobileMoney)
           ? PaymentMethod.mtnMomo
           : PaymentMethod.cashOnDelivery,
       _repository =
           repository ??
           ((demoMode ?? kDebugMode)
               ? const MockGasRepository()
               : const UnavailableGasRepository()),
       _feed = feed ?? const SilentOrderFeed(),
       _dispatch =
           dispatch ??
           ((demoMode ?? kDebugMode)
               ? MockDispatchGateway()
               : const UnavailableDispatchGateway()),
       _payments =
           payments ??
           ((demoMode ?? kDebugMode)
               ? MockPaymentGateway()
               : const OfflinePaymentGateway()),
       _admin =
           admin ??
           ((demoMode ?? kDebugMode)
               ? MockAdminGateway()
               : const UnavailableAdminGateway()),
       _authGateway = auth ?? const OfflineAuthGateway(),
       _riderGateway =
           riders ??
           ((demoMode ?? kDebugMode)
               ? MockRiderGateway()
               : const UnavailableRiderGateway()),
       _market =
           market ??
           ((demoMode ?? kDebugMode)
               ? MockDistributorGateway()
               : const UnavailableDistributorGateway()),
       _support =
           support ??
           ((demoMode ?? kDebugMode)
               ? MockSupportGateway()
               : const UnavailableSupportGateway()),
       _location = locationService,
       _push = push ?? const DisabledPushGateway() {
    _tracker = riderTracker ?? RiderTracker(onPosition: _pushRiderPosition);
    if (_demoMode) _seedDemoData();
    _paymentSub = _payments.settlements.listen(_applyPaymentResult);
  }

  final GasRepository _repository;
  final OrderFeed _feed;
  final DispatchGateway _dispatch;
  final PaymentGateway _payments;
  final AdminGateway _admin;
  final AuthGateway _authGateway;
  final RiderGateway _riderGateway;
  final DistributorGateway _market;
  final SupportGateway _support;

  /// FCM when this build is configured; a silent no-op otherwise.
  final PushGateway _push;

  /// Device GPS for launch-time distance ranking. Null in tests, so no screen
  /// ever waits on a permission prompt it cannot answer.
  final LocationService? _location;

  /// Streams the rider's own position while they are on shift with a delivery.
  /// Web and desktop resolve to a tracker that never starts.
  late final RiderTracker _tracker;

  /// The rider's own current deliveries; drives when live tracking runs.
  List<Order> _riderActiveJobs = const [];

  /// Ceiling for reads and unlocks; a dead mobile link must resolve into an
  /// error state instead of hanging a spinner.
  final Duration networkTimeout;

  /// Ceiling for order placement and payment initiation.
  final Duration orderTimeout;

  /// Launch switch for MTN MoMo / Orange Money (cash-only by default).
  final bool mobileMoneyEnabled;

  /// Debug/test fixtures only; release builds start empty and load or restore.
  final bool _demoMode;

  /// Injectable so tests can pin the depletion estimate to a fixed day.
  final DateTime Function() _clock;

  /// English at launch; the EN | FR pill changes it for the running session.
  AppLanguage language;

  /// Null until the customer opts into the usage survey.
  UsageSurvey? _usageSurvey;

  /// Persisted when the customer skips the first-launch survey or switches it
  /// off later, so the prompt does not reappear on every launch.
  bool _usageSurveySkipped = false;

  /// Day key the customer pushed the refill nudge away, so it waits until
  /// tomorrow instead of reappearing on every rebuild.
  String? _refillReminderDismissedOn;

  /// False until [load] settles, so the launch prompt waits for stored answers.
  bool _hasLoaded = false;

  List<GasProduct> _products = const [];
  List<DeliveryZone> _zones = const [];
  List<Order> _orders = const [];
  List<ShopItem> _shopItems = const [];

  /// Extras cart keyed by `shop_items.id`; the quantity is per line.
  final Map<String, int> _cart = {};

  /// True when the cart is checked out without a cylinder refill.
  bool _accessoriesOnly = false;

  String? _selectedProductId;
  int _quantity = 1;
  PaymentMethod _paymentMethod;

  /// Number typed at checkout; persisted once an order is placed.
  String _paymentPhone = '';

  /// Editable display name for the profile tab.
  String _customerName = '';

  String _landmark = kDefaultLandmark;
  double _latitude = kDefaultLatitude;
  double _longitude = kDefaultLongitude;
  String _zoneName = kDefaultZoneName;

  /// True only once a device fix or a confirmed pin supplied the coordinates.
  /// The zone centre the app copies in on load is not the customer's location.
  bool _locationConfirmed = false;

  /// A device fix that resolved while the pin sheet was open, kept apart from
  /// the delivery coordinates until the customer confirms the pin.
  double? _fixLatitude;
  double? _fixLongitude;

  Order? _activeOrder;
  bool _loading = false;

  /// True while the last catalogue/order fetch failed or timed out.
  bool _offline = false;

  StreamSubscription<OrderStatusEvent>? _orderSub;
  StreamSubscription<RiderFix>? _riderSub;
  StreamSubscription<PaymentResult>? _paymentSub;

  /// Depot and rider inbox topics; each alerts its own audience while open.
  StreamSubscription<OrderAlertEvent>? _depotInboxSub;
  StreamSubscription<OrderAlertEvent>? _riderInboxSub;

  /// In-app alerts. Push will mirror the same kinds later.
  final StreamController<OrderAlert> _alertEvents =
      StreamController<OrderAlert>.broadcast();

  /// Drops a realtime frame that repeats a change already announced.
  final Set<String> _sentAlerts = {};

  String? _watchedDepotId;
  String? _watchedRiderId;
  String? _dispatchError;

  /// The catalogue, zones and extras of the selected depot.
  ///
  /// Rows that predate the marketplace carry no depot, so an untagged
  /// catalogue still shows instead of an empty storefront.
  List<GasProduct> get products =>
      _scoped(_products, (row) => row.distributorId);
  List<DeliveryZone> get zones => _scoped(_zones, (row) => row.distributorId);
  List<Order> get orders => _orders;
  List<ShopItem> get shopItems =>
      _scoped(_shopItems, (row) => row.distributorId);

  List<T> _scoped<T>(List<T> all, String Function(T) depotOf) {
    final id = selectedDistributor?.id;
    // A city without an active depot has an empty storefront; returning the
    // nationwide rows is what let Bamenda sell Limbe's cylinders.
    if (id == null) return _marketLoaded ? const [] : all;
    final scoped = [
      for (final row in all)
        if (depotOf(row) == id) row,
    ];
    if (scoped.isNotEmpty) return scoped;
    final anyTagged = all.any((row) => depotOf(row).isNotEmpty);
    return anyTagged ? scoped : all;
  }

  /// Snapshot of the cart, in catalogue order.
  List<AccessoryLine> get cartLines => [
    for (final item in shopItems)
      if ((_cart[item.id] ?? 0) > 0)
        AccessoryLine.fromShopItem(item, _cart[item.id]!),
  ];

  int get cartCount => _cart.values.fold(0, (sum, qty) => sum + qty);
  int get cartTotalFcfa =>
      cartLines.fold(0, (sum, line) => sum + line.totalFcfa);
  bool get hasCart => _cart.isNotEmpty;
  bool get accessoriesOnly => _accessoriesOnly;

  int quantityFor(String itemId) => _cart[itemId] ?? 0;
  bool get isLoading => _loading;
  bool get isOffline => _offline;

  /// False only before the first successful load on a fresh install.
  bool get hasCatalogue => _products.isNotEmpty;
  int get quantity => _quantity;
  PaymentMethod get paymentMethod => _paymentMethod;
  String get paymentPhone => _paymentPhone;
  String get customerName => _customerName;
  String get landmark => _landmark;
  double get latitude => _latitude;
  double get longitude => _longitude;

  /// Where the storefront measures distances from: a device fix that resolved
  /// before the pin was confirmed wins over the saved delivery pin.
  double get customerLatitude => _fixLatitude ?? _latitude;
  double get customerLongitude => _fixLongitude ?? _longitude;

  /// True once a device fix or a confirmed pin supplied real coordinates. The
  /// zone centre seeded on load does not count, so until then the storefront
  /// stays alphabetical and shows no distances.
  bool get hasLocationFix => _fixLatitude != null || _locationConfirmed;
  String get zoneName => _zoneName;
  Order? get activeOrder => _activeOrder;

  UsageSurvey? get usageSurvey => _usageSurvey;
  bool get usageSurveySkipped => _usageSurveySkipped;
  bool get hasLoaded => _hasLoaded;

  /// First launch with neither answers nor a skip on file.
  bool get shouldPromptUsageSurvey =>
      _usageSurvey == null && !_usageSurveySkipped;

  /// Null when the survey was skipped, which is what keeps the gauge off Home.
  GasDepletion? get gasDepletion {
    final survey = _usageSurvey;
    if (survey == null) return null;
    return GasDepletion.estimate(survey, _clock());
  }

  /// The gauge-driven refill nudge; null once dismissed for the day, while
  /// the gauge is healthy, or while a refill is already on its way.
  RefillReminder? get refillReminder {
    if (_refillReminderDismissedOn == RefillReminderStore.dayKey(_clock())) {
      return null;
    }
    return RefillReminder.from(gasDepletion, _orders);
  }

  /// Puts the refill nudge away until tomorrow, not for this refill cycle.
  Future<void> dismissRefillReminder() async {
    final now = _clock();
    if (_refillReminderDismissedOn == RefillReminderStore.dayKey(now)) return;
    _refillReminderDismissedOn = RefillReminderStore.dayKey(now);
    notifyListeners();
    await RefillReminderStore.save(now);
  }

  /// Real figures for the profile card, from the orders loaded for this guest.
  int get ordersCount => _orders.length;
  int get ordersTotalFcfa => _orders
      .where((order) => order.status != OrderStatus.cancelled)
      .fold(0, (sum, order) => sum + order.totalFcfa);

  /// Last dispatch PIN failure: `invalid`, `locked` or `offline`.
  String? get dispatchError => _dispatchError;

  // --- Admin --------------------------------------------------------------

  /// Null for every customer session, which is what keeps the Admin Panel
  /// entry points out of the tree entirely.
  AdminIdentity? _adminIdentity;

  AdminGateway get admin => _admin;
  AdminIdentity? get adminIdentity => _adminIdentity;
  bool get isAdmin => _adminIdentity != null;
  bool get isSuperAdmin => _adminIdentity?.isSuperAdmin ?? false;

  /// Re-checks the persisted Supabase session against `admin_users`.
  ///
  /// The gateway signs out an account that is no longer an active admin, so a
  /// revoked teammate loses the panel on the next check rather than when the
  /// JWT expires.
  Future<void> refreshAdminSession() async {
    try {
      final identity = await _admin.restore();
      if (identity == null && _adminIdentity == null) return;
      _adminIdentity = identity;
      notifyListeners();
    } catch (error) {
      debugPrint('GazDirect: admin session unavailable ($error)');
    }
  }

  /// Throws [AdminAuthException]; the sign-in screen translates it.
  Future<void> adminSignIn(String email, String password) async {
    final identity = await _admin.signIn(email: email, password: password);
    _adminIdentity = identity;
    notifyListeners();
  }

  Future<void> adminSignOut() async {
    _adminIdentity = null;
    notifyListeners();
    try {
      await _admin.signOut();
    } catch (error) {
      debugPrint('GazDirect: admin sign-out failed ($error)');
    }
  }
  // --- Customer session ---------------------------------------------------

  /// `guest` or `account`; null until the customer picks a door.
  String? _sessionMode;
  String? _accountEmail;

  String? get sessionMode => _sessionMode;
  String? get accountEmail => _accountEmail;
  bool get isSignedIn => _accountEmail != null;

  /// Reads the remembered door so a restart lands on the right screen.
  Future<void> restoreSession() async {
    _sessionMode = await SessionStore.mode();
    _accountEmail = await SessionStore.email();
  }

  /// The name and phone the signed-in account already has on file, so a form
  /// can open with them instead of asking again. Empty when signed out, for a
  /// guest, or when the account details cannot be read.
  Future<AccountProfile> accountProfile() async {
    if (!isSignedIn) return AccountProfile.empty;
    try {
      return await _bounded(_authGateway.accountProfile());
    } catch (error) {
      debugPrint('GazDirect: account profile unavailable ($error)');
      return AccountProfile.empty;
    }
  }

  // --- Rider registration -------------------------------------------------

  /// The signed-in account's rider row, or null before applying. Guests never
  /// have one, which is what keeps the workspace out of their profile.
  Rider? _myRider;
  bool _riderLoaded = false;

  Rider? get myRider => _myRider;

  /// True while the profile is still reading the application on first build.
  bool get riderLoading => isSignedIn && !_riderLoaded;

  /// Approved riders are the only ones who get the rider workspace; the
  /// database enforces the same rule on every read and write.
  bool get isApprovedRider => _myRider?.isApproved ?? false;

  /// Reloads the application, e.g. after sign-in or when Profile comes back.
  Future<void> loadRiderProfile() async {
    if (!isSignedIn) {
      _riderLoaded = true;
      _riderActiveJobs = const [];
      unawaited(_tracker.stop());
      if (_myRider != null) {
        _myRider = null;
        notifyListeners();
      }
      return;
    }
    try {
      _myRider = await _bounded(_riderGateway.myProfile());
    } catch (error) {
      debugPrint('GazDirect: rider profile unavailable ($error)');
    }
    _riderLoaded = true;
    _watchRiderInbox();
    await _resumeRiderShift();
    notifyListeners();
  }

  /// True while the phone is streaming this rider's live position.
  bool get isLiveTracking => _tracker.isTracking;

  /// Cold start on shift: fetch the rider's deliveries before deciding, so a
  /// rider who locks the phone mid-delivery keeps being tracked.
  Future<void> _resumeRiderShift() async {
    final rider = _myRider;
    if (rider == null ||
        !rider.isApproved ||
        !rider.usesApp ||
        !rider.isOnline) {
      _riderActiveJobs = const [];
      await _tracker.stop();
      return;
    }
    try {
      _riderActiveJobs = await _bounded(_riderGateway.jobs());
    } catch (error) {
      debugPrint('GazDirect: rider jobs unavailable ($error)');
    }
    // Never awaited: the first start can wait on a permission prompt, and the
    // workspace must stay usable while the rider answers it.
    unawaited(_syncRiderTracking());
  }

  /// Live tracking runs only while the rider is on shift *and* carrying a
  /// delivery; either ending stops the stream (and the notification).
  Future<void> _syncRiderTracking() async {
    final rider = _myRider;
    final onShift =
        rider != null && rider.isApproved && rider.usesApp && rider.isOnline;
    final hasDelivery = _riderActiveJobs.any((order) => order.status.isActive);
    if (!onShift || !hasDelivery) {
      await _tracker.stop();
      return;
    }
    final started = await _tracker.start(
      locale: language == AppLanguage.fr ? 'fr' : 'en',
    );
    if (!started) {
      debugPrint('GazDirect: live tracking unavailable on this device');
    }
  }

  Future<void> _pushRiderPosition(double latitude, double longitude) async {
    final rider = _myRider;
    if (rider == null) return;
    try {
      await _riderGateway.updatePosition(
        riderId: rider.id,
        latitude: latitude,
        longitude: longitude,
      );
    } catch (error) {
      debugPrint('GazDirect: rider position not sent ($error)');
    }
  }

  /// Throws [RiderException]; the form translates the reason.
  Future<Rider> applyAsRider(RiderApplication application) async {
    final rider = await _bounded(_riderGateway.apply(application));
    _myRider = rider;
    _riderLoaded = true;
    _watchRiderInbox();
    notifyListeners();
    return rider;
  }

  Future<List<Order>> riderJobs() async {
    final jobs = await _bounded(_riderGateway.jobs());
    _riderActiveJobs = jobs;
    // Not awaited: starting the GPS stream may wait on a permission prompt.
    unawaited(_syncRiderTracking());
    return jobs;
  }

  Future<DailyCod> riderDailyCod() => _bounded(_riderGateway.todaySummary());

  /// The rider's own cash due today and any handover they already confirmed.
  Future<RiderCashDay> riderCashDay() => _bounded(_riderGateway.cashDay());

  /// Records the rider's end-of-day handover. The server stamps the depot,
  /// order count and variance, so only the counted amount is sent.
  Future<CashHandover> riderConfirmCashHandover({
    required int amountFcfa,
    String? note,
  }) => _bounded(
    _riderGateway.confirmCashHandover(amountFcfa: amountFcfa, note: note),
  );

  /// Advances one of the rider's own deliveries; the last step also records
  /// the cash collected, matching the dispatch console.
  Future<Order> riderAdvance(Order order) async {
    final updated = await _bounded(_riderGateway.advance(order));
    final index = _orders.indexWhere((row) => row.id == updated.id);
    if (index >= 0) {
      _orders = List.of(_orders)..[index] = updated;
    }
    final jobIndex = _riderActiveJobs.indexWhere((row) => row.id == updated.id);
    if (jobIndex >= 0) {
      _riderActiveJobs = List.of(_riderActiveJobs)..[jobIndex] = updated;
    }
    // Delivering the last job ends the shift's tracking, even from a screen
    // that has already been popped. Not awaited: a fresh start may wait on a
    // permission prompt, and the workspace must not freeze behind it.
    unawaited(_syncRiderTracking());
    notifyListeners();
    return updated;
  }

  Future<void> setRiderOnline(bool isOnline) async {
    await _bounded(_riderGateway.setOnline(isOnline));
    final rider = _myRider;
    if (rider == null) return;
    _myRider = rider.copyWith(isOnline: isOnline && rider.isApproved);
    await _resumeRiderShift();
    notifyListeners();
  }

  // --- Marketplace --------------------------------------------------------

  String _selectedCity = kDefaultCity;
  String? _selectedDistributorId;

  /// Counts "show me the depots" requests from order screens, so the shell can
  /// bring the depot shelf back to the front.
  int _browseDepotsRequest = 0;
  List<Distributor> _allDistributors = const [];
  List<DepotListing> _listings = const [];
  Distributor? _myDistributor;
  bool _distributorLoaded = false;

  /// True once the approved depot list has loaded, which is when the
  /// storefront can be scoped to the selected city.
  bool _marketLoaded = false;

  /// True while a depot read is in flight, so the Market shows its spinner
  /// instead of claiming there is no depot here yet.
  bool _marketLoading = false;

  /// The gateway the distributor portal and the platform console call.
  DistributorGateway get distributorApi => _market;

  /// Customer support and the admin queue both read and write tickets here.
  SupportGateway get support => _support;

  /// The depot's trading name for an order, when this session has the depot
  /// list loaded; empty otherwise, and the database still snapshots the name.
  String depotNameFor(String distributorId) {
    if (distributorId.isEmpty) return '';
    for (final depot in _allDistributors) {
      if (depot.id == distributorId) return depot.businessName;
    }
    if (_myDistributor?.id == distributorId) {
      return _myDistributor!.businessName;
    }
    return '';
  }

  /// The city the customer is browsing — any Cameroonian town, shortlisted or
  /// typed by hand.
  String get city => _selectedCity;

  /// Every approved depot in [city], open or closed, so a closed depot still
  /// shows with its badge instead of vanishing.
  List<Distributor> get distributors => [
    for (final depot in _allDistributors)
      if (depot.isApproved && depot.city == _selectedCity) depot,
  ];

  /// The same depots as the storefront cards show them: closest first once the
  /// customer's location is known, alphabetical otherwise.
  List<DepotListing> get depotListings => rankDepotListings(
    [
      for (final listing in _listings)
        if (listing.depot.isApproved && listing.depot.city == _selectedCity)
          listing,
    ],
    latitude: customerPoint?.latitude,
    longitude: customerPoint?.longitude,
  );

  /// Every approved depot on the platform, nearest first once the customer's
  /// position is known. The Market tab lists all of them, so a city with no
  /// depot of its own still sees the closest ones elsewhere.
  List<DepotListing> get marketListings => rankDepotListings(
    [
      for (final listing in _listings)
        if (listing.depot.isApproved) listing,
    ],
    latitude: customerPoint?.latitude,
    longitude: customerPoint?.longitude,
    homeCity: _selectedCity,
  );

  /// True while the depot list is being read, so the empty states never claim
  /// there is no depot while one is still on its way.
  bool get marketLoading => _marketLoading;

  /// False before the first successful read, or when the last one failed; the
  /// Market offers a retry instead of saying the city has no depot.
  bool get marketLoaded => _marketLoaded;

  /// Paid placements shown on Home, nearest first.
  List<DepotListing> get featuredListings => [
    for (final listing in marketListings)
      if (listing.depot.isFeatured) listing,
  ];

  /// True when the selected city already has an approved depot.
  bool get hasLocalDepots => depotListings.isNotEmpty;

  /// How many approved depots exist anywhere. One means every customer should
  /// be pointed at it, close or not.
  int get approvedDepotCount =>
      _listings.where((listing) => listing.depot.isApproved).length;

  /// The closest approved depot, offered when the selected city has none. The
  /// ranking already puts measurable depots first, so the head of the list is
  /// the nearest one (or the first alphabetical before a fix).
  DepotListing? get nearestAvailableDepot {
    final ranked = marketListings;
    return ranked.isEmpty ? null : ranked.first;
  }

  /// Home points at the nearest depot elsewhere when the selected city has no
  /// depot, or when the platform has exactly one approved depot.
  bool get shouldSurfaceNearestElsewhere =>
      _marketLoaded && (!hasLocalDepots || approvedDepotCount == 1);

  /// The customer's coordinates when they may be measured from: a device fix
  /// or a confirmed pin, never the 0,0 placeholder a city switch leaves.
  ({double latitude, double longitude})? get customerPoint {
    if (!hasLocationFix) return null;
    final point = (latitude: customerLatitude, longitude: customerLongitude);
    return point.latitude == 0 && point.longitude == 0 ? null : point;
  }

  /// Straight-line kilometres from the customer to [listing]'s nearest point,
  /// or null until their position is known.
  double? distanceTo(DepotListing listing) {
    final point = customerPoint;
    if (point == null) return null;
    return listing.distanceKmFrom(point.latitude, point.longitude);
  }

  /// Approved depots currently accepting orders in [city].
  List<Distributor> get openDistributors => [
    for (final depot in distributors)
      if (depot.isOpen) depot,
  ];

  /// The depot whose catalogue, zones and extras the storefront shows.
  Distributor? get selectedDistributor {
    for (final depot in _allDistributors) {
      if (depot.id == _selectedDistributorId) return depot;
    }
    final list = distributors;
    for (final depot in list) {
      if (depot.isOpen) return depot;
    }
    return list.isEmpty ? null : list.first;
  }

  /// True when the browsing depot is in the selected city and already prices a
  /// delivery there. Swap Refill and checkout stay closed otherwise.
  bool get canOrderHere {
    if (!_marketLoaded) return true;
    final depot = selectedDistributor;
    if (depot == null || depot.city != _selectedCity) return false;
    return zones.isNotEmpty;
  }

  /// The signed-in account's own depot, whatever its approval status.
  Distributor? get myDistributor => _myDistributor;

  /// True while Profile is still reading the application on first build.
  bool get distributorLoading => isSignedIn && !_distributorLoaded;

  /// Only an approved depot gets the portal; the database enforces the same.
  bool get isApprovedDistributor => _myDistributor?.isApproved ?? false;

  /// True when the cart holds another depot's extras.
  bool get cartSwitchesDistributor {
    if (!hasCart) return false;
    final current = selectedDistributor;
    if (current == null) return false;
    for (final item in _shopItems) {
      if ((_cart[item.id] ?? 0) > 0 &&
          item.distributorId.isNotEmpty &&
          item.distributorId != current.id) {
        return true;
      }
    }
    return false;
  }

  /// Asks the device for a fix at launch, so the market ranks depots by real
  /// distance without the customer opening the pin sheet. A refusal is silent:
  /// the selected city still orders the list.
  ///
  /// When the fix lands in another shortlisted town and this city has nothing
  /// to order from, the storefront follows the customer there — standing in
  /// Limbe should not show an empty Buea shelf. A city that has depots is never
  /// swapped under the customer; its distances simply tell the truth.
  Future<void> locateCustomer() async {
    final service = _location;
    if (service == null) return;
    try {
      final fix = await _bounded(service.currentPosition());
      applyLocationFix(fix.latitude, fix.longitude);
      final resolved = cityForPin(fix.latitude, fix.longitude);
      if (resolved != null && resolved != _selectedCity && !hasLocalDepots) {
        await setCity(resolved);
      }
    } catch (error) {
      debugPrint('GazDirect: launch location unavailable ($error)');
    }
  }

  /// Reads every approved depot and restores the remembered city.
  Future<void> loadMarketplace() async {
    _marketLoading = true;
    notifyListeners();
    try {
      _listings = await _bounded(_market.listings());
      _allDistributors = [for (final listing in _listings) listing.depot];
      _marketLoaded = true;
      final chosen = selectedDistributor;
      _selectedDistributorId = chosen?.id;
      _syncZoneToDistributor();
    } catch (error) {
      debugPrint('GazDirect: distributors unavailable ($error)');
    } finally {
      _marketLoading = false;
    }
    await loadDistributorProfile();
    notifyListeners();
  }

  /// Switches the marketplace city, persisted on the device and, for a
  /// signed-in customer, on the account.
  Future<void> setCity(String next) async {
    final city = normalizeCity(next);
    if (city.isEmpty || city == _selectedCity) return;
    _selectedCity = city;
    _selectedDistributorId = null;
    // Extras belong to a depot in the old city and cannot be checked out here.
    _cart.clear();
    _accessoriesOnly = false;
    // A gate, pin and landmark belong to the city they were dropped in;
    // carrying them over would bill the new city with the old one's zone. A
    // device fix is where the customer stands, so it stays and keeps the
    // Market's distances meaningful.
    _clearAddress();
    _selectedDistributorId = selectedDistributor?.id;
    _syncZoneToDistributor();
    notifyListeners();
    await CityPrefs.save(city);
    if (isSignedIn) {
      try {
        await _authGateway.savePreferredCity(city);
      } catch (error) {
        debugPrint('GazDirect: preferred city not synced ($error)');
      }
    }
  }

  /// Makes [depot] the active storefront. [clearCart] drops extras from the
  /// previous depot, which is what the switching prompt collects.
  Future<void> selectDistributor(
    Distributor depot, {
    bool clearCart = false,
  }) async {
    if (clearCart) {
      _cart.clear();
      _accessoriesOnly = false;
    }
    if (depot.city != _selectedCity) _clearAddress();
    _selectedCity = depot.city;
    _selectedDistributorId = depot.id;
    _selectedProductId = null;
    _syncZoneToDistributor();
    notifyListeners();
    await CityPrefs.save(depot.city);
  }

  /// Keeps checkout pointed at a zone the selected depot actually serves.
  void _syncZoneToDistributor() {
    final scoped = zones;
    if (scoped.isEmpty) return;
    final current = _zoneName.trim().toLowerCase();
    final served = scoped.any((zone) {
      final full = zone.name.toLowerCase();
      return current == full || current == zone.neighborhood.toLowerCase();
    });
    if (served) return;
    final zone = scoped.first;
    _zoneName = zone.name;
    _latitude = zone.latitude;
    _longitude = zone.longitude;
    // A zone centre is a fallback address, not the customer's position, so
    // only a device fix keeps distances on.
    _locationConfirmed = false;
  }

  /// Drops the delivery address that belonged to the previous city.
  void _clearAddress() {
    _zoneName = '';
    _landmark = '';
    _latitude = 0;
    _longitude = 0;
    _locationConfirmed = false;
  }

  /// Drops the address and the device fix, e.g. when the account is deleted.
  void _clearLocation() {
    _clearAddress();
    _fixLatitude = null;
    _fixLongitude = null;
  }

  /// How many times a screen asked for the depot shelf, so the shell opens the
  /// Home tab from any route.
  int get browseDepotsRequest => _browseDepotsRequest;

  /// Asks the shell to show the depot shelf of the current city.
  void browseDepotsNow() {
    _browseDepotsRequest++;
    notifyListeners();
  }

  /// Approved depots in [city], for the rider application's depot picker.
  Future<List<Distributor>> distributorsInCity(String city) async {
    try {
      return await _bounded(_market.approved(city: city));
    } catch (error) {
      debugPrint('GazDirect: city distributors unavailable ($error)');
      return const [];
    }
  }

  /// Reads the signed-in account's depot application, e.g. after sign-in.
  Future<void> loadDistributorProfile() async {
    if (!isSignedIn) {
      _distributorLoaded = true;
      if (_myDistributor != null) {
        _myDistributor = null;
        notifyListeners();
      }
      return;
    }
    try {
      _myDistributor = await _bounded(_market.mine());
    } catch (error) {
      debugPrint('GazDirect: distributor profile unavailable ($error)');
    }
    _distributorLoaded = true;
    _watchDepotInbox();
    notifyListeners();
  }

  /// Throws [DistributorException]; the wizard translates the reason.
  ///
  /// [setup] carries the cylinders, equipment and delivery zones configured on
  /// the wizard; they land with the depot in one transaction, so an approved
  /// depot needs no extra setup step. [photoBytes] is the shop-front photo
  /// picked on the form: it uploads as soon as the row exists, so a saved
  /// application keeps it, and a failed upload leaves the application standing
  /// instead of failing the submission.
  Future<Distributor> applyAsDistributor(
    DistributorApplication application, {
    required DistributorSetup setup,
    Uint8List? photoBytes,
  }) async {
    final registration = await _bounded(_market.apply(application, setup));
    var depot = registration.depot;
    if (photoBytes != null && photoBytes.isNotEmpty) {
      try {
        depot = await _saveDepotPhoto(depot, photoBytes);
      } catch (error) {
        debugPrint('GazDirect: depot photo not uploaded ($error)');
      }
    }
    await _saveSetupShopPhotos(depot, setup, registration.shopItemIds);
    _distributorLoaded = true;
    _watchDepotInbox();
    // Refresh the shelf first: it reloads the owner's profile too, and this
    // fresh row is what must stand afterwards.
    await loadMarketplace();
    _myDistributor = depot;
    notifyListeners();
    return depot;
  }

  /// Attaches the photos picked for the accessories to the rows the
  /// registration just created. Best-effort, like the depot photo: a failed
  /// upload keeps the accessory, and photos upload only into this depot's own
  /// folder, which the storage policy allows for a pending depot.
  Future<void> _saveSetupShopPhotos(
    Distributor depot,
    DistributorSetup setup,
    List<String> shopItemIds,
  ) async {
    for (var index = 0; index < setup.shopItems.length; index++) {
      final item = setup.shopItems[index];
      final bytes = item.photoBytes;
      if (bytes == null || bytes.isEmpty || index >= shopItemIds.length) {
        continue;
      }
      try {
        final url = await _bounded(
          _market.uploadShopImage(distributorId: depot.id, bytes: bytes),
        );
        await _bounded(
          _market.saveShopItem(
            id: shopItemIds[index],
            distributorId: depot.id,
            nameEn: item.nameEn,
            nameFr: item.nameFr,
            category: item.category,
            priceFcfa: item.priceFcfa,
            stockQty: item.stockQty,
            isAvailable: item.stockQty > 0,
            imageUrl: url,
          ),
        );
      } catch (error) {
        debugPrint('GazDirect: accessory photo not uploaded ($error)');
      }
    }
  }

  /// Uploads a new shop-front photo, points `logo_url` at it and removes the
  /// photo it replaced from `depot-images`.
  Future<Distributor> uploadDepotPhoto(Uint8List bytes) async {
    final depot = _myDistributor;
    if (depot == null) {
      throw const DistributorException(DistributorFailure.notSignedIn);
    }
    final updated = await _saveDepotPhoto(depot, bytes);
    await loadMarketplace();
    _myDistributor = updated;
    notifyListeners();
    return updated;
  }

  /// Deletes the stored photo and clears `logo_url`.
  Future<Distributor> removeDepotPhoto() async {
    final depot = _myDistributor;
    if (depot == null) {
      throw const DistributorException(DistributorFailure.notSignedIn);
    }
    final url = depot.logoUrl?.trim() ?? '';
    if (url.isNotEmpty) {
      await _deleteDepotPhotoQuietly(depot.id, url);
    }
    // Clear the row either way: a stale object must not keep showing.
    final updated = await _bounded(_market.setLogo(depot.id, null));
    await loadMarketplace();
    _myDistributor = updated;
    notifyListeners();
    return updated;
  }

  Future<Distributor> _saveDepotPhoto(
    Distributor depot,
    Uint8List bytes,
  ) async {
    final previous = depot.logoUrl?.trim() ?? '';
    final url = await _bounded(
      _market.uploadDepotPhoto(distributorId: depot.id, bytes: bytes),
    );
    final Distributor updated;
    try {
      updated = await _bounded(_market.setLogo(depot.id, url));
    } catch (_) {
      // The row still points at the old photo, so nothing will ever read the
      // object just written: drop it instead of orphaning it in `depot-images`.
      await _deleteDepotPhotoQuietly(depot.id, url);
      rethrow;
    }
    // Only once the new URL is stored: had saving it failed, the row would
    // still need the old object. The equality guard keeps a backend that
    // echoed the same URL from deleting the photo just saved.
    if (previous.isNotEmpty && previous != url) {
      await _deleteDepotPhotoQuietly(depot.id, previous);
    }
    return updated;
  }

  /// Removes a depot photo no row points at any more. Best-effort by design: a
  /// failed delete never fails or undoes the change that made it stale.
  Future<void> _deleteDepotPhotoQuietly(
    String distributorId,
    String imageUrl,
  ) async {
    try {
      await _bounded(
        _market.deleteDepotPhoto(
          distributorId: distributorId,
          imageUrl: imageUrl,
        ),
      );
    } catch (error) {
      debugPrint('GazDirect: depot photo delete failed ($error)');
    }
  }

  /// Opens or closes the depot to new orders.
  Future<Distributor> setDistributorOpen(bool isOpen) async {
    final depot = _myDistributor;
    if (depot == null) {
      throw const DistributorException(DistributorFailure.notSignedIn);
    }
    final updated = await _bounded(_market.setOpen(depot.id, isOpen));
    _myDistributor = updated;
    await loadMarketplace();
    return updated;
  }

  /// Edits the owner-facing depot details. The verdict, the commission and the
  /// rating are pinned by the database trigger, so the portal cannot change
  /// them even if the payload tried to.
  Future<Distributor> updateDistributorProfile({
    required String businessName,
    required String neighborhood,
    required String depotAddress,
    required String phone,
    required List<String> brandsCarried,
    double? latitude,
    double? longitude,
  }) async {
    final depot = _myDistributor;
    if (depot == null) {
      throw const DistributorException(DistributorFailure.notSignedIn);
    }
    final updated = await _bounded(
      _market.updateProfile(
        id: depot.id,
        businessName: businessName,
        neighborhood: neighborhood,
        depotAddress: depotAddress,
        phone: phone,
        brandsCarried: brandsCarried,
        latitude: latitude,
        longitude: longitude,
      ),
    );
    _myDistributor = updated;
    await loadMarketplace();
    return updated;
  }

  /// Refreshes the depot after the platform console changed its verdict.
  Future<void> refreshDistributor() async {
    await loadMarketplace();
  }

  /// Customer sign-up. Name and phone are also kept on this device, so the
  /// profile and checkout arrive already filled in.
  Future<AuthAccount> signUpAccount({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async {
    final account = await _authGateway.signUp(
      name: name,
      phone: phone,
      email: email,
      password: password,
    );
    await updateCustomerName(name);
    await updateCustomerPhone(phone);
    await _rememberAccount(account);
    return account;
  }

  /// Customer log-in. An active admin email also unlocks the Admin Panel, so
  /// the panel entry appears without a second sign-in.
  Future<AuthAccount> signInAccount({
    required String email,
    required String password,
  }) async {
    final account = await _authGateway.signIn(email: email, password: password);
    await _rememberAccount(account);
    return account;
  }

  /// Recovery-link events, so the app can ask for a new password even when the
  /// link opened a fresh session.
  Stream<void> get passwordRecovery => _authGateway.passwordRecovery;

  /// True when a recovery link opened the app before the first screen was
  /// listening; reading it clears the flag.
  bool takePendingRecovery() => _authGateway.takePendingRecovery();

  /// Emails the reset link. Throws [AuthFailureException] when refused.
  Future<void> requestPasswordReset(String email, {String? redirectTo}) =>
      _bounded(_authGateway.sendPasswordReset(email, redirectTo: redirectTo));

  /// Saves the new password, then remembers the account the link signed in so
  /// the customer lands in the app as themselves.
  Future<void> updatePassword(String password) async {
    await _bounded(_authGateway.updatePassword(password));
    final email = await _bounded(_authGateway.sessionEmail());
    if (email != null && email.isNotEmpty) {
      await _rememberAccount(AuthAccount(email: email));
    }
  }

  /// Guests keep ordering on the persistent `x-guest-id`; this only remembers
  /// that they chose the guest door.
  Future<void> continueAsGuest() async {
    _accountEmail = null;
    _sessionMode = SessionStore.guest;
    notifyListeners();
    await SessionStore.save(mode: SessionStore.guest);
  }

  Future<void> _rememberAccount(AuthAccount account) async {
    // An unconfirmed sign-up has no session yet, so nothing is remembered.
    if (account.emailConfirmationPending) return;
    _accountEmail = account.email;
    _sessionMode = SessionStore.account;
    notifyListeners();
    await SessionStore.save(mode: SessionStore.account, email: account.email);
    // Promote the session to admin state when `admin_users` says so.
    await refreshAdminSession();
    // A returning rider lands on their application or workspace directly.
    await loadRiderProfile();
    // A distributor owner lands on their application or portal.
    await loadDistributorProfile();
    // The token now belongs to this account, not the guest that had it.
    unawaited(_syncPush(force: true));
  }

  /// Clears the Supabase session, the admin identity and the remembered door.
  Future<void> signOut() async {
    try {
      await _authGateway.signOut();
    } catch (error) {
      debugPrint('GazDirect: sign-out failed ($error)');
    }
    _accountEmail = null;
    _sessionMode = null;
    _adminIdentity = null;
    _myRider = null;
    _riderLoaded = false;
    _riderActiveJobs = const [];
    await _tracker.stop();
    _myDistributor = null;
    _distributorLoaded = false;
    _stopInboxes();
    notifyListeners();
    // Back to the install's guest identity for the next order.
    unawaited(_syncPush(force: true));
    await SessionStore.clear();
  }

  /// Closes the signed-in account for good. The database removes the customer's
  /// orders, reviews and auth user first; only then does this device forget the
  /// name, number, cart, delivery pin, survey and cached orders that belonged to
  /// it.
  ///
  /// Throws [AccountDeletionException] when the database refuses, and leaves the
  /// session untouched so the customer can act on the reason.
  Future<void> deleteAccount() async {
    await _bounded(_authGateway.deleteAccount());
    // Wiped before [signOut] notifies, so no screen can paint the old account.
    _customerName = '';
    _paymentPhone = '';
    _usageSurvey = null;
    _usageSurveySkipped = false;
    _refillReminderDismissedOn = null;
    _orders = const [];
    _activeOrder = null;
    _cart.clear();
    _accessoriesOnly = false;
    _clearLocation();
    // Clears the session, admin/rider/depot state and remembered door, and
    // notifies once with every field already blank.
    await signOut();
    await CustomerProfile.saveName('');
    await PaymentPrefs.clear();
    await UsageSurveyStore.clear();
    await UsageSurveyStore.clearSkipped();
    await RefillReminderStore.clear();
    await OfflineCache.clear();
  }

  bool get dispatchUnlocked => _dispatch.isSignedIn;

  /// Localised copy; screens rebuild because [AppState] is a [ChangeNotifier].
  GazStrings get t => GazStrings(language);

  /// English is the launch language; the EN | FR pill switches the running
  /// session only, so it is deliberately not persisted.
  void setLanguage(AppLanguage next) {
    if (language == next) return;
    language = next;
    notifyListeners();
    // The next push must arrive in the language now on screen.
    unawaited(_syncPush());
    // The persistent tracking notification must switch language too.
    if (_tracker.isTracking) unawaited(_restartRiderTracking());
  }

  Future<void> _restartRiderTracking() async {
    await _tracker.stop();
    await _syncRiderTracking();
  }

  String get coordinatesLabel =>
      '${_latitude.toStringAsFixed(3)}, ${_longitude.toStringAsFixed(3)}';

  GasProduct get selectedProduct {
    final catalogue = products;
    if (catalogue.isEmpty) {
      throw StateError('The gas catalogue is not loaded');
    }
    return catalogue.firstWhere(
      (product) => product.id == _selectedProductId,
      orElse: () => catalogue.firstWhere(
        (product) => product.isLastOrdered,
        orElse: () => catalogue.first,
      ),
    );
  }

  /// Resolves the zone for [zoneName], which may be a full label
  /// ("Mile 4, Limbe") or just the neighbourhood ("Mile 4").
  DeliveryZone get selectedZone {
    final served = zones;
    if (served.isEmpty) {
      throw StateError('Delivery zones are not loaded');
    }
    final label = _zoneName.trim().toLowerCase();
    for (final zone in served) {
      final full = zone.name.toLowerCase();
      final neighborhood = full.split(',').first.trim();
      if (label == full ||
          label == neighborhood ||
          label.startsWith('$neighborhood,')) {
        return zone;
      }
    }
    return served.first;
  }

  int get gasSubtotalFcfa =>
      _accessoriesOnly ? 0 : selectedProduct.priceFcfa * _quantity;
  int get subtotalFcfa => gasSubtotalFcfa + cartTotalFcfa;
  int get deliveryFeeFcfa => zones.isEmpty ? 0 : selectedZone.feeFcfa;
  int get totalFcfa => subtotalFcfa + deliveryFeeFcfa;

  Order? orderById(String id) {
    for (final order in _orders) {
      if (order.id == id) return order;
    }
    return null;
  }

  /// Alerts about this customer's, depot's or rider's orders, emitted while
  /// the surface that owns them is open.
  Stream<OrderAlert> get orderAlerts => _alertEvents.stream;

  /// Notification taps, resolved to an order id or the refill nudge.
  Stream<PushTap> get pushTaps => _push.taps;

  /// The push channel, so tests can assert what was registered when.
  PushGateway get push => _push;

  /// Asks for permission at a moment that makes sense (an order just landed,
  /// refill reminders were just enabled) and registers this device.
  Future<void> _registerPush() async {
    try {
      await _push.ensureRegistered(locale: language.code);
    } catch (error) {
      debugPrint('GazDirect: push registration failed ($error)');
    }
  }

  /// Keeps the stored token's language and owner current, without prompting.
  Future<void> _syncPush({bool force = false}) async {
    try {
      await _push.sync(locale: language.code, force: force);
    } catch (error) {
      debugPrint('GazDirect: push sync failed ($error)');
    }
  }

  /// Called once by the splash screen; keeps saved data and flags offline
  /// when the link is down.
  Future<void> load() async {
    await restoreSession();
    _selectedCity = await CityPrefs.load() ?? kDefaultCity;
    // The gate is not stored with the city, so a launch in another town must
    // not open on the launch city's pin.
    if (_selectedCity != kDefaultCity) _clearLocation();
    _paymentPhone = await PaymentPrefs.load();
    _usageSurvey = await UsageSurveyStore.load();
    _usageSurveySkipped = await UsageSurveyStore.loadSkipped();
    _refillReminderDismissedOn = await RefillReminderStore.load();
    _customerName = await CustomerProfile.loadName();
    _loading = true;
    notifyListeners();
    try {
      final results = await _bounded(
        Future.wait([
          _repository.fetchProducts(),
          _repository.fetchZones(),
          _repository.fetchOrders(),
          _repository.fetchShopItems(),
        ]),
      );
      final products = results[0] as List<GasProduct>;
      final zones = results[1] as List<DeliveryZone>;
      final orders = results[2] as List<Order>;
      if (products.isNotEmpty) _products = products;
      if (zones.isNotEmpty) _zones = zones;
      _orders = orders;
      final shopItems = results[3] as List<ShopItem>;
      if (shopItems.isNotEmpty) _shopItems = shopItems;
      _adoptActiveOrder();
      _offline = false;
      if (!_demoMode) await _saveCache();
    } catch (error) {
      _offline = true;
      if (!_demoMode) await _restoreCache();
      debugPrint('GazDirect: falling back to saved data ($error)');
    } finally {
      _hasLoaded = true;
      _loading = false;
      notifyListeners();
    }
    // The marketplace narrows the catalogue to the chosen depot.
    await loadMarketplace();
    // Not awaited: the first fix can wait on a permission prompt, and Home
    // must paint the city's depots either way.
    unawaited(locateCustomer());
    await refreshAdminSession();
    // A returning device re-writes its token in case FCM rotated it while the
    // app was closed; nothing is asked and nothing is shown.
    await _syncPush();
  }

  /// Writes the last good snapshot so a release launch can start offline.
  Future<void> _saveCache() async {
    await OfflineCache.save(
      OfflineSnapshot(
        products: _products,
        zones: _zones,
        shopItems: _shopItems,
        orders: _orders,
      ),
    );
  }

  /// Restores the cached snapshot, keeping any lists already in memory.
  Future<void> _restoreCache() async {
    final cached = await OfflineCache.load();
    if (cached == null) return;
    if (cached.products.isNotEmpty) _products = cached.products;
    if (cached.zones.isNotEmpty) _zones = cached.zones;
    if (cached.shopItems.isNotEmpty) _shopItems = cached.shopItems;
    _orders = cached.orders;
    _adoptActiveOrder();
  }

  /// Demo fixtures are seeded only for debug builds and tests.
  void _seedDemoData() {
    _products = List.of(demoProducts);
    _zones = List.of(demoZones);
    _orders = List.of(demoOrders);
    _shopItems = List.of(demoShopItems);
  }

  void selectProduct(GasProduct product, {int quantity = 1}) {
    _selectedProductId = product.id;
    _quantity = quantity;
    notifyListeners();
  }

  void selectPaymentMethod(PaymentMethod method) {
    // A cash-only launch ignores any wallet choice instead of failing later.
    final next = method.isMobileMoney && !mobileMoneyEnabled
        ? PaymentMethod.cashOnDelivery
        : method;
    if (_paymentMethod == next) return;
    _paymentMethod = next;
    notifyListeners();
  }

  void setPaymentPhone(String value) {
    if (_paymentPhone == value) return;
    _paymentPhone = value;
    notifyListeners();
  }

  Future<void> updateCustomerName(String value) async {
    final next = value.trim();
    if (_customerName == next) return;
    _customerName = next;
    await CustomerProfile.saveName(next);
    notifyListeners();
  }

  Future<void> updateCustomerPhone(String value) async {
    final next = PaymentPhone.normalize(value);
    _paymentPhone = next;
    await PaymentPrefs.save(next);
    notifyListeners();
  }

  void updateLandmark(String value) {
    _landmark = value;
    notifyListeners();
  }

  void confirmLocation({
    required String landmark,
    required double latitude,
    required double longitude,
    String? zoneName,
  }) {
    _landmark = landmark.trim().isEmpty ? kDefaultLandmark : landmark.trim();
    _latitude = latitude;
    _longitude = longitude;
    if (zoneName != null) _zoneName = zoneName;
    // The confirmed pin is now the delivery location, so the live fix that
    // ranked the storefront while the sheet was open is no longer needed.
    _locationConfirmed = true;
    _fixLatitude = null;
    _fixLongitude = null;
    notifyListeners();
  }

  /// Ranks the storefront on a device fix as soon as it resolves, before the
  /// customer confirms the pin. The delivery coordinates stay untouched until
  /// [confirmLocation], so cancelling the sheet keeps the saved address.
  void applyLocationFix(double latitude, double longitude) {
    if (latitude == 0 && longitude == 0) return;
    _fixLatitude = latitude;
    _fixLongitude = longitude;
    notifyListeners();
  }

  /// Builds the order shown on checkout, without persisting it yet.
  Order buildDraftOrder() {
    final product = selectedProduct;
    return Order(
      id: 'GD-${DateTime.now().millisecondsSinceEpoch % 100000}',
      productId: _accessoriesOnly ? '' : product.id,
      brand: _accessoriesOnly ? '' : product.brand,
      sizeKg: product.sizeKg,
      quantity: _accessoriesOnly ? 0 : _quantity,
      unitPriceFcfa: _accessoriesOnly ? 0 : product.priceFcfa,
      deliveryFeeFcfa: deliveryFeeFcfa,
      zoneName: '${selectedZone.name.split(',').first} Zone',
      landmark: _landmark,
      latitude: _latitude,
      longitude: _longitude,
      paymentMethod: _paymentMethod,
      status: OrderStatus.confirmed,
      createdAt: DateTime.now(),
      city: selectedDistributor?.city ?? '',
      distributorId: selectedDistributor?.id ?? '',
      accessories: cartLines,
      // Stored for cash too, so the order can be recovered after a reinstall.
      customerPhone: PaymentPhone.normalize(_paymentPhone),
    );
  }

  Future<Order> placeOrder() async {
    // Nothing can be delivered when no depot in this city prices the address.
    if (!canOrderHere) {
      throw StateError('No depot in $_selectedCity delivers here yet');
    }
    final draft = buildDraftOrder();
    final saved = await _repository.createOrder(draft).timeout(orderTimeout);
    _orders = [saved, ..._orders];
    _activeOrder = saved;
    // A refill starts a fresh burn cycle for the gauge.
    final usage = _usageSurvey;
    if (usage != null && saved.quantity > 0) {
      final next = usage.copyWith(
        sizeKg: saved.sizeKg,
        lastRefillAt: saved.createdAt,
      );
      _usageSurvey = next;
      await UsageSurveyStore.save(next);
    }
    _startWatching(saved);
    // Reaching the server proves the link is back.
    _offline = false;
    // The extras were bought with this order; start the next one empty.
    _cart.clear();
    _accessoriesOnly = false;
    // `orders_apply_stock` has already taken these units off the shelf. Re-read
    // the catalogue so the shop shows what is really left, not the launch copy.
    if (saved.accessories.isNotEmpty) await refreshShopItems();
    if (_paymentPhone.isNotEmpty) {
      _paymentPhone = PaymentPhone.normalize(_paymentPhone);
      await PaymentPrefs.save(_paymentPhone);
    }
    if (!_demoMode) await _saveCache();
    notifyListeners();
    // An order just landed, a natural moment to offer delivery updates.
    unawaited(_registerPush());
    return saved;
  }

  // --- Shop / accessories --------------------------------------------------

  void addShopItem(ShopItem item) {
    if (!item.inStock) return;
    final current = _cart[item.id] ?? 0;
    if (current >= item.stockQty) return;
    _cart[item.id] = current + 1;
    notifyListeners();
  }

  void removeShopItem(ShopItem item) {
    final current = _cart[item.id] ?? 0;
    if (current <= 1) {
      _cart.remove(item.id);
    } else {
      _cart[item.id] = current - 1;
    }
    if (_cart.isEmpty) _accessoriesOnly = false;
    notifyListeners();
  }

  void clearShopCart() {
    _cart.clear();
    _accessoriesOnly = false;
    notifyListeners();
  }

  /// Switches checkout between "with my cylinder" and "extras only".
  void setAccessoriesOnly(bool value) {
    final next = value && hasCart;
    if (_accessoriesOnly == next) return;
    _accessoriesOnly = next;
    notifyListeners();
  }

  // --- Payments ------------------------------------------------------------

  /// Starts a mobile money collection through the payment server.
  ///
  /// Cash orders are paid on delivery, so they never reach this path.
  Future<PaymentResult> startPayment(Order order, {String? phone}) async {
    if (!mobileMoneyEnabled || !order.paymentMethod.isMobileMoney) {
      throw const PaymentException('mobile_money_unavailable');
    }
    final number = PaymentPhone.normalize(phone ?? _paymentPhone);
    if (!PaymentPhone.isValid(number, order.paymentMethod)) {
      throw const PaymentException('invalid_phone');
    }
    _paymentPhone = number;
    final result = await _payments
        .initiate(order: order, method: order.paymentMethod, phone: number)
        // A hung collection must fail into the retry card, not a spinner.
        .timeout(
          orderTimeout,
          onTimeout: () => throw const PaymentException('timeout'),
        );
    _applyPaymentResult(result);
    return result;
  }

  void _applyPaymentResult(PaymentResult result) {
    final index = _orders.indexWhere((order) => order.id == result.orderId);
    if (index < 0) return;
    final current = _orders[index];
    if (current.paymentStatus == result.status) return;
    final updated = current.copyWith(paymentStatus: result.status);
    _orders = List.of(_orders)..[index] = updated;
    if (_activeOrder?.id == updated.id) _activeOrder = updated;
    debugPrint(
      'GazDirect payment: ${updated.code} -> ${updated.paymentStatus.id}',
    );
    notifyListeners();
  }

  /// One-tap reorder: fills the checkout draft from a past [order] — the same
  /// cylinder, extras, landmark and payment method — and points checkout at
  /// the depot that fulfilled it.
  ///
  /// Returns false when nothing on that order can be repeated (the depot no
  /// longer sells it), leaving the current cart untouched.
  Future<bool> reorderFrom(Order order) async {
    final depot = _depotForOrder(order);
    if (depot != null && depot.id != selectedDistributor?.id) {
      await selectDistributor(depot);
    }
    final catalogue = products;
    if (catalogue.isEmpty || zones.isEmpty) return false;

    GasProduct? product;
    for (final row in catalogue) {
      if (row.id == order.productId) {
        product = row;
        break;
      }
    }
    if (product == null) {
      // A renamed SKU is still the same cylinder when brand and size match.
      for (final row in catalogue) {
        if (row.brand == order.brand && row.sizeKg == order.sizeKg) {
          product = row;
          break;
        }
      }
    }
    if (order.hasGas && product == null) return false;

    // Extras repeat only while this depot still stocks them.
    final stocked = shopItems;
    _cart.clear();
    for (final line in order.accessories) {
      for (final item in stocked) {
        if (item.id != line.itemId || !item.inStock) continue;
        final wanted = line.quantity < 1 ? 1 : line.quantity;
        _cart[item.id] = wanted > item.stockQty ? item.stockQty : wanted;
        break;
      }
    }
    if (!order.hasGas && _cart.isEmpty) return false;

    _accessoriesOnly = !order.hasGas;
    _selectedProductId = product?.id;
    _quantity = order.hasGas && order.quantity > 0 ? order.quantity : 1;
    if (order.landmark.trim().isNotEmpty) _landmark = order.landmark.trim();
    final zone = _zoneForLabel(order.zoneName);
    if (zone != null) {
      _zoneName = zone.name;
      final pinned = order.latitude != 0 || order.longitude != 0;
      _latitude = pinned ? order.latitude : zone.latitude;
      _longitude = pinned ? order.longitude : zone.longitude;
      // Only an order with real coordinates pins the customer down; a zone
      // centre fallback must not rank the storefront by distance.
      _locationConfirmed = pinned;
      _fixLatitude = null;
      _fixLongitude = null;
    }
    selectPaymentMethod(order.paymentMethod);
    if (_paymentPhone.isEmpty && order.customerPhone.isNotEmpty) {
      _paymentPhone = order.customerPhone;
    }
    notifyListeners();
    return true;
  }

  /// The depot that fulfilled [order], when it is still in the marketplace.
  Distributor? _depotForOrder(Order order) {
    if (order.distributorId.isEmpty) return null;
    for (final depot in _allDistributors) {
      if (depot.id == order.distributorId) return depot;
    }
    return null;
  }

  /// Matches a stored zone label ("Molyko Zone") to the depot's zones.
  DeliveryZone? _zoneForLabel(String label) {
    final wanted = label
        .toLowerCase()
        .replaceAll(RegExp(r'\s+zone$'), '')
        .trim();
    if (wanted.isEmpty) return null;
    for (final zone in zones) {
      final full = zone.name.toLowerCase();
      final neighborhood = full.split(',').first.trim();
      if (wanted == neighborhood ||
          wanted == full ||
          full.startsWith('$wanted,')) {
        return zone;
      }
    }
    return null;
  }

  /// Re-orders the most recent cylinder with the saved delivery details.
  void reorderLast() {
    // A fresh install that is offline has no catalogue to reorder from.
    if (_products.isEmpty) return;
    final last = _orders.isNotEmpty ? _orders.first : null;
    final match = _products.where(
      (product) => product.id == (last?.productId ?? selectedProduct.id),
    );
    if (match.isNotEmpty) _selectedProductId = match.first.id;
    _quantity = last?.quantity ?? 1;
    notifyListeners();
  }

  // --- Smart gas ----------------------------------------------------------

  Future<void> saveUsageSurvey(UsageSurvey survey) async {
    _usageSurvey = survey;
    _usageSurveySkipped = false;
    notifyListeners();
    await UsageSurveyStore.save(survey);
    await UsageSurveyStore.clearSkipped();
    // Refill reminders were just enabled, so this is the polite moment.
    unawaited(_registerPush());
  }

  /// Skip action: remembers the choice so the launch prompt stays away.
  Future<void> dismissUsageSurveyPrompt() async {
    if (_usageSurveySkipped) return;
    _usageSurveySkipped = true;
    notifyListeners();
    await UsageSurveyStore.saveSkipped();
  }

  /// Removes the estimate entirely; Home falls back to the plain reorder card.
  Future<void> clearUsageSurvey() async {
    if (_usageSurvey == null) return;
    _usageSurvey = null;
    _usageSurveySkipped = true;
    notifyListeners();
    await UsageSurveyStore.clear();
    await UsageSurveyStore.saveSkipped();
  }

  // --- Live tracking -------------------------------------------------------

  Stream<IncomingOrder> get incomingDispatchOrders => _feed.incomingOrders();

  /// Recovers an order from its short code and the phone stored on it; the
  /// server rebinds it to this install's guest id before returning it.
  Future<Order?> recoverOrder({
    required String code,
    required String phone,
  }) async {
    final recovered = await _bounded(
      _repository.recoverOrder(code: code, phone: phone),
    );
    if (recovered == null) return null;
    final next = List.of(_orders);
    final index = next.indexWhere((order) => order.id == recovered.id);
    if (index >= 0) {
      next[index] = recovered;
    } else {
      next.insert(0, recovered);
    }
    _orders = next;
    _offline = false;
    _adoptActiveOrder();
    if (!_demoMode) await _saveCache();
    notifyListeners();
    return recovered;
  }

  /// Re-reads the extras catalogue so the shelf follows the units the stock
  /// trigger took (order placed) or gave back (order cancelled).
  ///
  /// Best-effort: a failed refresh keeps the rows already on screen, and the
  /// database still refuses to sell a unit twice.
  Future<bool> refreshShopItems() async {
    try {
      final items = await _bounded(_repository.fetchShopItems());
      if (items.isNotEmpty) _shopItems = items;
      _pruneCartToStock();
      if (!_demoMode) await _saveCache();
      notifyListeners();
      return true;
    } catch (error) {
      debugPrint('GazDirect: extras refresh failed ($error)');
      return false;
    }
  }

  /// Trims cart lines another customer's order emptied, and drops items the
  /// depot hid, so checkout never asks for units the guard would refuse.
  void _pruneCartToStock() {
    final catalogue = {for (final item in _shopItems) item.id: item};
    var changed = false;
    for (final id in _cart.keys.toList()) {
      final item = catalogue[id];
      // Not in this snapshot: leave the line for the server to judge.
      if (item == null) continue;
      final left = item.isAvailable ? item.stockQty : 0;
      if ((_cart[id] ?? 0) <= left) continue;
      changed = true;
      if (left <= 0) {
        _cart.remove(id);
      } else {
        _cart[id] = left;
      }
    }
    if (changed && _cart.isEmpty) _accessoriesOnly = false;
  }

  /// Re-reads the order snapshot after a missed realtime frame, a tab switch
  /// or a reconnect. Returns false so screens can offer a retry when the
  /// network is still down.
  Future<bool> refreshOrders() async {
    try {
      _orders = await _bounded(_repository.fetchOrders());
      _adoptActiveOrder();
      _offline = false;
      if (!_demoMode) await _saveCache();
      notifyListeners();
      return true;
    } catch (error) {
      _offline = true;
      debugPrint('GazDirect: order refresh failed ($error)');
      notifyListeners();
      return false;
    }
  }

  /// Customer closes a phone-call delivery from the tracking screen.
  ///
  /// The database only allows it once the order is on the way, and realtime
  /// republishes the new status; the local row is updated immediately so the
  /// screen settles without waiting for that frame.
  Future<bool> confirmOrderDelivered(Order order) async {
    try {
      await _bounded(_repository.confirmDelivery(order.id));
    } catch (error) {
      debugPrint('GazDirect: delivery confirmation failed ($error)');
      return false;
    }
    final index = _orders.indexWhere((row) => row.id == order.id);
    final next = List.of(_orders);
    final current = index >= 0 ? next[index] : order;
    // `orders_settle_cash` writes the same thing server-side; mirroring it here
    // keeps the badge off "Pay on Delivery" until the realtime frame lands.
    final updated = current.copyWith(
      status: OrderStatus.delivered,
      deliveredAt: DateTime.now(),
      paymentStatus: current.paymentMethod == PaymentMethod.cashOnDelivery
          ? PaymentStatus.paid
          : null,
    );
    if (index >= 0) {
      next[index] = updated;
    } else {
      next.insert(0, updated);
    }
    _orders = next;
    if (_activeOrder?.id == updated.id) {
      _stopWatching();
      _activeOrder = null;
    }
    if (!_demoMode) await _saveCache();
    notifyListeners();
    return true;
  }

  /// Customer calls off an order still waiting for dispatch.
  ///
  /// The database is the authority on the window and returns an error when the
  /// depot already started; the local row flips immediately on success and the
  /// shelf is re-read because cancelling releases the reserved stock.
  Future<void> cancelOrder(Order order) async {
    await _bounded(_repository.cancelOrder(order.id));
    final index = _orders.indexWhere((row) => row.id == order.id);
    if (index < 0) return;
    final next = List.of(_orders);
    next[index] = next[index].copyWith(
      status: OrderStatus.cancelled,
      rawStatus: OrderStatus.cancelled.id,
    );
    _orders = next;
    if (_activeOrder?.id == order.id) {
      _stopWatching();
      _activeOrder = null;
    }
    if (!_demoMode) await _saveCache();
    notifyListeners();
    await refreshShopItems();
  }

  /// Rates a delivered order. The database keeps one review per order and moves
  /// the depot and rider averages itself; the local row records the review
  /// right away so the button does not reappear before the next refresh.
  Future<void> submitReview(
    Order order, {
    required int depotRating,
    int? riderRating,
    String comment = '',
  }) async {
    final ratedRider = order.riderId == null ? null : riderRating;
    await _bounded(
      _repository.submitReview(
        orderId: order.id,
        depotRating: depotRating,
        riderRating: ratedRider,
        comment: comment,
      ),
    );
    final index = _orders.indexWhere((row) => row.id == order.id);
    if (index < 0) return;
    final review = OrderReview(
      depotRating: depotRating,
      riderRating: ratedRider,
      comment: comment.trim(),
      createdAt: _clock(),
    );
    final next = List.of(_orders);
    next[index] = next[index].copyWith(review: review);
    _orders = next;
    if (!_demoMode) await _saveCache();
    notifyListeners();
  }

  /// Sends one order issue. Ownership and the depot snapshot are checked by
  /// the database; the sheet only collects the category and the customer's
  /// words.
  Future<void> submitSupportTicket(SupportTicketDraft draft) =>
      _bounded(_support.submit(draft));

  /// The customer's own reports, for the Support screen.
  Future<List<SupportTicket>> loadMySupportTickets() =>
      _bounded(_support.myTickets());

  void _adoptActiveOrder() {
    Order? next;
    for (final order in _orders) {
      if (order.status.isActive) {
        next = order;
        break;
      }
    }
    if (next == null) {
      _stopWatching();
      _activeOrder = null;
      return;
    }
    if (_activeOrder?.id == next.id) {
      // Point the active order at the freshly fetched row.
      _activeOrder = next;
      return;
    }
    _activeOrder = next;
    _startWatching(next);
  }

  void _startWatching(Order order) {
    _orderSub?.cancel();
    _orderSub = null;
    try {
      _orderSub = _feed
          .watchOrder(order.id)
          .where((event) => !_isStale(event))
          .listen(
            _applyStatusEvent,
            onError: (Object error) =>
                debugPrint('GazDirect: order stream error ($error)'),
          );
    } catch (error) {
      debugPrint('GazDirect: order stream unavailable ($error)');
    }
    _watchRider(order.rider);
  }

  void _watchRider(Rider? rider) {
    _riderSub?.cancel();
    _riderSub = null;
    if (rider == null) return;
    try {
      _riderSub = _feed
          .watchRider(rider.id)
          .listen(
            _applyRiderFix,
            onError: (Object error) =>
                debugPrint('GazDirect: rider stream error ($error)'),
          );
    } catch (error) {
      debugPrint('GazDirect: rider stream unavailable ($error)');
    }
  }

  /// Realtime can replay or reorder frames on a weak mobile link; drop a
  /// status that is older than the one already on screen.
  bool _isStale(OrderStatusEvent event) {
    final current = orderById(event.orderId)?.status;
    if (current == null || !current.isActive) return false;
    if (event.status == OrderStatus.cancelled) return false;
    return event.status.isActive && event.status.step < current.step;
  }

  void _stopWatching() {
    _orderSub?.cancel();
    _riderSub?.cancel();
    _orderSub = null;
    _riderSub = null;
  }

  /// Follows the depot's own topic, so an open portal hears about new orders
  /// and cancellations instead of waiting for a manual refresh.
  void _watchDepotInbox() {
    final depot = _myDistributor;
    if (_watchedDepotId == depot?.id) return;
    _depotInboxSub?.cancel();
    _depotInboxSub = null;
    _watchedDepotId = depot?.id;
    if (depot == null) return;
    try {
      _depotInboxSub = _feed
          .watchDepot(depot.id)
          .listen(
            _applyDepotEvent,
            onError: (Object error) =>
                debugPrint('GazDirect: depot inbox error ($error)'),
          );
    } catch (error) {
      debugPrint('GazDirect: depot inbox unavailable ($error)');
    }
  }

  /// The depot is alerted for what needs action or is final; intermediate
  /// steps still reach the stream so the portal can reload its list.
  void _applyDepotEvent(OrderAlertEvent event) {
    final kind = event.isNew
        ? OrderAlertKind.placed
        : switch (event.status) {
            OrderStatus.cancelled => OrderAlertKind.cancelled,
            OrderStatus.delivered => OrderAlertKind.delivered,
            _ => null,
          };
    if (kind == null) return;
    _emitAlert(
      OrderAlert(
        orderId: event.orderId,
        code: orderCodeFor(event.orderId),
        audience: OrderAudience.depot,
        kind: kind,
        at: _clock(),
      ),
    );
  }

  /// Follows the rider's own topic once their profile is known.
  void _watchRiderInbox() {
    final rider = _myRider;
    if (_watchedRiderId == rider?.id) return;
    _riderInboxSub?.cancel();
    _riderInboxSub = null;
    _watchedRiderId = rider?.id;
    if (rider == null) return;
    try {
      _riderInboxSub = _feed
          .watchRiderOrders(rider.id)
          .listen(
            _applyRiderOrderEvent,
            onError: (Object error) =>
                debugPrint('GazDirect: rider inbox error ($error)'),
          );
    } catch (error) {
      debugPrint('GazDirect: rider inbox unavailable ($error)');
    }
  }

  /// A rider is alerted when a delivery is assigned or called off; their own
  /// step changes still reach the stream so the workspace can reload.
  void _applyRiderOrderEvent(OrderAlertEvent event) {
    final kind = event.riderAssigned
        ? OrderAlertKind.assigned
        : event.status == OrderStatus.cancelled
        ? OrderAlertKind.cancelled
        : null;
    if (kind == null) return;
    _emitAlert(
      OrderAlert(
        orderId: event.orderId,
        code: orderCodeFor(event.orderId),
        audience: OrderAudience.rider,
        kind: kind,
        at: _clock(),
      ),
    );
  }

  /// Alerts are ephemeral: a replayed frame becomes one snackbar, not two.
  void _emitAlert(OrderAlert alert) {
    if (_sentAlerts.length > 200) _sentAlerts.clear();
    if (!_sentAlerts.add(alert.id)) return;
    if (_alertEvents.isClosed) return;
    _alertEvents.add(alert);
  }

  void _stopInboxes() {
    _depotInboxSub?.cancel();
    _riderInboxSub?.cancel();
    _depotInboxSub = null;
    _riderInboxSub = null;
    _watchedDepotId = null;
    _watchedRiderId = null;
    _sentAlerts.clear();
  }

  void _applyStatusEvent(OrderStatusEvent event) {
    final index = _orders.indexWhere((order) => order.id == event.orderId);
    if (index < 0) return;
    final current = _orders[index];
    final updated = current.copyWith(
      status: event.status,
      rawStatus: event.rawStatus,
      rider: event.rider ?? current.rider,
      paymentStatus: event.paymentStatus,
      isTracked: event.isTracked ?? current.isTracked,
      declineCode: event.declineCode,
      declineNote: event.declineNote,
      declinedAt: event.declinedAt,
    );
    _orders = List.of(_orders)..[index] = updated;
    if (event.status != current.status) {
      // A decline is a cancellation with a reason, and the customer hears it
      // as such in the banner.
      final kind = updated.depotDeclined
          ? OrderAlertKind.declined
          : OrderAlertKind.forStatus(updated.status);
      if (kind != null) {
        _emitAlert(
          OrderAlert(
            orderId: updated.id,
            code: updated.code,
            audience: OrderAudience.customer,
            kind: kind,
            at: _clock(),
          ),
        );
      }
    }
    debugPrint('GazDirect live: ${updated.code} -> ${updated.status.id}');

    if (_activeOrder?.id == updated.id) {
      _activeOrder = updated.status.isActive ? updated : null;
      final rider = event.rider;
      if (updated.status.isClosed) {
        _stopWatching();
      } else if (rider != null && rider.id != current.rider?.id) {
        // Every change repeats the assigned rider; only a new assignment needs
        // a new rider subscription.
        _watchRider(rider);
      }
    }
    notifyListeners();
  }

  void _applyRiderFix(RiderFix fix) {
    var changed = false;
    final next = <Order>[];
    for (final order in _orders) {
      final rider = order.rider;
      if (rider != null && rider.id == fix.riderId) {
        next.add(
          order.copyWith(
            rider: rider.copyWith(
              latitude: fix.latitude,
              longitude: fix.longitude,
              isOnline: fix.isOnline,
            ),
          ),
        );
        changed = true;
      } else {
        next.add(order);
      }
    }
    if (!changed) return;
    _orders = next;
    final activeId = _activeOrder?.id;
    if (activeId != null) _activeOrder = orderById(activeId);
    notifyListeners();
  }

  // --- Dispatch ------------------------------------------------------------

  Future<bool> unlockDispatch(String pin) async {
    _dispatchError = null;
    try {
      await _bounded(_dispatch.signIn(pin));
      notifyListeners();
      return true;
    } catch (error) {
      final message = error.toString().toLowerCase();
      _dispatchError = _looksOffline(error)
          ? 'offline'
          : message.contains('locked')
          ? 'locked'
          : 'invalid';
      debugPrint('GazDirect: dispatch unlock failed ($error)');
      notifyListeners();
      return false;
    }
  }

  Future<void> lockDispatch() async {
    await _dispatch.signOut();
    _dispatchError = null;
    notifyListeners();
  }

  /// Runs a read/ops call under [networkTimeout] so a dead mobile link
  /// surfaces as an error instead of a spinner.
  Future<T> _bounded<T>(Future<T> operation) =>
      operation.timeout(networkTimeout);

  /// Timeouts and socket failures get their own message instead of "wrong PIN".
  static bool _looksOffline(Object error) =>
      error is TimeoutException ||
      error.toString().toLowerCase().contains('socket');

  Future<List<Order>> dispatchActiveOrders() =>
      _bounded(_dispatch.activeOrders());

  Future<List<Rider>> dispatchRiders() => _bounded(_dispatch.riders());

  Future<Order> dispatchAdvance(Order order) async {
    final next = order.status.next;
    if (next == null) {
      throw StateError('Order ${order.code} is already closed');
    }
    return _bounded(_dispatch.updateStatus(order, next));
  }

  Future<Order> dispatchAssignRider(
    Order order,
    Rider rider, {
    bool? isTracked,
  }) => _bounded(_dispatch.assignRider(order, rider, isTracked: isTracked));

  /// The rider finishes a delivery from the console.
  ///
  /// `orders_enforce_flow` accepts one step at a time, so the last two are
  /// written in order (`arrived`, then `delivered`).
  Future<Order> dispatchCompleteDelivery(Order order) async {
    var next = order;
    for (final status in const [OrderStatus.arrived, OrderStatus.delivered]) {
      if (next.status.step >= status.step) continue;
      next = await _bounded(_dispatch.updateStatus(next, status));
    }
    return next;
  }

  Future<Rider> dispatchMoveRider(
    Rider rider, {
    required double latitude,
    required double longitude,
    bool? isOnline,
  }) => _bounded(
    _dispatch.updateRiderPosition(
      rider,
      latitude: latitude,
      longitude: longitude,
      isOnline: isOnline,
    ),
  );

  @override
  void dispose() {
    unawaited(_tracker.stop());
    _stopWatching();
    _stopInboxes();
    _alertEvents.close();
    _paymentSub?.cancel();
    _payments.dispose();
    _feed.dispose();
    super.dispose();
  }
}

class GazScope extends InheritedNotifier<AppState> {
  const GazScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<GazScope>();
    assert(scope != null, 'GazScope was not found in the widget tree');
    return scope!.notifier!;
  }
}
