import 'gaz_strings.dart';

/// Copy for the multi-distributor marketplace: the city selector, the depot
/// storefront, the distributor application and portal, and the platform
/// console sections. English and French, like [GazStrings].
class MarketStrings {
  const MarketStrings(this.language);

  final AppLanguage language;

  bool get isFrench => language == AppLanguage.fr;

  String _s(String en, String fr) => isFrench ? fr : en;

  // City selector ----------------------------------------------------------
  String get cityLabel => _s('Your city', 'Votre ville');
  String get chooseCity => _s('Where are you ordering?', 'Où commandez-vous ?');
  String get chooseCityBody => _s(
    'GazDirect connects you with verified gas distributors in your city.',
    'GazDirect vous met en relation avec des distributeurs de gaz vérifiés de votre ville.',
  );

  /// City names are proper nouns and read the same in both languages, so the
  /// stored value — including a town the owner typed themselves — is the label.
  String cityName(String city) => city;

  // Marketplace ------------------------------------------------------------
  String verifiedIn(String city) =>
      _s('Verified distributors in $city', 'Distributeurs vérifiés à $city');
  String get marketplaceIntro => _s(
    'Every depot below is verified by GazDirect. Choose one to see its refills, extras and delivery fees.',
    'Chaque dépôt ci-dessous est vérifié par GazDirect. Choisissez-en un pour voir ses recharges, extras et frais de livraison.',
  );
  String get openNow => _s('Open', 'Ouvert');
  String get closedNow => _s('Closed', 'Fermé');
  String get verifiedBadge => _s('Verified', 'Vérifié');
  String startingFee(int fee) =>
      _s('Delivery from $fee FCFA', 'Livraison dès $fee FCFA');
  String get availableForDelivery =>
      _s('Available for delivery', 'Livraison disponible');
  String get unavailableNow => _s('Unavailable', 'Indisponible');
  String refillFrom(int price) =>
      _s('Refill from $price FCFA', 'Recharge dès $price FCFA');
  String deliveryFeeLabel(int fee) =>
      _s('Delivery $fee FCFA', 'Livraison $fee FCFA');

  /// A distance a customer reads at a glance: one decimal under 10 km, whole
  /// kilometres beyond it.
  String distanceLabel(double km) =>
      km < 10 ? '${km.toStringAsFixed(1)} km' : '${km.round()} km';
  String get nearestFirst => _s('Nearest first', 'Les plus proches d’abord');
  String ratingLabel(double rating) => rating.toStringAsFixed(1);
  String get viewDepot => _s('View depot', 'Voir le dépôt');
  String get chooseDepot => _s('Order from this depot', 'Commander ici');
  String get currentDepot => _s('Currently browsing', 'Dépôt sélectionné');
  String noDepotsIn(String city) => _s(
    'No active distributor in $city yet — know a gas depot here? Invite them to register!',
    'Aucun distributeur actif à $city pour le moment — un dépôt de gaz près de chez vous ? Invitez-le à s’inscrire !',
  );
  String get searchCity => _s('Search a city', 'Rechercher une ville');
  String useCustomCity(String city) => _s('Use “$city”', 'Utiliser « $city »');
  String get noDepotCatalogue => _s(
    'This depot has not published its catalogue yet.',
    'Ce dépôt n’a pas encore publié son catalogue.',
  );

  // Market tab --------------------------------------------------------------
  String get marketTitle => _s('Market', 'Marché');
  String get allDepots => _s('All depots', 'Tous les dépôts');
  String get marketIntro => _s(
    'Every verified depot, nearest first. Order from the one that suits you.',
    'Tous les dépôts vérifiés, les plus proches d’abord. Commandez où vous voulez.',
  );
  String get searchDepots => _s(
    'Search depot, city or brand',
    'Rechercher un dépôt, une ville ou une marque',
  );
  String get allBrands => _s('All brands', 'Toutes les marques');

  /// An approved depot that has not published a refill price yet still shows
  /// in the market, so customers know it is coming.
  String get settingUpStock => _s('Setting up stock', 'Stock en préparation');
  String get noSearchResults => _s(
    'No depot matches that search yet.',
    'Aucun dépôt ne correspond à cette recherche.',
  );

