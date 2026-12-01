import 'package:flutter/material.dart';

import '../l10n/legal_strings.dart';
import '../screens/legal_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// The three policies as tappable rows, used on Profile.
///
/// [keyPrefix] names the rows so tests can reach each one, e.g.
/// `profile-legal-privacy`.
class LegalLinksCard extends StatelessWidget {
  const LegalLinksCard({super.key, required this.keyPrefix});

  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final copy = LegalStrings(GazScope.of(context).language);
    final rows = [
      (
        key: 'privacy',
        icon: Icons.lock_outline_rounded,
        label: copy.privacyPolicy,
        kind: LegalDocumentKind.privacy,
      ),
      (
        key: 'terms',
        icon: Icons.description_outlined,
        label: copy.termsOfService,
        kind: LegalDocumentKind.terms,
      ),
      (
        key: 'cancellation',
        icon: Icons.assignment_return_outlined,
        label: copy.cancellationPolicy,
        kind: LegalDocumentKind.cancellation,
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 7),
            child: Text(
              copy.legalTitle,
              style: AppText.label.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final row in rows)
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: ValueKey('$keyPrefix-${row.key}'),
                onTap: () => openLegalDocument(context, row.kind),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 11, 12, 11),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: const BoxDecoration(
                          color: AppColors.canvas,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          row.icon,
                          size: 16,
                          color: AppColors.inkMuted,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          row.label,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: AppColors.inkFaint,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One line of consent plus compact links to every policy.
///
/// Used under the customer sign-up form, both application forms and Checkout.
/// [keyPrefix] names the links, e.g. `auth-legal-terms`.
class LegalConsentLinks extends StatelessWidget {
  const LegalConsentLinks({
    super.key,
    required this.keyPrefix,
    required this.intro,
  });

  final String keyPrefix;
  final String intro;

  @override
  Widget build(BuildContext context) {
    final copy = LegalStrings(GazScope.of(context).language);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          intro,
          style: AppText.label.copyWith(fontSize: 11, height: 1.4),
        ),
        const SizedBox(height: 2),
        Wrap(
          spacing: 12,
          runSpacing: 0,
          children: [
            _LegalTextLink(
              linkKey: '$keyPrefix-privacy',
              label: copy.privacyPolicy,
              kind: LegalDocumentKind.privacy,
            ),
            _LegalTextLink(
              linkKey: '$keyPrefix-terms',
              label: copy.termsOfService,
              kind: LegalDocumentKind.terms,
            ),
            _LegalTextLink(
              linkKey: '$keyPrefix-cancellation',
              label: copy.cancellationPolicy,
              kind: LegalDocumentKind.cancellation,
            ),
          ],
        ),
      ],
    );
  }
}

class _LegalTextLink extends StatelessWidget {
  const _LegalTextLink({
    required this.linkKey,
    required this.label,
    required this.kind,
  });

  final String linkKey;
  final String label;
  final LegalDocumentKind kind;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      key: ValueKey(linkKey),
      onPressed: () => openLegalDocument(context, kind),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.flame,
        padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
        minimumSize: const Size(0, 26),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          decoration: TextDecoration.underline,
          decorationColor: AppColors.flame,
        ),
      ),
      child: Text(label),
    );
  }
}
