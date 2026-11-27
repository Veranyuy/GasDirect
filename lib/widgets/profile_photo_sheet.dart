import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/background_removal_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Returns the picked photo's bytes, or null when the customer backs out.
typedef PhotoPicker = Future<Uint8List?> Function();

/// Gallery-only picker, downscaled and re-encoded so a 12 MP JPEG leaves the
/// phone at a few hundred KB instead of several MB.
Future<Uint8List?> pickProfilePhoto() async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 85,
  );
  if (file == null) return null;
  return file.readAsBytes();
}

/// Pick → remove background → preview the transparent PNG.
///
/// Resolves with the bytes the profile should show (the cutout when one exists,
/// otherwise the original), or null when the sheet is dismissed.
Future<Uint8List?> showProfilePhotoSheet(
  BuildContext context, {
  BackgroundRemovalService? service,
  PhotoPicker? picker,
}) {
  return showModalBottomSheet<Uint8List>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => ProfilePhotoSheet(service: service, picker: picker),
  );
}

class ProfilePhotoSheet extends StatefulWidget {
  const ProfilePhotoSheet({super.key, this.service, this.picker});

  /// Defaults to [SupabaseBackgroundRemovalService] when omitted.
  final BackgroundRemovalService? service;

  /// Defaults to [pickProfilePhoto]; tests inject a fake.
  final PhotoPicker? picker;

  @override
  State<ProfilePhotoSheet> createState() => _ProfilePhotoSheetState();
}

class _ProfilePhotoSheetState extends State<ProfilePhotoSheet> {
  late final BackgroundRemovalService _service =
      widget.service ?? SupabaseBackgroundRemovalService();

  Uint8List? _original;
  Uint8List? _cutout;
  bool _busy = false;
  bool _showOriginal = false;
  String? _error;

  Future<void> _pick() async {
    setState(() => _error = null);
    Uint8List? bytes;
    try {
      bytes = await (widget.picker ?? pickProfilePhoto)();
    } catch (_) {
      if (mounted) {
        setState(() => _error = GazScope.of(context).t.photoPickerUnavailable);
      }
      return;
    }
    if (bytes == null || !mounted) return;
    if (bytes.isEmpty ||
        bytes.length > SupabaseBackgroundRemovalService.maxUploadBytes) {
      setState(() => _error = GazScope.of(context).t.photoTooLarge);
      return;
    }
    setState(() {
      _original = bytes;
      _cutout = null;
      _showOriginal = true;
    });
  }

  Future<void> _removeBackground() async {
    final original = _original;
    if (original == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final cutout = await _service.removeBackground(original);
      if (!mounted) return;
      setState(() {
        _cutout = cutout;
        _showOriginal = false;
      });
    } on BackgroundRemovalException catch (error) {
      // The original stays on screen untouched; only the hint changes.
      if (!mounted) return;
      final t = GazScope.of(context).t;
      setState(() {
        _error = switch (error.code) {
          'image_too_large' => t.photoTooLarge,
          'unsupported_image' => t.photoUnsupported,
          _ => t.backgroundRemovalFailed,
        };
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    final shown = _showOriginal ? _original : (_cutout ?? _original);

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
        decoration: const BoxDecoration(
          color: AppColors.canvas,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t.profilePhotoTitle,
                      style: AppText.screenTitle,
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('save-photo'),
                    onPressed: () =>
                        Navigator.of(context).pop(_cutout ?? _original),
                    child: Text(t.done),
                  ),
                ],
              ),
              Text(t.profilePhotoHint, style: AppText.label),
              const SizedBox(height: 14),
              AspectRatio(
                aspectRatio: 1,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.line),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: shown == null
                      ? const _EmptyFrame()
                      : _Checkerboard(
                          child: Image.memory(
                            shown,
                            key: ValueKey(
                              _showOriginal
                                  ? 'original-preview'
                                  : 'cutout-preview',
                            ),
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) => const _EmptyFrame(),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              if (_cutout != null)
                Row(
                  key: const ValueKey('cutout-status'),
                  children: [
                    const Icon(
                      Icons.check_circle,
                      size: 16,
                      color: AppColors.cashGreenDeep,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(t.backgroundRemoved, style: AppText.label),
                    ),
                    TextButton(
                      key: const ValueKey('toggle-original'),
                      onPressed: () =>
                          setState(() => _showOriginal = !_showOriginal),
                      child: Text(
                        _showOriginal ? t.showCutout : t.showOriginal,
                      ),
                    ),
                  ],
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    _error!,
                    key: const ValueKey('photo-error'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.sctmBordeaux,
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('choose-photo'),
                      onPressed: _busy ? null : _pick,
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: Text(
                        _original == null ? t.choosePhoto : t.changePhoto,
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: AppColors.ink,
                        side: const BorderSide(color: AppColors.line),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('remove-background'),
                      onPressed: _original == null || _busy
                          ? null
                          : _removeBackground,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      child: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.white,
                              ),
                            )
                          : Text(
                              t.removeBackground,
                              textAlign: TextAlign.center,
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyFrame extends StatelessWidget {
  const _EmptyFrame();

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    return ColoredBox(
      color: AppColors.white,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.portrait_outlined,
              size: 34,
              color: AppColors.inkFaint,
            ),
            const SizedBox(height: 6),
            Text(t.choosePhoto, style: AppText.label),
          ],
        ),
      ),
    );
  }
}

/// The standard transparency checkerboard behind a cutout preview.
class _Checkerboard extends StatelessWidget {
  const _Checkerboard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: const _CheckerPainter(), child: child);
  }
}

class _CheckerPainter extends CustomPainter {
  const _CheckerPainter();

  static const double _square = 10;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.white);
    final dark = Paint()..color = AppColors.line;
    for (var y = 0.0; y < size.height; y += _square) {
      for (var x = 0.0; x < size.width; x += _square) {
        final odd = ((x / _square).floor() + (y / _square).floor()).isOdd;
        if (!odd) continue;
        canvas.drawRect(Rect.fromLTWH(x, y, _square, _square), dark);
      }
    }
  }

  @override
  bool shouldRepaint(_CheckerPainter oldDelegate) => false;
}