  /// The platform itself has no approved depot: unlike [noDepotHereYet] there
  /// are no near ones to list below, so the copy must not promise any.
  String get noDepotsAtAll => _s(
    'No depot has joined GazDirect yet — check back soon.',
    'Aucun dépôt n’a encore rejoint GazDirect — revenez bientôt.',
  );
  String get marketUnavailable => _s(
    'The depot list could not be loaded. Check your connection and try again.',
    'La liste des dépôts n’a pas pu être chargée. Vérifiez votre connexion et réessayez.',
  );
  String get retry => _s('Try again', 'Réessayer');

  // Home featured adverts ---------------------------------------------------
  String get featuredTitle =>
      _s('Featured distributors', 'Distributeurs sponsorisés');
  String get featuredBadge => _s('Featured', 'Sponsorisé');
  String get featuredPartner => _s('Featured partner', 'Partenaire sponsorisé');
  String get browseAllDepots =>
      _s('Browse all depots in Market', 'Voir tous les dépôts dans le Marché');
  String get nearestAvailableDepot =>
      _s('Nearest available depot', 'Dépôt disponible le plus proche');
  String awayIn(String distance, String city) =>
      _s('$distance away in $city', 'à $distance de vous, à $city');
  String nearestAvailableLine(String distance, String city) => _s(
    'Nearest available depot • $distance away in $city',
    'Dépôt le plus proche • à $distance de vous, à $city',
  );
  String noDepotHereYet(String city) => _s(
    'No depot in $city yet — these are the closest available.',
    'Aucun dépôt à $city pour le moment — voici les plus proches.',
  );
  String get trackYourDelivery =>
      _s('Track your delivery', 'Suivez votre livraison');

  // Cart / depot switching -------------------------------------------------
  String get oneDepotTitle =>
      _s('One depot per order', 'Un dépôt par commande');
  String switchCartBody(String from, String to) => _s(
    'Your cart has extras from $from. Clear it to order from $to?',
    'Votre panier contient des extras de $from. Le vider pour commander chez $to ?',
  );
  String get keepCart => _s('Keep my cart', 'Garder mon panier');
  String get switchAndClear => _s('Clear and switch', 'Vider et changer');

  // Depot storefront -------------------------------------------------------
  String get depotRefills => _s('Cylinder refills', 'Recharges de bouteilles');
  String get depotExtras => _s('Shop & extras', 'Boutique & extras');
  String get chooseNeighborhood => _s('Your neighbourhood', 'Votre quartier');
  String get chooseNeighborhoodBody => _s(
    'Delivery fees are set by this depot.',
    'Les frais de livraison sont fixés par ce dépôt.',
  );
  String get noZonesYet => _s(
    'This depot has not published delivery zones yet.',
    'Ce dépôt n’a pas encore publié ses zones de livraison.',
  );
  String get depotClosedNotice => _s(
    'This depot is closed right now. You can browse, but it will not accept the order.',
    'Ce dépôt est fermé. Vous pouvez parcourir, mais il n’acceptera pas la commande.',
  );
  String get brands => _s('Brands', 'Marques');
  String get depotAddressLabel => _s('Depot', 'Dépôt');
  String get orderRefill => _s('Order', 'Commander');

