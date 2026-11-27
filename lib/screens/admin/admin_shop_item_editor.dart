import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/admin_service.dart';
import '../../l10n/admin_strings.dart';
import '../../models/shop_item.dart';
import '../../theme/app_theme.dart';
import '../../widgets/shop_item_image.dart';

/// An image chosen for upload, from the gallery or a test double.
class PickedShopImage {
  const PickedShopImage({
    required this.bytes,
    required this.fileName,
    this.contentType,
  });

  final Uint8List bytes;
  final String fileName;
  final String? contentType;

  bool get isSupported {
    final name = fileName.toLowerCase();
    final mime = contentType ?? '';
    if (mime.isNotEmpty) return mime.startsWith('image/');
    return name.endsWith('.jpg') ||
        name.endsWith('.jpeg') ||
        name.endsWith('.png') ||
        name.endsWith('.webp');
  }
}

typedef ShopImagePicker = Future<PickedShopImage?> Function();

/// Add/edit form for one `shop_items` row: bilingual name, category, price,
/// stock, availability and the product photo.
///
/// The photo is uploaded as soon as it is picked (with progress), and for an
/// existing item its public URL is written to `image_url` immediately, so a
/// photo is never lost because the rest of the form was abandoned.
class AdminShopItemEditor extends StatefulWidget {
  const AdminShopItemEditor({
    super.key,
    required this.strings,
    required this.gateway,
    this.item,
    this.sortOrder,
    this.pickImage,
    this.onImageUpdated,
  });

  final AdminStrings strings;
  final AdminGateway gateway;

  /// Null creates a new item.
  final ShopItem? item;
  final int? sortOrder;
  final ShopImagePicker? pickImage;
  final ValueChanged<ShopItem>? onImageUpdated;

  @override
  State<AdminShopItemEditor> createState() => _AdminShopItemEditorState();
}

class _AdminShopItemEditorState extends State<AdminShopItemEditor> {
  late final TextEditingController _nameEn =
      TextEditingController(text: widget.item?.nameEn ?? '');
  late final TextEditingController _nameFr =
      TextEditingController(text: widget.item?.nameFr ?? '');
  late final TextEditingController _price =
      TextEditingController(text: '${widget.item?.priceFcfa ?? ''}');
  late final TextEditingController _stock =
      TextEditingController(text: '${widget.item?.stockQty ?? 0}');
  late String _category = kShopCategories.contains(widget.item?.category)
      ? widget.item!.category
      : kShopCategories.first;
  late bool _available = widget.item?.isAvailable ?? true;
  late String? _imageUrl = widget.item?.imageUrl;

  bool _uploading = false;
  bool _saving = false;
  String? _error;
  String? _photoError;

  @override
  void dispose() {
    _nameEn.dispose();
    _nameFr.dispose();
    _price.dispose();
    _stock.dispose();
    super.dispose();
  }

  ShopItem get _preview => ShopItem(
        id: widget.item?.id ?? 'draft',
        nameEn: _nameEn.text,
        nameFr: _nameFr.text,
        category: _category,
        priceFcfa: int.tryParse(_price.text.trim()) ?? 0,
        stockQty: int.tryParse(_stock.text.trim()) ?? 0,
        isAvailable: _available,
        sortOrder: widget.item?.sortOrder ?? widget.sortOrder ?? 0,
        imageUrl: _imageUrl,
      );

