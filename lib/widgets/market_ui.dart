import 'package:flutter/material.dart';

import '../l10n/market_strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// White bordered surface shared by the marketplace, the portal and the
/// platform console sections.
class MarketCard extends StatelessWidget {
  const MarketCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: child,
    );
  }
}

class MarketChip extends StatelessWidget {
  const MarketChip({
    super.key,
    required this.label,
    this.color = AppColors.ink,
    this.background = AppColors.canvas,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
          color: color,
        ),
      ),
    );
  }
}

/// Open/closed badge used on the depot cards and in the portal.
class DepotStatusChip extends StatelessWidget {
  const DepotStatusChip({
    super.key,
    required this.isOpen,
    required this.strings,
  });

  final bool isOpen;
  final MarketStrings strings;

  @override
  Widget build(BuildContext context) {
    return MarketChip(
      label: isOpen ? strings.openNow : strings.closedNow,
      color: isOpen ? const Color(0xFF0F6B39) : const Color(0xFF8A5A00),
      background: isOpen ? const Color(0xFFE4F5EA) : const Color(0xFFFFF4D6),
    );
  }
}

class MarketSectionTitle extends StatelessWidget {
  const MarketSectionTitle({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: AppText.sectionTitle.copyWith(fontSize: 15),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class MarketEmpty extends StatelessWidget {
  const MarketEmpty({super.key, required this.message, this.icon, this.action});

  final String message;
  final IconData? icon;

  /// Optional way out of the empty state, e.g. retrying a failed read.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 8),
      child: Column(
        children: [
          Icon(
            icon ?? Icons.inbox_rounded,
            size: 26,
            color: AppColors.inkFaint,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppText.label.copyWith(height: 1.4),
          ),
          if (action != null) ...[const SizedBox(height: 4), action!],
        ],
      ),
    );
  }
}

class MarketLoading extends StatelessWidget {
  const MarketLoading({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 32),
    child: Center(
      child: CircularProgressIndicator(
        color: AppColors.flame,
        strokeWidth: 2.4,
      ),
    ),
  );
}

/// Asks before dropping a cart that belongs to another depot.
///
/// Returns true when the customer chose to clear the cart and switch.
Future<bool> confirmDepotSwitch(
  BuildContext context, {
  required String from,
  required String to,
}) async {
  final strings = MarketStrings(GazScope.of(context).language);
  final answer = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(strings.oneDepotTitle),
      content: Text(
        strings.switchCartBody(from, to),
        style: AppText.label.copyWith(height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(
            strings.keepCart,
            style: const TextStyle(color: AppColors.inkMuted),
          ),
        ),
        FilledButton(
          key: const ValueKey('switch-depot-clear-cart'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
          child: Text(strings.switchAndClear),
        ),
      ],
    ),
  );
  return answer ?? false;
}
