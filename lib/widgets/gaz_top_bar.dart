import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// White top bar with a 48dp back target, matching the prototype headers.
class GazTopBar extends StatelessWidget {
  const GazTopBar({
    super.key,
    required this.title,
    this.showBack = true,
    this.trailing,
  });

  final String title;
  final bool showBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.white,
      padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
      child: Row(
        children: [
          if (showBack)
            SizedBox(
              width: 48,
              height: 48,
              child: IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                tooltip: GazScope.of(context).t.back,
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                color: AppColors.ink,
              ),
            )
          else
            const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.screenTitle.copyWith(fontSize: 18),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Round floating map control (search / filter / recenter).
class MapControlButton extends StatelessWidget {
  const MapControlButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: Material(
        color: AppColors.white,
        shape: const CircleBorder(),
        elevation: 0,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Tooltip(
            message: tooltip ?? '',
            child: Icon(icon, size: 21, color: AppColors.ink),
          ),
        ),
      ),
    );
  }
}
