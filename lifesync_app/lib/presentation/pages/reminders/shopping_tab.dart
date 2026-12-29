part of '../reminders_page.dart';

extension _RemindersShoppingTab on _RemindersPageState {
  // â”€â”€ Tab Belanja â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _buildShoppingFilterIcon() {
    return _buildIconFilterButton<String>(
      value: _shoppingFilterMode,
      icon: _shoppingFilterMode == 'unbought'
          ? Icons.radio_button_unchecked
          : (_shoppingFilterMode == 'bought'
              ? Icons.check_circle_outline
              : Icons.shopping_bag_outlined),
      color: _shoppingFilterMode == 'bought' ? LsColors.income : LsColors.amber,
      isHighlighted: _shoppingFilterMode != 'all',
      tooltip: 'Status Belanja',
      options: const [
        LsDropdownOption(
            value: 'unbought',
            label: 'Belum Dibeli',
            icon: Icons.radio_button_unchecked),
        LsDropdownOption(
            value: 'bought',
            label: 'Sudah Dibeli',
            icon: Icons.check_circle_outline),
        LsDropdownOption(
            value: 'all',
            label: 'Semua Belanja',
            icon: Icons.shopping_bag_outlined),
      ],
      onSelected: (val) => _update(() {
        _shoppingFilterMode = val;
        if (val == 'bought') {
          _purchasedExpanded = true;
        }
      }),
    );
  }

  Widget _buildShoppingCategoryFilterIcon(List<ShoppingItem> allItems) {
    final savedCategories = ref.watch(shoppingCategoriesProvider);
    final categorySet = <String>{...savedCategories};
    for (final item in allItems) {
      final c = item.category?.trim();
      if (c != null && c.isNotEmpty) categorySet.add(c);
    }
    final categories = categorySet.toList();
    final counts = <String, int>{};
    for (final item in allItems) {
      if (item.deleted) continue;
      final c = item.category?.trim();
      if (c != null && c.isNotEmpty) {
        counts[c] = (counts[c] ?? 0) + 1;
      }
    }
    final activeCategory = _shoppingCategoryFilter != 'all' &&
            !categorySet.contains(_shoppingCategoryFilter)
        ? 'all'
        : _shoppingCategoryFilter;

    return _buildIconFilterButton<String>(
      value: activeCategory,
      icon: Icons.category_outlined,
      color: activeCategory == 'all' ? LsColors.mute(context) : LsColors.brand,
      isHighlighted: activeCategory != 'all',
      tooltip: 'Filter Kategori',
      options: [
        LsDropdownOption(
          value: 'all',
          label: 'Semua Kategori (${allItems.where((i) => !i.deleted).length})',
          icon: Icons.all_inclusive_rounded,
        ),
        for (final cat in categories)
          LsDropdownOption(
            value: cat,
            label: '$cat (${counts[cat] ?? 0})',
            icon: Icons.label_outline_rounded,
          ),
        const LsDropdownOption(
          value: '__manage__',
          label: 'Kelola Kategori...',
          icon: Icons.tune_rounded,
        ),
      ],
      onSelected: (val) {
        if (val == '__manage__') {
          showManageShoppingCategoriesSheet(context);
          return;
        }
        _update(() => _shoppingCategoryFilter = val);
      },
    );
  }

  Widget _buildShoppingTab(
      AsyncValue<List<ShoppingItem>> shoppingAsync, NumberFormat fmt) {
    final allShoppingItems = (shoppingAsync.valueOrNull ?? const [])
        .where((i) => !i.deleted)
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _shoppingSearchController,
                  onChanged: (val) =>
                      _update(() => _shoppingSearchQuery = val.trim()),
                  decoration: InputDecoration(
                    hintText: AppTranslations.get(
                        ref.watch(localeProvider).languageCode, 'cari_belanja'),
                    hintStyle:
                        TextStyle(fontSize: 13, color: LsColors.mute(context)),
                    prefixIcon: const Icon(Icons.search,
                        size: 20, color: LsColors.brand),
                    suffixIcon: _shoppingSearchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _shoppingSearchController.clear();
                              FocusScope.of(context).unfocus();
                              _update(() => _shoppingSearchQuery = '');
                            },
                          )
                        : null,
                    isDense: true,
                    filled: true,
                    fillColor: LsColors.surface(context),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: LsColors.line(context)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: LsColors.line(context)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildShoppingCategoryFilterIcon(allShoppingItems),
              const SizedBox(width: 6),
              _buildShoppingFilterIcon(),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: LsHintCard(
            title: lang == 'en' ? 'Shopping Guide' : 'Panduan Daftar Belanja',
            lines: [
              lang == 'en'
                  ? '• Check an item to record its actual price without overwriting the estimate.'
                  : '• Centang barang untuk mencatat Harga Realisasi tanpa menimpa Estimasi.',
              lang == 'en'
                  ? '• Use top-right icons to filter by category/status or manage categories.'
                  : '• Gunakan ikon kanan atas untuk filter kategori/status & Kelola Kategori.',
            ],
          ),
        ),
        Expanded(
          child: shoppingAsync.when(
            data: (items) {
              final activeItems = items.where((i) => !i.deleted).toList();
              final searched = activeItems.where((item) {
                if (_shoppingCategoryFilter != 'all') {
                  final cat = (item.category ?? '').trim().toLowerCase();
                  if (cat != _shoppingCategoryFilter.trim().toLowerCase()) {
                    return false;
                  }
                }
                if (_shoppingSearchQuery.isNotEmpty) {
                  final q = _shoppingSearchQuery.toLowerCase();
                  final matchName = item.name.toLowerCase().contains(q);
                  final matchCat =
                      (item.category ?? '').toLowerCase().contains(q);
                  final matchLoc =
                      (item.location ?? '').toLowerCase().contains(q);
                  if (!matchName && !matchCat && !matchLoc) return false;
                }
                return true;
              }).toList();

              final filtered = searched.where((i) {
                if (_shoppingFilterMode == 'unbought') return !i.isChecked;
                if (_shoppingFilterMode == 'bought') return i.isChecked;
                return true;
              }).toList();

              if (filtered.isEmpty) {
                return _emptyState(Icons.shopping_cart_outlined,
                    'Belum ada pengingat belanja.');
              }

              final pending = filtered.where((i) => !i.isChecked).toList();
              final bought = filtered.where((i) => i.isChecked).toList();

              Widget buildSectionHeader({
                required String title,
                required int count,
                required Color color,
                required IconData icon,
                required bool expanded,
                required VoidCallback onToggle,
              }) {
                return LsCard(
                  onTap: onToggle,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, size: 18, color: color),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: LsColors.ink(context),
                          ),
                        ),
                      ),
                      LsChip(
                        '$count ${AppTranslations.get(lang, 'barang_unit')}',
                        color: color,
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        expanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: LsColors.mute(context),
                      ),
                    ],
                  ),
                );
              }

              // Mode filter spesifik (Belum Dibeli / Sudah Dibeli): langsung flat list tanpa header bertumpuk
              if (_shoppingFilterMode == 'unbought') {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                  children: [
                    for (final item in pending) _buildShoppingRow(item, fmt),
                  ],
                );
              }
              if (_shoppingFilterMode == 'bought') {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                  children: [
                    for (final item in bought) _buildShoppingRow(item, fmt),
                  ],
                );
              }

              // Mode 'Semua Belanja': dua seksi simetris yang sama-sama collapsible
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                children: [
                  if (pending.isNotEmpty) ...[
                    buildSectionHeader(
                      title: AppTranslations.get(lang, 'belum_dibeli_count'),
                      count: pending.length,
                      color: LsColors.amber,
                      icon: Icons.shopping_cart_outlined,
                      expanded: _pendingExpanded,
                      onToggle: () =>
                          _update(() => _pendingExpanded = !_pendingExpanded),
                    ),
                    if (_pendingExpanded) ...[
                      const SizedBox(height: 10),
                      for (final item in pending) _buildShoppingRow(item, fmt),
                    ],
                  ],
                  if (pending.isNotEmpty && bought.isNotEmpty)
                    const SizedBox(height: 10),
                  if (bought.isNotEmpty) ...[
                    buildSectionHeader(
                      title: lang == 'en'
                          ? 'Purchased Items'
                          : 'Barang Sudah Dibeli',
                      count: bought.length,
                      color: LsColors.income,
                      icon: Icons.check_rounded,
                      expanded: _purchasedExpanded,
                      onToggle: () => _update(
                          () => _purchasedExpanded = !_purchasedExpanded),
                    ),
                    if (_purchasedExpanded) ...[
                      const SizedBox(height: 10),
                      for (final item in bought) _buildShoppingRow(item, fmt),
                    ],
                  ],
                ],
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, st) => Center(child: Text('Error: $e')),
          ),
        ),
      ],
    );
  }

  Widget _buildShoppingRow(ShoppingItem item, NumberFormat fmt) {
    final mute = LsColors.mute(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: LsCard(
        padding: const EdgeInsets.fromLTRB(6, 6, 8, 6),
        onTap: () {
          if (item.isChecked) {
            showCreateShoppingSheet(context, existingItem: item);
          } else {
            _showShoppingCheckoffDialog(item);
          }
        },
        child: Row(
          children: [
            Checkbox(
              activeColor: LsColors.income,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6)),
              value: item.isChecked,
              onChanged: (val) {
                if (!item.isChecked) {
                  _showShoppingCheckoffDialog(item);
                } else {
                  _uncheckShoppingItem(item);
                }
              },
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        decoration:
                            item.isChecked ? TextDecoration.lineThrough : null,
                        color: item.isChecked ? mute : LsColors.ink(context),
                      ),
                    ),
                    if (item.category != null &&
                        item.category!.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      LsChip(item.category!.trim(), color: LsColors.brand),
                      const SizedBox(height: 2),
                    ],
                    if (item.notes != null && item.notes!.isNotEmpty)
                      Text(
                          '${AppTranslations.get(lang, 'catatan_titik')} ${item.notes}',
                          style: const TextStyle(
                              fontSize: 11,
                              color: LsColors.brand,
                              fontStyle: FontStyle.italic)),
                    if (item.purchasedBy != null &&
                        item.purchasedBy!.isNotEmpty)
                      Text(
                          '${AppTranslations.get(lang, 'dibeli_oleh_titik')} ${item.purchasedBy}',
                          style: TextStyle(fontSize: 11, color: mute)),
                    if (item.location != null && item.location!.isNotEmpty)
                      Text(
                          '${AppTranslations.get(lang, 'tempat_titik')} ${item.location}',
                          style: TextStyle(fontSize: 11, color: mute)),
                    if (item.price > 0 &&
                        (item.realizationPrice == null ||
                            item.realizationPrice == 0))
                      Text(
                          '${AppTranslations.get(lang, 'estimasi_titik')} Rp ${fmt.format(item.price.toInt())}',
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: LsColors.income)),
                    if (item.price > 0 &&
                        item.realizationPrice != null &&
                        item.realizationPrice! > 0)
                      Text(
                          '${AppTranslations.get(lang, 'estimasi_titik')} Rp ${fmt.format(item.price.toInt())}\n${AppTranslations.get(lang, 'realisasi_titik')} Rp ${fmt.format(item.realizationPrice!.toInt())}',
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: LsColors.income)),
                    if (item.price == 0 &&
                        item.realizationPrice != null &&
                        item.realizationPrice! > 0)
                      Text(
                          '${AppTranslations.get(lang, 'realisasi_titik')} Rp ${fmt.format(item.realizationPrice!.toInt())}',
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: LsColors.income)),
                    if (item.isChecked && item.purchaseDate != null)
                      Text(
                          '${lang == 'en' ? 'Purchased:' : 'Dibeli:'} ${DateFormat('dd MMM yyyy, HH:mm', dateLocale).format(item.purchaseDate!)}',
                          style: const TextStyle(
                              fontSize: 11,
                              color: LsColors.income,
                              fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
            IconButton(
              icon: Icon(
                _pinnedShoppingIds.contains(item.id)
                    ? Icons.push_pin
                    : Icons.push_pin_outlined,
                size: 19,
                color: _pinnedShoppingIds.contains(item.id)
                    ? LsColors.amber
                    : mute,
              ),
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              tooltip: _pinnedShoppingIds.contains(item.id)
                  ? 'Lepas Pin Widget'
                  : 'Pin ke Widget',
              onPressed: () => _togglePinShopping(item.id),
            ),
            LsPopupMenuButton<String>(
              tooltip: 'Menu Belanja',
              options: [
                LsPopupMenuOption<String>(
                  value: 'edit',
                  label: lang == 'en' ? 'Edit Item' : 'Edit Barang',
                  icon: Icons.edit_outlined,
                ),
                LsPopupMenuOption<String>(
                  value: 'delete',
                  label: lang == 'en' ? 'Delete Item' : 'Hapus Barang',
                  icon: Icons.delete_outline_rounded,
                  isDanger: true,
                ),
              ],
              onSelected: (val) async {
                if (val == 'edit') {
                  showCreateShoppingSheet(context, existingItem: item);
                } else if (val == 'delete') {
                  final confirm = await showLsConfirmDialog(
                    context: context,
                    title:
                        AppTranslations.get(lang, 'hapus_barang_belanja_tanya'),
                    message: lang == 'en'
                        ? 'Are you sure you want to delete "${item.name}" from shopping list?'
                        : 'Apakah Anda yakin ingin menghapus "${item.name}" dari daftar belanja?',
                    confirmLabel: AppTranslations.get(lang, 'hapus'),
                    cancelLabel: AppTranslations.get(lang, 'batal'),
                    isDanger: true,
                  );
                  if (confirm != true) return;

                  final dbService = ref.read(databaseServiceProvider);
                  if (!kIsWeb) {
                    await dbService.db.writeTxn(() async {
                      item.deleted = true;
                      item.updatedAt = DateTime.now();
                      await dbService.db.shoppingItems.put(item);
                    });
                    ref.invalidate(shoppingItemsProvider);
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _uncheckShoppingItem(ShoppingItem item) async {
    item.isChecked = false;
    item.purchaseDate = null;
    item.updatedAt = DateTime.now();

    final dbService = ref.read(databaseServiceProvider);
    if (!kIsWeb) {
      await dbService.db.writeTxn(() async {
        await dbService.db.shoppingItems.put(item);
      });
      ref.invalidate(shoppingItemsProvider);
    }
  }
}
