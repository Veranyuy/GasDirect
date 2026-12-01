import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/auth_service.dart';
import '../data/background_removal_service.dart';
import '../l10n/auth_strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/payment_phone.dart';
import '../widgets/distributor_status_card.dart';
import '../widgets/legal_links.dart';
import '../widgets/profile_photo_sheet.dart';
import '../widgets/rider_status_card.dart';
import 'admin_sign_in_screen.dart';
import 'auth_screen.dart';
import 'support_screen.dart';
import 'usage_survey_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.backgrounds, this.picker});

  /// Cutout service; tests inject a fake, production calls the Edge Function.
  final BackgroundRemovalService? backgrounds;

  /// Photo source; tests inject a fake gallery.
  final PhotoPicker? picker;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  /// Session-only. The photo is sent to the cutout function and kept in memory,
  /// never written to Supabase storage, and clears when the app restarts.
  Uint8List? _photo;

  bool _riderChecked = false;

  /// True while the deletion RPC runs, so the row cannot be tapped twice.
  bool _deletingAccount = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_riderChecked) return;
    _riderChecked = true;
    // Reads the rider application once the tree is built, so the card shows the
    // stored verdict instead of flashing the form.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) GazScope.of(context).loadRiderProfile();
    });
  }

  Future<void> _edit(BuildContext context) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => const _EditProfileDialog(),
    );
    if (saved == true && context.mounted) {
      final t = GazScope.of(context).t;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(t.profileSaved)));
    }
  }

  Future<void> _changePhoto() async {
    final photo = await showProfilePhotoSheet(
      context,
      service: widget.backgrounds,
      picker: widget.picker,
    );
    if (photo != null && mounted) setState(() => _photo = photo);
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;
    final name = state.customerName;
    final phone = state.paymentPhone;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 22),
        children: [
          Text(t.profileTitle, style: AppText.screenTitle),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
              boxShadow: softShadow,
            ),
            child: Row(
              children: [
                Tooltip(
                  message: t.changePhoto,
                  child: GestureDetector(
                    key: const ValueKey('profile-photo'),
                    onTap: _changePhoto,
                    behavior: HitTestBehavior.opaque,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 54,
                          height: 54,
                          clipBehavior: Clip.antiAlias,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: AppColors.flameSoft,
                            shape: BoxShape.circle,
                          ),
                          child: _avatar(name),
                        ),
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: AppColors.ink,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.white,
                                width: 2,
                              ),
                            ),
                            child: const Icon(
                              Icons.photo_camera_outlined,
                              size: 11,
                              color: AppColors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? t.addName : name,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: name.isEmpty
                              ? AppColors.inkMuted
                              : AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        phone.isEmpty
                            ? t.addPhone
                            : '+237 ${PaymentPhone.pretty(phone)}',
                        style: AppText.label,
                      ),
                      if (state.isSignedIn) ...[
                        const SizedBox(height: 2),
                        Text(
                          AuthStrings(state.language)
                              .signedInAs(state.accountEmail!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.label.copyWith(fontSize: 10.5),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  key: const ValueKey('edit-profile'),
                  onPressed: () => _edit(context),
                  tooltip: t.editProfile,
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 19,
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.defaultPin, style: AppText.label),
                const SizedBox(height: 4),
                Text(
                  state.landmark.isEmpty ? t.noDeliveryZone : state.landmark,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                if (state.zoneName.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${state.zoneName} · ${state.coordinatesLabel}',
                    style: AppText.label,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Opt-in entry for the smart gas gauge; the survey can be edited or
          // switched off from here at any time.
          Material(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              key: const ValueKey('profile-smart-gas'),
              borderRadius: BorderRadius.circular(18),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const UsageSurveyScreen(),
                ),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: AppColors.ink,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.speed_rounded,
                        size: 18,
                        color: AppColors.flame,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.smartGasSetupTitle,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          Text(
                            state.usageSurvey == null
                                ? t.smartGasNotSetUp
                                : t.smartGasSummary(
                                    _kgLabel(state.usageSurvey!.sizeKg),
                                    state.usageSurvey!.householdSize,
                                  ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.label.copyWith(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.inkFaint,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          // One place for WhatsApp, the support line and order-problem FAQs.
          Material(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              key: const ValueKey('profile-support'),
              borderRadius: BorderRadius.circular(18),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SupportScreen(),
                ),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: AppColors.flameSoft,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.support_agent_rounded,
                        size: 19,
                        color: AppColors.flame,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.supportLink,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          Text(
                            t.supportHoursValue,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.label.copyWith(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.inkFaint,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Privacy, terms and the refund policy, all one tap away.
          const LegalLinksCard(keyPrefix: 'profile-legal'),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.profileOrders, style: AppText.label),
                      const SizedBox(height: 4),
                      Text(
                        '${state.ordersCount}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 34, color: AppColors.line),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.profileTotal, style: AppText.label),
                      const SizedBox(height: 4),
                      Text(
                        fcfa(state.ordersTotalFcfa),
                        style: AppText.price.copyWith(fontSize: 16),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Rider programme: sign-in prompt for guests, the application for
          // signed-in customers, then the stored verdict and the workspace.
          const SizedBox(height: 14),
          const RiderStatusCard(),
          // Distributor programme: signed-in customers can register a depot and
          // open its portal once the platform approves it.
          const SizedBox(height: 14),
          const DistributorStatusCard(),
          // Admin-only. A customer never has an identity, so this subtree -
          // and the word "Admin" - is absent from their profile entirely.
          if (state.isAdmin) ...[
            const SizedBox(height: 14),
            Material(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                key: const ValueKey('admin-panel-entry'),
                borderRadius: BorderRadius.circular(18),
                onTap: () => openAdminPanel(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          color: AppColors.ink,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.shield_outlined,
                          size: 18,
                          color: AppColors.white,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Admin Panel',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            Text(
                              state.adminIdentity?.email ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.label.copyWith(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.inkFaint,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton.icon(
              key: const ValueKey('profile-sign-out'),
              onPressed: _signOut,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.ink,
                backgroundColor: AppColors.white,
                side: const BorderSide(color: AppColors.line),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: Text(
                AuthStrings(state.language).signOut,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          // A guest has no account to close, so the row only exists once the
          // customer signed in.
          if (state.isSignedIn) ...[
            const SizedBox(height: 6),
            TextButton(
              key: const ValueKey('profile-delete-account'),
              onPressed: _deletingAccount ? null : _deleteAccount,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFB42318),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(AuthStrings(state.language).deleteAccount),
            ),
          ],
        ],
      ),
    );
  }

  /// Clears the session and returns to the sign-up / log-in door.
  Future<void> _signOut() async {
    final state = GazScope.of(context);
    await state.signOut();
    if (!mounted) return;
    await _openAuthScreen();
  }

  /// Returns to the sign-up / log-in door and drops the rest of the stack.
  Future<void> _openAuthScreen() => Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const AuthScreen()),
        (route) => false,
      );

  /// Removes the account after a deliberate confirmation, then returns to the
  /// sign-up / log-in door. A refusal keeps the session and explains itself.
  Future<void> _deleteAccount() async {
    final state = GazScope.of(context);
    final copy = AuthStrings(state.language);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const ValueKey('delete-account-dialog'),
        backgroundColor: AppColors.white,
        title: Text(copy.deleteAccountTitle, style: AppText.cardTitle),
        content: Text(
          copy.deleteAccountBody,
          style: AppText.label.copyWith(height: 1.4),
        ),
        actions: [
          TextButton(
            key: const ValueKey('delete-account-keep'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(copy.deleteAccountKeep),
          ),
          FilledButton(
            key: const ValueKey('delete-account-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB42318),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(copy.deleteAccountConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _deletingAccount = true);
    try {
      await state.deleteAccount();
      if (!mounted) return;
      // Shown before the route change: the push future only settles when the
      // sign-up screen is popped, so awaiting it first would swallow the note.
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(copy.deleteAccountDone)));
      await _openAuthScreen();
    } catch (error) {
      if (!mounted) return;
      setState(() => _deletingAccount = false);
      final failure = error is AccountDeletionException
          ? error.failure
          : AccountDeletionFailure.unknown;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(copy.deleteAccountError(failure))),
        );
    }
  }

  /// The chosen photo when there is one, otherwise the name's initials.
  Widget _avatar(String name) {
    final initials = Text(
      _initials(name),
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        color: AppColors.flame,
      ),
    );
    final photo = _photo;
    if (photo == null) return initials;
    return Image.memory(
      photo,
      key: const ValueKey('profile-photo-image'),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => initials,
    );
  }

  static String _kgLabel(double size) => size == size.roundToDouble()
      ? size.toStringAsFixed(0)
      : size.toStringAsFixed(1);

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts[1].substring(0, 1))
        .toUpperCase();
  }
}

class _EditProfileDialog extends StatefulWidget {
  const _EditProfileDialog();

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  bool _ready = false;
  bool _saving = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final state = GazScope.of(context);
    _name.text = state.customerName;
    _phone.text = PaymentPhone.pretty(state.paymentPhone);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final state = GazScope.of(context);
    final digits = PaymentPhone.normalize(_phone.text);
    if (digits.isNotEmpty && !PaymentPhone.isCameroonNumber(digits)) {
      setState(() => _error = state.t.profileInvalidPhone);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    await state.updateCustomerName(_name.text);
    await state.updateCustomerPhone(digits);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;

    return AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(t.editProfile),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('profile-name'),
            controller: _name,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
            decoration: InputDecoration(
              labelText: t.profileName,
              hintText: t.profileNameHint,
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('profile-phone'),
            controller: _phone,
            keyboardType: TextInputType.phone,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
            decoration: InputDecoration(
              labelText: t.profilePhone,
              hintText: t.profilePhoneHint,
              errorText: _error,
              isDense: true,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(
            t.dispatchCancel,
            style: const TextStyle(color: AppColors.inkMuted),
          ),
        ),
        FilledButton(
          key: const ValueKey('save-profile'),
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
          child: Text(t.saveProfile),
        ),
      ],
    );
  }
}
