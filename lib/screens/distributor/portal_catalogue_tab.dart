import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../l10n/market_strings.dart';
import '../../models/distributor.dart';
import '../../models/gas_product.dart';
import '../../models/shop_item.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/market_ui.dart';
import '../../widgets/shop_item_image.dart';

/// The depot's own catalogue: cylinder refill prices and shop items with
/// photos and stock. Every write is scoped to this distributor.
class PortalCatalogueTab extends StatefulWidget {
  const PortalCatalogueTab({super.key, required this.depot});

  final Distributor depot;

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

  Future<void> _load() async {
    final api = GazScope.of(context).distributorApi;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final products = await api.products(widget.depot.id);
      final shopItems = await api.shopItems(widget.depot.id);
      if (!mounted) return;
      setState(() {
        _products = products;
        _shopItems = shopItems;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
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
    final draft = await showDialog<_ShopDraft>(
      context: context,
      builder: (_) => _ShopDialog(
        item: item,
        strings: _strings,
        upload: (bytes, name) =>
            GazScope.of(context).distributorApi.uploadShopImage(
                  bytes: bytes,
                  fileName: name,
                ),
      ),
    );
    if (draft == null || !mounted) return;
    try {
      await GazScope.of(context).distributorApi.saveShopItem(
            id: item?.id,
            distributorId: widget.depot.id,
            nameEn: draft.nameEn,
            nameFr: draft.nameFr,
            category: draft.category,
            priceFcfa: draft.price,
            stockQty: draft.stock,
            isAvailable: draft.available,
            imageUrl: draft.imageUrl,
            sortOrder: item?.sortOrder ?? 0,
          );
      _toast(_strings.saved);
      await _load();
    } catch (_) {
      _toast(_strings.saveFailed);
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
    this.imageUrl,
  });

  final String nameEn;
  final String nameFr;
  final String category;
  final int price;
  final int stock;
  final bool available;
  final String? imageUrl;
}

class _ShopDialog extends StatefulWidget {
  const _ShopDialog({
    required this.strings,
    required this.upload,
    this.item,
  });

  final MarketStrings strings;
  final ShopItem? item;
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
  String? _imageUrl;
  bool _uploading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _imageUrl = widget.item?.imageUrl;
  }

  @override
  void dispose() {
    _nameEn.dispose();
    _nameFr.dispose();
    _price.dispose();
    _stock.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final strings = widget.strings;
    setState(() => _uploading = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        setState(() => _error = strings.saveFailed);
        return;
      }
      final url = await widget.upload(bytes, picked.name);
      if (!mounted) return;
      setState(() => _imageUrl = url);
    } catch (_) {
      if (mounted) setState(() => _error = strings.saveFailed);
    } finally {
      if (mounted) setState(() => _uploading = false);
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
        imageUrl: _imageUrl,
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
            Row(
              children: [
                SizedBox(
                  width: 44,
                  height: 44,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: _imageUrl == null || _imageUrl!.isEmpty
                        ? Container(
                            color: AppColors.canvas,
                            child: const Icon(
                              Icons.image_outlined,
                              size: 18,
                              color: AppColors.inkFaint,
                            ),
                          )
                        : Image.network(
                            _imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              color: AppColors.canvas,
                              child: const Icon(
                                Icons.image_outlined,
                                size: 18,
                                color: AppColors.inkFaint,
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('shop-pick-photo'),
                    onPressed: _uploading ? null : _pickPhoto,
                    child: Text(
                      _uploading ? strings.uploadingPhoto : strings.choosePhoto,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                ),
              ],
            ),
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
