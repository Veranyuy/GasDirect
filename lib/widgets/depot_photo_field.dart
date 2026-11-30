import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../l10n/market_strings.dart';
import '../models/distributor.dart';
import '../theme/app_theme.dart';

/// Returns the bytes of one photo the owner picked, or null when they backed
/// out. Injected in tests so the picker never opens.
typedef DepotPhotoPicker = Future<Uint8List?> Function();

/// Picks one photo from the gallery, downscaled so a phone shot fits the
/// bucket's ceiling.
Future<Uint8List?> pickDepotPhoto() async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 1400,
    maxHeight: 1400,
    imageQuality: 78,
  );
  if (file == null) return null;
  return file.readAsBytes();
}

/// The depot's shop-front photo: a preview, a button to pick or replace it and
/// one to remove it. The bytes stay with the caller until it saves, so the
/// registration form can upload them once the depot row exists.
class DepotPhotoField extends StatelessWidget {
  const DepotPhotoField({
    super.key,
    required this.strings,
    required this.onPick,
    required this.onRemove,
    this.photoUrl,
    this.bytes,
    this.enabled = true,
    this.pickPhoto,
  });

  final MarketStrings strings;

  /// The stored photo, shown until [bytes] replaces it.
  final String? photoUrl;

  /// The photo picked but not yet uploaded.
  final Uint8List? bytes;

  final bool enabled;
  final ValueChanged<Uint8List> onPick;
  final VoidCallback onRemove;
  final DepotPhotoPicker? pickPhoto;

  String? get _previewUrl {
    final url = photoUrl?.trim() ?? '';
    return url.isEmpty ? null : url;
  }

  bool get _hasPhoto => bytes != null || _previewUrl != null;

  Future<void> _pick(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final picked = await (pickPhoto ?? pickDepotPhoto)();
    if (picked == null) return;
    if (picked.isEmpty) {
      messenger?.showSnackBar(
        SnackBar(content: Text(strings.depotPhotoFailed)),
      );
      return;
    }
    if (picked.length > kDepotPhotoMaxBytes) {
      messenger?.showSnackBar(
        SnackBar(content: Text(strings.depotPhotoFailed)),
      );
      return;
    }
    onPick(picked);
  }

  @override
  Widget build(BuildContext context) {
    final url = _previewUrl;
    return Column(
      key: const ValueKey('depot-photo-field'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 96,
                height: 72,
                child: bytes != null
                    ? Image.memory(
                        bytes!,
                        key: const ValueKey('depot-photo-preview'),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _fallback(),
                      )
                    : url != null
                        ? Image.network(
                            url,
                            key: const ValueKey('depot-photo-preview'),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => _fallback(),
                            loadingBuilder: (context, child, progress) =>
                                progress == null ? child : _fallback(),
                          )
                        : _fallback(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.depotPhoto,
                    style: AppText.label.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    strings.depotPhotoHelp,
                    style: AppText.label.copyWith(fontSize: 10, height: 1.3),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      OutlinedButton(
                        key: const ValueKey('pick-depot-photo'),
                        onPressed: enabled ? () => _pick(context) : null,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          minimumSize: const Size(0, 30),
                          textStyle: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: Text(
                          _hasPhoto
                              ? strings.changeDepotPhoto
                              : strings.addDepotPhoto,
                        ),
                      ),
                      if (_hasPhoto)
                        TextButton(
                          key: const ValueKey('remove-depot-photo'),
                          onPressed: enabled ? onRemove : null,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 30),
                            foregroundColor: const Color(0xFFB3261E),
                            textStyle: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: Text(strings.removeDepotPhoto),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _fallback() => Container(
        color: AppColors.canvas,
        alignment: Alignment.center,
        child: const Icon(
          Icons.storefront_rounded,
          size: 28,
          color: AppColors.inkFaint,
        ),
      );
}
