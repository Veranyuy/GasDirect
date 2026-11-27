import 'package:flutter/material.dart';

import '../../l10n/admin_strings.dart';
import '../../models/gas_product.dart';
import '../../models/shop_item.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/admin/admin_ui.dart';
import '../../widgets/shop_item_image.dart';
import 'admin_shop_item_editor.dart';

/// Inline price, stock and availability editing for the two catalogues, plus
/// the full item form (photo, category, bilingual name) for shop extras.
class AdminCatalogueTab extends StatefulWidget {
  const AdminCatalogueTab({super.key});

  @override
  State<AdminCatalogueTab> createState() => _AdminCatalogueTabState();
}

class _AdminCatalogueTabState extends State<AdminCatalogueTab> {
  List<GasProduct> _products = const [];
  List<ShopItem> _items = const [];
  bool _loading = true;
  String? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  Future<void> _load() async {
    final gateway = GazScope.of(context).admin;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final products = await gateway.fetchProducts();
      final items = await gateway.fetchShopItems();
      if (!mounted) return;
      setState(() {
        _products = products;
        _items = items;
        _loading = false;
      });
    } catch (error) {
      debugPrint('GazDirect: admin catalogue load failed ($error)');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<void> Function() action) async {
    final s = AdminStrings(GazScope.of(context).language);
    try {
      await action();
      if (!mounted) return;
      _snack(s.saved);
    } catch (error) {
      debugPrint('GazDirect: admin catalogue write failed ($error)');
      if (!mounted) return;
      _snack(s.saveFailed);
    }
  }

  Future<void> _productPrice(GasProduct product, int price) => _run(() async {
        await GazScope.of(context).admin.updateProductPrice(product.id, price);
        if (!mounted) return;
        setState(() {
          _products = [
            for (final row in _products)
              row.id == product.id ? row.copyWith(priceFcfa: price) : row,
          ];
        });
      });

  Future<void> _productAvailable(GasProduct product, bool value) =>
      _run(() async {
        await GazScope.of(context).admin.setProductAvailable(product.id, value);
        if (!mounted) return;
        setState(() {
          _products = [
            for (final row in _products)
              row.id == product.id ? row.copyWith(isAvailable: value) : row,
          ];
        });
      });

  Future<void> _itemPrice(ShopItem item, int price) => _run(() async {
        await GazScope.of(context).admin.updateShopItemPrice(item.id, price);
        if (!mounted) return;
        setState(() {
          _items = [
            for (final row in _items)
              row.id == item.id ? row.copyWith(priceFcfa: price) : row,
          ];
        });
      });

  Future<void> _itemStock(ShopItem item, int stock) => _run(() async {
        await GazScope.of(context).admin.updateShopStock(item.id, stock);
        if (!mounted) return;
        setState(() {
          _items = [
            for (final row in _items)
              row.id == item.id ? row.copyWith(stockQty: stock) : row,
          ];
        });
      });

  Future<void> _itemAvailable(ShopItem item, bool value) => _run(() async {
        await GazScope.of(context).admin.setShopItemAvailable(item.id, value);
        if (!mounted) return;
        setState(() {
          _items = [
            for (final row in _items)
              row.id == item.id ? row.copyWith(isAvailable: value) : row,
          ];
        });
      });

  /// New items go after the current catalogue so they never jump the shelf.
  int get _nextSortOrder {
    var highest = 0;
    for (final item in _items) {
      if (item.sortOrder > highest) highest = item.sortOrder;
    }
    return highest + 10;
  }

  void _apply(ShopItem saved) {
    final index = _items.indexWhere((row) => row.id == saved.id);
    setState(() {
      _items = index >= 0
          ? (List.of(_items)..[index] = saved)
          : (List.of(_items)..add(saved));
    });
  }

  Future<void> _editItem([ShopItem? item]) async {
    final state = GazScope.of(context);
    final s = AdminStrings(state.language);
    final saved = await showDialog<ShopItem>(
      context: context,
      builder: (_) => AdminShopItemEditor(
        strings: s,
        gateway: state.admin,
        item: item,
        sortOrder: item == null ? _nextSortOrder : item.sortOrder,
        onImageUpdated: (updated) {
          if (mounted) _apply(updated);
        },
      ),
    );
    if (saved == null || !mounted) return;
    _apply(saved);
    _snack(s.itemSaved);
  }

