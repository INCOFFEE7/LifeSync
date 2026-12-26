import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar/isar.dart';
import 'package:lifesync_app/core/database/database_service.dart';
import 'package:lifesync_app/core/providers/core_providers.dart';
import 'package:lifesync_app/domain/entities/shopping_item.dart';
import 'package:shared_preferences/shared_preferences.dart';

const List<String> kDefaultShoppingCategories = [
  'Sembako',
  'Perlengkapan Rumah Tangga',
  'Pakaian',
  'Kebersihan Habis Pakai',
  'Lainnya',
];

const String _kShoppingCategoriesPrefsKey = 'shopping_categories_v1';

final shoppingItemsProvider = StreamProvider<List<ShoppingItem>>((ref) {
  final dbService = ref.watch(databaseServiceProvider);
  if (kIsWeb) return Stream.value([]);
  return dbService.db.shoppingItems
      .filter()
      .deletedEqualTo(false)
      .sortByCreatedAtDesc()
      .watch(fireImmediately: true);
});

class ShoppingCategoriesNotifier extends StateNotifier<List<String>> {
  ShoppingCategoriesNotifier()
      : super(List<String>.from(kDefaultShoppingCategories)) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_kShoppingCategoriesPrefsKey);
      if (saved != null && saved.isNotEmpty) {
        state = saved;
      }
    } catch (_) {
      // Fallback to default categories silently if prefs unavailable.
    }
  }

  Future<void> _save(List<String> next) async {
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kShoppingCategoriesPrefsKey, next);
    } catch (_) {
      // Keep in-memory state if persistence fails.
    }
  }

  bool _containsIgnoreCase(String candidate, {String? excluding}) {
    final target = candidate.toLowerCase();
    final excl = excluding?.toLowerCase();
    return state.any((c) {
      final lower = c.toLowerCase();
      if (excl != null && lower == excl) return false;
      return lower == target;
    });
  }

  Future<String?> addCategory(String raw) async {
    final name = raw.trim();
    if (name.isEmpty) return 'Nama kategori tidak boleh kosong.';
    if (_containsIgnoreCase(name)) return 'Kategori "$name" sudah ada.';
    await _save([...state, name]);
    return null;
  }

  Future<String?> renameCategory(
    String oldName,
    String rawNewName,
    DatabaseService dbService,
  ) async {
    final newName = rawNewName.trim();
    if (newName.isEmpty) return 'Nama kategori tidak boleh kosong.';
    if (newName == oldName) return null;
    if (_containsIgnoreCase(newName, excluding: oldName)) {
      return 'Kategori "$newName" sudah ada.';
    }

    final next = state.map((c) => c == oldName ? newName : c).toList();
    if (!next.contains(newName)) {
      next.add(newName);
    }
    await _save(next);

    if (!kIsWeb) {
      await dbService.db.writeTxn(() async {
        final affected = await dbService.db.shoppingItems
            .filter()
            .deletedEqualTo(false)
            .categoryEqualTo(oldName)
            .findAll();
        final now = DateTime.now();
        for (final item in affected) {
          item.category = newName;
          item.updatedAt = now;
        }
        if (affected.isNotEmpty) {
          await dbService.db.shoppingItems.putAll(affected);
        }
      });
    }
    return null;
  }

  Future<bool> deleteCategory(String name) async {
    if (!state.contains(name)) return false;
    final next = state.where((c) => c != name).toList();
    await _save(next);
    return true;
  }

  int countUsage(String name, List<ShoppingItem> items) {
    final target = name.trim().toLowerCase();
    return items
        .where((i) =>
            !i.deleted && (i.category ?? '').trim().toLowerCase() == target)
        .length;
  }
}

final shoppingCategoriesProvider =
    StateNotifierProvider<ShoppingCategoriesNotifier, List<String>>(
  (ref) => ShoppingCategoriesNotifier(),
);
