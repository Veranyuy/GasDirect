import 'package:flutter/material.dart';

import '../l10n/gaz_strings.dart';
import '../theme/app_theme.dart';

/// Subtle EN | FR segmented pill.
///
/// Shared by Home, the onboarding deck and the auth screen so a French speaker
/// can switch before creating an account. The choice lives on [AppState], so
/// every screen reading `GazScope.of(context)` follows it immediately.
class LanguageToggle extends StatelessWidget {
  const LanguageToggle({
    super.key,
    required this.language,
    required this.onChanged,
  });

  final AppLanguage language;
  final ValueChanged<AppLanguage> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('language-toggle'),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.line),
        boxShadow: softShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final option in AppLanguage.values)
            Semantics(
              button: true,
              selected: language == option,
              label: option.code.toUpperCase(),
              onTap: () => onChanged(option),
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(option),
                child: Container(
                  height: 34,
                  constraints: const BoxConstraints(minWidth: 42),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: language == option
                        ? AppColors.flame
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: Text(
                    option.code.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                      color: language == option
                          ? AppColors.white
                          : AppColors.inkMuted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
