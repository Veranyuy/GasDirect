import '../models/location.dart';
import '../models/order.dart';
import '../models/order_alert.dart';
import '../models/order_decline.dart';
import '../models/payment_method.dart';
import '../models/payment_status.dart';
import '../models/shop_item.dart';
import '../models/support_ticket.dart';

enum AppLanguage {
  en('en'),
  fr('fr');

  const AppLanguage(this.code);

  final String code;
}

/// All customer-facing copy in English and French.
///
/// Screens read it through `GazScope.of(context).t` so switching language
/// rebuilds the whole tree.
class GazStrings {
  const GazStrings(this.language);

  final AppLanguage language;

  bool get isFrench => language == AppLanguage.fr;

  String _s(String en, String fr) => isFrench ? fr : en;

  // Shared ----------------------------------------------------------------
  String get brand => 'GazDirect';
  String get back => _s('Back', 'Retour');

  // Home ------------------------------------------------------------------
  String get runningLow => _s('Running low?', 'Bientôt à court ?');
  String reorderLast(String size, String brand) => _s(
        'Reorder your last $size $brand!',
        'Renouvelez votre dernière bouteille $size $brand !',
      );
  String get quickReorder => _s('Quick Reorder', 'Commande rapide');
  String get swapRefill => _s('Swap Refill', 'Échanger');
  String get quickActions => _s('Quick Actions', 'Actions rapides');
  String get currentLocation => _s('Current Location:', 'Position actuelle :');
  String get landmarkHint => _s(
        'Describe your gate or landmark…',
        'Décrivez votre portail ou un repère…',
      );
  String get serviceCities => _s('Across Cameroon', 'Partout au Cameroun');
  String get cityBuea => 'Buea';
  String get cityLimbe => 'Limbe';

  // Refill reminder + reorder ----------------------------------------------
  String get refillReminderTitle =>
      _s('Gas running low', 'Bientôt à court de gaz');
  String refillReminderBody(int days) {
    if (days <= 0) {
      return _s(
        'Your gauge estimate says this cylinder is empty — reorder to keep cooking.',
        'Votre jauge estime que cette bouteille est vide — recommandez pour continuer à cuisiner.',
      );
    }
    return _s(
      'Your gauge estimate says about $days ${days == 1 ? 'day' : 'days'} of gas left.',
      'Votre jauge estime qu’il reste environ $days ${days == 1 ? 'jour' : 'jours'} de gaz.',
    );
  }

  String get refillReminderReorder =>
      _s('Reorder last bottle', 'Recommander la dernière bouteille');
  String get refillReminderLater => _s('Later', 'Plus tard');
  String get reorder => _s('Reorder', 'Commander à nouveau');
  String get reorderUnavailable => _s(
        'This order can’t be repeated — that depot no longer sells these items.',
        'Cette commande ne peut pas être répétée — ce dépôt ne vend plus ces articles.',
      );

  // Connectivity -----------------------------------------------------------
  String get offlineBanner => _s(
        'You’re offline — showing saved details. Reconnect to refresh.',
        'Vous êtes hors ligne — détails enregistrés affichés. Reconnectez-vous pour actualiser.',
      );
  String get retry => _s('Try again', 'Réessayer');
  String get loadingCatalogue =>
      _s('Loading the gas catalogue…', 'Chargement du catalogue de gaz…');
  String get catalogueUnavailableTitle =>
      _s('Catalogue unavailable', 'Catalogue indisponible');
  String get catalogueUnavailableBody => _s(
        'We couldn’t load prices and cylinders. Check your connection and try again.',
        'Impossible de charger les prix et les bouteilles. Vérifiez votre connexion et réessayez.',
      );
  /// An approved depot that has not published prices yet — not a network
  /// fault, so it must not borrow the connection-error copy above.
  String get catalogueEmptyTitle =>
      _s('No prices yet', 'Aucun prix pour l’instant');
  String get catalogueEmptyBody => _s(
        'This depot hasn’t published its cylinder prices yet. Check back soon or pick another depot.',
        'Ce dépôt n’a pas encore publié ses prix de bouteilles. Revenez bientôt ou choisissez un autre dépôt.',
      );
  String get noDeliveryZone =>
      _s('Set your delivery area', 'Choisissez votre zone de livraison');
  String get checkoutUnavailableTitle =>
      _s('No depot here yet', 'Aucun dépôt ici pour l’instant');
  String get checkoutUnavailableBody => _s(
        'No depot in this city serves your delivery area, so there is nothing to order yet. Choose a city with an active depot to order cylinders and extras.',
        'Aucun dépôt de cette ville ne dessert votre zone, il n’y a donc rien à commander pour l’instant. Choisissez une ville avec un dépôt actif pour commander des bouteilles et des extras.',
      );
  String get dispatchLoadFailed => _s(
        'Could not load orders — check your connection',
        'Impossible de charger les commandes — vérifiez votre connexion',
      );
  String get dispatchOffline => _s(
        'No connection — check your data and try again',
        'Pas de connexion — vérifiez vos données et réessayez',
      );

  // Smart pin -------------------------------------------------------------
  String get searchArea => _s('Search area', 'Rechercher une zone');
  String get mapFilters => _s('Map filters', 'Filtres de la carte');
  String get confirmLocation => _s('Confirm Location', 'Confirmer la position');
  String deliveryLocation(String coordinates) => _s(
        'Set delivery location: $coordinates',
        'Position de livraison : $coordinates',
      );
  String get outsideCoverage => _s('Outside coverage', 'Hors zone desservie');
  String get outsideCoverageBanner => _s(
        'We can’t price this spot yet — drop the pin on a neighbourhood a depot serves.',
        'Impossible de chiffrer ce point pour l’instant — placez le repère sur un quartier desservi par un dépôt.',
      );
  String get dragPinHint => _s(
        'Drag the pin to your exact gate',
        'Déplacez le repère jusqu’à votre portail',
      );
  String get usePresentLocation =>
      _s('Use Present Location', 'Utiliser ma position');
  String get locating => _s('Locating…', 'Localisation…');
  String get locationSynced => _s(
        'Pinned to your present location',
        'Repère placé sur votre position actuelle',
      );
  String get locationOutOfArea => _s(
        'Your position is not in a priced delivery area — drop the pin on your neighbourhood.',
        'Votre position n’est pas dans une zone de livraison tarifée — placez le repère sur votre quartier.',
      );

  /// One message per GPS failure; manual pin selection always stays available.
  String locationFailure(LocationFailure reason) => switch (reason) {
        LocationFailure.servicesDisabled => _s(
            'Turn on location services to use your present location.',
            'Activez la localisation pour utiliser votre position.',
          ),
        LocationFailure.permissionDenied => _s(
            'Location permission is needed. Allow it, or place the pin manually.',
            'L’autorisation de localisation est nécessaire. Autorisez-la ou placez le repère manuellement.',
          ),
        LocationFailure.permissionDeniedForever => _s(
            'Location is blocked for GazDirect. Enable it in settings, or place the pin manually.',
            'La localisation est bloquée pour GazDirect. Activez-la dans les réglages ou placez le repère manuellement.',
          ),
        LocationFailure.timeout => _s(
            'Could not get a GPS fix in time. Place the pin manually.',
            'Position GPS introuvable à temps. Placez le repère manuellement.',
          ),
        LocationFailure.unavailable => _s(
            'Your location is unavailable right now. Place the pin manually.',
            'Votre position est indisponible pour le moment. Placez le repère manuellement.',
          ),
      };

