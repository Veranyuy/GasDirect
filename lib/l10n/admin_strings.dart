import 'gaz_strings.dart';

/// Copy for the Admin Panel, in English and French.
///
/// Kept apart from [GazStrings] because none of it is ever shown to a customer:
/// the whole surface is behind the admin sign-in.
class AdminStrings {
  const AdminStrings(this.language);

  final AppLanguage language;

  bool get isFrench => language == AppLanguage.fr;

  String _s(String en, String fr) => isFrench ? fr : en;

  // Shared ------------------------------------------------------------------
  String get title => _s('Admin Panel', 'Panneau admin');
  String get signInTitle => _s('Admin sign-in', 'Connexion admin');
  String get signInSubtitle => _s(
        'Authorized staff only. Customers never see this screen.',
        'Personnel autorisé uniquement. Les clients ne voient jamais cet écran.',
      );
  String get email => _s('Email', 'E-mail');
  String get emailHint => 'you@example.com';
  String get password => _s('Password', 'Mot de passe');
  String get signIn => _s('Sign in', 'Se connecter');
  String get signOut => _s('Sign out', 'Se déconnecter');
  String get accessHint => _s(
        'Access is granted by the Super Admin. If you were just added, ask them to set up your login.',
        'L’accès est accordé par le super admin. Si vous venez d’être ajouté, demandez-lui de créer votre accès.',
      );
  String get unauthorized => 'Unauthorized / Accès refusé';
  String get unauthorizedBody => _s(
        'This account is not an active GazDirect admin. It has been signed out.',
        'Ce compte n’est pas un administrateur GazDirect actif. La session a été fermée.',
      );
  String get invalidCredentials =>
      _s('Wrong email or password.', 'E-mail ou mot de passe incorrect.');
  String get emailNotConfirmed => _s(
        'Confirm your email address, then sign in again.',
        'Confirmez votre adresse e-mail, puis reconnectez-vous.',
      );
  String get offline =>
      _s('No connection — try again.', 'Pas de connexion — réessayez.');
  String get emailRequired =>
      _s('Enter your email address.', 'Saisissez votre adresse e-mail.');
  String get passwordRequired =>
      _s('Enter your password.', 'Saisissez votre mot de passe.');
  String get retry => _s('Try again', 'Réessayer');
  String get refresh => _s('Refresh', 'Actualiser');
  String get loadFailed =>
      _s('Could not load — check your connection', 'Chargement impossible — vérifiez votre connexion');
  String get saveFailed =>
      _s('Could not save — try again', 'Enregistrement impossible — réessayez');
  String get saved => _s('Saved', 'Enregistré');
  String get sessionExpired => _s(
        'Admin session expired — sign in again.',
        'Session admin expirée — reconnectez-vous.',
      );
  String get sessionExpiredBody => _s(
        'Your access was revoked or your session ended. Nothing here is visible to customers.',
        'Votre accès a été révoqué ou votre session a pris fin. Rien ici n’est visible pour les clients.',
      );
  String get backToApp => _s('Back to app', 'Retour à l’application');

  // Tabs --------------------------------------------------------------------
  String get tabOrders => _s('Orders', 'Commandes');
  String get tabStock => _s('Stock', 'Stock');
  String get tabRiders => _s('Riders', 'Livreurs');
  String get tabZones => _s('Zones', 'Zones');
  String get tabSales => _s('Sales', 'Ventes');
  String get tabTeam => _s('Team', 'Équipe');
  String get tabDistributors => _s('Distributors', 'Distributeurs');
  String get tabAnalytics => _s('Analytics', 'Analyses');
  String get tabSupport => _s('Support', 'Support');

  String get ordersTitle => _s('Orders control', 'Contrôle des commandes');
  String get stockTitle => _s('Cylinders & shop', 'Bouteilles & boutique');
  String get zonesTitle => _s('Zones & fees', 'Zones & frais');
  String get salesTitle => _s('Today’s sales', 'Ventes du jour');
  String get teamTitle => _s('Team & access', 'Équipe & accès');

