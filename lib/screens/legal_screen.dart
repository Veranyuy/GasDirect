import 'package:flutter/material.dart';

import '../l10n/legal_strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/gaz_top_bar.dart';
import 'support_screen.dart';

/// Opens one of the legal policies on top of the current screen.
void openLegalDocument(BuildContext context, LegalDocumentKind kind) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => LegalScreen(kind: kind)),
  );
}

/// A readable, scrollable legal policy in the current app language.
///
/// Reached from Profile, Checkout and every registration flow. The same text
/// is also published as static HTML for the app store review forms.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.kind});

  final LegalDocumentKind kind;

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final copy = LegalStrings(state.language);
    final doc = copy.document(kind);

    return Scaffold(
      key: const ValueKey('legal-screen'),
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            GazTopBar(title: copy.titleFor(kind)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                children: [
                  Container(
                    key: ValueKey('legal-${kind.name}'),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(doc.title, style: AppText.screenTitle),
                        const SizedBox(height: 4),
                        Text(
                          copy.lastUpdated,
                          style: AppText.label.copyWith(fontSize: 11),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          doc.summary,
                          style: AppText.label.copyWith(
                            height: 1.45,
                            color: AppColors.ink,
                          ),
                        ),
                        for (var i = 0; i < doc.sections.length; i++) ...[
                          const SizedBox(height: 18),
                          Text(
                            '${i + 1}. ${doc.sections[i].heading}',
                            style: AppText.cardTitle.copyWith(fontSize: 13.5),
                          ),
                          for (final paragraph in doc.sections[i].body) ...[
                            const SizedBox(height: 6),
                            Text(
                              paragraph,
                              style: AppText.label.copyWith(
                                height: 1.5,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _SupportCard(
                    title: copy.footerTitle,
                    body: copy.footerBody,
                    action: copy.footerAction,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SupportCard extends StatelessWidget {
  const _SupportCard({
    required this.title,
    required this.body,
    required this.action,
  });

  final String title;
  final String body;
  final String action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.flameSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFFC7B3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.support_agent_rounded,
                size: 18,
                color: AppColors.flame,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title, style: AppText.cardTitle),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(body, style: AppText.label.copyWith(height: 1.45)),
          const SizedBox(height: 8),
          TextButton(
            key: const ValueKey('legal-support'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SupportScreen()),
            ),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.flame,
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            child: Text(action),
          ),
        ],
      ),
    );
  }
}