  // Checkout --------------------------------------------------------------
  String get orderReview => _s('Order Review', 'Récapitulatif');
  String get item => _s('Item:', 'Article :');
  String get deliveryFee => _s('Delivery Fee:', 'Frais de livraison :');
  String get zone => _s('Zone', 'Zone');
  String get total => _s('Total:', 'Total :');
  String get paymentMethods => _s('Payment Methods', 'Moyens de paiement');
  String get mobileMoneyComingSoon =>
      _s('MTN MoMo & Orange Money', 'MTN MoMo et Orange Money');
  String get mobileMoneyComingSoonBody => _s(
        'Coming soon — pay cash on delivery for now.',
        'Bientôt disponible — payez en espèces à la livraison pour le moment.',
      );
  String get selectPayment =>
      _s('Select your payment', 'Choisissez votre moyen de paiement');
  String get slideToOrder =>
      _s('Slide to Order Gas', 'Glissez pour commander');
  String get swapNoticeTitle =>
      _s('1-to-1 Exchange', 'Échange 1 contre 1');
  String swapNotice(String brand, String size) => _s(
        'Rider swaps your empty $brand $size cylinder for a sealed full $brand $size cylinder.',
        'Le livreur récupère votre bouteille $brand $size vide et vous remet une bouteille $brand $size pleine et scellée.',
      );

  String paymentLabel(PaymentMethod method) => switch (method) {
        PaymentMethod.mtnMomo => 'MTN MoMo',
        PaymentMethod.orangeMoney => 'Orange Money',
        PaymentMethod.cashOnDelivery =>
          _s('Cash on Delivery', 'Paiement à la livraison'),
      };

  // Payments --------------------------------------------------------------
  String get paymentTitle => _s('Payment', 'Paiement');
  String get paymentPhone => _s('Mobile Money Number', 'Numéro Mobile Money');
  String get paymentPhoneHint => '6XX XX XX XX';
  String get paymentPhoneHelper => _s(
        'The number linked to your wallet',
        'Le numéro lié à votre portefeuille',
      );
  String get contactPhone => _s('Contact number', 'Numéro de contact');
  String get contactPhoneHelper => _s(
        'Required — for delivery updates and order recovery',
        'Obligatoire — pour les nouvelles de livraison et retrouver la commande',
      );
  String get contactPhoneRequired => _s(
        'Enter a contact number so we can reach you and recover this order.',
        'Saisissez un numéro de contact pour vous joindre et retrouver cette commande.',
      );
  String get contactPhoneInvalid => _s(
        'Enter a valid Cameroon mobile number (9 digits).',
        'Saisissez un numéro mobile camerounais valide (9 chiffres).',
      );
  String paymentPhoneInvalid(PaymentMethod method) =>
      method == PaymentMethod.mtnMomo
          ? _s(
              'Enter a valid MTN MoMo number (67, 650–654, 680–684).',
              'Saisissez un numéro MTN MoMo valide (67, 650–654, 680–684).',
            )
          : _s(
              'Enter a valid Orange Money number (69, 655–659, 685–689).',
              'Saisissez un numéro Orange Money valide (69, 655–659, 685–689).',
            );
  String get amountToPay => _s('Amount to pay', 'Montant à payer');
  String get paymentRequestSent => _s('Request sent', 'Demande envoyée');
  String get paymentStepProcessing => _s('Processing', 'En cours');
  String get paymentStepPaid => paymentPaid;
  String get paymentApproveHint => _s(
        'Approve the prompt on your phone to finish.',
        'Validez la demande sur votre téléphone pour terminer.',
      );
  String get paymentProcessing =>
      _s('Processing payment…', 'Paiement en cours…');
  String get paymentPending => _s('Payment pending', 'Paiement en attente');
  String get paymentPaid => _s('Paid', 'Payé');
  String get paymentFailed => _s('Payment failed', 'Paiement échoué');
  String get paymentFailedShort => _s('Failed', 'Échoué');
  String get payOnDelivery =>
      _s('Pay on Delivery', 'Paiement à la livraison');
  String get paymentConfirmedTitle =>
      _s('Payment confirmed', 'Paiement confirmé');
  String get paymentConfirmedBody => _s(
        'Payment received — your rider is on the way.',
        'Paiement reçu — votre livreur est en route.',
      );
  String get paymentFailedTitle => paymentFailed;
  String get paymentFailedBody => _s(
        'No money left your account. Try again or pay on delivery.',
        'Aucun montant n’a été débité. Réessayez ou payez à la livraison.',
      );
  String get retryPayment => _s('Try again', 'Réessayer');
  String get paymentCheckStatus =>
      _s('Check status', 'Vérifier le statut');
  String get continueToTracking =>
      _s('Track my delivery', 'Suivre ma livraison');
  String get paymentStartFailed => _s(
        'The payment request could not be started — try again',
        'La demande de paiement n’a pas pu démarrer — réessayez',
      );
  String get checkoutFailed => _s(
        'Could not place the order — try again',
        'Impossible de passer la commande — réessayez',
      );
  String get checkoutOutOfStock => _s(
        'An extra just sold out — adjust your cart and try again',
        'Un extra vient d’être épuisé — ajustez votre panier et réessayez',
      );

  /// Tag shown on the order list and Live Tracking.
  String paymentBadge(PaymentStatus status, PaymentMethod method) {
    if (method == PaymentMethod.cashOnDelivery &&
        status != PaymentStatus.paid) {
      return payOnDelivery;
    }
    return switch (status) {
      PaymentStatus.pending => paymentPending,
      PaymentStatus.processing => paymentStepProcessing,
      PaymentStatus.paid => paymentPaid,
      PaymentStatus.failed => paymentFailedShort,
    };
  }

  // Tracking --------------------------------------------------------------
  String get deliveryInProgress =>
      _s('Delivery in Progress', 'Livraison en cours');
  String get yourLocation => _s('Your Location', 'Votre position');
  String get rider => _s('Rider:', 'Livreur :');
  String get bike => _s('Bike:', 'Moto :');
  String get callRider => _s('Call Rider', 'Appeler le livreur');
  String get shareStatus => _s('Share Status', 'Partager le statut');
  String get recenter => _s('Recenter', 'Recentrer');
  String get shareTrackingLink =>
      _s('Share tracking link', 'Partager le lien de suivi');
  String get live => _s('LIVE', 'DIRECT');
  String get liveUpdates =>
      _s('Updates live', 'Mise à jour en direct');
  String get orderProgress => _s('Order progress', 'Progression');
  String get assigningRider =>
      _s('Assigning nearest rider…', 'Attribution du livreur…');
  String get riderAtGate =>
      _s('Rider is at your gate', 'Le livreur est à votre portail');
  String get deliveredEnjoy =>
      _s('Delivered — enjoy your gas!', 'Livrée — profitez de votre gaz !');
  int etaMinutes(OrderStatus status) => switch (status) {
        OrderStatus.pending => 20,
        OrderStatus.confirmed => 18,
        OrderStatus.pickedUp => 14,
        OrderStatus.enRoute => 8,
        OrderStatus.arrived => 1,
        OrderStatus.delivered || OrderStatus.cancelled => 0,
      };
  String etaBadge(OrderStatus status) => status == OrderStatus.arrived
      ? _s('Now', 'Maintenant')
      : '${etaMinutes(status)} min';
  String etaForStatus(OrderStatus status) => switch (status) {
        OrderStatus.delivered => deliveredEnjoy,
        OrderStatus.arrived => riderAtGate,
        OrderStatus.cancelled => statusLabel(OrderStatus.cancelled),
        _ => _s(
            'Estimated arrival: ${etaMinutes(status)} min',
            'Arrivée estimée : ${etaMinutes(status)} min',
          ),
      };
  String stepLabel(OrderStatus status) => switch (status) {
        OrderStatus.pending => _s('New', 'Nouvelle'),
        OrderStatus.confirmed => _s('Confirmed', 'Confirmée'),
        OrderStatus.pickedUp => _s('Picked up', 'Récupérée'),
        OrderStatus.enRoute => _s('En route', 'En route'),
        OrderStatus.arrived => _s('Arrived', 'Arrivé'),
        OrderStatus.delivered => _s('Delivered', 'Livrée'),
        OrderStatus.cancelled => _s('Cancelled', 'Annulée'),
      };
  String riderAway(String name) =>
      _s('$name is on the way', '$name est en route');
  String get recentred => _s('Recentred on your area', 'Recentré sur votre zone');
  String get trackingLinkCopied =>
      _s('Tracking link copied', 'Lien de suivi copié');
  String calling(String name) => _s('Calling $name…', 'Appel de $name…');
  String get statusShared => _s('Status shared', 'Statut partagé');
  String get trackingRefresh => _s('Refresh status', 'Actualiser le statut');