  // Orders ------------------------------------------------------------------
  String get allCities => _s('All', 'Toutes');
  String get statusLabel => _s('Status', 'Statut');
  String get filterActive => _s('Active', 'Actives');
  String get filterNeedsConfirm => _s('Needs confirming', 'À confirmer');
  String get filterAll => _s('All orders', 'Toutes');
  String get filterDelivered => _s('Delivered', 'Livrées');
  String get filterCancelled => _s('Cancelled', 'Annulées');
  String get needsConfirm => _s('New', 'Nouvelle');
  String get confirmOrder => _s('Confirm Order', 'Confirmer');
  String get assignRider => _s('Assign Rider', 'Assigner un livreur');
  String get advanceStatus => _s('Advance Status', 'Avancer');
  String get cancelOrder => _s('Cancel Order', 'Annuler');
  String get cancelConfirmTitle =>
      _s('Cancel this order?', 'Annuler cette commande ?');
  String get cancelConfirmBody => _s(
        'The customer loses the delivery and any extras go back to stock. This cannot be undone.',
        'Le client perd la livraison et les extras retournent en stock. Action irréversible.',
      );
  String get keepOrder => _s('Keep order', 'Conserver');
  String get simulateGps => _s('Simulate GPS', 'Simuler le GPS');
  String get noOrders => _s(
        'No orders match these filters.', 'Aucune commande pour ces filtres.');
  String get noRiderAssigned =>
      _s('No rider assigned yet', 'Aucun livreur assigné');
  String get assignRiderFirst =>
      _s('Assign a rider first', 'Assignez d’abord un livreur');
  String get chooseRider => _s('Choose a rider', 'Choisir un livreur');
  String get noRiders => _s('No riders yet', 'Aucun livreur');
  String noCityRiders(String city) =>
      _s('No $city riders yet', 'Aucun livreur pour $city');
  String get orderUpdated => _s('Order updated', 'Commande mise à jour');
  String get updateFailed =>
      _s('Update failed — try again', 'Mise à jour impossible — réessayez');
  String get riderMoved =>
      _s('Rider position synced', 'Position du livreur synchronisée');
  String get customerPhone => _s('Customer phone', 'Téléphone client');
  String get landmark => _s('Landmark', 'Repère');
  String get extras => _s('Extras', 'Extras');
  String get total => _s('Total', 'Total');
  String get city => _s('City', 'Ville');

  // Stock -------------------------------------------------------------------
  String get cylindersSection => _s('Gas cylinders', 'Bouteilles de gaz');
  String get shopSection => _s('Shop & extras', 'Boutique & extras');
  String get price => _s('Price (FCFA)', 'Prix (FCFA)');
  String get stockQty => _s('Stock', 'Stock');
  String get available => _s('Available', 'Disponible');
  String get unavailable => _s('Hidden', 'Masqué');
  String get priceHint =>
      _s('Press Enter to save', 'Appuyez sur Entrée pour enregistrer');
  String get invalidPrice =>
      _s('Enter a price above 0', 'Saisissez un prix supérieur à 0');
  String get invalidStock =>
      _s('Enter a stock of 0 or more', 'Saisissez un stock de 0 ou plus');
  String get addShopItem => _s('Add item', 'Ajouter un article');
  String get newShopItem => _s('New shop item', 'Nouvel article');
  String get editShopItem => _s('Edit item', 'Modifier l’article');
  String get nameEnLabel => _s('Name (English)', 'Nom (anglais)');
  String get nameFrLabel => _s('Name (French)', 'Nom (français)');
  String get categoryLabel => _s('Category', 'Catégorie');
  String get itemNameRequired => _s(
        'Enter a name in both languages.',
        'Saisissez un nom dans les deux langues.',
      );
  String get productImage => _s('Product photo', 'Photo du produit');
  String get choosePhoto => _s('Choose photo', 'Choisir une photo');
  String get changePhoto => _s('Change photo', 'Changer la photo');
  String get uploadingPhoto => _s('Uploading photo…', 'Envoi de la photo…');
  String get photoSaved => _s('Photo saved', 'Photo enregistrée');
  String get photoReady => _s('Photo ready', 'Photo prête');
  String get noPhoto => _s('No photo yet', 'Aucune photo');
  String get photoFailed => _s(
        'Photo upload failed — try again',
        'Envoi de la photo impossible — réessayez',
      );
  String get photoUnsupported => _s(
        'Pick a JPG, PNG or WebP image.',
        'Choisissez une image JPG, PNG ou WebP.',
      );
  String get photoTooLarge => _s(
        'The photo must be under 5 MB.',
        'La photo doit faire moins de 5 Mo.',
      );
  String get saveItem => _s('Save item', 'Enregistrer l’article');
  String get itemSaved => _s('Item saved', 'Article enregistré');