  // Distributor application ------------------------------------------------
  String get distributorApplyTitle =>
      _s('Become a Gas Distributor', 'Devenir distributeur de gaz');
  String get distributorApplyCta =>
      _s('Register as a Gas Distributor', 'Devenir distributeur');
  String get distributorApplyBody => _s(
    'Sell gas from your own depot. Add your stock, prices, delivery zones and riders; GazDirect sends you customers and takes a small commission per delivery.',
    'Vendez du gaz depuis votre dépôt. Ajoutez votre stock, vos prix, vos zones et vos livreurs ; GazDirect vous envoie des clients et prélève une petite commission par livraison.',
  );
  String get businessName =>
      _s('Business / depot name', 'Nom commercial / dépôt');
  String get businessPhone => _s('Business phone', 'Téléphone du dépôt');
  String get depotNeighborhood => _s('Neighbourhood', 'Quartier');
  String get depotLandmark =>
      _s('Neighbourhood & landmark', 'Quartier et repère');
  String get registrationNumber => _s(
    'Business registration / tax ID (optional)',
    'Numéro d’immatriculation / NIU (facultatif)',
  );
  String get pinLocation =>
      _s('Use current location', 'Utiliser ma position actuelle');
  String get pinningLocation => _s('Locating…', 'Localisation…');
  String get pinLocationHint => _s(
    'Pin the depot’s exact spot so nearby customers find you first.',
    'Épinglez l’emplacement exact du dépôt pour être trouvé en priorité par les clients proches.',
  );
  String get repinLocationHint => _s(
    'Moved or wrongly pinned? Save the depot’s exact spot again.',
    'Dépôt déplacé ou mal épinglé ? Enregistrez à nouveau son emplacement exact.',
  );
  String get locationPinnedLabel => _s('Location pinned', 'Position épinglée');
  String get locationPinnedNote => _s(
    'You can still edit the city, neighbourhood and landmark.',
    'Vous pouvez toujours modifier la ville, le quartier et le repère.',
  );
  String get locationPinFailed => _s(
    'Could not read your location — check GPS, or type the address.',
    'Position indisponible — vérifiez le GPS ou saisissez l’adresse.',
  );
  String get brandsCarried => _s('Brands carried', 'Marques distribuées');
  String get brandsHint =>
      _s('Tradex, Total, SCTM, Bocom…', 'Tradex, Total, SCTM, Bocom…');
  String get submitApplication => _s('Send application', 'Envoyer la demande');
  String get applicationSent => _s(
    'Application sent — pending super-admin approval',
    'Demande envoyée — en attente de validation',
  );
  String get applicationExists => _s(
    'This account already runs a distributor.',
    'Ce compte gère déjà un distributeur.',
  );
  String get applicationInvalid => _s(
    'Fill every field with a valid business phone (9 digits).',
    'Remplissez tous les champs avec un téléphone valide (9 chiffres).',
  );
  String get applicationFailed => _s(
    'Could not send the application — try again',
    'Envoi impossible — réessayez',
  );
  String get distributorSignInRequired => _s(
    'Sign in to register a distributor.',
    'Connectez-vous pour enregistrer un distributeur.',
  );
  String get distributorStatusTitle =>
      _s('Gas distributor', 'Distributeur de gaz');
  String get statusPending =>
      _s('Pending super-admin approval', 'En attente de validation');
  String get statusPendingBody => _s(
    'The platform owner reviews every depot before it goes live.',
    'Le propriétaire de la plateforme vérifie chaque dépôt avant sa mise en ligne.',
  );
  String get statusApproved =>
      _s('Approved — open your portal', 'Approuvé — ouvrez votre espace');
  String get statusApprovedBody => _s(
    'Your depot is live. Publish prices, zones and riders to start receiving orders.',
    'Votre dépôt est en ligne. Publiez prix, zones et livreurs pour recevoir des commandes.',
  );
  String get statusRejected => _s('Application rejected', 'Demande refusée');
  String get statusRejectedBody => _s(
    'The platform owner could not verify this depot. Contact support to appeal.',
    'Le propriétaire n’a pas pu vérifier ce dépôt. Contactez le support pour faire appel.',
  );
  String get statusSuspended => _s('Depot suspended', 'Dépôt suspendu');
  String get statusSuspendedBody => _s(
    'This depot is paused. Its orders and catalogue are hidden from customers.',
    'Ce dépôt est suspendu. Ses commandes et son catalogue sont masqués aux clients.',
  );
  String get openPortal => _s('Open distributor portal', 'Ouvrir l’espace');