  // Phone-call delivery (no live GPS)
  String get orderSentTitle =>
      _s('Order Sent · Rider On the Way', 'Commande envoyée · Livreur en route');
  String get orderSentHelper => _s(
        'Your rider will call you upon arrival at your landmark.',
        'Votre livreur vous appellera à son arrivée à votre repère.',
      );
  String get noLiveMap => _s(
        'This delivery is handled by phone, so there is no live map.',
        'Cette livraison se fait par téléphone : pas de carte en direct.',
      );
  String get confirmReceived =>
      _s('Confirm I Received My Gas', 'Confirmer la réception du gaz');
  String get confirmReceivedDone => _s(
        'Delivery confirmed — enjoy your gas!',
        'Livraison confirmée — profitez de votre gaz !',
      );
  String get confirmReceivedFailed => _s(
        'Could not confirm — try again',
        'Confirmation impossible — réessayez',
      );
  String get confirmReceivedTooEarly => _s(
        'Confirm once the rider is on the way.',
        'Confirmez dès que le livreur est en route.',
      );
  String get callUnavailable =>
      _s('This device cannot place calls', 'Cet appareil ne peut pas appeler');

  /// A browser cannot tell whether `tel:` reached a dialler, so the number is
  /// shown where it can still be used.
  String callNoDialler(String number) => _s(
        'If no dialler opened, call $number from your phone',
        'Si aucun composeur ne s’ouvre, appelez $number depuis votre téléphone',
      );
  String get statusRefreshed =>
      _s('Status refreshed', 'Statut actualisé');
  String get statusRefreshFailed => _s(
        'Could not refresh — check your connection',
        'Actualisation impossible — vérifiez votre connexion',
      );

  String statusLabel(OrderStatus status) => switch (status) {
        OrderStatus.pending => _s('Pending', 'En attente'),
        OrderStatus.confirmed => _s('Confirmed', 'Confirmée'),
        OrderStatus.pickedUp =>
          _s('Rider Picked Up!', 'Bouteille récupérée !'),
        OrderStatus.enRoute => _s('En route', 'En route'),
        OrderStatus.arrived => _s('Arrived at your gate', 'Arrivé à votre portail'),
        OrderStatus.delivered => _s('Delivered', 'Livrée'),
        OrderStatus.cancelled => _s('Cancelled', 'Annulée'),
      };

  // In-app order alerts -----------------------------------------------------
  String orderAlertText(OrderAlert alert) => switch (alert.kind) {
        OrderAlertKind.placed => _s(
            'New order ${alert.code} for your depot.',
            'Nouvelle commande ${alert.code} pour votre dépôt.',
          ),
        OrderAlertKind.confirmed => _s(
            'Order ${alert.code} is confirmed.',
            'Commande ${alert.code} confirmée.',
          ),
        OrderAlertKind.pickedUp => _s(
            'Order ${alert.code}: the rider picked it up.',
            'Commande ${alert.code} : bouteille récupérée.',
          ),
        OrderAlertKind.onTheWay => _s(
            'Order ${alert.code} is on the way.',
            'Commande ${alert.code} en route.',
          ),
        OrderAlertKind.arrived => _s(
            'Order ${alert.code}: the rider is at your gate.',
            'Commande ${alert.code} : le livreur est à votre portail.',
          ),
        OrderAlertKind.delivered => _s(
            'Order ${alert.code} delivered.',
            'Commande ${alert.code} livrée.',
          ),
        OrderAlertKind.cancelled => _s(
            'Order ${alert.code} was cancelled.',
            'Commande ${alert.code} annulée.',
          ),
        OrderAlertKind.declined => _s(
            'The depot declined order ${alert.code}. Order from another depot.',
            'Le dépôt a refusé la commande ${alert.code}. Commandez dans un autre dépôt.',
          ),
        OrderAlertKind.assigned => _s(
            'Delivery ${alert.code} is assigned to you.',
            'Livraison ${alert.code} qui vous est attribuée.',
          ),
      };
  String get orderAlertView => _s('View', 'Voir');

  // Depot answer -----------------------------------------------------------
  String get awaitingDepot => _s(
        'Waiting for the depot to accept',
        'En attente du dépôt',
      );
  String get acceptedByDepot =>
      _s('Accepted by the depot', 'Acceptée par le dépôt');
  String get awaitingDepotShort => _s('Awaiting depot', 'En attente');
  String get acceptedByDepotShort => _s('Accepted', 'Acceptée');
  String get declinedByDepot => _s('Declined by the depot', 'Refusée par le dépôt');
  String get depotDeclinedTitle => _s(
        'The depot declined this order',
        'Le dépôt a refusé cette commande',
      );
  String get depotDeclinedBody => _s(
        'Nothing will be delivered for it, so nothing was charged. Order from another depot in your city — it only takes a minute.',
        'Aucune livraison ne sera faite, rien ne vous sera facturé. Commandez dans un autre dépôt de votre ville — cela ne prend qu’une minute.',
      );
  String get orderFromAnotherDepot => _s(
        'Order from another depot',
        'Commander dans un autre dépôt',
      );
  String get declineReason => _s('Reason', 'Motif');
  String get declineReasonUnknown =>
      _s('No reason given', 'Aucun motif indiqué');

  /// The depot's reason in the customer's language; `other` keeps its note.
  String declineReasonText(String code, String note) {
    final written = note.trim();
    return switch (DepotDeclineReason.fromCode(code)) {
      DepotDeclineReason.outOfStock => _s(
          'Out of that cylinder brand/size',
          'Marque ou format de bouteille épuisé',
        ),
      DepotDeclineReason.closingSoon =>
        _s('The depot was closing', 'Le dépôt fermait'),
      DepotDeclineReason.noRider =>
        _s('No rider available', 'Aucun livreur disponible'),
      DepotDeclineReason.other || null =>
        written.isEmpty ? declineReasonUnknown : written,
    };
  }

  /// The state to show above an order: the depot's answer wins over the folded
  /// journey status, so "waiting" never reads as "confirmed".
  String orderStateLabel(Order order) {
    if (order.depotDeclined) return declinedByDepot;
    if (order.awaitingDepot) return awaitingDepot;
    if (order.rawStatus == 'confirmed') return acceptedByDepot;
    return statusLabel(order.status);
  }

