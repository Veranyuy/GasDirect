import 'gaz_strings.dart';

/// The three legal documents the app publishes in both languages.
enum LegalDocumentKind { privacy, terms, cancellation }

/// One numbered heading with its paragraphs.
class LegalSection {
  const LegalSection({required this.heading, required this.body});

  final String heading;
  final List<String> body;
}

/// A whole policy: title, one-line summary and its sections.
class LegalDocument {
  const LegalDocument({
    required this.kind,
    required this.title,
    required this.summary,
    required this.sections,
  });

  final LegalDocumentKind kind;
  final String title;
  final String summary;
  final List<LegalSection> sections;
}

/// Legal copy in English and French.
///
/// Kept apart from [GazStrings] because the policies are long-form documents
/// rather than screen labels. The same text is published as static HTML in
/// `web/privacy.html`, `web/terms.html` and `web/cancellation.html` for the
/// store review forms.
class LegalStrings {
  const LegalStrings(this.language);

  final AppLanguage language;

  bool get isFrench => language == AppLanguage.fr;

  String _s(String en, String fr) => isFrench ? fr : en;

  // Shared -----------------------------------------------------------------
  String get legalTitle => _s('Legal', 'Informations légales');
  String get privacyPolicy =>
      _s('Privacy Policy', 'Politique de confidentialité');
  String get termsOfService =>
      _s('Terms of Service', 'Conditions d’utilisation');
  String get cancellationPolicy => _s(
        'Cancellation & Refund Policy',
        'Politique d’annulation et de remboursement',
      );

  String get lastUpdated => _s(
        'Last updated 1 December 2026',
        'Dernière mise à jour : 1er décembre 2026',
      );

  String titleFor(LegalDocumentKind kind) => switch (kind) {
        LegalDocumentKind.privacy => privacyPolicy,
        LegalDocumentKind.terms => termsOfService,
        LegalDocumentKind.cancellation => cancellationPolicy,
      };

  // Consent lines ----------------------------------------------------------
  String get consentSignUp => _s(
        'By creating an account you accept these policies.',
        'En créant un compte, vous acceptez ces politiques.',
      );
  String get consentSignIn => _s(
        'Signing in means you accept these policies.',
        'En vous connectant, vous acceptez ces politiques.',
      );
  String get consentRegistration => _s(
        'By submitting this application you accept these policies.',
        'En envoyant cette candidature, vous acceptez ces politiques.',
      );
  String get consentCheckout => _s(
        'By placing this order you accept these policies.',
        'En passant cette commande, vous acceptez ces politiques.',
      );

  // Footer -----------------------------------------------------------------
  String get footerTitle =>
      _s('Questions about this policy?', 'Une question sur cette politique ?');
  String get footerBody => _s(
        'Our team answers privacy, order and refund questions from the Support screen. Support hours are Monday to Saturday, 8:00 – 19:00.',
        'Notre équipe répond aux questions de confidentialité, de commande et de remboursement depuis l’écran Support. Le support est ouvert du lundi au samedi, de 8h à 19h.',
      );
  String get footerAction => _s('Contact support', 'Contacter le support');

  /// The policy for [kind] in this language.
  LegalDocument document(LegalDocumentKind kind) => switch (kind) {
        LegalDocumentKind.privacy => _privacy(),
        LegalDocumentKind.terms => _terms(),
        LegalDocumentKind.cancellation => _cancellation(),
      };