  // Distributor onboarding wizard -------------------------------------------
  String stepOf(int step, int total) =>
      _s('Step $step of $total', 'Étape $step sur $total');
  String get stepProfileTitle =>
      _s('Depot profile & location', 'Profil & emplacement du dépôt');
  String get stepCylindersTitle =>
      _s('Gas cylinders & refill prices', 'Bouteilles & prix de recharge');
  String get stepShopTitle =>
      _s('Gas equipment & accessories', 'Équipement & accessoires gaz');
  String get stepZonesTitle =>
      _s('Delivery zones & fees', 'Zones & frais de livraison');
  String get stepProfileBody => _s(
    'Who you are, where customers find you, and the exact spot they measure their distance from.',
    'Qui vous êtes, où les clients vous trouvent, et le point exact à partir duquel ils mesurent leur distance.',
  );
  String get stepCylindersBody => _s(
    'Tick every cylinder you sell and enter its refill price: this is what customers see in the Market.',
    'Cochez chaque bouteille vendue et saisissez son prix de recharge : c’est ce que les clients voient dans le Marché.',
  );
  String get stepShopBody => _s(
    'Optional: add the regulators, hoses, burners and other gas parts you sell with the cylinders.',
    'Facultatif : ajoutez les détendeurs, tuyaux, brûleurs et autres pièces gaz vendus avec les bouteilles.',
  );
  String get stepZonesBody => _s(
    'Add the neighbourhoods you deliver to and the fee you charge. At least one zone is required.',
    'Ajoutez les quartiers desservis et les frais appliqués. Au moins une zone est requise.',
  );
  String cylindersHelp(String select, String price) => _s(
    'Tap $select, then its $price below.',
    'Touchez $select, puis son $price ci-dessous.',
  );
  String get newCylinderPrice => _s(
    'New cylinder + gas (FCFA, optional)',
    'Bouteille neuve + gaz (FCFA, facultatif)',
  );
  String get atLeastOneCylinder => _s(
    'Tick at least one cylinder and enter its refill price.',
    'Cochez au moins une bouteille et saisissez son prix de recharge.',
  );
  String get atLeastOneZone => _s(
    'Add at least one delivery zone and its fee.',
    'Ajoutez au moins une zone de livraison et ses frais.',
  );
  String get zonePrefill =>
      _s('Use my neighbourhood', 'Utiliser mon quartier');
  String get addZone => _s('Add another zone', 'Ajouter une zone');
  String get removeZone => _s('Remove', 'Retirer');
  String get continueLabel => _s('Continue', 'Continuer');
  String get backLabel => _s('Back', 'Retour');
  String get stepOptional => _s('Optional', 'Facultatif');
  String get equipmentRegulator =>
      _s('Regulator / valve head', 'Détendeur / tête de valve');
  String get equipmentHose => _s('Gas hose pipe', 'Tuyau de gaz');
  String get equipmentBurner =>
      _s('Burner / stove head', 'Brûleur / tête de réchaud');
  String get equipmentClamps => _s('Hose clamps', 'Colliers de serrage');
  String get equipmentSeals => _s('Seals / washers', 'Joints / rondelles');
  String get equipmentLeakSpray =>
      _s('Leak test spray', 'Spray détecteur de fuite');
  String get setupInvalid => _s(
    'Check the highlighted step and try again.',
    'Vérifiez l’étape indiquée et réessayez.',
  );
  String newCylinderLine(int price) => _s(
    'new cylinder + gas: $price FCFA',
    'bouteille neuve + gaz : $price FCFA',
  );
  String get noSubmittedCylinders =>
      _s('No cylinder submitted.', 'Aucune bouteille soumise.');
  String get noSubmittedZones =>
      _s('No delivery zone submitted.', 'Aucune zone de livraison soumise.');

  // Distributor portal -----------------------------------------------------
  String get portalTitle => _s('Distributor Portal', 'Espace distributeur');
  String get tabPortalOrders => _s('Orders & Dispatch', 'Commandes');
  String get tabPortalCatalogue => _s('Gas & Shop', 'Gaz & boutique');
  String get tabPortalZones => _s('Zones & Fees', 'Zones & frais');
  String get tabPortalRiders => _s('Riders & Earnings', 'Livreurs & gains');
  String get depotWithdrawn => _s('Depot withdrawn', 'Dépôt retiré');
  String get portalNotApproved => _s(
    'This depot is not approved, so the portal is read-only.',
    'Ce dépôt n’est pas approuvé : l’espace est en lecture seule.',
  );
  String get incomingOrders => _s('Incoming orders', 'Commandes entrantes');
  String get liveOrders => _s('Live orders', 'Commandes en cours');
  String get pastOrders => _s('Past orders', 'Commandes passées');
  String get noPortalOrders => _s(
    'No order yet. Customers in your city will appear here.',
    'Aucune commande. Les clients de votre ville apparaîtront ici.',
  );
  String get assignRider => _s('Assign rider', 'Assigner un livreur');
  String get noRidersToAssign => _s(
    'Add a rider first, in Riders & Earnings.',
    'Ajoutez d’abord un livreur dans Livreurs & gains.',
  );
  String get assigned => _s('Assigned', 'Assigné');
  String get noRiderAssigned =>
      _s('No rider assigned', 'Aucun livreur assigné');
  String get extrasOnlyLabel => _s('Extras only', 'Extras uniquement');
  String get advanceOrder => _s('Advance', 'Avancer');
  String get completeOrder =>
      _s('Delivered — cash collected', 'Livrée — espèces reçues');
  String get orderAdvanced => _s('Order updated', 'Commande mise à jour');
  String get orderFailed =>
      _s('Update failed — try again', 'Mise à jour impossible — réessayez');
  String get assignmentFailed =>
      _s('Could not assign — try again', 'Assignation impossible — réessayez');
  String get customerPhone => _s('Customer', 'Client');