  /// The same answer in the short form an order card's chip has room for.
  String orderChipLabel(Order order) {
    if (order.depotDeclined) return declinedByDepot;
    if (order.awaitingDepot) return awaitingDepotShort;
    if (order.rawStatus == 'confirmed') return acceptedByDepotShort;
    return statusLabel(order.status);
  }

  // Shop / accessories ----------------------------------------------------
  String get shopTitle => _s('Shop & Extras', 'Boutique & extras');
  String get shopSubtitle => _s(
        'Gas parts and household items, delivered with your refill.',
        'Pièces détachées et articles maison, livrés avec votre recharge.',
      );
  String get shopSeeAll => _s('See all', 'Tout voir');
  String get shopAdd => _s('Add', 'Ajouter');
  String get shopAddOne => _s('Add one', 'Ajouter un');
  String get shopRemoveOne => _s('Remove one', 'Retirer un');
  String shopInStock(int qty) => _s('$qty in stock', '$qty en stock');
  String get shopOutOfStock => _s('Out of stock', 'Rupture de stock');
  String get shopViewPhoto => _s('View photo', 'Voir la photo');
  String get shopAboutItem =>
      _s('About this item', 'À propos de cet article');
  String get shopSpecs => _s('Specifications', 'Caractéristiques');
  String get shopSpecCategory => _s('Category', 'Catégorie');
  String get shopSpecStock => _s('Stock', 'Stock');
  String get shopSpecAvailability => _s('Availability', 'Disponibilité');
  String get shopSpecDepot => _s('Sold by', 'Vendu par');
  String get shopSpecCity => _s('Depot city', 'Ville du dépôt');
  String get shopSpecPhotos => _s('Photos', 'Photos');
  String get shopAvailable => _s('Available', 'Disponible');
  String get shopUnavailable => _s('Not available', 'Indisponible');
  String shopPhotoCount(int count) => _s('$count angles', '$count angles');
  String get shopAddToCart => _s('Add to cart', 'Ajouter au panier');
  String shopInYourCart(int quantity) =>
      _s('$quantity in your cart', '$quantity dans votre panier');
  String get shopSomeDepot => _s('a GazDirect depot', 'un dépôt GazDirect');

  /// `shop_items` has no description column, so the sheet's description is
  /// composed from stored values only: category, depot, price and shelf.
  String shopItemSummary({
    required String name,
    required String category,
    required String depot,
    required String price,
    required String stock,
  }) =>
      _s(
        '$name — $category from $depot. $price each. $stock.',
        '$name — $category chez $depot. $price l’unité. $stock.',
      );
  String get shopCartEmpty =>
      _s('No extras added yet', 'Aucun extra ajouté');
  String get shopAddToGas =>
      _s('Add to my gas order', 'Ajouter à ma commande de gaz');
  String get shopOrderOnly =>
      _s('Order extras only', 'Commander les extras seuls');
  String shopCategory(String category) => switch (category) {
        'gas_accessory' => _s('Gas accessories', 'Accessoires gaz'),
        'accessories' => _s('Gas parts', 'Pièces gaz'),
        'kitchen' => _s('Kitchen', 'Cuisine'),
        'household' => _s('Household', 'Maison'),
        'auto_part' => _s('Car & auto parts', 'Pièces auto'),
        _ => _s('Other items', 'Autres articles'),
      };
  String shopItemName(ShopItem item) => isFrench ? item.nameFr : item.nameEn;
  String accessoryName(AccessoryLine line) =>
      isFrench ? line.nameFr : line.nameEn;
  String accessorySummary(List<AccessoryLine> lines) => lines
      .map((line) => '${accessoryName(line)} ×${line.quantity}')
      .join(', ');
  String get extrasLabel => _s('Extras', 'Extras');
  String get extrasOnly => _s('Extras only', 'Extras uniquement');
  String get subtotalLine => _s('Subtotal:', 'Sous-total :');
  String get accessoriesOnlyTitle => _s('Extras only', 'Extras uniquement');
  String get accessoriesOnlyNotice => _s(
        'No cylinder this time — the rider brings only your extras.',
        'Pas de bouteille cette fois — le livreur apporte uniquement vos extras.',
      );
  String get slideToOrderExtras =>
      _s('Slide to Order Extras', 'Glissez pour commander les extras');

  // Orders ----------------------------------------------------------------
  String get myOrders => _s('My Orders', 'Mes commandes');
  String get noOrders => _s(
        'No orders yet — your first refill is one tap away.',
        'Aucune commande — votre premier remplissage est à un clic.',
      );
  String get trackOrder => _s('Track order', 'Suivre la commande');
  String get cancelOrder => _s('Cancel order', 'Annuler la commande');
  String get cancelOrderTitle =>
      _s('Cancel this order?', 'Annuler cette commande ?');
  String get cancelOrderBody => _s(
        'The depot has not started the delivery. Items reserved for it go '
            'back on the shelf.',
        'Le dépôt n’a pas encore commencé la livraison. Les articles réservés '
            'retournent en stock.',
      );
  String get cancelOrderKeep => _s('Keep order', 'Garder la commande');
  String get cancelOrderConfirm => _s('Cancel order', 'Annuler');
  String get cancelOrderDone => _s('Order cancelled.', 'Commande annulée.');
  String get cancelOrderTooLate => _s(
        'The depot already started this delivery, so it can no longer be cancelled.',
        'Le dépôt a déjà commencé cette livraison : elle ne peut plus être annulée.',
      );
  String get cancelOrderFailed => _s(
        'Could not cancel the order. Check your connection and try again.',
        'Impossible d’annuler la commande. Vérifiez votre connexion et réessayez.',
      );
  String get rateOrder =>
      _s('Rate this delivery', 'Noter cette livraison');
  String get rateOrderTitle =>
      _s('How was this delivery?', 'Comment s’est passée la livraison ?');
  String get rateDepot => _s('The depot', 'Le dépôt');
  String get rateRider => _s('Your rider', 'Votre livreur');
  String get rateCommentHint =>
      _s('Anything to add? (optional)', 'Un commentaire ? (facultatif)');
  String get rateSubmit => _s('Send review', 'Envoyer l’avis');
  String get rateThanks =>
      _s('Thanks — your review is in.', 'Merci — votre avis est enregistré.');
  String get rateAlready => _s(
        'You already reviewed this delivery.',
        'Vous avez déjà noté cette livraison.',
      );
  String get rateFailed => _s(
        'Could not send the review. Check your connection and try again.',
        'Impossible d’envoyer l’avis. Vérifiez votre connexion et réessayez.',
      );
  String get recoverOrder =>
      _s('Recover an order', 'Retrouver une commande');
  String get recoverShort => _s('Recover', 'Retrouver');
  String get recoverOrderBody => _s(
        'New phone or reinstalled? Enter the order code and the number used for delivery.',
        'Nouveau téléphone ou réinstallation ? Saisissez le code de la commande et le numéro utilisé pour la livraison.',
      );
  String get orderCode => _s('Order code', 'Code de commande');
  String get orderCodeHint => 'GD-XXXXXX';
  String get recoveryPhone =>
      _s('Phone on the order', 'Numéro sur la commande');
  String get recoverAction =>
      _s('Find my order', 'Retrouver ma commande');
  String get recoveryInvalid => _s(
        'Enter the 6-character code and a 9-digit phone number.',
        'Saisissez le code à 6 caractères et un numéro à 9 chiffres.',
      );
  String get recoveryNotFound => _s(
        'No order matches that code and phone. Check both and try again.',
        'Aucune commande ne correspond à ce code et ce numéro. Vérifiez et réessayez.',
      );
  String get recoveryFailed => _s(
        'Could not recover the order — check your connection.',
        'Impossible de retrouver la commande — vérifiez votre connexion.',
      );
  String orderRecovered(String code) =>
      _s('Order $code recovered', 'Commande $code retrouvée');

