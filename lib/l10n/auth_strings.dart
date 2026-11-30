import '../data/auth_service.dart';
import 'gaz_strings.dart';

/// Copy for the first-launch carousel, the sign-up / log-in screen and the
/// post-auth welcome. Kept beside [GazStrings] so every screen reads the same
/// language from `GazScope.of(context).language`.
class AuthStrings {
  const AuthStrings(this.language);

  final AppLanguage language;

  bool get isFrench => language == AppLanguage.fr;

  String _s(String en, String fr) => isFrench ? fr : en;

  // Onboarding --------------------------------------------------------------
  String get skip => _s('Skip', 'Passer');
  String get next => _s('Next', 'Suivant');
  String get getStarted => _s('Get started', 'Commencer');
  String get continueToSignUp =>
      _s('Continue to sign up', 'Continuer vers l’inscription');

  String get slideSwapTitle => _s(
        'SAFE CYLINDER SWAP &\nSMART GAS TRACKING',
        'ÉCHANGE SÉCURISÉ &\nSUIVI INTELLIGENT DU GAZ',
      );
  String get slideSwapBody => _s(
        'Hand over your empty cylinder and get a sealed one, one-for-one. '
            'The Smart Gas gauge then estimates how many days are left, so you '
            'refill before the pot goes cold.',
        'Remettez votre bouteille vide et recevez une bouteille scellée, '
            'une contre une. La jauge intelligente estime ensuite les jours '
            'restants pour que vous ravitaillez avant la panne.',
      );
  String get slideShopTitle => _s(
        'SHOP EXTRAS, AUTO PARTS\n& CASH ON DELIVERY',
        'BOUTIQUE, PIÈCES AUTO\n& PAIEMENT À LA LIVRAISON',
      );
  String get slideShopBody => _s(
        'Add a regulator, a hotplate or the part your car needs to the same '
            'run. Pay the rider in cash once the box is in your hands — no card, '
            'no wallet needed.',
        'Ajoutez un détendeur, une plaque ou la pièce de votre voiture à la '
            'même course. Payez le livreur en espèces à la réception — sans '
            'carte ni portefeuille.',
      );
  String get cashOnDelivery => _s('Cash on delivery', 'Paiement à la livraison');
  String get oneToOneSwap => _s('1-to-1 swap', 'Échange 1 pour 1');

  // Sign up / log in --------------------------------------------------------
  String get signUpTab => _s('Sign up', 'Inscription');
  String get logInTab => _s('Log in', 'Connexion');

  String get signUpTitle =>
      _s('Create your account', 'Créez votre compte');
  String get signInTitle => _s('Welcome back', 'Bon retour');
  String get signUpSubtitle => _s(
        'Order gas and extras across Cameroon, and keep every delivery in one '
            'place.',
        'Commandez gaz et extras partout au Cameroun, et gardez toutes vos '
            'livraisons au même endroit.',
      );
  String get signInSubtitle => _s(
        'Log in to sync your orders, saved PIN and delivery details.',
        'Connectez-vous pour retrouver vos commandes, votre repère et vos '
            'coordonnées.',
      );

  String get nameLabel => _s('Full name', 'Nom complet');
  String get nameHint => _s('e.g. Nadege Enow', 'ex. Nadege Enow');
  String get phoneLabel => _s('Phone number', 'Numéro de téléphone');
  String get phoneHint => _s('6XX XXX XXX', '6XX XXX XXX');
  String get emailLabel => _s('Email', 'E-mail');
  String get emailHint => _s('you@example.com', 'vous@exemple.com');
  String get passwordLabel => _s('Password', 'Mot de passe');
  String get passwordHint =>
      _s('At least 6 characters', 'Au moins 6 caractères');

  String get createAccount => _s('Create account', 'Créer le compte');
  String get logIn => _s('Log in', 'Se connecter');
  String get orDivider => _s('or', 'ou');
  String get continueAsGuest =>
      _s('Continue as guest', 'Continuer en invité');
  String get guestNote => _s(
        'Order with cash on delivery straight away. You can create an account '
            'at any time.',
        'Commandez directement en espèces à la livraison. Vous pourrez créer '
            'un compte plus tard.',
      );
  String get staffHint => _s(
        'Staff? Log in with your admin email to unlock the Admin Panel.',
        'Personnel ? Connectez-vous avec votre e-mail admin pour déverrouiller '
            'le panneau.',
      );

  String get nameRequired =>
      _s('Add the name the rider should ask for.', 'Ajoutez le nom à demander.');
  String get phoneInvalid =>
      _s('Enter a 9-digit Cameroon mobile number.', 'Entrez un numéro camerounais à 9 chiffres.');
  String get emailInvalid =>
      _s('That email address looks incomplete.', 'Cette adresse e-mail semble incomplète.');
  String get passwordShort =>
      _s('Use at least 6 characters.', 'Utilisez au moins 6 caractères.');

