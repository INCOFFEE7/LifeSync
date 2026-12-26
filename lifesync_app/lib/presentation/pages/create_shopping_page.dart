import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lifesync_app/core/providers/core_providers.dart';
import 'package:lifesync_app/core/utils/translations.dart';
import 'package:lifesync_app/domain/entities/shopping_item.dart';
import 'package:lifesync_app/presentation/providers/localization_provider.dart';
import 'package:lifesync_app/presentation/providers/shopping_providers.dart';
import 'package:lifesync_app/presentation/widgets/calculator_input_dialog.dart';
import 'package:lifesync_app/presentation/widgets/ls_design.dart';

Future<void> showCreateShoppingSheet(
  BuildContext context, {
  ShoppingItem? existingItem,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: FractionallySizedBox(
        heightFactor: 0.9,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: CreateShoppingPage(
            existingItem: existingItem,
            isSheet: true,
          ),
        ),
      ),
    ),
  );
}

Future<void> showManageShoppingCategoriesSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: const _ManageShoppingCategoriesSheet(),
    ),
  );
}

class CreateShoppingPage extends ConsumerStatefulWidget {
  final ShoppingItem? existingItem;
  final bool isSheet;

  const CreateShoppingPage({
    super.key,
    this.existingItem,
    this.isSheet = false,
  });

  @override
  ConsumerState<CreateShoppingPage> createState() => _CreateShoppingPageState();
}

