import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/distributor_service.dart';
import '../../l10n/market_strings.dart';
import '../../models/distributor.dart';
import '../../models/gas_product.dart';
import '../../models/shop_item.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/market_ui.dart';
import '../../widgets/shop_item_image.dart';

/// Bytes of a photo chosen for a shop item; null when the picker is dismissed.
///
/// [source] is the place the vendor chose: the camera for a part on the shelf,
/// or the gallery for a photo taken earlier.
typedef ShopItemPhotoPicker = Future<Uint8List?> Function(ImageSource source);

/// Picker that downscales and re-encodes a phone photo, so a 12 MP JPEG leaves
/// the device at a few hundred KB instead of several MB, whether it came from
/// the camera or the gallery. Works on Flutter Web (canvas resize) and on
/// mobile through `image_picker`.
Future<Uint8List?> pickShopItemPhoto(ImageSource source) async {
  final file = await ImagePicker().pickImage(
    source: source,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 82,
  );
  return file?.readAsBytes();
}

/// Asks whether the photo is being taken now or already exists on the device.
Future<ImageSource?> chooseShopPhotoSource(
  BuildContext context,
  MarketStrings strings,
) {
  return showModalBottomSheet<ImageSource>(
    context: context,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => SafeArea(
      key: const ValueKey('shop-photo-source-sheet'),
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: AppColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(strings.productPhoto, style: AppText.sectionTitle),
            const SizedBox(height: 4),
            _PhotoSourceTile(
              key: const ValueKey('shop-photo-camera'),
              icon: Icons.photo_camera_outlined,
              label: strings.takePhoto,
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            _PhotoSourceTile(
              key: const ValueKey('shop-photo-gallery'),
              icon: Icons.photo_library_outlined,
              label: strings.chooseFromGallery,
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PhotoSourceTile extends StatelessWidget {
  const _PhotoSourceTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: Container(
        width: 38,
        height: 38,
        decoration: const BoxDecoration(
          color: AppColors.flameSoft,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 19, color: AppColors.flame),
      ),
      title: Text(
        label,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: AppColors.ink,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
    );
  }
}

/// The depot's own catalogue: cylinder refill prices and shop items with
/// photos and stock. Every write is scoped to this distributor.
class PortalCatalogueTab extends StatefulWidget {
  const PortalCatalogueTab({
    super.key,
    required this.depot,
    this.pickImage,
    this.active = true,
  });

  final Distributor depot;

  /// Defaults to [pickShopItemPhoto]; tests inject a fake.
  final ShopItemPhotoPicker? pickImage;

  /// True while this tab is the one on screen. Customers take units off the
  /// shelf and cancellations put them back, so the tab re-reads whenever it
  /// comes back to the front.
  final bool active;

  @override
  State<PortalCatalogueTab> createState() => _PortalCatalogueTabState();
}

class _PortalCatalogueTabState extends State<PortalCatalogueTab> {
  List<GasProduct> _products = const [];
  List<ShopItem> _shopItems = const [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(covariant PortalCatalogueTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _load(silent: true);
  }

  /// Reads the depot's catalogue and stock. [silent] refreshes under the rows
  /// already on screen, so returning to the tab never flashes a spinner and a
  /// failed read never replaces them with an error card.
  Future<void> _load({bool silent = false}) async {
    final api = GazScope.of(context).distributorApi;
    if (!silent) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final products = await api.products(widget.depot.id);
      final shopItems = await api.shopItems(widget.depot.id);
      if (!mounted) return;
      setState(() {
        _products = products;
        _shopItems = shopItems;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted || silent) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  MarketStrings get _strings => MarketStrings(GazScope.of(context).language);

  Future<void> _editProduct([GasProduct? product]) async {
    final draft = await showDialog<_ProductDraft>(
      context: context,
      builder: (_) => _ProductDialog(product: product, strings: _strings),
    );
    if (draft == null || !mounted) return;
    try {
      await GazScope.of(context).distributorApi.saveProduct(
            id: product?.id,
            distributorId: widget.depot.id,
            brand: draft.brand,
            sizeKg: draft.sizeKg,
            priceFcfa: draft.price,
            isAvailable: draft.available,
          );
      _toast(_strings.saved);
      await _load();
    } catch (_) {
      _toast(_strings.saveFailed);
    }
  }

  Future<void> _editShopItem([ShopItem? item]) async {
    final api = GazScope.of(context).distributorApi;
    // The row on screen was read when this tab opened; re-read it so the form
    // starts from the stock the trigger has left, and saving it cannot put
    // units that were already sold back on the shelf.
    final current = item == null ? null : await _freshShopItem(api, item);
    if (!mounted) return;
    // Every photo this form uploads, so the ones the row does not keep can be
    // removed again instead of lingering in the bucket.
    final uploads = <String>[];
    final draft = await showDialog<_ShopDraft>(
      context: context,
      builder: (_) => _ShopDialog(
        item: current,
        strings: _strings,
        pickImage: widget.pickImage,
        upload: (bytes, name) async {
          final url = await api.uploadShopImage(
            distributorId: widget.depot.id,
            bytes: bytes,
            fileName: name,
          );
          uploads.add(url);
          return url;
        },
      ),
    );
    // Nothing the form uploaded is reachable from a row. Deletion needs no
    // widget state, so it also runs when the page closed under the dialog.
    if (draft == null || !mounted) {
      await _removeShopPhotos(api, uploads);
      return;
    }
    final photos = draft.photos;
    try {
      await api.saveShopItem(
        id: current?.id,
        distributorId: widget.depot.id,
        nameEn: draft.nameEn,
        nameFr: draft.nameFr,
        category: draft.category,
        priceFcfa: draft.price,
        stockQty: draft.stock,
        isAvailable: draft.available,
        imageUrl: photos.isEmpty ? '' : photos.first,
        imageUrls: photos,
        sortOrder: current?.sortOrder ?? 0,
      );
    } catch (_) {
      // The row still points at its previous photos, so every upload is unused.
      await _removeShopPhotos(api, uploads);
      _toast(_strings.saveFailed);
      return;
    }
    // The row keeps `photos`; every angle it dropped is unreachable now.
    await _removeShopPhotos(api, {
      for (final url in uploads)
        if (!photos.contains(url)) url,
      for (final url in current?.photoUrls ?? const <String>[])
        if (!photos.contains(url)) url,
    });
    _toast(_strings.saved);
    await _load();
  }

  /// Today's copy of [item], so the editor never writes a number that has been
  /// overtaken by a sale. Falls back to the row on screen when the read fails.
  Future<ShopItem> _freshShopItem(
    DistributorGateway api,
    ShopItem item,
  ) async {
    try {
      for (final row in await api.shopItems(widget.depot.id)) {
        if (row.id == item.id) return row;
      }
    } catch (_) {
      // Keep the row already on screen.
    }
    return item;
  }

  /// Best-effort removal of photos no row points at: an orphan is invisible to
  /// customers, and a failed delete must never block or hide a saved item.
  Future<void> _removeShopPhotos(
    DistributorGateway api,
    Iterable<String> urls,
  ) async {
    for (final url in urls) {
      try {
        await api.deleteShopImage(
          distributorId: widget.depot.id,
          imageUrl: url,
        );
      } catch (_) {
        // The storage policies still apply; nothing else to do here.
      }
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final strings = _strings;
    if (_loading) return const MarketLoading();
    if (_failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(strings.saveFailed, style: AppText.label),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: _load, child: Text(strings.save)),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          MarketSectionTitle(
            title: strings.depotRefills,
            trailing: TextButton.icon(
              key: const ValueKey('portal-add-product'),
              onPressed: () => _editProduct(),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: Text(strings.addProduct),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.flame,
                textStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (_products.isEmpty)
            MarketCard(child: MarketEmpty(message: strings.noProducts))
          else
            for (final product in _products)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ProductRow(
                  product: product,
                  strings: strings,
                  onEdit: () => _editProduct(product),
                ),
              ),
          const SizedBox(height: 16),
          MarketSectionTitle(
            title: strings.depotExtras,
            trailing: TextButton.icon(
              key: const ValueKey('portal-add-shop-item'),
              onPressed: () => _editShopItem(),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: Text(strings.addShopItem),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.flame,
                textStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (_shopItems.isEmpty)
            MarketCard(child: MarketEmpty(message: strings.noShopItems))
          else
            for (final item in _shopItems)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ShopRow(
                  item: item,
                  strings: strings,
                  onEdit: () => _editShopItem(item),
                ),
              ),
        ],
      ),
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({
    required this.product,
    required this.strings,
    required this.onEdit,
  });

  final GasProduct product;
  final MarketStrings strings;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return MarketCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.title,
                  style: AppText.cardTitle.copyWith(fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  '${fcfa(product.priceFcfa)} FCFA',
                  style: AppText.label.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ),
          MarketChip(
            label: product.isAvailable ? strings.available : strings.hidden,
            color: product.isAvailable
                ? const Color(0xFF0F6B39)
                : AppColors.inkMuted,
            background: product.isAvailable
                ? const Color(0xFFE4F5EA)
                : AppColors.canvas,
          ),
          const SizedBox(width: 4),
          IconButton(
            key: ValueKey('portal-edit-product-${product.id}'),
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 17),
            color: AppColors.inkMuted,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class _ShopRow extends StatelessWidget {
  const _ShopRow({
    required this.item,
    required this.strings,
    required this.onEdit,
  });

  final ShopItem item;
  final MarketStrings strings;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return MarketCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          ShopItemImage(item: item, size: 38, radius: 9),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.isFrench ? item.nameFr : item.nameEn,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                Text(
                  '${fcfa(item.priceFcfa)} FCFA · '
                  '${strings.itemStock} ${item.stockQty}',
                  style: AppText.label.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('portal-edit-shop-${item.id}'),
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 17),
            color: AppColors.inkMuted,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class _ProductDraft {
  const _ProductDraft({
    required this.brand,
    required this.sizeKg,
    required this.price,
    required this.available,
  });

  final String brand;
  final double sizeKg;
  final int price;
  final bool available;
}

class _ProductDialog extends StatefulWidget {
  const _ProductDialog({required this.strings, this.product});

  final MarketStrings strings;
  final GasProduct? product;

  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  late final TextEditingController _brand =
      TextEditingController(text: widget.product?.brand ?? 'Tradex');
  late final TextEditingController _size = TextEditingController(
    text: (widget.product?.sizeKg ?? 12.5).toString(),
  );
  late final TextEditingController _price = TextEditingController(
    text: '${widget.product?.priceFcfa ?? 7900}',
  );
  late bool _available = widget.product?.isAvailable ?? true;
  String? _error;

  @override
  void dispose() {
    _brand.dispose();
    _size.dispose();
    _price.dispose();
    super.dispose();
  }

  void _save() {
    final size = double.tryParse(_size.text.replaceAll(',', '.'));
    final price = int.tryParse(_price.text.trim());
    if (_brand.text.trim().isEmpty ||
        size == null ||
        size <= 0 ||
        price == null ||
        price <= 0) {
      setState(() => _error = widget.strings.invalidValue);
      return;
    }
    Navigator.of(context).pop(
      _ProductDraft(
        brand: _brand.text,
        sizeKg: size,
        price: price,
        available: _available,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(
        widget.product == null ? strings.addProduct : strings.editProduct,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Field(
              controller: _brand,
              label: strings.brandLabel,
              keyName: 'product-brand',
            ),
            const SizedBox(height: 10),
            _Field(
              controller: _size,
              label: strings.sizeLabel,
              keyName: 'product-size',
              numeric: true,
            ),
            const SizedBox(height: 10),
            _Field(
              controller: _price,
              label: strings.refillPrice,
              keyName: 'product-price',
              numeric: true,
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _available,
              onChanged: (value) => setState(() => _available = value),
              title: Text(
                _available ? strings.available : strings.hidden,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
            if (_error != null)
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFB3261E),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            GazScope.of(context).t.dispatchCancel,
            style: const TextStyle(color: AppColors.inkMuted),
          ),
        ),
        FilledButton(
          key: const ValueKey('save-product'),
          onPressed: _save,
          style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
          child: Text(strings.save),
        ),
      ],
    );
  }
}

class _ShopDraft {
  const _ShopDraft({
    required this.nameEn,
    required this.nameFr,
    required this.category,
    required this.price,
    required this.stock,
    required this.available,
    this.photos = const [],
  });

  final String nameEn;
  final String nameFr;
  final String category;
  final int price;
  final int stock;
  final bool available;

  /// Every angle, hero first.
  final List<String> photos;
}

class _ShopDialog extends StatefulWidget {
  const _ShopDialog({
    required this.strings,
    required this.upload,
    this.item,
    this.pickImage,
  });

  final MarketStrings strings;
  final ShopItem? item;
  final ShopItemPhotoPicker? pickImage;
  final Future<String> Function(Uint8List bytes, String fileName) upload;

  @override
  State<_ShopDialog> createState() => _ShopDialogState();
}

class _ShopDialogState extends State<_ShopDialog> {
  late final TextEditingController _nameEn =
      TextEditingController(text: widget.item?.nameEn ?? '');
  late final TextEditingController _nameFr =
      TextEditingController(text: widget.item?.nameFr ?? '');
  late final TextEditingController _price =
      TextEditingController(text: '${widget.item?.priceFcfa ?? 1500}');
  late final TextEditingController _stock =
      TextEditingController(text: '${widget.item?.stockQty ?? 10}');
  late String _category = widget.item?.category ?? 'accessories';
  late bool _available = widget.item?.isAvailable ?? true;

  /// Every angle, hero first. Empty means "no photo": a saved new item stores
  /// none, and saving an edit clears the old ones.
  late final List<String> _photos = [...?widget.item?.photoUrls];
  bool _uploading = false;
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

  /// Picks and uploads one photo. [asMain] replaces the hero instead of adding
  /// another angle.
  Future<void> _pickPhoto({bool asMain = false}) async {
    if (_uploading) return;
    final strings = widget.strings;
    final replacesHero = asMain && _photos.isNotEmpty;
    if (!replacesHero && _photos.length >= kShopItemMaxPhotos) {
      setState(() => _photoError = strings.photoLimitReached);
      return;
    }
    setState(() => _photoError = null);
    final source = await chooseShopPhotoSource(context, strings);
    if (source == null || !mounted) return;
    Uint8List? bytes;
    try {
      bytes = await (widget.pickImage ?? pickShopItemPhoto)(source);
    } catch (_) {
      if (mounted) setState(() => _photoError = strings.photoUnsupported);
      return;
    }
    if (bytes == null || !mounted) return;
    if (bytes.isEmpty) {
      setState(() => _photoError = strings.photoUnsupported);
      return;
    }
    if (bytes.length > kShopImageMaxBytes) {
      setState(() => _photoError = strings.photoTooLarge);
      return;
    }
    setState(() => _uploading = true);
    try {
      final url = await widget.upload(
        bytes,
        'shop-item.${shopImageExtension(shopImageContentType(bytes))}',
      );
      if (!mounted) return;
      setState(() {
        if (replacesHero) {
          _photos[0] = url;
        } else {
          _photos.add(url);
        }
        _uploading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _photoError = strings.photoUploadFailed;
      });
    }
  }

  void _save() {
    final price = int.tryParse(_price.text.trim());
    final stock = int.tryParse(_stock.text.trim());
    if (_nameEn.text.trim().isEmpty ||
        _nameFr.text.trim().isEmpty ||
        price == null ||
        price <= 0 ||
        stock == null ||
        stock < 0) {
      setState(() => _error = widget.strings.invalidValue);
      return;
    }
    Navigator.of(context).pop(
      _ShopDraft(
        nameEn: _nameEn.text,
        nameFr: _nameFr.text,
        category: _category,
        price: price,
        stock: stock,
        available: _available,
        photos: List.unmodifiable(_photos),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(
        widget.item == null ? strings.addShopItem : strings.editShopItem,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ShopPhotoCard(
              photos: _photos,
              uploading: _uploading,
              strings: strings,
              onAdd: _pickPhoto,
              onReplaceMain: () => _pickPhoto(asMain: true),
              onRemoveMain: () => setState(() => _photos.removeAt(0)),
              onRemoveAt: (index) => setState(() => _photos.removeAt(index)),
              onMakeMain: (index) => setState(() {
                final photo = _photos.removeAt(index);
                _photos.insert(0, photo);
              }),
              error: _photoError,
            ),
            const SizedBox(height: 12),
            _Field(
              controller: _nameEn,
              label: strings.itemNameEn,
              keyName: 'shop-name-en',
            ),
            const SizedBox(height: 10),
            _Field(
              controller: _nameFr,
              label: strings.itemNameFr,
              keyName: 'shop-name-fr',
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'Catégorie',
              ),
              items: [
                for (final category in kShopCategories)
                  DropdownMenuItem(
                    value: category,
                    child: Text(
                      strings.shopCategory(category),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
              ],
              onChanged: (value) =>
                  setState(() => _category = value ?? _category),
            ),
            const SizedBox(height: 10),
            _Field(
              controller: _price,
              label: strings.itemPrice,
              keyName: 'shop-price',
              numeric: true,
            ),
            const SizedBox(height: 10),
            _Field(
              controller: _stock,
              label: strings.itemStock,
              keyName: 'shop-stock',
              numeric: true,
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _available,
              onChanged: (value) => setState(() => _available = value),
              title: Text(
                _available ? strings.available : strings.hidden,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
            if (_error != null)
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFB3261E),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            GazScope.of(context).t.dispatchCancel,
            style: const TextStyle(color: AppColors.inkMuted),
          ),
        ),
        FilledButton(
          key: const ValueKey('save-shop-item'),
          onPressed: _save,
          style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
          child: Text(strings.save),
        ),
      ],
    );
  }
}

/// The product photo picker at the top of the shop item form: a dashed
/// dropzone until a photo exists, then the main angle with the other angles
/// beneath it. Any angle can be removed, and tapping one makes it the hero.
class _ShopPhotoCard extends StatelessWidget {
  const _ShopPhotoCard({
    required this.photos,
    required this.uploading,
    required this.strings,
    required this.onAdd,
    required this.onReplaceMain,
    required this.onRemoveMain,
    required this.onRemoveAt,
    required this.onMakeMain,
    this.error,
  });

  /// Hero first, then the extra angles.
  final List<String> photos;
  final bool uploading;
  final MarketStrings strings;
  final VoidCallback onAdd;
  final VoidCallback onReplaceMain;
  final VoidCallback onRemoveMain;
  final ValueChanged<int> onRemoveAt;
  final ValueChanged<int> onMakeMain;
  final String? error;

  bool get _hasPhotos => photos.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                strings.productPhotos,
                style: AppText.label.copyWith(fontSize: 11),
              ),
            ),
            if (_hasPhotos)
              Text(
                '${photos.length}/$kShopItemMaxPhotos',
                style: AppText.label.copyWith(fontSize: 10.5),
              ),
          ],
        ),
        const SizedBox(height: 6),
        GestureDetector(
          key: const ValueKey('shop-photo-card'),
          onTap: uploading ? null : onAdd,
          child: SizedBox(
            height: 148,
            child: _hasPhotos
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      _PhotoPreview(url: photos.first),
                      Positioned(
                        left: 8,
                        top: 8,
                        child: Container(
                          key: const ValueKey('shop-photo-main-badge'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.ink.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            strings.mainPhoto,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : _Dropzone(strings: strings, uploading: uploading),
          ),
        ),
        if (_hasPhotos) ...[
          const SizedBox(height: 8),
          // A wrap, not a horizontal list: the dialog measures intrinsic
          // widths, which a scroll viewport cannot answer.
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var index = 1; index < photos.length; index++)
                _AngleTile(
                  url: photos[index],
                  index: index,
                  strings: strings,
                  onTap: () => onMakeMain(index),
                  onRemove: () => onRemoveAt(index),
                ),
              if (photos.length < kShopItemMaxPhotos)
                _AddAngleTile(onTap: onAdd),
            ],
          ),
        ],
        if (uploading) ...[
          const SizedBox(height: 8),
          const LinearProgressIndicator(
            key: ValueKey('shop-photo-progress'),
            minHeight: 3,
            color: AppColors.flame,
            backgroundColor: AppColors.flameSoft,
          ),
          const SizedBox(height: 4),
          Text(
            strings.uploadingPhoto,
            style: AppText.label.copyWith(fontSize: 10.5),
          ),
        ] else if (_hasPhotos) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('shop-photo-replace'),
                  onPressed: onReplaceMain,
                  icon: const Icon(
                    Icons.add_photo_alternate_outlined,
                    size: 16,
                  ),
                  label: Text(
                    strings.changePhoto,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              TextButton(
                key: const ValueKey('shop-photo-remove'),
                onPressed: onRemoveMain,
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFA32424),
                  textStyle: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(strings.removePhoto),
              ),
            ],
          ),
        ],
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(
            error!,
            key: const ValueKey('shop-photo-error'),
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFFB3261E),
            ),
          ),
        ],
      ],
    );
  }
}