  String get addProduct => _s('Add a cylinder', 'Ajouter une bouteille');
  String get editProduct => _s('Edit cylinder', 'Modifier la bouteille');
  String get brandLabel => _s('Brand', 'Marque');
  String get sizeLabel => _s('Size (kg)', 'Taille (kg)');
  String get refillPrice =>
      _s('Refill price (FCFA)', 'Prix de recharge (FCFA)');
  String get available => _s('Available', 'Disponible');
  String get hidden => _s('Hidden', 'Masqué');
  String get save => _s('Save', 'Enregistrer');
  String get cancel => _s('Cancel', 'Annuler');
  String get saved => _s('Saved', 'Enregistré');
  String get saveFailed =>
      _s('Could not save — try again', 'Enregistrement impossible — réessayez');
  String get invalidValue =>
      _s('Check the values and try again', 'Vérifiez les valeurs et réessayez');
  String get noProducts => _s(
    'No cylinder published yet. Add your first price.',
    'Aucune bouteille publiée. Ajoutez votre premier prix.',
  );
  String get addShopItem => _s('Add a shop item', 'Ajouter un article');
  String get editShopItem => _s('Edit shop item', 'Modifier l’article');
  String get itemNameEn => _s('Name (English)', 'Nom (anglais)');
  String get itemNameFr => _s('Name (French)', 'Nom (français)');
  String get itemPrice => _s('Price (FCFA)', 'Prix (FCFA)');
  String get itemStock => _s('Stock', 'Stock');
  String get photoUrl => _s('Photo', 'Photo');
  String get choosePhoto => _s('Choose photo', 'Choisir une photo');
  String get takePhoto => _s('Take a photo', 'Prendre une photo');
  String get chooseFromGallery =>
      _s('Choose from gallery', 'Choisir dans la galerie');
  String get uploadingPhoto => _s('Uploading…', 'Envoi…');
  String get productPhoto => _s('Product photo', 'Photo du produit');
  String get tapToUploadPhoto =>
      _s('Tap to upload tool/part photo', 'Touchez pour ajouter une photo');
  String get photoHint =>
      _s('JPG, PNG or WebP · up to 5 MB', 'JPG, PNG ou WebP · 5 Mo max');
  String get changePhoto => _s('Replace photo', 'Remplacer la photo');
  String get removePhoto => _s('Remove', 'Retirer');
  String get productPhotos => _s('Product photos', 'Photos du produit');
  String get addPhoto => _s('Add a photo', 'Ajouter une photo');
  String get mainPhoto => _s('Main photo', 'Photo principale');
  String get makeMainPhoto => _s(
    'Tap to use as the main photo',
    'Touchez pour définir la photo principale',
  );
  String get photoLimitReached =>
      _s('Up to 8 photos per item.', '8 photos maximum par article.');
  String get photoUnsupported => _s(
    'Choose a JPG, PNG or WebP image.',
    'Choisissez une image JPG, PNG ou WebP.',
  );
  String get photoTooLarge => _s(
    'That photo is over 5 MB. Choose a smaller one.',
    'Cette photo dépasse 5 Mo. Choisissez-en une plus légère.',
  );
  String get photoUploadFailed => _s(
    'Photo upload failed. Check your connection and try again.',
    'Envoi de la photo impossible. Vérifiez votre connexion et réessayez.',
  );
  String get noShopItems => _s(
    'No shop item yet. Add accessories or household extras.',
    'Aucun article. Ajoutez des accessoires ou extras.',
  );
  String get noImage => _s('No photo', 'Sans photo');
  String get addShopItemShort => _s('Add', 'Ajouter');
  String shopCategory(String category) => switch (category) {
    'gas_accessory' => _s('Gas accessories', 'Accessoires gaz'),
    'kitchen' => _s('Kitchen', 'Cuisine'),
    'household' => _s('Household', 'Maison'),
    'auto_part' => _s('Car & auto parts', 'Pièces auto'),
    'general' => _s('Other items', 'Autres articles'),
    _ => _s('Gas parts', 'Pièces gaz'),
  };