  /// Customer-facing category names, reused in the admin dropdown.
  String shopCategoryLabel(String category) => switch (category) {
        'gas_accessory' => _s('Gas accessories', 'Accessoires gaz'),
        'accessories' => _s('Gas parts', 'Pièces gaz'),
        'kitchen' => _s('Kitchen', 'Cuisine'),
        'household' => _s('Household', 'Maison'),
        'auto_part' => _s('Car & auto parts', 'Pièces auto'),
        _ => _s('Other items', 'Autres articles'),
      };

  // Zones & fees ------------------------------------------------------------
  String get deliveryFee => _s('Delivery fee (FCFA)', 'Frais de livraison (FCFA)');
  String get zonesSection => _s('Delivery zones', 'Zones de livraison');

  // Riders & approvals ------------------------------------------------------
  String get ridersTitle => _s('Riders & approvals', 'Livreurs & validations');
  String get pendingApplications =>
      _s('Pending applications', 'Candidatures en attente');
  String get noPendingApplications =>
      _s('No pending applications', 'Aucune candidature en attente');
  String get riderRoster => _s('Rider roster', 'Liste des livreurs');
  String get riderPendingShort => _s('Pending', 'En attente');
  String get riderApprovedShort => _s('Approved', 'Approuvé');
  String get riderRejectedShort => _s('Rejected', 'Refusé');
  String get riderSuspendedShort => _s('Suspended', 'Suspendu');
  String get approve => _s('Approve', 'Approuver');
  String get reject => _s('Reject', 'Refuser');
  String get suspend => _s('Suspend', 'Suspendre');
  String get reinstate => _s('Approve / reinstate', 'Approuver / rétablir');
  String get riderVehicle => _s('Vehicle', 'Véhicule');
  String get riderMotorbike => _s('Motorbike', 'Moto');
  String get riderTricycle => _s('Cargo tricycle', 'Tricycle cargo');
  String get riderIdNumber =>
      _s('ID / licence', 'CNI / permis');
  String get addPhoneRider =>
      _s('Add phone-call rider', 'Ajouter un livreur par appel');
  String get addPhoneRiderBody => _s(
        'For a rider without a smartphone: they are called with each drop-off and their delivery shows no live GPS.',
        'Pour un livreur sans smartphone : il est appelé pour chaque livraison et sa course n’affiche pas de GPS en direct.',
      );
  String get riderApprovedToast =>
      _s('Rider approved', 'Livreur approuvé');
  String get riderRejectedToast =>
      _s('Application rejected', 'Candidature refusée');
  String get riderSuspendedToast =>
      _s('Rider suspended', 'Livreur suspendu');
  String get online => _s('Online', 'En ligne');
  String get offlineRider => _s('Offline', 'Hors ligne');
  String get addRider => _s('Add rider', 'Ajouter un livreur');
  String get editRider => _s('Edit rider', 'Modifier le livreur');
  String get riderName => _s('Full name', 'Nom complet');
  String get riderPhone => _s('Phone', 'Téléphone');
  String get riderPlate => _s('Plate number', 'Plaque');
  String get riderCity => _s('City', 'Ville');
  String get riderMode => _s('Dispatch mode', 'Mode de dispatch');
  String get riderUsesApp =>
      _s('Rider Uses App (Live Tracking)', 'Livreur avec l’app (suivi GPS)');
  String get riderUsesAppHint => _s(
        'Updates pick-up and delivery in the app; the customer sees the live map.',
        'Met à jour la récupération et la livraison dans l’app ; le client voit la carte en direct.',
      );
  String get riderPhoneOnly =>
      _s('Phone-Call Only (No Smartphone)', 'Appel seulement (pas de smartphone)');
  String get riderPhoneOnlyHint => _s(
        'Admin calls this rider with the drop-off details; no live GPS.',
        'L’admin appelle ce livreur avec les détails ; pas de GPS en direct.',
      );
  String get riderUsesAppShort => _s('Live tracking', 'Suivi GPS');
  String get riderPhoneOnlyShort => _s('Phone dispatch', 'Par appel');
  String get riderPhoneLabel => _s('Rider phone', 'Téléphone du livreur');
  String get noGpsTracking => _s('No GPS tracking', 'Sans suivi GPS');
  String get dispatchWithoutGps =>
      _s('Dispatch without GPS', 'Envoyer sans GPS');
  String get callRider => _s('Call rider', 'Appeler le livreur');
  String get phoneDispatchStarted => _s(
        'Order sent — call the rider with the drop-off details',
        'Commande envoyée — appelez le livreur avec les détails de livraison',
      );
  String get save => _s('Save', 'Enregistrer');
  String get riderSaved => _s('Rider saved', 'Livreur enregistré');
  String get riderRequired => _s(
        'A name, phone and plate are required.', 'Nom, téléphone et plaque requis.');