  @override
  Widget build(BuildContext context) {
    final s = AdminStrings(GazScope.of(context).language);
    if (_loading) return const AdminLoading();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      children: [
        AdminSectionHeader(title: s.stockTitle),
        if (_error != null)
          AdminErrorView(message: s.loadFailed, retryLabel: s.retry, onRetry: _load)
        else ...[
          Text(s.cylindersSection, style: AppText.cardTitle),
          const SizedBox(height: 8),
          for (final product in _products)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ProductRow(
                product: product,
                strings: s,
                onPrice: (value) => _productPrice(product, value),
                onAvailable: (value) => _productAvailable(product, value),
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: Text(s.shopSection, style: AppText.cardTitle)),
              TextButton.icon(
                key: const ValueKey('admin-shop-add'),
                onPressed: () => _editItem(),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: Text(s.addShopItem),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.flame,
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          if (_items.isEmpty)
            AdminEmptyView(
              message: s.shopSection,
              icon: Icons.storefront_outlined,
            )
          else
            for (final item in _items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ShopRow(
                  item: item,
                  strings: s,
                  onEdit: () => _editItem(item),
                  onPrice: (value) => _itemPrice(item, value),
                  onStock: (value) => _itemStock(item, value),
                  onAvailable: (value) => _itemAvailable(item, value),
                ),
              ),
        ],
      ],
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({
    required this.product,
    required this.strings,
    required this.onPrice,
    required this.onAvailable,
  });

  final GasProduct product;
  final AdminStrings strings;
  final ValueChanged<int> onPrice;
  final ValueChanged<bool> onAvailable;

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${product.brand} (${product.sizeLabel})',
                      style: AppText.cardTitle,
                    ),
                    Text(
                      product.isAvailable ? strings.available : strings.unavailable,
                      style: AppText.label.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
              Switch(
                key: ValueKey('admin-product-available-${product.id}'),
                value: product.isAvailable,
                onChanged: onAvailable,
              ),
            ],
          ),
          const SizedBox(height: 4),
          AdminNumberField(
            fieldKey: ValueKey('admin-product-price-${product.id}'),
            value: product.priceFcfa,
            label: strings.price,
            onSaved: onPrice,
            invalidMessage: strings.invalidPrice,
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
    required this.onPrice,
    required this.onStock,
    required this.onAvailable,
  });

  final ShopItem item;
  final AdminStrings strings;
  final VoidCallback onEdit;
  final ValueChanged<int> onPrice;
  final ValueChanged<int> onStock;
  final ValueChanged<bool> onAvailable;

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShopItemImage(item: item, size: 44),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.isFrench ? item.nameFr : item.nameEn,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.cardTitle.copyWith(fontSize: 13),
                    ),
                    const SizedBox(height: 3),
                    AdminChip(label: strings.shopCategoryLabel(item.category)),
                    const SizedBox(height: 3),
                    Text(
                      '${strings.stockQty}: ${item.stockQty}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.label.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
              Switch(
                key: ValueKey('admin-shop-available-${item.id}'),
                value: item.isAvailable,
                onChanged: onAvailable,
              ),
              IconButton(
                key: ValueKey('admin-shop-edit-${item.id}'),
                onPressed: onEdit,
                tooltip: strings.editShopItem,
                icon: const Icon(Icons.edit_outlined, size: 18),
                color: AppColors.inkMuted,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              AdminNumberField(
                fieldKey: ValueKey('admin-shop-price-${item.id}'),
                value: item.priceFcfa,
                label: strings.price,
                onSaved: onPrice,
                invalidMessage: strings.invalidPrice,
                width: 140,
              ),
              AdminNumberField(
                fieldKey: ValueKey('admin-shop-stock-${item.id}'),
                value: item.stockQty,
                label: strings.stockQty,
                suffixText: '',
                minValue: 0,
                onSaved: onStock,
                invalidMessage: strings.invalidStock,
                width: 120,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