  // Privacy ----------------------------------------------------------------
  LegalDocument _privacy() => LegalDocument(
        kind: LegalDocumentKind.privacy,
        title: privacyPolicy,
        summary: _s(
          'What GazDirect collects, why we collect it, who it is shared with, and how to have it deleted.',
          'Ce que GazDirect collecte, pourquoi, avec qui ces données sont partagées et comment les faire supprimer.',
        ),
        sections: [
          LegalSection(
            heading: _s('Who we are', 'Qui nous sommes'),
            body: [
              _s(
                'GazDirect is a gas delivery platform for Cameroon. We connect customers with independent, verified gas distributors (depots) and independent dispatch riders. This policy covers the GazDirect app and website and applies to customers, guests who order without an account, depot staff and riders.',
                'GazDirect est une plateforme de livraison de gaz au Cameroun. Nous mettons en relation les clients avec des distributeurs de gaz indépendants et vérifiés (les dépôts) et des livreurs indépendants. Cette politique couvre l’application et le site GazDirect ; elle s’applique aux clients, aux invités qui commandent sans compte, au personnel des dépôts et aux livreurs.',
              ),
              _s(
                'We are responsible for the account, order, support and location data described here. Depot and rider business records are held on their behalf so that deliveries can be run.',
                'Nous sommes responsables du traitement des données de compte, de commande, de support et de localisation décrites ici. Les dossiers professionnels des dépôts et des livreurs sont conservés pour leur compte afin d’assurer les livraisons.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('What we collect', 'Données collectées'),
            body: [
              _s(
                'Account: your name, phone number, email address and a password (stored hashed, never readable by us). Delivery: your address, landmark, zone, drop-off coordinates and any note you add for the rider. Orders: the cylinders and extras you buy, amounts, payment method and status, delivery status, ratings and support reports.',
                'Compte : nom, numéro de téléphone, adresse e-mail et mot de passe (stocké sous forme hachée, jamais lisible par nous). Livraison : adresse, repère, zone, coordonnées du point de livraison et toute note destinée au livreur. Commandes : bouteilles et extras achetés, montants, moyen et statut de paiement, statut de livraison, notes et signalements.',
              ),
              _s(
                'If you register a depot we also collect the business name, city, neighbourhood, address, phone, registration number, brands carried and the shop-front photo. If you apply as a rider we collect your full name, phone, city, depot, vehicle type, plate number and ID or licence number.',
                'Si vous inscrivez un dépôt, nous collectons aussi la raison sociale, la ville, le quartier, l’adresse, le téléphone, le numéro d’immatriculation, les marques distribuées et la photo de la devanture. Si vous postulez comme livreur, nous collectons votre nom, téléphone, ville, dépôt, type de véhicule, plaque et numéro de CNI ou de permis.',
              ),
              _s(
                'Device: your language, city and cart stay on your phone. Our servers see the technical data needed to serve the app, such as your IP address and error logs.',
                'Appareil : la langue, la ville et le panier restent sur votre téléphone. Nos serveurs voient les données techniques nécessaires au service, comme l’adresse IP et les journaux d’erreurs.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Phone numbers', 'Numéros de téléphone'),
            body: [
              _s(
                'We use your phone number to create and secure your account, confirm orders, let the depot and the assigned rider contact you about a delivery, help you recover an order on a new phone, and answer support requests. The number on an order is shown to the depot fulfilling it and to the rider carrying it. We do not sell phone numbers or share them with advertisers.',
                'Votre numéro sert à créer et sécuriser votre compte, confirmer les commandes, permettre au dépôt et au livreur assigné de vous joindre au sujet d’une livraison, retrouver une commande sur un nouveau téléphone et répondre à vos demandes de support. Le numéro d’une commande est communiqué au dépôt qui la prépare et au livreur qui la porte. Nous ne vendons pas les numéros et ne les partageons pas avec des annonceurs.',
              ),
            ],
          ),
          LegalSection(
            heading: _s(
              'Delivery addresses and landmarks',
              'Adresses et repères de livraison',
            ),
            body: [
              _s(
                'Your address, landmark, delivery zone and pinned coordinates are used to price the delivery, route the rider, show the drop-off on the map and keep a record of where each order went. For a guest order the address is stored with the order, not with an account.',
                'Votre adresse, votre repère, votre zone et les coordonnées du repère servent à calculer les frais de livraison, guider le livreur, afficher le point de livraison sur la carte et garder la trace de chaque commande. Pour une commande d’invité, l’adresse est liée à la commande, pas à un compte.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Live GPS location', 'Localisation GPS en direct'),
            body: [
              _s(
                'Customers: your location is read only when you tap “Use present location” to place the delivery pin. We do not track customers in the background.',
                'Clients : la position n’est lue que lorsque vous touchez « Utiliser ma position » pour placer le repère. Nous ne suivons pas les clients en arrière-plan.',
              ),
              _s(
                'Riders: while a rider is on shift with the app, their position is shared with dispatch and with the customer whose order they are carrying, so the delivery can be followed live. Sharing stops when the rider goes off shift or the delivery ends. A rider can be approved for phone-call delivery instead, in which case no live position is shared.',
                'Livreurs : pendant le service, avec l’application, la position du livreur est partagée avec la répartition et avec le client dont il porte la commande, pour suivre la livraison en direct. Le partage s’arrête à la fin du service ou de la livraison. Un livreur peut être approuvé pour une livraison par appel, sans position partagée.',
              ),
              _s(
                'You can revoke the location permission in your phone settings at any time. Manual pin placement and phone-call delivery keep working without it.',
                'Vous pouvez retirer l’autorisation de localisation dans les réglages du téléphone à tout moment. Le repère manuel et la livraison par appel restent possibles sans elle.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Photos', 'Photos'),
            body: [
              _s(
                'Depots upload shop-front and item photos so we can verify the business and customers can see what they are buying. Photos you send with a support report — a damaged seal, a wrong cylinder — are used to resolve that report and trace the cylinder. We do not read your photo library; only images you choose are uploaded.',
                'Les dépôts envoient des photos de leur devanture et de leurs articles pour que nous vérifiions l’entreprise et que les clients voient ce qu’ils achètent. Les photos jointes à un signalement — sceau endommagé, bouteille erronée — servent à traiter ce signalement et à tracer la bouteille. Nous ne lisons pas votre galerie : seules les images que vous choisissez sont envoyées.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Order history', 'Historique des commandes'),
            body: [
              _s(
                'We keep your orders, items, amounts, payment and delivery status, ratings and support reports. This record is used to show your history, repeat an order, handle refunds and disputes, prevent fraud and trace a cylinder when a safety problem is reported.',
                'Nous conservons vos commandes, articles, montants, statuts de paiement et de livraison, notes et signalements. Cet historique sert à afficher vos commandes, les recommander, traiter remboursements et litiges, prévenir la fraude et tracer une bouteille en cas de problème de sécurité.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Who we share it with', 'Avec qui nous partageons'),
            body: [
              _s(
                'The depot that fulfils your order receives the items, drop-off address, landmark, contact number and amount due. The assigned rider receives the drop-off, landmark, your phone number and the cash amount to collect. Our hosting and database provider (Supabase, hosted in the European Union) stores the data for us. We may disclose data when Cameroon law requires it, or to protect someone’s safety in a gas emergency.',
                'Le dépôt qui prépare votre commande reçoit les articles, l’adresse, le repère, le numéro de contact et le montant dû. Le livreur assigné reçoit le point de livraison, le repère, votre numéro et les espèces à encaisser. Notre hébergeur et fournisseur de base de données (Supabase, hébergé dans l’Union européenne) stocke les données pour nous. Nous pouvons communiquer des données si la loi camerounaise l’exige ou pour protéger la sécurité de quelqu’un en cas d’urgence gaz.',
              ),
              _s(
                'We never sell personal data.',
                'Nous ne vendons jamais de données personnelles.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('How long we keep it', 'Durées de conservation'),
            body: [
              _s(
                'Account and delivery data is kept while your account is active. After deletion we remove your profile, saved addresses and sign-in identity; order, payment and support records that we must keep for accounting, tax, dispute resolution or cylinder safety are retained and detached from your account where the law allows. Rider location is used for the active delivery and is not kept as a continuous movement history.',
                'Les données de compte et de livraison sont conservées tant que votre compte est actif. Après suppression, nous effaçons le profil, les adresses enregistrées et l’identité de connexion ; les commandes, paiements et signalements que nous devons garder pour la comptabilité, les impôts, les litiges ou la traçabilité des bouteilles sont conservés et détachés de votre compte lorsque la loi le permet. La position d’un livreur sert à la livraison en cours et n’est pas conservée comme un historique continu de déplacements.',
              ),
            ],
          ),
          LegalSection(
            heading: _s(
              'Your rights and account deletion',
              'Vos droits et la suppression du compte',
            ),
            body: [
              _s(
                'You can ask to see, correct or delete your data. A signed-in customer can delete an account in Profile → Delete account; this removes the profile and signs the device out. To delete a guest order, or to ask for a copy of your records, contact support with the order code and the phone number used.',
                'Vous pouvez demander à consulter, corriger ou supprimer vos données. Un client connecté peut supprimer son compte dans Profil → Supprimer le compte ; cela efface le profil et déconnecte l’appareil. Pour supprimer une commande d’invité ou demander une copie de vos données, contactez le support avec le code de commande et le numéro utilisé.',
              ),
              _s(
                'We answer requests as soon as possible and no later than 30 days. Uninstalling the app does not delete your account — use the in-app deletion.',
                'Nous répondons dès que possible et au plus tard sous 30 jours. Désinstaller l’application ne supprime pas votre compte : utilisez la suppression dans l’application.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Security', 'Sécurité'),
            body: [
              _s(
                'Data travels over HTTPS. Access is restricted by database row-level security, so a customer can only read their own orders, reports and account and a depot only its own orders and stock. Passwords are hashed. We do not store card numbers: Cash on Delivery and mobile money are handled without card data.',
                'Les données circulent en HTTPS. L’accès est limité par les politiques de sécurité au niveau des lignes : un client ne lit que ses propres commandes, signalements et compte, un dépôt que ses commandes et son stock. Les mots de passe sont hachés. Nous ne stockons pas de numéros de carte : le paiement à la livraison et le Mobile Money se font sans données de carte.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Children', 'Enfants'),
            body: [
              _s(
                'GazDirect is for adults. The app is not intended for anyone under 18 and we do not knowingly collect data from children.',
                'GazDirect est destiné aux adultes. L’application n’est pas conçue pour les moins de 18 ans et nous ne collectons pas sciemment de données d’enfants.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Changes and contact', 'Modifications et contact'),
            body: [
              _s(
                'If this policy changes we update the date at the top and, for important changes, tell you in the app. Questions? Contact support from the app or at support@gazdirect.cm.',
                'Si cette politique change, nous mettons la date à jour en haut et, pour les changements importants, nous vous prévenons dans l’application. Une question ? Contactez le support dans l’application ou à support@gazdirect.cm.',
              ),
            ],
          ),
        ],
      );

  // Terms ------------------------------------------------------------------
  LegalDocument _terms() => LegalDocument(
        kind: LegalDocumentKind.terms,
        title: termsOfService,
        summary: _s(
          'How the GazDirect marketplace works, the cylinder exchange rules, prices and Cash on Delivery.',
          'Le fonctionnement de la place de marché GazDirect, les règles d’échange des bouteilles, les prix et le paiement à la livraison.',
        ),
        sections: [
          LegalSection(
            heading: _s('What GazDirect is', 'Ce qu’est GazDirect'),
            body: [
              _s(
                'GazDirect is a technology platform that connects customers in Cameroon with verified independent gas distributors (depots) and independent dispatch riders. Depots own their stock, set their prices and fill or exchange cylinders. Riders collect from the depot and deliver to you.',
                'GazDirect est une plateforme technologique qui met en relation les clients au Cameroun avec des distributeurs de gaz indépendants et vérifiés (les dépôts) et des livreurs indépendants. Les dépôts possèdent leur stock, fixent leurs prix et remplissent ou échangent les bouteilles. Les livreurs récupèrent au dépôt et livrent chez vous.',
              ),
              _s(
                'GazDirect does not sell gas, does not own cylinders and is not the seller in your order. The sale is between you and the depot, and the delivery is carried out by the rider. Our role is to take the order, show the price, route the delivery, let you follow it and step in when something goes wrong.',
                'GazDirect ne vend pas de gaz, ne possède pas de bouteilles et n’est pas le vendeur de votre commande. La vente se fait entre vous et le dépôt, et la livraison est effectuée par le livreur. Notre rôle est de prendre la commande, afficher le prix, organiser la livraison, vous permettre de la suivre et intervenir en cas de problème.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Verification, not operation', 'Vérification, pas exploitation'),
            body: [
              _s(
                'Before a depot goes live we review its application, including its business details, registration number and shop-front photo. Before a rider is dispatched we review their identity, plate and vehicle. This verification means the business and the person were checked at onboarding; it does not make GazDirect the operator of the depot or the employer of the rider.',
                'Avant la mise en service d’un dépôt, nous examinons sa candidature : coordonnées, numéro d’immatriculation et photo de la devanture. Avant d’envoyer un livreur, nous vérifions son identité, sa plaque et son véhicule. Cette vérification signifie que l’entreprise et la personne ont été contrôlées à l’inscription ; elle ne fait pas de GazDirect l’exploitant du dépôt ni l’employeur du livreur.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Your account', 'Votre compte'),
            body: [
              _s(
                'Give accurate details, keep the phone on your order reachable, keep your password private and use one account per person. You are responsible for orders placed from your signed-in device. Guest orders are tied to the phone number and the order code — keep the code to track or recover the order.',
                'Donnez des informations exactes, gardez joignable le téléphone indiqué sur vos commandes, gardez votre mot de passe privé et utilisez un compte par personne. Vous êtes responsable des commandes passées depuis votre appareil connecté. Les commandes d’invité sont liées au numéro et au code de commande : gardez le code pour suivre ou retrouver la commande.',
              ),
              _s(
                'We may suspend an account used for fraud, abuse, unsafe behaviour or repeated false reports.',
                'Nous pouvons suspendre un compte utilisé pour la fraude, l’abus, un comportement dangereux ou des signalements mensongers répétés.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Placing an order', 'Passer une commande'),
            body: [
              _s(
                'The app shows the cylinder or extras, the depot price, the delivery fee for your zone and the total in FCFA before you order. Stock belongs to the depot, so an item can sell out between adding it to your cart and sliding to order. An order is confirmed when the depot accepts it.',
                'L’application affiche la bouteille ou les extras, le prix du dépôt, les frais de livraison de votre zone et le total en FCFA avant la commande. Le stock appartient au dépôt : un article peut être épuisé entre son ajout au panier et la commande. La commande est confirmée quand le dépôt l’accepte.',
              ),
              _s(
                'Estimated arrivals are estimates, not guarantees, and depend on traffic, weather and rider availability. You must give a reachable phone number and an address with a landmark the rider can find.',
                'Les délais estimés sont des estimations, pas des garanties, et dépendent de la circulation, de la météo et de la disponibilité des livreurs. Vous devez fournir un numéro joignable et une adresse avec un repère que le livreur peut trouver.',
              ),
            ],
          ),
          LegalSection(
            heading: _s(
              'Cylinder safety and exchange rules',
              'Sécurité et règles d’échange des bouteilles',
            ),
            body: [
              _s(
                'Deliveries are a 1-to-1 exchange: the rider takes an empty cylinder of the same brand and size and gives you a sealed full one. Have your empty cylinder ready at the door. Check the seal, the brand, the size and the cylinder body before the rider leaves. Do not accept a cylinder with a broken or tampered seal, a leaking valve, deep rust or dents, or one that hisses or smells of gas.',
                'La livraison est un échange 1 contre 1 : le livreur reprend une bouteille vide de la même marque et du même format et vous remet une bouteille pleine scellée. Ayez votre bouteille vide prête à la porte. Vérifiez le sceau, la marque, le format et l’état de la bouteille avant le départ du livreur. N’acceptez pas une bouteille dont le sceau est cassé ou trafiqué, dont le robinet fuit, profondément rouillée ou cabossée, ni une bouteille qui siffle ou sent le gaz.',
              ),
              _s(
                'Never refill or repair a damaged cylinder yourself, never store a cylinder on its side or near a flame or heat source, and keep cylinders in a ventilated space. If you smell gas: close the valve, open the windows, do not switch anything on or off, keep flames away and call support immediately. The safety instructions printed on the cylinder and the brand’s own rules apply in addition to these terms.',
                'Ne remplissez ni ne réparez jamais vous-même une bouteille endommagée, ne la stockez pas couchée, près d’une flamme ou d’une source de chaleur, et gardez-la dans un endroit ventilé. Si vous sentez le gaz : fermez le robinet, ouvrez les fenêtres, n’allumez et n’éteignez rien, éloignez toute flamme et appelez immédiatement le support. Les consignes de sécurité imprimées sur la bouteille et les règles de la marque s’appliquent en plus des présentes conditions.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Prices and payment', 'Prix et paiement'),
            body: [
              _s(
                'Prices are set by the depot and shown in FCFA; the delivery fee is set by zone and shown at checkout. Prices and stock can change before you order. Cash on Delivery: you pay the rider at your door in FCFA, ideally with the exact amount, and the rider collects the cash on behalf of the depot. Mobile money is offered when it is enabled in your area and you approve the prompt on your phone.',
                'Les prix sont fixés par le dépôt et affichés en FCFA ; les frais de livraison dépendent de la zone et sont affichés au récapitulatif. Les prix et le stock peuvent changer avant votre commande. Paiement à la livraison : vous payez le livreur à votre porte en FCFA, si possible avec l’appoint, et le livreur encaisse pour le compte du dépôt. Le Mobile Money est proposé lorsqu’il est activé dans votre zone et que vous validez la demande sur votre téléphone.',
              ),
              _s(
                'We never ask for your PIN or a card number in the app.',
                'Nous ne demandons jamais votre code PIN ni un numéro de carte dans l’application.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Delivery and handover', 'Livraison et remise'),
            body: [
              _s(
                'The rider delivers to the pin and landmark you set and calls the number on the order on arrival. If you cannot be reached, or the address cannot be found after a reasonable wait, the delivery may return to the depot and the order may be closed as undelivered. For a cash order nothing is charged; any amount already paid is handled under the Cancellation & Refund Policy. Confirm receipt only once the cylinder is handed over.',
                'Le livreur livre au repère et à l’adresse que vous avez indiqués et appelle le numéro de la commande à son arrivée. Si vous êtes injoignable, ou si l’adresse est introuvable après une attente raisonnable, la livraison peut retourner au dépôt et la commande être clôturée comme non livrée. Pour une commande en espèces, rien n’est facturé ; tout montant déjà payé est traité selon la Politique d’annulation et de remboursement. Ne confirmez la réception qu’une fois la bouteille remise.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Ratings and reports', 'Notes et signalements'),
            body: [
              _s(
                'Rate the depot and the rider honestly after a delivery. Report a wrong or damaged cylinder through Support within 24 hours of delivery, with a photo where possible, so the depot can trace it. Abusive, false or defamatory reviews and reports may be removed.',
                'Notez honnêtement le dépôt et le livreur après une livraison. Signalez une bouteille erronée ou endommagée via le support dans les 24 heures suivant la livraison, avec une photo si possible, pour que le dépôt puisse la tracer. Les avis et signalements abusifs, mensongers ou diffamatoires peuvent être retirés.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Acceptable use', 'Usage acceptable'),
            body: [
              _s(
                'Do not place fake or prank orders, harass depot staff or riders, misuse a tracking link, scrape or attack the service, or use the app to break the law. The app, its content and the GazDirect name belong to GazDirect and may not be copied for a competing service.',
                'Ne passez pas de fausses commandes, ne harcelez pas le personnel des dépôts ni les livreurs, ne détournez pas un lien de suivi, n’aspirez pas et n’attaquez pas le service, et n’utilisez pas l’application pour enfreindre la loi. L’application, son contenu et le nom GazDirect appartiennent à GazDirect et ne peuvent pas être copiés pour un service concurrent.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Liability', 'Responsabilité'),
            body: [
              _s(
                'The depot is responsible for the gas, the cylinder and its condition; the rider is responsible for the delivery. GazDirect is responsible for running the platform with reasonable care and for the support it promises. GazDirect is not liable for a depot’s stock, a rider’s conduct or delays outside its control, but nothing in these terms removes rights you have under Cameroonian law, including gas safety rules.',
                'Le dépôt est responsable du gaz, de la bouteille et de son état ; le livreur est responsable de la livraison. GazDirect est responsable du fonctionnement de la plateforme avec un soin raisonnable et du support promis. GazDirect n’est pas responsable du stock d’un dépôt, du comportement d’un livreur ni des retards hors de son contrôle, mais rien dans ces conditions ne supprime les droits que vous confère la loi camerounaise, notamment en matière de sécurité du gaz.',
              ),
            ],
          ),
          LegalSection(
            heading: _s(
              'Changes, suspension and law',
              'Modifications, suspension et droit applicable',
            ),
            body: [
              _s(
                'We may update these terms; the date at the top shows the current version, and important changes are announced in the app. We may pause or end access for a serious breach. These terms are governed by the laws of Cameroon. Raise a disagreement with Support first — most problems are resolved there.',
                'Nous pouvons mettre à jour ces conditions ; la date en haut indique la version en vigueur et les changements importants sont annoncés dans l’application. Nous pouvons suspendre ou fermer un accès en cas de manquement grave. Ces conditions sont régies par le droit camerounais. Exposez d’abord le désaccord au support : la plupart des problèmes s’y règlent.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Contact', 'Contact'),
            body: [
              _s(
                'Use the Support screen in the app, or write to support@gazdirect.cm. Support hours are Monday to Saturday, 8:00 – 19:00.',
                'Utilisez l’écran Support dans l’application ou écrivez à support@gazdirect.cm. Le support est ouvert du lundi au samedi, de 8h à 19h.',
              ),
            ],
          ),
        ],
      );

  // Cancellation -----------------------------------------------------------
  LegalDocument _cancellation() => LegalDocument(
        kind: LegalDocumentKind.cancellation,
        title: cancellationPolicy,
        summary: _s(
          'Free cancellation before dispatch, what happens once the rider is on the way, and how damaged or wrong cylinders are resolved.',
          'L’annulation gratuite avant expédition, ce qui se passe une fois le livreur en route et comment sont réglées les bouteilles endommagées ou erronées.',
        ),
        sections: [
          LegalSection(
            heading: _s('In short', 'En bref'),
            body: [
              _s(
                'Before the depot starts the delivery you can cancel free from the app. Once the rider is on the way, cancellation depends on the depot. A wrong, damaged or leaking cylinder is swapped or refunded — never used. Money already paid goes back to the wallet or number that paid.',
                'Avant que le dépôt ne lance la livraison, vous pouvez annuler gratuitement depuis l’application. Une fois le livreur en route, l’annulation dépend du dépôt. Une bouteille erronée, endommagée ou qui fuit est échangée ou remboursée — jamais utilisée. Tout montant déjà payé revient au portefeuille ou au numéro qui a payé.',
              ),
            ],
          ),
          LegalSection(
            heading: _s(
              'Cancel free before dispatch',
              'Annulation gratuite avant expédition',
            ),
            body: [
              _s(
                'Open Orders, choose the order and tap Cancel order while it is Pending or Confirmed and the rider has not picked it up. Nothing is charged, reserved items go back on the depot’s shelf and a cash order is never billed. If a mobile money payment was already taken, the refund is started automatically.',
                'Ouvrez Commandes, choisissez la commande et touchez Annuler la commande tant qu’elle est En attente ou Confirmée et que le livreur ne l’a pas récupérée. Rien n’est facturé, les articles réservés retournent en stock et une commande en espèces n’est jamais débitée. Si un paiement Mobile Money a déjà été pris, le remboursement est lancé automatiquement.',
              ),
            ],
          ),
          LegalSection(
            heading: _s(
              'After the rider has picked up',
              'Après la récupération par le livreur',
            ),
            body: [
              _s(
                'Once the status is Picked up, En route or Arrived, the app no longer offers cancellation. Call support; the depot decides whether the delivery can still be stopped. If the rider has already travelled, the depot may keep the delivery fee. Refusing a correct, sealed cylinder at the door does not refund the delivery fee.',
                'Dès que le statut est Bouteille récupérée, En route ou Arrivé, l’application ne propose plus l’annulation. Appelez le support ; le dépôt décide si la livraison peut encore être arrêtée. Si le livreur s’est déjà déplacé, le dépôt peut conserver les frais de livraison. Refuser à la porte une bouteille correcte et scellée ne rembourse pas les frais de livraison.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Wrong cylinder or item', 'Bouteille ou article erroné'),
            body: [
              _s(
                'Do not open or connect a cylinder you did not order. Report it from the order with “Report a problem”, choose Wrong cylinder or item, add a photo and keep the cylinder as delivered. The depot arranges a free swap and collects the wrong item; you pay no second delivery fee.',
                'N’ouvrez pas et ne branchez pas une bouteille que vous n’avez pas commandée. Signalez-le depuis la commande avec « Signaler un problème », choisissez Bouteille ou article erroné, ajoutez une photo et gardez la bouteille telle que livrée. Le dépôt organise un échange gratuit et reprend l’article erroné ; vous ne payez pas de deuxième livraison.',
              ),
            ],
          ),
          LegalSection(
            heading: _s(
              'Damaged seal, leak or safety problem',
              'Sceau endommagé, fuite ou problème de sécurité',
            ),
            body: [
              _s(
                'Do not use the cylinder. If you smell gas, close the valve, ventilate the room, keep flames and switches away and call support immediately. Report it in the app so the cylinder can be traced. A leaking or damaged cylinder is replaced free of charge, and any amount paid is refunded or applied to the replacement, as you prefer.',
                'N’utilisez pas la bouteille. Si vous sentez le gaz, fermez le robinet, aérez la pièce, éloignez flammes et interrupteurs, puis appelez immédiatement le support. Signalez-le dans l’application pour que la bouteille soit tracée. Une bouteille qui fuit ou endommagée est remplacée gratuitement, et tout montant payé est remboursé ou déduit du remplacement, selon votre choix.',
              ),
            ],
          ),
          LegalSection(
            heading: _s(
              'Missing extras or short delivery',
              'Extras manquants ou livraison incomplète',
            ),
            body: [
              _s(
                'Report a missing or incorrect extra within 24 hours. The depot delivers the missing item or refunds its price.',
                'Signalez un extra manquant ou erroné dans les 24 heures. Le dépôt livre l’article manquant ou rembourse son prix.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Refunds: method and timing', 'Remboursements : moyen et délai'),
            body: [
              _s(
                'Refunds return to the wallet or mobile money number that paid the order — we cannot send a refund to a different person. Mobile money refunds usually arrive within 3 working days; cash refunds are handed over by the depot or credited to your next order with your agreement. Keep the order code ready: it is how we find the payment.',
                'Les remboursements reviennent au portefeuille ou au numéro Mobile Money qui a payé la commande — nous ne pouvons pas rembourser une autre personne. Les remboursements Mobile Money arrivent généralement sous 3 jours ouvrés ; les remboursements en espèces sont remis par le dépôt ou déduits de votre prochaine commande avec votre accord. Gardez le code de commande : c’est ainsi que nous retrouvons le paiement.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Orders we cancel', 'Commandes annulées par nous'),
            body: [
              _s(
                'A depot or GazDirect may cancel when there is no stock, no rider available, or the address turns out to be outside a priced zone. Nothing is charged, and anything already paid is refunded in full.',
                'Un dépôt ou GazDirect peut annuler en cas de rupture de stock, d’absence de livreur ou d’adresse hors zone tarifée. Rien n’est facturé et tout montant déjà payé est remboursé intégralement.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('How to ask', 'Comment demander'),
            body: [
              _s(
                'Use the Support screen: WhatsApp, phone, or “Report a problem” on the order. Include the order code. Support is open Monday to Saturday, 8:00 – 19:00, and WhatsApp replies on Sundays and public holidays within 2 hours. If a refund is not settled within 3 working days, write to support@gazdirect.cm.',
                'Utilisez l’écran Support : WhatsApp, téléphone ou « Signaler un problème » sur la commande. Indiquez le code de commande. Le support est ouvert du lundi au samedi, de 8h à 19h, et WhatsApp répond le dimanche et les jours fériés sous 2 heures. Si un remboursement n’est pas réglé sous 3 jours ouvrés, écrivez à support@gazdirect.cm.',
              ),
            ],
          ),
          LegalSection(
            heading: _s('Abuse', 'Abus'),
            body: [
              _s(
                'Repeated false damage or non-delivery claims, or returning a different cylinder than the one delivered, may lead to the account being suspended while the depot’s claim is reviewed.',
                'Des déclarations répétées et mensongères de dommage ou de non-livraison, ou le retour d’une bouteille différente de celle livrée, peuvent entraîner la suspension du compte pendant l’examen de la réclamation du dépôt.',
              ),
            ],
          ),
        ],
      );
}