  // Dispatch (ops / rider) ------------------------------------------------
  String get dispatchTitle => _s('Rider Dispatch', 'Répartition livreurs');
  String get dispatchAccess => _s('Dispatch access', 'Accès répartition');
  String get dispatchPinPrompt => _s(
        'Enter the 4-digit dispatch PIN',
        'Saisissez le code de répartition à 4 chiffres',
      );
  String get dispatchPinHint => _s('4-digit PIN', 'Code à 4 chiffres');
  String get dispatchUnlock => _s('Unlock', 'Déverrouiller');
  String get dispatchCancel => _s('Cancel', 'Annuler');
  String get dispatchPinError =>
      _s('Wrong PIN — try again', 'Code incorrect — réessayez');
  String get dispatchPinLocked => _s(
        'Too many attempts — wait a few minutes',
        'Trop de tentatives — patientez quelques minutes',
      );
  String get dispatchNoOrders => _s(
        'No active orders right now.',
        'Aucune commande active pour le moment.',
      );
  String get dispatchRefresh => _s('Refresh', 'Actualiser');
  String get dispatchIncoming => _s('Incoming orders', 'Commandes entrantes');
  String dispatchAdvanceTo(String status) =>
      _s('Advance to $status', 'Passer à $status');
  String get dispatchAssignRider => _s('Assign rider', 'Assigner le livreur');
  String get dispatchSimulateGps => _s('Simulate GPS', 'Simuler le GPS');
  String get dispatchRiderPing =>
      _s('Rider position synced', 'Position du livreur synchronisée');
  String get dispatchRiderOnline => _s('Rider online', 'Livreur en ligne');
  String get dispatchRiderOffline => _s('Rider offline', 'Livreur hors ligne');
  String get dispatchRider => _s('Rider on shift', 'Livreur de service');
  String get dispatchUpdated => _s('Order updated', 'Commande mise à jour');
  String get dispatchUpdateFailed =>
      _s('Update failed — try again', 'Mise à jour impossible — réessayez');
  String get dispatchSessionExpired => _s(
        'Dispatch session expired — unlock again',
        'Session expirée — reconnectez-vous',
      );
  String get dispatchLock => _s('Lock console', 'Verrouiller');
  String get dispatchDropOff => _s('Drop-off', 'Livraison à');
  String get dispatchLive => _s('Ops live', 'Ops en direct');
  String get dispatchNoRider =>
      _s('No rider assigned yet', 'Aucun livreur assigné');
  String get dispatchRiders => _s('Riders on shift', 'Livreurs de service');
  String get dispatchChooseRider =>
      _s('Choose a rider', 'Choisir un livreur');
  String get dispatchNoRiders =>
      _s('No riders available', 'Aucun livreur disponible');
  String dispatchNoCityRiders(String city) => _s(
        'No $city riders on the roster',
        'Aucun livreur pour $city',
      );

  // Rider workspace
  String get dispatchMyDeliveries => _s('My deliveries', 'Mes livraisons');
  String get dispatchOtherOrders =>
      _s('Other live orders', 'Autres commandes en cours');
  String get dispatchNoAssigned => _s(
        'No delivery assigned to you yet.',
        'Aucune livraison ne vous est encore attribuée.',
      );
  String get dispatchConfirmPickup =>
      _s('Confirm Picked Up', 'Confirmer la récupération');
  String get dispatchStartDelivery =>
      _s('Start Delivery (En Route)', 'Démarrer la livraison (en route)');
  String get dispatchCompleteDelivery => _s(
        'Complete Delivery & Cash Collected',
        'Terminer la livraison & espèces reçues',
      );
  String get dispatchCallCustomer =>
      _s('Call Customer', 'Appeler le client');
  String get dispatchCollect => _s('Collect', 'À encaisser');
  String get dispatchAssignedToYou => _s('Assigned to you', 'Qui vous est attribuée');
  String get dispatchUsesApp => _s('App rider', 'Livreur avec l’app');
  String get dispatchPhoneOnly =>
      _s('Phone-call rider', 'Livreur par appel');
  String get dispatchNoGps => _s('No live GPS', 'Pas de GPS en direct');
  String get dispatchAssignToMe =>
      _s('Assign to me', 'M’attribuer');

  // Rider registration & workspace -----------------------------------------
  String get riderApplyTitle =>
      _s('Become a Dispatch Rider', 'Devenir livreur');
  String get riderApplyBody => _s(
        'Deliver gas in your city. Our team reviews every application before it goes live.',
        'Livrez du gaz dans votre ville. Notre équipe vérifie chaque candidature avant sa mise en service.',
      );
  String get riderGuestPrompt => _s(
        'Create an account or sign in to apply — rider applications are tied to your GazDirect login.',
        'Créez un compte ou connectez-vous pour postuler : les candidatures sont liées à votre compte GazDirect.',
      );
  String get riderSignInAction =>
      _s('Sign in to apply', 'Se connecter pour postuler');
  String get riderApplyAction => _s('Apply to ride', 'Postuler');
  String get riderStatusPending =>
      _s('Pending admin review', 'En attente de validation');
  String get riderStatusPendingBody => _s(
        'We have your application. Dispatch can reach you once an admin approves it.',
        'Nous avons reçu votre candidature. La répartition pourra vous joindre dès l’approbation.',
      );
  String get riderStatusApproved => _s('Approved', 'Approuvé');
  String get riderStatusApprovedBody => _s(
        'You are on the GazDirect roster. Open your workspace to take deliveries.',
        'Vous faites partie de l’équipe GazDirect. Ouvrez votre espace pour prendre des livraisons.',
      );
  String get riderStatusPhoneOnlyBody => _s(
        'You are on the roster. Dispatch will call you with each delivery — no app updates needed.',
        'Vous faites partie de l’équipe. La répartition vous appellera pour chaque livraison — aucune mise à jour dans l’app.',
      );
  String get riderStatusRejected => _s('Application rejected', 'Candidature refusée');
  String get riderStatusRejectedBody => _s(
        'Our team could not approve this application. Visit the GazDirect office for details.',
        'Notre équipe n’a pas pu approuver cette candidature. Passez au bureau GazDirect pour en savoir plus.',
      );
  String get riderStatusSuspended =>
      _s('Rider account suspended', 'Compte livreur suspendu');
  String get riderStatusSuspendedBody => _s(
        'Your rider access is paused. Contact the GazDirect team to restore it.',
        'Votre accès livreur est suspendu. Contactez l’équipe GazDirect pour le rétablir.',
      );
  String get riderOpenWorkspace =>
      _s('Open Rider Workspace', 'Ouvrir l’espace livreur');
  String get riderApplicationTitle =>
      _s('Rider application', 'Candidature livreur');
  String get riderApplicationIntro => _s(
        'Tell us how you ride and how dispatch can reach you. An admin checks these details before your first delivery.',
        'Indiquez votre véhicule et comment la répartition peut vous joindre. Un admin vérifie ces détails avant votre première livraison.',
      );
  String get riderFullName => _s('Full name', 'Nom complet');
  String get riderPhone => _s('Phone number', 'Numéro de téléphone');
  String get riderCity => _s('City', 'Ville');
  String get riderVehicle => _s('Vehicle', 'Véhicule');
  String get riderMotorbike => _s('Motorbike', 'Moto');
  String get riderTricycle => _s('Cargo tricycle', 'Tricycle cargo');
  String get riderPlate => _s('Plate number', 'Plaque');
  String get riderPlateHint => 'SW 451 BH';
  String get riderIdNumber =>
      _s('National ID / licence number', 'Numéro de CNI / permis');
  String get riderDeviceMode => _s('How will dispatch reach you?', 'Comment la répartition vous joint-elle ?');
  String get riderUsesAppLabel =>
      _s('Smartphone app', 'Application smartphone');
  String get riderUsesAppHint => _s(
        'You see jobs and update them in the app; customers follow you live.',
        'Vous voyez les courses et les mettez à jour dans l’app ; les clients vous suivent en direct.',
      );
  String get riderPhoneOnlyLabel =>
      _s('Phone-call only', 'Par appel seulement');
  String get riderPhoneOnlyHint => _s(
        'Dispatch calls you with each drop-off. No app updates, no live map.',
        'La répartition vous appelle pour chaque livraison. Pas de mise à jour dans l’app, pas de carte.',
      );
  String get riderSubmitApplication =>
      _s('Submit application', 'Envoyer la candidature');
  String get riderApplicationSent => _s(
        'Application sent — pending admin review',
        'Candidature envoyée — en attente de validation',
      );
  String get riderApplicationExists => _s(
        'You already have a rider application.',
        'Vous avez déjà une candidature livreur.',
      );
  String get riderApplicationInvalid => _s(
        'Fill every field with a valid phone number (9 digits).',
        'Remplissez tous les champs avec un numéro valide (9 chiffres).',
      );
  String get riderApplicationFailed => _s(
        'Could not send the application — try again',
        'Envoi impossible — réessayez',
      );
  String get riderSignInRequired => _s(
        'Sign in to apply as a rider.',
        'Connectez-vous pour postuler comme livreur.',
      );