class _CreateShoppingPageState extends ConsumerState<CreateShoppingPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _notesController = TextEditingController();
  final _purchasedByController = TextEditingController();
  final _locationController = TextEditingController();
  final _priceController = TextEditingController();
  final _realizationController = TextEditingController();

  double _price = 0.0;
  double? _realizationPrice;
  String _selectedCategory = kDefaultShoppingCategories.first;

  bool get _isReadOnly =>
      widget.existingItem != null && widget.existingItem!.isChecked;

  @override
  void initState() {
    super.initState();
    if (widget.existingItem != null) {
      final item = widget.existingItem!;
      _nameController.text = item.name;
      _notesController.text = item.notes ?? '';
      _purchasedByController.text = item.purchasedBy ?? '';
      _locationController.text = item.location ?? '';
      _price = item.price;
      _realizationPrice = item.realizationPrice;
      if (item.category != null && item.category!.trim().isNotEmpty) {
        _selectedCategory = item.category!.trim();
      }
      if (_price > 0) {
        _priceController.text =
            NumberFormat('#,###', 'id_ID').format(_price.toInt());
      }
      if (_realizationPrice != null && _realizationPrice! > 0) {
        _realizationController.text =
            NumberFormat('#,###', 'id_ID').format(_realizationPrice!.toInt());
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _notesController.dispose();
    _purchasedByController.dispose();
    _locationController.dispose();
    _priceController.dispose();
    _realizationController.dispose();
    super.dispose();
  }

  Future<void> _saveShoppingItem() async {
    if (_isReadOnly) return;
    if (!_formKey.currentState!.validate()) return;

    final name = _nameController.text.trim();

    final dbService = ref.read(databaseServiceProvider);
    if (!kIsWeb) {
      await dbService.db.writeTxn(() async {
        if (widget.existingItem == null) {
          final newItem = ShoppingItem()
            ..name = name
            ..isChecked = false
            ..category = _selectedCategory
            ..price = _price
            ..realizationPrice = _realizationPrice
            ..notes = _notesController.text.trim().isEmpty
                ? null
                : _notesController.text.trim()
            ..purchasedBy = _purchasedByController.text.trim().isEmpty
                ? null
                : _purchasedByController.text.trim()
            ..location = _locationController.text.trim().isEmpty
                ? null
                : _locationController.text.trim()
            ..createdAt = DateTime.now()
            ..updatedAt = DateTime.now();
          await dbService.db.shoppingItems.put(newItem);
        } else {
          final item = widget.existingItem!;
          item.name = name;
          item.category = _selectedCategory;
          item.price = _price;
          item.realizationPrice = _realizationPrice;
          item.notes = _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim();
          item.purchasedBy = _purchasedByController.text.trim().isEmpty
              ? null
              : _purchasedByController.text.trim();
          item.location = _locationController.text.trim().isEmpty
              ? null
              : _locationController.text.trim();
          item.updatedAt = DateTime.now();
          await dbService.db.shoppingItems.put(item);
        }
      });
      ref.invalidate(shoppingItemsProvider);
    }

    if (mounted) {
      showLsToast(
        context,
        'Item belanja "$name" berhasil disimpan!',
        type: LsToastType.success,
      );
      Navigator.pop(context);
    }
  }

  InputDecoration _deco(BuildContext context, String label,
      {String? hint, String? prefixText, Widget? suffixIcon}) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: w));
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefixText,
      suffixIcon: suffixIcon,
      labelStyle: TextStyle(
          color: LsColors.mute(context),
          fontWeight: FontWeight.w500,
          fontSize: 13),
      filled: true,
      fillColor: LsColors.paper(context),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: border(LsColors.line(context)),
      enabledBorder: border(LsColors.line(context)),
      focusedBorder: border(LsColors.brand, 1.8),
      errorBorder: border(LsColors.expense),
      focusedErrorBorder: border(LsColors.expense, 1.8),
    );
  }

  Widget _section(BuildContext context, String title, IconData icon,
      Color color, List<Widget> children) {
    return LsCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    shape: BoxShape.circle),
                child: Icon(icon, size: 14, color: color),
              ),
              const SizedBox(width: 8),
              LsEyebrow(title),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(localeProvider).languageCode;
    final currencyFmt = NumberFormat('#,###', 'id_ID');
    final savedCategories = ref.watch(shoppingCategoriesProvider);
    final categories = savedCategories.contains(_selectedCategory)
        ? savedCategories
        : [_selectedCategory, ...savedCategories];
    final titleText = _isReadOnly
        ? AppTranslations.get(lang, 'detail_item_belanja')
        : (widget.existingItem == null
            ? AppTranslations.get(lang, 'tambah_item_belanja')
            : AppTranslations.get(lang, 'edit_item_belanja'));

    return Scaffold(
      backgroundColor: LsColors.paper(context),
      appBar: widget.isSheet
          ? null
          : AppBar(
              title: Text(
                titleText,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: LsColors.ink(context)),
              ),
              backgroundColor: LsColors.surface(context),
              surfaceTintColor: LsColors.surface(context),
              elevation: 0,
              scrolledUnderElevation: 0,
              shape: Border(bottom: BorderSide(color: LsColors.line(context))),
            ),
      body: Column(
        children: [
          if (widget.isSheet)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              decoration: BoxDecoration(
                color: LsColors.surface(context),
                border:
                    Border(bottom: BorderSide(color: LsColors.line(context))),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: LsColors.line(context),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          titleText,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: LsColors.ink(context),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(context),
                        tooltip: AppTranslations.get(lang, 'tutup'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isReadOnly) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: LsColors.income.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: LsColors.income.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle,
                                color: LsColors.income, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Item belanja ini sudah dibeli pada ${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(widget.existingItem!.purchaseDate ?? widget.existingItem!.updatedAt)} (Read-Only).',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: LsColors.income,
                                    fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // ── 1. Informasi Barang & Kategori ──
                    _section(
                        context,
                        AppTranslations.get(lang, 'informasi_barang'),
                        Icons.shopping_basket_rounded,
                        LsColors.brand, [
                      TextFormField(
                        controller: _nameController,
                        enabled: !_isReadOnly,
                        decoration: _deco(context,
                            '${AppTranslations.get(lang, 'nama_barang')} *',
                            hint: 'Misal: Beras 5kg, Minyak Goreng, Sabun'),
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: LsColors.ink(context)),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty)
                            return 'Nama barang tidak boleh kosong';
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: _isReadOnly
                                  ? null
                                  : () async {
                                      final picked =
                                          await showLsOptionsSheet<String>(
                                        context: context,
                                        title: AppTranslations.get(
                                            lang, 'kategori_kebutuhan'),
                                        subtitle:
                                            'Pilih kategori barang belanjaan',
                                        headerIcon: Icons.category_outlined,
                                        selectedValue: _selectedCategory,
                                        options: categories
                                            .map(
                                              (c) => LsOptionItem<String>(
                                                value: c,
                                                title: c,
                                                icon:
                                                    Icons.shopping_bag_outlined,
                                                iconColor: LsColors.brand,
                                              ),
                                            )
                                            .toList(),
                                      );
                                      if (picked != null && mounted) {
                                        setState(
                                            () => _selectedCategory = picked);
                                      }
                                    },
                              child: InputDecorator(
                                decoration: _deco(
                                    context,
                                    AppTranslations.get(
                                        lang, 'kategori_kebutuhan')),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _selectedCategory,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: LsColors.ink(context),
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      color: _isReadOnly
                                          ? LsColors.mute(context)
                                          : LsColors.brand,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (!_isReadOnly) ...[
                            const SizedBox(width: 8),
                            IconButton.outlined(
                              onPressed: () async {
                                final before =
                                    ref.read(shoppingCategoriesProvider);
                                await showManageShoppingCategoriesSheet(
                                    context);
                                if (!mounted) return;
                                final after =
                                    ref.read(shoppingCategoriesProvider);
                                if (!after.contains(_selectedCategory) &&
                                    after.isNotEmpty) {
                                  setState(
                                      () => _selectedCategory = after.first);
                                } else if (after.length > before.length) {
                                  final added = after.firstWhere(
                                    (c) => !before.contains(c),
                                    orElse: () => _selectedCategory,
                                  );
                                  setState(() => _selectedCategory = added);
                                }
                              },
                              tooltip:
                                  AppTranslations.get(lang, 'kelola_kategori'),
                              style: IconButton.styleFrom(
                                minimumSize: const Size(48, 48),
                                side: BorderSide(color: LsColors.line(context)),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(
                                Icons.tune_rounded,
                                color: LsColors.brand,
                                size: 20,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ]),
                    const SizedBox(height: 10),

                    // ── 2. Harga Estimasi & Realisasi ──
                    _section(
                        context,
                        AppTranslations.get(lang, 'harga_section'),
                        Icons.attach_money_rounded,
                        LsColors.income, [
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _priceController,
                              readOnly: true,
                              onTap: _isReadOnly
                                  ? null
                                  : () async {
                                      final val =
                                          await showCalculatorInputDialog(
                                        context: context,
                                        title: 'Input Harga Estimasi',
                                        initialValue: _price,
                                      );
                                      if (val != null) {
                                        setState(() {
                                          _price = val;
                                          _priceController.text = currencyFmt
                                              .format(_price.toInt());
                                        });
                                      }
                                    },
                              decoration: _deco(
                                context,
                                '${AppTranslations.get(lang, 'harga_estimasi')} (Rp)',
                                prefixText: 'Rp ',
                                suffixIcon: Icon(Icons.calculate,
                                    color: _isReadOnly
                                        ? LsColors.mute(context)
                                        : LsColors.brand),
                              ),
                              style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  color: _isReadOnly
                                      ? LsColors.mute(context)
                                      : LsColors.brand),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _realizationController,
                              readOnly: true,
                              onTap: _isReadOnly
                                  ? null
                                  : () async {
                                      final val =
                                          await showCalculatorInputDialog(
                                        context: context,
                                        title: 'Input Harga Realisasi',
                                        initialValue:
                                            _realizationPrice ?? _price,
                                      );
                                      if (val != null) {
                                        setState(() {
                                          _realizationPrice = val;
                                          _realizationController.text =
                                              currencyFmt.format(val.toInt());
                                        });
                                      }
                                    },
                              decoration: _deco(
                                context,
                                '${AppTranslations.get(lang, 'harga_realisasi')} (Rp)',
                                prefixText: 'Rp ',
                                suffixIcon: Icon(Icons.calculate,
                                    color: _isReadOnly
                                        ? LsColors.mute(context)
                                        : LsColors.income),
                              ),
                              style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  color: _isReadOnly
                                      ? LsColors.mute(context)
                                      : LsColors.income),
                            ),
                          ),
                        ],
                      ),
                    ]),
                    const SizedBox(height: 10),

                    // ── 3. Pembelian & Toko ──
                    _section(
                        context,
                        AppTranslations.get(lang, 'pembelian_toko'),
                        Icons.storefront_rounded,
                        LsColors.violet, [
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _locationController,
                              enabled: !_isReadOnly,
                              decoration: _deco(context,
                                  AppTranslations.get(lang, 'tempat_toko'),
                                  hint: 'e.g. Supermarket, Pasar'),
                              style: TextStyle(
                                  fontSize: 13.5, color: LsColors.ink(context)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _purchasedByController,
                              enabled: !_isReadOnly,
                              decoration: _deco(context,
                                  AppTranslations.get(lang, 'dibeli_oleh'),
                                  hint: 'e.g. Ibu, Ayah'),
                              style: TextStyle(
                                  fontSize: 13.5, color: LsColors.ink(context)),
                            ),
                          ),
                        ],
                      ),
                    ]),
                    const SizedBox(height: 10),

                    // ── 4. Catatan ──
                    _section(
                        context,
                        AppTranslations.get(lang, 'catatan_tambahan'),
                        Icons.notes_rounded,
                        LsColors.mute(context), [
                      TextFormField(
                        controller: _notesController,
                        enabled: !_isReadOnly,
                        maxLines: 2,
                        decoration: _deco(context,
                            AppTranslations.get(lang, 'catatan_opsional'),
                            hint: 'e.g. Beli merk Sania jika ada'),
                        style: TextStyle(
                            fontSize: 13.5, color: LsColors.ink(context)),
                      ),
                    ]),
                    const SizedBox(height: 20),

                    if (!_isReadOnly)
                      FilledButton.icon(
                        onPressed: _saveShoppingItem,
                        style: FilledButton.styleFrom(
                          backgroundColor: LsColors.brand,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(Icons.save_rounded, size: 18),
                        label: Text(AppTranslations.get(lang, 'simpan_barang'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 15)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ManageShoppingCategoriesSheet extends ConsumerStatefulWidget {
  const _ManageShoppingCategoriesSheet();

  @override
  ConsumerState<_ManageShoppingCategoriesSheet> createState() =>
      _ManageShoppingCategoriesSheetState();
}

class _ManageShoppingCategoriesSheetState
    extends ConsumerState<_ManageShoppingCategoriesSheet> {
  final _addController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _addController.dispose();
    super.dispose();
  }

  Future<void> _addCategory() async {
    final err = await ref
        .read(shoppingCategoriesProvider.notifier)
        .addCategory(_addController.text);
    if (!mounted) return;
    if (err != null) {
      setState(() => _errorText = err);
      return;
    }
    _addController.clear();
    setState(() => _errorText = null);
  }

  Future<void> _renameCategory(String oldName) async {
    final ctrl = TextEditingController(text: oldName);
    String? dialogError;
    final renamed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Edit Kategori',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Nama kategori baru',
              errorText: dialogError,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                final err = await ref
                    .read(shoppingCategoriesProvider.notifier)
                    .renameCategory(
                      oldName,
                      ctrl.text,
                      ref.read(databaseServiceProvider),
                    );
                if (!ctx.mounted) return;
                if (err != null) {
                  setDialogState(() => dialogError = err);
                  return;
                }
                ref.invalidate(shoppingItemsProvider);
                Navigator.pop(ctx, true);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (renamed == true && mounted) {
      showLsToast(
        context,
        'Kategori & item terkait berhasil diperbarui.',
        type: LsToastType.success,
      );
    }
  }

  Future<void> _deleteCategory(String name, int usageCount) async {
    if (usageCount > 0) {
      final goEdit = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Kategori Sedang Dipakai',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          content: Text(
            'Kategori "$name" sedang dipakai oleh $usageCount barang belanja sehingga tidak bisa dihapus.\n\n'
            'Silakan edit nama kategori ini atau ganti kategori pada barang yang menggunakannya terlebih dahulu.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Tutup'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Edit Kategori'),
            ),
          ],
        ),
      );
      if (goEdit == true && mounted) {
        await _renameCategory(name);
      }
      return;
    }

    final confirm = await showLsConfirmDialog(
      context: context,
      title: 'Hapus Kategori?',
      message:
          'Kategori "$name" tidak dipakai oleh barang mana pun. Hapus sekarang?',
      confirmLabel: 'Hapus',
      cancelLabel: 'Batal',
      isDanger: true,
    );
    if (confirm != true || !mounted) return;

    await ref.read(shoppingCategoriesProvider.notifier).deleteCategory(name);
    if (mounted) {
      showLsToast(
        context,
        'Kategori "$name" dihapus.',
        type: LsToastType.success,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(shoppingCategoriesProvider);
    final items = ref.watch(shoppingItemsProvider).valueOrNull ?? const [];
    final notifier = ref.read(shoppingCategoriesProvider.notifier);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.78,
      ),
      decoration: BoxDecoration(
        color: LsColors.surface(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: LsColors.line(context),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.category_outlined, color: LsColors.brand),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Kelola Kategori Belanja',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: LsColors.ink(context),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _addController,
                    onSubmitted: (_) => _addCategory(),
                    decoration: InputDecoration(
                      hintText: 'Tambah kategori baru...',
                      errorText: _errorText,
                      isDense: true,
                      filled: true,
                      fillColor: LsColors.paper(context),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: LsColors.line(context)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _addCategory,
                  style: FilledButton.styleFrom(
                    backgroundColor: LsColors.brand,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Tambah'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              itemCount: categories.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (context, index) {
                final cat = categories[index];
                final usage = notifier.countUsage(cat, items);
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: LsColors.paper(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: LsColors.line(context)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cat,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                                color: LsColors.ink(context),
                              ),
                            ),
                            Text(
                              usage == 0
                                  ? 'Belum dipakai'
                                  : 'Dipakai $usage barang',
                              style: TextStyle(
                                fontSize: 11,
                                color: usage == 0
                                    ? LsColors.mute(context)
                                    : LsColors.brand,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        tooltip: 'Edit Kategori',
                        onPressed: () => _renameCategory(cat),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: usage == 0
                              ? LsColors.expense
                              : LsColors.mute(context),
                        ),
                        tooltip: usage == 0
                            ? 'Hapus Kategori'
                            : 'Tidak bisa dihapus (sedang dipakai)',
                        onPressed: () => _deleteCategory(cat, usage),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