  String get zoneName => _s('Neighbourhood', 'Quartier');
  String get deliveryFee =>
      _s('Delivery fee (FCFA)', 'Frais de livraison (FCFA)');
  String get delete => _s('Delete', 'Supprimer');
  String deleteZoneBody(String zone) => _s(
    'Remove $zone from your delivery zones?',
    'Retirer $zone de vos zones de livraison ?',
  );
  String get noZones => _s(
    'No delivery zone yet. Add the neighbourhoods you serve.',
    'Aucune zone. Ajoutez les quartiers que vous desservez.',
  );
  String get zoneSaved => _s('Zone saved', 'Zone enregistrée');

  String get approve => _s('Approve', 'Approuver');
  String get reject => _s('Reject', 'Refuser');
  String get suspend => _s('Suspend', 'Suspendre');
  String get reinstate => _s('Reinstate', 'Rétablir');
  String get pendingRiders =>
      _s('Applications to your depot', 'Candidatures pour votre dépôt');
  String get noPendingRiders =>
      _s('No pending rider application.', 'Aucune candidature en attente.');
  String get depotRiders => _s('Your riders', 'Vos livreurs');
  String get noDepotRiders => _s(
    'No rider yet. Add a phone-call rider or wait for an application.',
    'Aucun livreur. Ajoutez un livreur par appel ou attendez une candidature.',
  );
  String get addPhoneRider =>
      _s('Add phone-call rider', 'Ajouter un livreur par appel');
  String get riderName => _s('Full name', 'Nom complet');
  String get riderPhone => _s('Phone', 'Téléphone');
  String get riderPlate => _s('Plate number', 'Plaque');
  String get riderUsesApp => _s('Smartphone app', 'Application smartphone');
  String get riderPhoneOnly => _s('Phone-call only', 'Par appel seulement');
  String get riderSaved => _s('Rider saved', 'Livreur enregistré');
  String get todayCod => _s('Cash collected today', 'Espèces aujourd’hui');
  String get weekCod => _s('Cash collected this week', 'Espèces cette semaine');
  String get todayOrders => _s('Orders today', 'Commandes aujourd’hui');
  String get weekOrders => _s('Orders this week', 'Commandes cette semaine');
  String get commissionOwed =>
      _s('Platform commission owed', 'Commission due à la plateforme');
  String get commissionWeek =>
      _s('Commission this week', 'Commission cette semaine');
  String get pendingOrdersCount =>
      _s('Orders in progress', 'Commandes en cours');

  // Incoming order answer ---------------------------------------------------
  String get awaitingYourAnswer =>
      _s('Waiting for your answer', 'En attente de votre réponse');
  String get acceptOrder => _s('Accept order', 'Accepter');
  String get declineOrder => _s('Decline', 'Refuser');
  String get orderAccepted => _s('Order accepted', 'Commande acceptée');
  String get orderDeclined => _s(
    'Order declined — the customer is told why',
    'Commande refusée — le client voit le motif',
  );
  String get acceptFailed =>
      _s('Could not accept — try again', 'Acceptation impossible — réessayez');
  String get declineFailed =>
      _s('Could not decline — try again', 'Refus impossible — réessayez');
  String get declineReasonTitle =>
      _s('Why decline this order?', 'Pourquoi refuser cette commande ?');
  String get declineReasonHelp => _s(
    'The customer reads this reason and is pointed to another depot.',
    'Le client voit ce motif et est orienté vers un autre dépôt.',
  );
  String get declineOutOfStock => _s(
    'Out of this cylinder brand/size',
    'Marque ou format de bouteille épuisé',
  );
  String get declineClosingSoon =>
      _s('Depot closing soon', 'Dépôt bientôt fermé');
  String get declineNoRider =>
      _s('No rider available', 'Aucun livreur disponible');
  String get declineOther => _s('Other reason', 'Autre motif');
  String get declineNoteLabel =>
      _s('Note for the customer', 'Note pour le client');
  String get declineNoteHint => _s(
    'e.g. only 6 kg bottles left in this brand',
    'ex. il ne reste que des bouteilles de 6 kg dans cette marque',
  );
  String get declineNoteRequired => _s(
    'Add a short note so the customer knows what happened.',
    'Ajoutez une courte note pour expliquer le refus au client.',
  );
  String get declineSubmit => _s('Decline order', 'Refuser la commande');
  String get cancelShort => _s('Cancel', 'Annuler');