  // Rider workspace
  String get riderWorkspaceTitle => _s('Rider Workspace', 'Espace livreur');
  String get riderWorkspaceOnline => _s('On shift', 'En service');
  String get riderWorkspaceOffline => _s('Off shift', 'Hors service');
  String get riderActiveJobs => _s('Active jobs', 'Courses actives');
  String get riderNoJobs => _s(
        'No job assigned yet. Dispatch will send your next delivery here.',
        'Aucune course attribuée. La répartition enverra votre prochaine livraison ici.',
      );
  String get riderTodayCash =>
      _s('Cash collected today', 'Espèces encaissées aujourd’hui');
  String get riderTodayDeliveries =>
      _s('Deliveries today', 'Livraisons aujourd’hui');
  String get riderCashTitle =>
      _s('Daily cash handover', 'Remise des espèces du jour');
  String get riderCashHint => _s(
        'The cash you collected from delivered cash orders. Confirm what you hand to the depot.',
        'Les espèces encaissées sur les commandes livrées. Confirmez ce que vous remettez au dépôt.',
      );
  String get riderCashDue => _s('Cash due', 'Espèces dues');
  String get riderCashHanded => _s('Handed over', 'Remis');
  String get riderCashConfirm => _s('Confirm handover', 'Confirmer la remise');
  String get riderCashDialogBody => _s(
        'Enter the amount you are handing to the depot. A day’s handover can only be confirmed once.',
        'Saisissez le montant remis au dépôt. Une remise ne peut être confirmée qu’une fois par jour.',
      );
  String get riderCashAmount =>
      _s('Amount handed over (FCFA)', 'Montant remis (FCFA)');
  String get riderCashNote => _s('Note (optional)', 'Note (facultatif)');
  String get riderCashDone => _s('Handover confirmed', 'Remise confirmée');
  String get riderCashAlready => _s(
        'Today’s handover is already confirmed.',
        'La remise du jour est déjà confirmée.',
      );
  String get riderCashInvalidAmount =>
      _s('Enter a valid amount.', 'Saisissez un montant valide.');
  String get riderCashFailed => _s(
        'Could not confirm the handover — try again',
        'Confirmation impossible — réessayez',
      );
  String get riderCashAwaiting =>
      _s('Awaiting handover', 'En attente de remise');
  String get riderCashBalanced => _s('Balanced', 'Équilibré');
  String riderCashShort(String amount) =>
      _s('Short by $amount', 'Manque $amount');
  String riderCashOver(String amount) =>
      _s('Over by $amount', 'Excédent $amount');
  String riderCashDueChanged(String then, String now) => _s(
    'Cash due was $then when you confirmed; it now reads $now.',
    'Les espèces dues étaient $then à la confirmation ; elles sont maintenant $now.',
  );
  String riderCashAdjusted(
    String then,
    String now,
    String reason,
    String? by,
  ) {
    final signer = (by ?? '').trim();
    return _s(
      'The depot corrected this handover from $then to $now · $reason'
          '${signer.isEmpty ? '' : ' · signed by $signer'}',
      'Le dépôt a corrigé cette remise de $then à $now · $reason'
          '${signer.isEmpty ? '' : ' · signé par $signer'}',
    );
  }
  String get riderCustomerLabel => _s('Customer', 'Client');
  String get riderCollectCash =>
      _s('Cash to collect', 'Espèces à encaisser');
  String get riderRefresh => _s('Refresh', 'Actualiser');
  String get riderJobsFailed => _s(
        'Could not load your jobs — check your connection',
        'Chargement des courses impossible — vérifiez votre connexion',
      );
  String get riderStepRejected => _s(
        'The order is not at that step any more — refresh and try again',
        'La commande n’en est plus là — actualisez et réessayez',
      );
  String get riderNotApprovedBody => _s(
        'Your rider access is not active yet.',
        'Votre accès livreur n’est pas encore actif.',
      );