  // Sales -------------------------------------------------------------------
  String get todaysOrders => _s('Today’s orders', 'Commandes du jour');
  String get deliveredDeliveries =>
      _s('Confirmed deliveries', 'Livraisons confirmées');
  String get revenue => _s('Revenue', 'Recettes');
  String get splitTitle => _s('Orders by city', 'Commandes par ville');
  String get splitHint => _s(
        'Orders that weren’t cancelled, biggest revenue first.',
        'Commandes non annulées, classées par chiffre d’affaires.',
      );
  String get ordersWord => _s('orders', 'commandes');

  // Daily cash reconciliation -----------------------------------------------
  String get cashTitle =>
      _s('Daily cash reconciliation', 'Rapprochement des espèces');
  String get cashSubtitle => _s(
        'Delivered cash orders against the handover each rider confirmed.',
        'Commandes en espèces livrées face aux remises confirmées par chaque livreur.',
      );
  String get cashDue => _s('Cash due', 'Espèces dues');
  String get cashHanded => _s('Handed over', 'Remis');
  String get cashTotalDue => _s('Total due', 'Total dû');
  String get cashTotalHanded => _s('Total handed over', 'Total remis');
  String get cashVariance => _s('Variance', 'Écart');
  String get cashBalanced => _s('Balanced', 'Équilibré');
  String get cashAwaiting => _s('Awaiting handover', 'En attente de remise');
  String get cashNoRider =>
      _s('No rider assigned', 'Aucun livreur assigné');
  String cashShort(String amount) =>
      _s('Short by $amount', 'Manque $amount');
  String cashOver(String amount) =>
      _s('Over by $amount', 'Excédent $amount');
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
  String cashNoActivityOn(String day) => _s(
        'No cash activity on $day.',
        'Aucune activité en espèces le $day.',
      );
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
  String get cashUnassigned => _s('No depot', 'Sans dépôt');
  String get cashConfirmedDue => _s('Confirmed due', 'Dû confirmé');
  String get cashPendingDue => _s('Still to confirm', 'Encore à confirmer');
  String get cashTotalsEquation => _s(
        'Handed over − confirmed due = variance',
        'Remis − dû confirmé = écart',
      );
  String get cashNotHandedOver => _s(
        'Still to confirm and riderless cash have no receipt, so they are not in the variance.',
        'L’encore à confirmer et les espèces sans livreur n’ont pas de remise : ils ne sont pas dans l’écart.',
      );

