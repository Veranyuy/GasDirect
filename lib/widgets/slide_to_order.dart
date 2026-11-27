import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Orange "Slide to Order Gas →" control with a draggable thumb.
class SlideToOrder extends StatefulWidget {
  const SlideToOrder({
    super.key,
    required this.label,
    required this.onCompleted,
  });

  final String label;
  final VoidCallback onCompleted;

  @override
  State<SlideToOrder> createState() => _SlideToOrderState();
}

class _SlideToOrderState extends State<SlideToOrder> {
  static const double _thumb = 48;
  static const double _pad = 5;

  double _drag = 0;
  bool _completed = false;

  void _complete() {
    if (_completed) return;
    setState(() => _completed = true);
    Future<void>.delayed(const Duration(milliseconds: 140), () {
      if (mounted) widget.onCompleted();
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxDrag =
            (constraints.maxWidth - _thumb - _pad * 2).clamp(0.0, 4000.0);
        final progress = maxDrag <= 0 ? 0.0 : (_drag / maxDrag).clamp(0.0, 1.0);

        return Container(
          height: 58,
          decoration: BoxDecoration(
            color: AppColors.flame,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33FF5A1F),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Stack(
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 64),
                  child: Opacity(
                    opacity: (1 - progress * 0.9).clamp(0.0, 1.0),
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: _pad + _drag,
                top: _pad,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: _completed
                      ? null
                      : (details) {
                          setState(() {
                            _drag = (_drag + details.delta.dx).clamp(
                              0.0,
                              maxDrag,
                            );
                          });
                        },
                  onHorizontalDragEnd: _completed
                      ? null
                      : (_) {
                          if (maxDrag > 0 && _drag / maxDrag > 0.8) {
                            setState(() => _drag = maxDrag);
                            _complete();
                          } else {
                            setState(() => _drag = 0);
                          }
                        },
                  onTap: _complete,
                  child: Container(
                    width: _thumb,
                    height: _thumb,
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _completed
                          ? Icons.check_rounded
                          : Icons.arrow_forward_rounded,
                      color: AppColors.flame,
                      size: 24,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