  // Smart gas tracking ----------------------------------------------------
  String get smartGasTitle => _s('Smart gas', 'Gaz intelligent');
  String get smartGasRemainingLabel =>
      _s('remaining', 'restant');
  String get smartGasDaysLabel => _s('days left', 'jours restants');
  String get smartGasToday => _s('Today', 'Auj.');
  String smartGasHorizon(int days) => _s('+$days days', '+$days j');
  String get smartGasLowSoon => _s('Low soon', 'Bientôt vide');
  String get smartGasRunningLow => _s('Running low', 'Presque vide');
  String get smartGasRefill => _s('Refill now', 'Recharger');
  String get smartGasRecalibrate =>
      _s('Recalibrate estimate', 'Recalibrer l’estimation');
  String smartGasSummary(String size, int people) => _s(
        '$size kg · $people people',
        '$size kg · $people pers.',
      );
  String get smartGasNotSetUp =>
      _s('Not set up yet', 'Pas encore configuré');
  String get smartGasSetupTitle =>
      _s('Smart gas tracking', 'Suivi intelligent du gaz');
  String get smartGasSetupBody => _s(
        'Estimate how long your cylinder will last from your cooking habits.',
        'Estimez la durée de votre bouteille selon vos habitudes de cuisson.',
      );
  String get surveyTitle => _s('Gas usage setup', 'Réglage de consommation');
  String get surveyIntro => _s(
        'Three quick answers and GazDirect can estimate what is left in your cylinder. You can change or turn this off anytime.',
        'Trois réponses rapides et GazDirect estime ce qu’il reste dans votre bouteille. Modifiable ou désactivable à tout moment.',
      );
  String get surveyCooking =>
      _s('How often do you cook?', 'À quelle fréquence cuisinez-vous ?');
  String get surveyCookingLight => _s('Lightly', 'Peu');
  String get surveyCookingLightBody => _s(
        '1 meal a day, often eating out',
        '1 repas par jour, souvent dehors',
      );
  String get surveyCookingRegular => _s('Daily', 'Tous les jours');
  String get surveyCookingRegularBody => _s(
        '2–3 meals a day for the household',
        '2 à 3 repas par jour pour le foyer',
      );
  String get surveyCookingHeavy => _s('Heavy use', 'Forte utilisation');
  String get surveyCookingHeavyBody => _s(
        '4+ meals, boiling water, large pots',
        '4 repas et plus, eau bouillie, grandes marmites',
      );
  String get surveyCylinder => _s('Cylinder size', 'Taille de la bouteille');
  String get surveyHousehold =>
      _s('People in your household', 'Personnes dans le foyer');
  String surveyHouseholdValue(int people) => _s(
        '$people ${people == 1 ? 'person' : 'people'}',
        '$people ${people == 1 ? 'personne' : 'personnes'}',
      );
  String get surveyLastRefill =>
      _s('When did you last refill?', 'Quand avez-vous rechargé ?');
  String get surveyRefilledToday => _s('Today', 'Aujourd’hui');
  String surveyRefilledDaysAgo(int days) => _s(
        days == 1 ? '1 day ago' : '$days days ago',
        days == 1 ? 'il y a 1 jour' : 'il y a $days jours',
      );
  String surveyEstimate(int days) => _s(
        'Estimated: about $days ${days == 1 ? 'day' : 'days'} of gas left',
        'Estimation : environ $days ${days == 1 ? 'jour' : 'jours'} de gaz restant',
      );
  String get surveySave => _s('Save & Activate', 'Enregistrer et activer');
  String get surveySkip => _s('Skip', 'Passer');
  String get surveyTurnOff => _s('Stop tracking', 'Désactiver le suivi');
  String get surveySaved => _s('Gauge updated', 'Jauge mise à jour');
  String get surveyTurnedOff =>
      _s('Smart gas tracking off', 'Suivi intelligent désactivé');

  // Estimation terms ------------------------------------------------------
  String get estimateDisclaimerTitle =>
      _s('Estimate only', 'Estimation indicative');
  String get estimateDisclaimerBody => _s(
        'The gauge is a guide, not a measurement. It estimates the gas left from the cooking frequency, cylinder size, household size and last refill date you enter. It cannot measure the gas inside your cylinder, so it does not guarantee exact usage or that the gas will finish on the estimated day. Keep a spare when the gauge is low.',
        'La jauge est un repère, pas une mesure. Elle estime le gaz restant à partir de la fréquence de cuisson, de la taille de la bouteille, du nombre de personnes et de la date du dernier remplissage que vous saisissez. Elle ne peut pas mesurer le gaz contenu dans votre bouteille : elle ne garantit donc ni une consommation exacte ni que le gaz finira le jour estimé. Gardez une réserve lorsque la jauge est basse.',
      );
  String get estimateDisclaimerAck => _s(
        'I understand this is an approximate guide, not an exact measurement.',
        'Je comprends qu’il s’agit d’une indication approximative et non d’une mesure exacte.',
      );
  String get estimateDisclaimerRequired => _s(
        'Confirm the estimate notice above to save.',
        'Confirmez l’avis d’estimation ci-dessus pour enregistrer.',
      );
  String get estimateDisclaimerReview =>
      _s('How we estimate', 'Comment nous estimons');

  // Support & help ---------------------------------------------------------
  String get supportTitle => _s('Support & help', 'Aide et support');
  String get supportIntro => _s(
        'We are here for late deliveries, wrong or damaged cylinders, rider problems and refunds.',
        'Nous sommes là pour les livraisons en retard, les bouteilles erronées ou endommagées, les problèmes de livreur et les remboursements.',
      );
  String get supportWhatsapp =>
      _s('Chat on WhatsApp', 'Discuter sur WhatsApp');
  String get supportWhatsappHint => _s('Fastest reply', 'Réponse la plus rapide');
  String get supportCall => _s('Call support', 'Appeler le support');
  String get supportCallHint => _s('Speak to the team', 'Parler à l’équipe');
  String get supportHoursTitle =>
      _s('Opening hours', 'Horaires d’ouverture');
  String get supportHoursValue => _s(
        'Monday – Saturday · 8:00 – 19:00',
        'Lundi – samedi · 8h – 19h',
      );
  String get supportHoursNote => _s(
        'Sunday and public holidays: WhatsApp only, replies within 2 hours.',
        'Dimanche et jours fériés : WhatsApp uniquement, réponse sous 2 heures.',
      );
  String get supportFaqTitle => _s('Common problems', 'Problèmes fréquents');
  String get supportFaqDelayedTitle =>
      _s('My delivery is late', 'Ma livraison est en retard');
  String get supportFaqDelayedBody => _s(
        'Check the live status in Orders. If the rider is more than 30 minutes past the ETA, message us on WhatsApp with your order code — we call the depot and update you.',
        'Vérifiez le statut en direct dans Commandes. Si le livreur a plus de 30 minutes de retard sur l’heure prévue, écrivez-nous sur WhatsApp avec votre code de commande : nous appelons le dépôt et vous tenons informé.',
      );
  String get supportFaqWrongTitle =>
      _s('Wrong cylinder or item', 'Bouteille ou article erroné');
  String get supportFaqWrongBody => _s(
        'Do not open or use a wrong cylinder. Send us the order code and a photo on WhatsApp; the depot arranges a free swap and collection.',
        'N’ouvrez pas et n’utilisez pas une bouteille erronée. Envoyez-nous le code de commande et une photo sur WhatsApp ; le dépôt organise un échange et une reprise gratuits.',
      );
  String get supportFaqDamagedTitle =>
      _s('Damaged seal or leak', 'Sceau endommagé ou fuite');
  String get supportFaqDamagedBody => _s(
        'If you smell gas, close the valve, ventilate the room and keep flames away. Then call us immediately and report it in the app so the cylinder is traced.',
        'Si vous sentez le gaz, fermez le robinet, aérez la pièce et éloignez toute flamme. Appelez-nous ensuite immédiatement et signalez-le dans l’application pour tracer la bouteille.',
      );
  String get supportFaqCancelledTitle =>
      _s('Cancelled order or refund', 'Commande annulée ou remboursement');
  String get supportFaqCancelledBody => _s(
        'A cancelled cash order is never charged. If money left your wallet for a cancelled delivery, report it with the order code and we refund the same number within 3 working days.',
        'Une commande en espèces annulée n’est jamais débitée. Si de l’argent a quitté votre portefeuille pour une livraison annulée, signalez-le avec le code de commande : nous remboursons le même numéro sous 3 jours ouvrés.',
      );
  String get supportFaqRefundTitle =>
      _s('How refunds work', 'Comment fonctionnent les remboursements');
  String get supportFaqRefundBody => _s(
        'Approved refunds return to the wallet or cash number used for the order. Mobile money refunds usually land within 3 working days; cash refunds are handed over by the depot.',
        'Les remboursements approuvés sont renvoyés vers le portefeuille ou le numéro utilisé pour la commande. Les remboursements Mobile Money arrivent généralement sous 3 jours ouvrés ; les remboursements en espèces sont remis par le dépôt.',
      );
  String get supportReportsTitle => _s('My reports', 'Mes signalements');
  String get supportReportsEmpty => _s(
        'No reports yet. Open an order and tap “Report a problem” to send one.',
        'Aucun signalement. Ouvrez une commande et touchez « Signaler un problème » pour en envoyer un.',
      );
  String get supportReportsUnavailable => _s(
        'Could not load your reports — try again.',
        'Impossible de charger vos signalements — réessayez.',
      );
  String get supportReportSent => _s(
        'Report sent — support will follow up',
        'Signalement envoyé — le support vous répondra',
      );
  String get supportReportFailed => _s(
        'Could not send the report. Try again.',
        'Envoi du signalement impossible. Réessayez.',
      );
  String get supportWhatsappUnavailable => _s(
        'WhatsApp could not open on this device. Call us instead.',
        'WhatsApp n’a pas pu s’ouvrir sur cet appareil. Appelez-nous plutôt.',
      );
  String supportCallNoDialler(String number) => _s(
        'No dialler on this device. Call us on $number.',
        'Aucun composeur sur cet appareil. Appelez-nous au $number.',
      );
  String get supportCallUnavailable => _s(
        'The call could not start. Try again.',
        'L’appel n’a pas pu démarrer. Réessayez.',
      );
  String get supportLink =>
      _s('Contact support', 'Contacter le support');
  String get supportNeedHelp => _s('Need help?', 'Besoin d’aide ?');
  String get supportWhatsappMessage => _s(
        'Hello GazDirect, I need help with my order.',
        'Bonjour GazDirect, j’ai besoin d’aide pour ma commande.',
      );