  // Support queue -----------------------------------------------------------
  String get supportTitle => _s('Support queue', 'File de support');
  String get supportIntro => _s(
        'Order issues reported by customers, newest first.',
        'Problèmes de commande signalés par les clients, les plus récents d’abord.',
      );
  String get supportEmpty => _s('No tickets here.', 'Aucun ticket ici.');
  String get supportQueueFailed => _s(
        'Could not load tickets — check your connection',
        'Chargement des tickets impossible — vérifiez votre connexion',
      );
  String get supportFilterAll => _s('All', 'Tous');
  String get supportFilterOpen => _s('Open', 'Ouverts');
  String get supportFilterResolved => _s('Resolved', 'Résolus');
  String get supportOrder => _s('Order', 'Commande');
  String get supportDepot => _s('Depot', 'Dépôt');
  String get supportCustomer => _s('Customer', 'Client');
  String get supportStartReview => _s('Start review', 'Prendre en charge');
  String get supportResolve => _s('Resolve', 'Résoudre');
  String get supportReopen => _s('Reopen', 'Rouvrir');
  String get supportResolveTitle =>
      _s('Resolve this ticket', 'Résoudre ce ticket');
  String get supportResolveBody => _s(
        'Add what was done — the customer sees this reply in Support.',
        'Ajoutez ce qui a été fait — le client voit cette réponse dans Support.',
      );
  String get supportNoteHint => _s(
        'e.g. Refunded 8 500 FCFA, cylinder collected',
        'ex. 8 500 FCFA remboursés, bouteille récupérée',
      );
  String get supportUpdated => _s('Ticket updated', 'Ticket mis à jour');
  String get supportUpdateFailed =>
      _s('Could not update the ticket', 'Mise à jour du ticket impossible');
  String get supportNoDepot => _s('No depot', 'Sans dépôt');

  // Team --------------------------------------------------------------------
  String get teamSuperOnly =>
      _s('Super admin only', 'Super admin uniquement');
  String get teamSuperOnlyBody => _s(
        'Only ${'veranyuykarlayuni@gmail.com'} can see or change the admin team.',
        'Seul ${'veranyuykarlayuni@gmail.com'} peut voir ou modifier l’équipe admin.',
      );
  String get grantAdmin => _s('Grant admin access', 'Accorder l’accès admin');
  String get grantAdminBody => _s(
        'Enter the teammate’s email. They must sign in with that exact address.',
        'Saisissez l’e-mail du coéquipier. Il doit se connecter avec cette adresse exacte.',
      );
  String get grant => _s('Grant', 'Accorder');
  String get cancel => _s('Cancel', 'Annuler');
  String get noTeam => _s('No admins yet', 'Aucun admin');
  String get role => _s('Role', 'Rôle');
  String get roleSuper => _s('Super Admin', 'Super Admin');
  String get roleAdmin => _s('Admin', 'Admin');
  String get active => _s('Active', 'Actif');
  String get revoked => _s('Revoked', 'Révoqué');
  String get addedBy => _s('Added by', 'Ajouté par');
  String get you => _s('You', 'Vous');
  String get grantSuccess => _s('Admin access granted', 'Accès admin accordé');
  String get revokeSuccess => _s('Access updated', 'Accès mis à jour');
  String get removeAdmin => _s('Remove', 'Retirer');
  String get removeConfirm => _s(
        'Remove this admin?', 'Retirer cet administrateur ?');
  String get removeConfirmBody => _s(
        'They lose the Admin Panel immediately. Their login still exists.',
        'Il perd immédiatement le panneau admin. Son identifiant existe toujours.',
      );
  String get emailTaken =>
      _s('That email is already an admin.', 'Cet e-mail est déjà administrateur.');
  String get protectedAdmin => _s(
        'The Super Admin account cannot be removed or deactivated.',
        'Le compte super admin ne peut être retiré ni désactivé.',
      );
  String get notAllowed =>
      _s('Only the Super Admin can do that.', 'Seul le super admin peut faire cela.');
}
