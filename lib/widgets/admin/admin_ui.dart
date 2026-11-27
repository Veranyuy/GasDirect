import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';

/// White bordered surface used by every admin section.
class AdminCard extends StatelessWidget {
  const AdminCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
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

class AdminSectionHeader extends StatelessWidget {
  const AdminSectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
      child: Row(
        children: [
          Expanded(child: Text(title, style: AppText.sectionTitle)),
          ?trailing,
        ],
      ),
    );
  }
}

class AdminLoading extends StatelessWidget {
  const AdminLoading({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: CircularProgressIndicator(
            color: AppColors.flame,
            strokeWidth: 2.6,
          ),
        ),
      );
}

class AdminErrorView extends StatelessWidget {
  const AdminErrorView({
    super.key,
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      child: Column(
        children: [
          const Icon(Icons.cloud_off_rounded, color: AppColors.inkMuted, size: 28),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppText.label.copyWith(height: 1.4),
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onRetry, child: Text(retryLabel)),
        ],
      ),
    );
  }
}

class AdminEmptyView extends StatelessWidget {
  const AdminEmptyView({super.key, required this.message, this.icon});

  final String message;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          Icon(icon ?? Icons.inbox_rounded, size: 30, color: AppColors.inkFaint),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppText.label,
          ),
        ],
      ),
    );
  }
}

/// Small inline label used for statuses, cities and roles.
class AdminChip extends StatelessWidget {
  const AdminChip({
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

/// Numeric field that only writes when the value validates, so a half-typed
/// price never reaches the database.
class AdminNumberField extends StatefulWidget {
  const AdminNumberField({
    super.key,
    required this.value,
    required this.onSaved,
    required this.invalidMessage,
    this.label,
    this.minValue = 1,
    this.width,
    this.fieldKey,
    this.suffixText = 'FCFA',
  });

  final int value;
  final ValueChanged<int> onSaved;
  final String invalidMessage;
  final String? label;
  final int minValue;
  final double? width;
  final Key? fieldKey;
  final String suffixText;

  @override
  State<AdminNumberField> createState() => _AdminNumberFieldState();
}

class _AdminNumberFieldState extends State<AdminNumberField> {
  late final TextEditingController _controller =
      TextEditingController(text: '${widget.value}');
  late final FocusNode _focus = FocusNode();
  bool _invalid = false;

  @override
  void didUpdateWidget(AdminNumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && widget.value != oldWidget.value) {
      _controller.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit(String raw) {
    final value = int.tryParse(raw.trim());
    if (value == null || value < widget.minValue) {
      setState(() => _invalid = true);
      return;
    }
    setState(() => _invalid = false);
    if (value != widget.value) {
      widget.onSaved(value);
    } else {
      _focus.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width ?? 132,
      child: TextField(
        key: widget.fieldKey,
        controller: _controller,
        focusNode: _focus,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        textInputAction: TextInputAction.done,
        textAlign: TextAlign.right,
        onSubmitted: _submit,
        onChanged: (_) {
          if (_invalid) setState(() => _invalid = false);
        },
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppColors.ink,
        ),
        decoration: InputDecoration(
          labelText: widget.label,
          suffixText: widget.suffixText,
          errorText: _invalid ? widget.invalidMessage : null,
          errorMaxLines: 2,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.flame, width: 1.4),
          ),
        ),
      ),
    );
  }
}