/// One extra angle: tapping it moves it to the front, so it becomes the photo
/// the storefront shows; the corner button drops it again.
class _AngleTile extends StatelessWidget {
  const _AngleTile({
    required this.url,
    required this.index,
    required this.strings,
    required this.onTap,
    required this.onRemove,
  });

  final String url;
  final int index;
  final MarketStrings strings;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: strings.makeMainPhoto,
      child: GestureDetector(
        key: ValueKey('shop-photo-angle-$index'),
        onTap: onTap,
        child: SizedBox(
          width: 58,
          height: 58,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(
                  url,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    color: AppColors.canvas,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.broken_image_outlined,
                      size: 18,
                      color: AppColors.inkFaint,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                child: GestureDetector(
                  key: ValueKey('shop-photo-angle-remove-$index'),
                  onTap: onRemove,
                  child: Container(
                    width: 19,
                    height: 19,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: Color(0xCC1B1B1B),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 12,
                      color: AppColors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Adds another angle next to the thumbnails.
class _AddAngleTile extends StatelessWidget {
  const _AddAngleTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _DashedBorderPainter(color: AppColors.line),
      child: GestureDetector(
        key: const ValueKey('shop-photo-add'),
        onTap: onTap,
        child: const SizedBox(
          width: 58,
          height: 58,
          child: Icon(
            Icons.add_a_photo_outlined,
            size: 20,
            color: AppColors.flame,
          ),
        ),
      ),
    );
  }
}

class _PhotoPreview extends StatelessWidget {
  const _PhotoPreview({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.network(
        url,
        key: const ValueKey('shop-photo-preview'),
        // No explicit width: the dialog measures intrinsic widths, and an
        // infinite one fails that pass. The card's SizedBox is tight already.
        fit: BoxFit.cover,
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : Container(
                color: AppColors.canvas,
                alignment: Alignment.center,
                child: const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.flame,
                  ),
                ),
              ),
        errorBuilder: (_, _, _) => Container(
          color: AppColors.canvas,
          alignment: Alignment.center,
          child: const Icon(
            Icons.broken_image_outlined,
            size: 26,
            color: AppColors.inkFaint,
          ),
        ),
      ),
    );
  }
}

class _Dropzone extends StatelessWidget {
  const _Dropzone({required this.strings, required this.uploading});

  final MarketStrings strings;
  final bool uploading;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorderPainter(color: AppColors.line),
      child: Container(
        key: const ValueKey('shop-photo-dropzone'),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: const BoxDecoration(
                color: AppColors.flameSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.add_a_photo_outlined,
                size: 20,
                color: AppColors.flame,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              uploading ? strings.uploadingPhoto : strings.tapToUploadPhoto,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              strings.photoHint,
              textAlign: TextAlign.center,
              style: AppText.label.copyWith(fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rounded dashed outline for the empty photo dropzone. One flat Paint and a
/// finite loop, so it never animates and tests can settle.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color});

  final Color color;

  static const double _radius = 14;
  static const double _dash = 6;
  static const double _gap = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(_radius),
        ),
      );
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + _dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.keyName,
    this.numeric = false,
  });

  final TextEditingController controller;
  final String label;
  final String keyName;
  final bool numeric;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: ValueKey(keyName),
      controller: controller,
      keyboardType: numeric ? TextInputType.number : TextInputType.text,
      inputFormatters: numeric
          ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]
          : null,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: AppColors.ink,
      ),
      decoration: InputDecoration(labelText: label, isDense: true),
    );
  }
}