  static Future<PickedShopImage?> _pickFromGallery() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1400,
      maxHeight: 1400,
      imageQuality: 85,
    );
    if (file == null) return null;
    return PickedShopImage(
      bytes: await file.readAsBytes(),
      fileName: file.name.isEmpty ? 'shop-item.jpg' : file.name,
      contentType: file.mimeType,
    );
  }

  Future<void> _pickPhoto() async {
    if (_uploading) return;
    final s = widget.strings;
    setState(() => _photoError = null);
    final picked = await (widget.pickImage ?? _pickFromGallery)();
    if (picked == null || !mounted) return;
    if (picked.bytes.isEmpty || !picked.isSupported) {
      setState(() => _photoError = s.photoUnsupported);
      return;
    }
    if (picked.bytes.length > 5 * 1024 * 1024) {
      setState(() => _photoError = s.photoTooLarge);
      return;
    }
    setState(() => _uploading = true);
    try {
      final url = await widget.gateway.uploadShopImage(
        bytes: picked.bytes,
        fileName: picked.fileName,
        contentType: picked.contentType,
      );
      var persisted = url;
      final id = widget.item?.id;
      if (id != null) {
        final updated = await widget.gateway.updateShopItemImage(id, url);
        persisted = updated.imageUrl ?? url;
        widget.onImageUpdated?.call(updated);
      }
      if (!mounted) return;
      setState(() {
        _imageUrl = persisted;
        _uploading = false;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.photoSaved)));
    } catch (error) {
      debugPrint('GazDirect: shop photo upload failed ($error)');
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _photoError = s.photoFailed;
      });
    }
  }

  Future<void> _save() async {
    if (_saving || _uploading) return;
    final s = widget.strings;
    final nameEn = _nameEn.text.trim();
    final nameFr = _nameFr.text.trim();
    final price = int.tryParse(_price.text.trim());
    final stock = int.tryParse(_stock.text.trim()) ?? -1;
    if (nameEn.isEmpty || nameFr.isEmpty) {
      setState(() => _error = s.itemNameRequired);
      return;
    }
    if (price == null || price <= 0) {
      setState(() => _error = s.invalidPrice);
      return;
    }
    if (stock < 0) {
      setState(() => _error = s.invalidStock);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.gateway.saveShopItem(
        id: widget.item?.id,
        nameEn: nameEn,
        nameFr: nameFr,
        category: _category,
        priceFcfa: price,
        stockQty: stock,
        isAvailable: _available,
        imageUrl: _imageUrl,
        sortOrder: widget.item?.sortOrder ?? widget.sortOrder,
      );
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } catch (error) {
      debugPrint('GazDirect: shop item save failed ($error)');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = s.saveFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final errorStyle = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      color: const Color(0xFFA32424),
    );

    return AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(widget.item == null ? s.newShopItem : s.editShopItem),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShopItemImage(item: _preview, size: 64, radius: 14),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.productImage,
                        style: AppText.label.copyWith(fontSize: 11),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _imageUrl == null ? s.noPhoto : s.photoReady,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.label.copyWith(
                          fontSize: 10.5,
                          color: AppColors.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        key: const ValueKey('admin-shop-image-pick'),
                        onPressed: _uploading ? null : _pickPhoto,
                        icon: const Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 16,
                        ),
                        label: Text(
                          _imageUrl == null ? s.choosePhoto : s.changePhoto,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          textStyle: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_uploading) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(
                key: ValueKey('admin-shop-image-progress'),
                minHeight: 3,
                color: AppColors.flame,
                backgroundColor: AppColors.flameSoft,
              ),
              const SizedBox(height: 4),
              Text(s.uploadingPhoto, style: AppText.label.copyWith(fontSize: 10.5)),
            ],
            if (_photoError != null) ...[
              const SizedBox(height: 6),
              Text(
                _photoError!,
                key: const ValueKey('admin-shop-photo-error'),
                style: errorStyle,
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('admin-shop-name-en'),
              controller: _nameEn,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: s.nameEnLabel, isDense: true),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('admin-shop-name-fr'),
              controller: _nameFr,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: s.nameFrLabel, isDense: true),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: const ValueKey('admin-shop-category'),
              initialValue: _category,
              isExpanded: true,
              decoration: InputDecoration(labelText: s.categoryLabel, isDense: true),
              items: [
                for (final category in kShopCategories)
                  DropdownMenuItem(
                    value: category,
                    child: Text(
                      s.shopCategoryLabel(category),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _category = value);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('admin-shop-price'),
              controller: _price,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: s.price,
                suffixText: 'FCFA',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('admin-shop-stock'),
              controller: _stock,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(labelText: s.stockQty, isDense: true),
            ),
            SwitchListTile(
              key: const ValueKey('admin-shop-available'),
              contentPadding: EdgeInsets.zero,
              title: Text(s.available, style: AppText.label),
              value: _available,
              onChanged: (value) => setState(() => _available = value),
            ),
            if (_error != null)
              Text(
                _error!,
                key: const ValueKey('admin-shop-editor-error'),
                style: errorStyle,
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(
          key: const ValueKey('admin-shop-save'),
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.white,
                  ),
                )
              : Text(widget.item == null ? s.addShopItem : s.saveItem),
        ),
      ],
    );
  }
}