  // Daily cash reconciliation -----------------------------------------------
  String get cashReconciliation =>
      _s('Daily cash reconciliation', 'Rapprochement des espèces');
  String get cashDue => _s('Cash due', 'Espèces dues');
  String get cashHanded => _s('Handed over', 'Remis');
  String get cashBalanced => _s('Balanced', 'Équilibré');
  String get cashAwaiting => _s('Awaiting handover', 'En attente de remise');
  String get cashNoRider => _s('No rider assigned', 'Aucun livreur assigné');
  String cashShort(String amount) => _s('Short by $amount', 'Manque $amount');
  String cashOver(String amount) => _s('Over by $amount', 'Excédent $amount');
  String cashDueChanged(String then, String now) => _s(
    'Due recalculated: was $then, now $now',
    'Dû recalculé : $then, maintenant $now',
  );
  String get cashAdjust => _s('Correct amount', 'Corriger le montant');
  String get cashAdjustTitle =>
      _s('Correct this handover', 'Corriger cette remise');
  String get cashAdjustHelp => _s(
    'The rider’s receipt is kept. The correction is recorded with your reason.',
    'La remise du livreur est conservée. La correction est enregistrée avec votre motif.',
  );
  String get cashAdjustAmount =>
      _s('Corrected amount (FCFA)', 'Montant corrigé (FCFA)');
  String get cashAdjustReason => _s('Reason', 'Motif');
  String get cashAdjustInvalid => _s(
    'Enter a different amount and a reason of at least 4 characters.',
    'Saisissez un montant différent et un motif d’au moins 4 caractères.',
  );
  String get cashAdjusted => _s('Handover corrected', 'Remise corrigée');
  String get cashCorrections => _s('Corrections', 'Corrections');
  String cashAdjustmentLine(String delta, String reason, String? by) {
    final signer = (by ?? '').trim();
    return _s(
      '$delta · $reason${signer.isEmpty ? '' : ' · signed by $signer'}',
      '$delta · $reason${signer.isEmpty ? '' : ' · signé par $signer'}',
    );
  }

  String get cashAdjustFailed => _s(
    'Could not correct the handover',
    'Correction de la remise impossible',
  );
  String noCashOn(String day) =>
      _s('No cash activity on $day.', 'Aucune activité en espèces le $day.');
  String cashOpenDays(int count) =>
      _s('Open days · $count', 'Jours ouverts · $count');
  String get cashOpenDaysTitle =>
      _s('Earlier days still open', 'Jours antérieurs non soldés');
  String get cashOpenDaysHelp => _s(
    'Cash delivered on these days has not been confirmed by its rider yet.',
    'L’espèces livrée ces jours-là n’a pas encore été confirmée par son livreur.',
  );
  String cashOpenDayLine(String amount, int riders) =>
      _s('$amount · $riders riders', '$amount · $riders livreurs');
  String get closeDepot => _s('Close depot', 'Fermer le dépôt');
  String get openDepot => _s('Open depot', 'Ouvrir le dépôt');
  String get depotIsOpen => _s('Accepting orders', 'Accepte les commandes');
  String get depotIsClosed =>
      _s('Closed to new orders', 'Fermé aux nouvelles commandes');
  String get depotToggled => _s('Depot updated', 'Dépôt mis à jour');
  String get depotToggleFailed =>
      _s('Could not update the depot', 'Mise à jour du dépôt impossible');
  String get editProfile => _s('Edit depot details', 'Modifier le dépôt');
  String get profileSaved =>
      _s('Depot details updated', 'Détails du dépôt mis à jour');
  String get profileRestricted => _s(
    'Approval status and commission are set by GazDirect.',
    'Le statut d’approbation et la commission sont fixés par GazDirect.',
  );
  String get depotPhoto => _s('Depot photo', 'Photo du dépôt');
  String get depotPhotoHelp => _s(
    'A clear photo of the shop front helps customers find you.',
    'Une photo nette de la devanture aide les clients à vous trouver.',
  );
  String get addDepotPhoto => _s('Add photo', 'Ajouter une photo');
  String get changeDepotPhoto => _s('Change photo', 'Changer la photo');
  String get removeDepotPhoto => _s('Remove', 'Retirer');
  String get depotPhotoFailed => _s(
    'The depot photo could not be saved.',
    'La photo du dépôt n’a pas pu être enregistrée.',
  );