  // Report a problem -------------------------------------------------------
  String get reportProblem =>
      _s('Report a problem', 'Signaler un problème');
  String get reportProblemTitle =>
      _s('Report an order issue', 'Signaler un problème de commande');
  String get reportProblemIntro => _s(
        'Tell us what went wrong. We attach the order, depot and your contact number automatically.',
        'Dites-nous ce qui s’est passé. La commande, le dépôt et votre numéro sont joints automatiquement.',
      );
  String get reportCategoryTitle =>
      _s('What happened?', 'Que s’est-il passé ?');
  String supportCategoryLabel(SupportCategory category) => switch (category) {
        SupportCategory.delayed =>
          _s('Late delivery', 'Livraison en retard'),
        SupportCategory.wrongItem =>
          _s('Wrong cylinder or item', 'Bouteille ou article erroné'),
        SupportCategory.damagedSeal =>
          _s('Damaged seal or leak', 'Sceau endommagé ou fuite'),
        SupportCategory.riderIssue =>
          _s('Rider issue', 'Problème de livreur'),
        SupportCategory.refund =>
          _s('Refund or dispute', 'Remboursement ou litige'),
        SupportCategory.other => _s('Something else', 'Autre chose'),
      };
  String get reportNotesTitle =>
      _s('Describe the problem', 'Décrivez le problème');
  String get reportNotesHint => _s(
        'What happened, and what would fix it?',
        'Que s’est-il passé et que faudrait-il pour le régler ?',
      );
  String get reportNotesRequired => _s(
        'Add a few words so the team can help.',
        'Ajoutez quelques mots pour aider l’équipe.',
      );
  String get reportCategoryRequired =>
      _s('Choose what happened.', 'Choisissez ce qui s’est passé.');
  String get reportContactTitle => _s('Contact number', 'Numéro de contact');
  String get reportContactHelper => _s(
        'We call this number about this report',
        'Nous appelons ce numéro au sujet de ce signalement',
      );
  String get reportContactInvalid => _s(
        'Enter a valid 9-digit Cameroon number.',
        'Saisissez un numéro camerounais à 9 chiffres.',
      );
  String reportAttachments(String orderCode, String depot) {
    final place = depot.trim().isEmpty
        ? _s('depot on file', 'dépôt enregistré')
        : depot.trim();
    return _s(
      'Attached: $orderCode · $place',
      'Joint : $orderCode · $place',
    );
  }
  String get reportSubmit => _s('Send report', 'Envoyer le signalement');
  String get reportSentWhatsapp =>
      _s('Prefer WhatsApp?', 'Vous préférez WhatsApp ?');
  String supportTicketStatusLabel(SupportTicketStatus status) =>
      switch (status) {
        SupportTicketStatus.open => _s('Open', 'Ouvert'),
        SupportTicketStatus.inReview => _s('In review', 'En cours'),
        SupportTicketStatus.resolved => _s('Resolved', 'Résolu'),
      };
  String get supportTicketAdminNote =>
      _s('Support reply', 'Réponse du support');

  // Navigation / profile --------------------------------------------------
  String get navHome => _s('Home', 'Accueil');
  String get navMarket => _s('Market', 'Marché');
  String get navOrders => _s('Orders', 'Commandes');
  String get navProfile => _s('Profile', 'Profil');
  String get profileTitle => _s('Profile', 'Profil');
  String get editProfile => _s('Edit profile', 'Modifier le profil');
  String get profileName => _s('Name', 'Nom');
  String get profilePhone => _s('Phone', 'Téléphone');
  String get profileNameHint => _s('Your name', 'Votre nom');
  String get profilePhoneHint => '6 XX XX XX XX';
  String get addName => _s('Add your name', 'Ajoutez votre nom');
  String get addPhone => _s('Add your phone', 'Ajoutez votre numéro');
  String get saveProfile => _s('Save', 'Enregistrer');
  String get profileInvalidPhone => _s(
        'Enter a valid 9-digit Cameroon number.',
        'Saisissez un numéro camerounais à 9 chiffres.',
      );
  String get profileSaved => _s('Profile updated', 'Profil mis à jour');
  String get profileOrders => _s('Orders placed', 'Commandes passées');
  String get profileTotal => _s('Total value', 'Valeur totale');
  String get defaultPin =>
      _s('Default delivery pin', 'Point de livraison par défaut');
  String get lifetimeRefills =>
      _s('Lifetime refills', 'Recharges au total');
  String cylinders(int count) =>
      _s('$count cylinders', '$count bouteilles');

  // Profile photo (ApyHub cutout) -------------------------------------------
  String get profilePhotoTitle => _s('Profile photo', 'Photo de profil');
  String get profilePhotoHint => _s(
        'Pick a photo and we remove the background for a clean cutout.',
        'Choisissez une photo : nous retirons l’arrière-plan pour un détourage net.',
      );
  String get changePhoto => _s('Change photo', 'Changer la photo');
  String get choosePhoto => _s('Choose photo', 'Choisir une photo');
  String get removeBackground =>
      _s('Remove background', 'Retirer l’arrière-plan');
  String get backgroundRemoved =>
      _s('Transparent PNG ready', 'PNG transparent prêt');
  String get showOriginal => _s('Show original', 'Voir l’original');
  String get showCutout => _s('Show cutout', 'Voir le détourage');
  String get backgroundRemovalFailed => _s(
        'We could not remove the background. Your photo is unchanged — try again.',
        'Impossible de retirer l’arrière-plan. Votre photo reste intacte — réessayez.',
      );
  String get photoTooLarge => _s(
        'That photo is over 10 MB. Pick a smaller one.',
        'Cette photo dépasse 10 Mo. Choisissez-en une plus légère.',
      );
  String get photoUnsupported => _s(
        'Use a JPEG, PNG or WebP photo.',
        'Utilisez une photo JPEG, PNG ou WebP.',
      );
  String get photoPickerUnavailable => _s(
        'The photo picker is not available on this device.',
        'Le sélecteur de photos n’est pas disponible sur cet appareil.',
      );
  String get done => _s('Done', 'Terminé');
}