  // Password reset ----------------------------------------------------------
  String get forgotPassword =>
      _s('Forgot password?', 'Mot de passe oublié ?');
  String get forgotPasswordTitle =>
      _s('Reset your password', 'Réinitialisez votre mot de passe');
  String get forgotPasswordBody => _s(
        'Enter the email on your account and we will send a link to choose a '
            'new password.',
        'Entrez l’e-mail de votre compte et nous vous enverrons un lien pour '
            'choisir un nouveau mot de passe.',
      );
  String get sendResetLink => _s('Send reset link', 'Envoyer le lien');
  String get resetLinkSent => _s(
        'Check your inbox for the reset link.',
        'Consultez votre boîte mail pour le lien de réinitialisation.',
      );
  String get resetTitle =>
      _s('Choose a new password', 'Choisissez un nouveau mot de passe');
  String get resetBody => _s(
        'Your reset link is valid. Pick a password you will remember.',
        'Votre lien est valide. Choisissez un mot de passe dont vous vous '
            'souviendrez.',
      );
  String get newPassword => _s('New password', 'Nouveau mot de passe');
  String get confirmPassword =>
      _s('Confirm password', 'Confirmez le mot de passe');
  String get passwordsDontMatch => _s(
        'The two passwords do not match.',
        'Les deux mots de passe ne correspondent pas.',
      );
  String get savePassword =>
      _s('Save new password', 'Enregistrer le mot de passe');
  String get passwordUpdated => _s(
        'Password updated. You are signed in.',
        'Mot de passe mis à jour. Vous êtes connecté.',
      );
  String get continueToApp => _s('Continue', 'Continuer');
  String get cancel => _s('Cancel', 'Annuler');
  String get errorGeneric => _s(
        'Something went wrong. Check your connection and try again.',
        'Une erreur est survenue. Vérifiez votre connexion et réessayez.',
      );
  String get confirmationSent => _s(
        'Confirm your email address, then log in.',
        'Confirmez votre adresse e-mail, puis connectez-vous.',
      );

  /// One sentence per failure the auth gateway can report.
  String authError(AuthFailure failure) => switch (failure) {
        AuthFailure.invalidCredentials => _s(
            'That email and password do not match an account.',
            'Cet e-mail et ce mot de passe ne correspondent à aucun compte.',
          ),
        AuthFailure.emailInUse => _s(
            'An account already uses this email. Log in instead.',
            'Un compte utilise déjà cet e-mail. Connectez-vous.',
          ),
        AuthFailure.weakPassword => _s(
            'Choose a stronger password (at least 6 characters).',
            'Choisissez un mot de passe plus solide (6 caractères minimum).',
          ),
        AuthFailure.emailNotConfirmed => _s(
            'Confirm your email address from the link we sent you.',
            'Confirmez votre adresse e-mail via le lien envoyé.',
          ),
        AuthFailure.rateLimited => _s(
            'Too many attempts. Wait a minute and try again.',
            'Trop de tentatives. Patientez une minute et réessayez.',
          ),
        AuthFailure.offline => _s(
            'We could not reach GazDirect. Check your connection.',
            'Impossible de joindre GazDirect. Vérifiez votre connexion.',
          ),
        AuthFailure.unavailable => _s(
            'Accounts are unavailable right now. Order as a guest instead.',
            'Les comptes sont indisponibles. Commandez en invité.',
          ),
        AuthFailure.unknown => _s(
            'Something went wrong. Try again in a moment.',
            'Une erreur est survenue. Réessayez dans un instant.',
          ),
      };

  // Welcome ----------------------------------------------------------------
  String welcome(String name) => name.trim().isEmpty
      ? _s('Welcome to GazDirect', 'Bienvenue sur GazDirect')
      : _s('Welcome, ${name.trim()}', 'Bienvenue, ${name.trim()}');
  String get preparingHome =>
      _s('Preparing your home…', 'Préparation de votre accueil…');
  String get adminUnlocked =>
      _s('Admin Panel unlocked', 'Panneau admin déverrouillé');
  String get guestSession => _s('Browsing as guest', 'Navigation en invité');

  // Profile ----------------------------------------------------------------
  String get signOut => _s('Log out', 'Se déconnecter');
  String get deleteAccount => _s('Delete account', 'Supprimer le compte');
  String get deleteAccountTitle =>
      _s('Delete your account?', 'Supprimer votre compte ?');
  String get deleteAccountBody => _s(
        'Your account, your order history and your reviews will be deleted '
            'for good. This cannot be undone.',
        'Votre compte, votre historique de commandes et vos avis seront '
            'définitivement supprimés. Cette action est irréversible.',
      );
  String get deleteAccountKeep =>
      _s('Keep my account', 'Garder mon compte');
  String get deleteAccountConfirm =>
      _s('Delete for good', 'Supprimer définitivement');
  String get deleteAccountDone =>
      _s('Your account has been deleted.', 'Votre compte a été supprimé.');

  /// One sentence per reason the database gives for keeping the account.
  String deleteAccountError(AccountDeletionFailure failure) =>
      switch (failure) {
        AccountDeletionFailure.activeDelivery => _s(
            'Finish or cancel your deliveries before deleting your account.',
            'Terminez ou annulez vos livraisons avant de supprimer votre compte.',
          ),
        AccountDeletionFailure.linkedAccount => _s(
            'This account runs a depot or a rider profile, or is on the admin '
                'team. Contact support to close it.',
            'Ce compte gère un dépôt ou un profil livreur, ou fait partie de '
                'l’équipe admin. Contactez le support pour le fermer.',
          ),
        AccountDeletionFailure.notSignedIn => _s(
            'Sign in again to delete your account.',
            'Reconnectez-vous pour supprimer votre compte.',
          ),
        AccountDeletionFailure.unavailable => _s(
            'Account deletion is unavailable right now. Try again in a moment.',
            'La suppression de compte est indisponible. Réessayez dans un instant.',
          ),
        AccountDeletionFailure.unknown => _s(
            'We could not delete your account. Try again in a moment.',
            'Impossible de supprimer votre compte. Réessayez dans un instant.',
          ),
      };

  String signedInAs(String email) =>
      _s('Signed in as $email', 'Connecté en tant que $email');
}