  // Platform console -------------------------------------------------------
  String get tabDistributors => _s('Distributors', 'Distributeurs');
  String get tabAnalytics => _s('Analytics', 'Analyses');
  String get distributorsTitle =>
      _s('Distributor approvals', 'Validation des distributeurs');
  String get analyticsTitle =>
      _s('Platform analytics', 'Analyses de la plateforme');
  String get allCities => _s('All Cities', 'Toutes les villes');
  String get viewDetails => _s('View details', 'Voir les détails');
  String get distributorDetails =>
      _s('Distributor details', 'Détails du distributeur');
  String get ownerAccount => _s('Owner account', 'Compte propriétaire');
  String get ownerEmail => _s('Owner email', 'E-mail du propriétaire');
  String get userId => _s('User ID', 'ID utilisateur');
  String get pinnedLocation =>
      _s('Pinned GPS location', 'Position GPS épinglée');
  String get notPinned => _s('Not pinned', 'Non épinglée');
  String get notProvided => _s('Not provided', 'Non fourni');
  String get openInMaps => _s('Open in maps', 'Ouvrir dans la carte');
  String get callOwner => _s('Call', 'Appeler');
  String get whatsappShort => 'WhatsApp';
  String get cylindersLabel => _s('Cylinders', 'Bouteilles');
  String get zonesLabel => _s('Delivery zones', 'Zones de livraison');
  String get featuredOnHome =>
      _s('Featured on Home page', 'Sponsorisé sur l’accueil');
  String get featuredHelp => _s(
    'Paying distributors appear first on Home, with a Featured badge.',
    'Les distributeurs sponsors apparaissent en premier sur l’accueil, avec un badge Sponsorisé.',
  );
  String get featuredUpdated =>
      _s('Featured status updated', 'Statut sponsorisé mis à jour');
  String get close => _s('Close', 'Fermer');
  String get noDistributors =>
      _s('No distributor application yet.', 'Aucune demande de distributeur.');
  String get commissionRate => _s('Commission rate', 'Taux de commission');
  String commissionPercent(double rate) => '${(rate * 100).round()}%';
  String get commissionInvalid => _s(
    'Enter a rate between 0 and 50%.',
    'Saisissez un taux entre 0 et 50 %.',
  );
  String get approvalUpdated =>
      _s('Approval updated', 'Validation mise à jour');
  String get commissionUpdated =>
      _s('Commission updated', 'Commission mise à jour');
  String get updateFailed =>
      _s('Update failed — try again', 'Échec — réessayez');
  String get gmv => _s('Gross merchandise value', 'Volume d’affaires');
  String get commissionEarned =>
      _s('Platform commission', 'Commission plateforme');
  String get ordersTotal => _s('Orders', 'Commandes');
  String get perCity => _s('By city', 'Par ville');
  String get perDistributor => _s('By distributor', 'Par distributeur');
  String get platformTotal => _s('Platform total', 'Total plateforme');
  String get noAnalytics =>
      _s('No trading data yet.', 'Aucune donnée de vente pour le moment.');
  String get cityFilter => _s('City', 'Ville');
  String get approveAction => _s('Approve', 'Approuver');
  String get registrationLabel => _s(
    'Registration / tax ID (optional)',
    'Immatriculation / NIU (facultatif)',
  );
  String get brandsLabel => _s('Brands', 'Marques');
  String get depotLabel => _s('Depot', 'Dépôt');
  String get notSet => '—';
}
