import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:googleapis/sheets/v4.dart' as sheets;
import 'package:isar/isar.dart';
import 'package:lifesync_app/core/providers/core_providers.dart';
import 'package:lifesync_app/data/providers/google_auth_provider.dart';
import 'package:lifesync_app/domain/entities/reminder.dart';
import 'package:lifesync_app/domain/entities/income_target.dart';
import 'package:lifesync_app/domain/entities/daily_income_record.dart';
import 'package:lifesync_app/domain/entities/financial_note.dart';
import 'package:lifesync_app/domain/entities/financial_item.dart';
import 'package:lifesync_app/domain/entities/bill.dart';
import 'package:lifesync_app/domain/entities/shopping_item.dart';
import 'package:lifesync_app/domain/entities/fasting_debt.dart';
import 'package:lifesync_app/domain/entities/qadha_record.dart';
import 'package:lifesync_app/domain/entities/menstruation_record.dart';
import 'package:lifesync_app/config/app_variant.dart';
import 'package:shared_preferences/shared_preferences.dart';

final syncEngineProvider = Provider((ref) {
  final dbService = ref.watch(databaseServiceProvider);
  final authService = ref.watch(googleAuthServiceProvider);
  return SyncEngine(dbService.db, authService);
});

class SyncEngine {
  final Isar db;
  final GoogleAuthService authService;

  SyncEngine(this.db, this.authService);

  Future<void> performSync({bool forceSync = false}) async {
    final prefs = await SharedPreferences.getInstance();
    if (forceSync) {
      await prefs.setBool('has_deleted_all', false);
    } else if (prefs.getBool('has_deleted_all') == true) {
      debugPrint(
          '[SyncEngine] Skipped sync because user performed delete-all.');
      return;
    }

    final client = await authService.getAuthenticatedClient();
    if (client == null) throw Exception('User not authenticated');

    final spreadsheetId = await authService.getSpreadsheetId();
    if (spreadsheetId == null) throw Exception('Spreadsheet not configured');

    final sheetsApi = sheets.SheetsApi(client);

    // Auto-provision any missing sheets/tabs in older spreadsheets
    final existingTitles =
        await _ensureRequiredSheetsExist(sheetsApi, spreadsheetId);

    // Sync ALL LifeHaven modules
    await _syncReminders(sheetsApi, spreadsheetId);
    await _syncFinancialNotes(sheetsApi, spreadsheetId);
    await _syncFinancialItems(sheetsApi, spreadsheetId);
    await _syncBills(sheetsApi, spreadsheetId);
    await _syncTargets(sheetsApi, spreadsheetId, existingTitles);
    await _syncDailyIncomeRecords(sheetsApi, spreadsheetId);
    await _syncShoppingItems(sheetsApi, spreadsheetId);

    // Sync BeeNest modules if in beebee flavor
    if (AppEnvironment.config.variant == AppVariant.beebee) {
      await _syncFastingDebts(sheetsApi, spreadsheetId);
      await _syncQadhaRecords(sheetsApi, spreadsheetId);
      await _syncMenstruationRecords(sheetsApi, spreadsheetId);
    }
  }

  /// Menarik (Restore) seluruh data dari Google Sheets ke database lokal Isar
  Future<int> performRestore() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('has_deleted_all', false);

    final client = await authService.getAuthenticatedClient();
    if (client == null) throw Exception('User not authenticated');

    final spreadsheetId = await authService.getSpreadsheetId();
    if (spreadsheetId == null) throw Exception('Spreadsheet not configured');

    final sheetsApi = sheets.SheetsApi(client);
    final existingTitles =
        await _ensureRequiredSheetsExist(sheetsApi, spreadsheetId);
    final targetSheet = existingTitles.contains('IncomeTargets')
        ? 'IncomeTargets'
        : 'Targets';

    Future<List<List<Object?>>> readRows(String range) async {
      try {
        final res = await sheetsApi.spreadsheets.values.get(spreadsheetId, range);
        return res.values ?? const [];
      } catch (_) {
        return const [];
      }
    }

    final reminderRows = await readRows('Reminders!A2:Z');
    final noteRows = await readRows('FinancialNotes!A2:Z');
    final itemRows = await readRows('FinancialItems!A2:Z');
    final billRows = await readRows('Bills!A2:Z');
    final targetRows = await readRows('$targetSheet!A2:Z');
    final incomeRecRows = await readRows('DailyIncomeRecords!A2:Z');
    final shoppingRows = await readRows('ShoppingItems!A2:Z');

    String col(List<Object?> r, int idx, [String def = '']) =>
        idx < r.length && r[idx] != null ? r[idx].toString() : def;
    double parseDbl(String v) => double.tryParse(v.replaceAll(',', '')) ?? 0.0;
    int? parseInt(String v) => int.tryParse(v) ?? double.tryParse(v)?.toInt();
    bool parseBool(String v) => v.toLowerCase() == 'true';

    int restored = 0;
    await db.writeTxn(() async {
      // 1. FinancialNotes
      for (final row in noteRows) {
        if (row.isEmpty) continue;
        final id = parseInt(col(row, 0));
        final n = FinancialNote()
          ..id = id ?? Isar.autoIncrement
          ..title = col(row, 1)
          ..date = DateTime.tryParse(col(row, 2)) ?? DateTime.now()
          ..notes = col(row, 3).isEmpty ? null : col(row, 3)
          ..updatedAt = DateTime.tryParse(col(row, 4)) ?? DateTime.now();
        await db.financialNotes.put(n);
        restored++;
      }

      // 2. FinancialItems
      for (final row in itemRows) {
        if (row.isEmpty) continue;
        final id = parseInt(col(row, 0));
        final item = FinancialItem()
          ..id = id ?? Isar.autoIncrement
          ..noteId = parseInt(col(row, 1)) ?? 0
          ..description = col(row, 2)
          ..amount = parseDbl(col(row, 3))
          ..type = col(row, 4, 'expense')
          ..createdAt = DateTime.tryParse(col(row, 5)) ?? DateTime.now()
          ..updatedAt = DateTime.tryParse(col(row, 6)) ?? DateTime.now();
        await db.financialItems.put(item);
        restored++;
      }

      // 3. Bills
      for (final row in billRows) {
        if (row.isEmpty) continue;
        final id = parseInt(col(row, 0));
        final b = Bill()
          ..id = id ?? Isar.autoIncrement
          ..name = col(row, 1)
          ..amount = parseDbl(col(row, 2))
          ..isPaid = parseBool(col(row, 3))
          ..dueDate = DateTime.tryParse(col(row, 4)) ?? DateTime.now()
          ..realizationAmount = parseDbl(col(row, 5))
          ..billType = col(row, 6, 'monthly')
          ..paidBy = col(row, 7).isEmpty ? null : col(row, 7)
          ..receivedBy = col(row, 8).isEmpty ? null : col(row, 8)
          ..month = col(row, 9)
          ..updatedAt = DateTime.tryParse(col(row, 10)) ?? DateTime.now()
          ..deleted = parseBool(col(row, 11));
        await db.bills.put(b);
        restored++;
      }

      // 4. Targets
      final existingTargets = await db.incomeTargets.where().findAll();
      final targetBySync = {for (final t in existingTargets) t.syncId: t};
      for (final row in targetRows) {
        if (row.isEmpty) continue;
        final syncId = col(row, 0);
        final t = targetBySync[syncId] ?? IncomeTarget();
        t
          ..syncId = syncId
          ..name = col(row, 1)
          ..targetAmount = parseDbl(col(row, 2))
          ..mode = col(row, 3, 'flexible')
          ..fixedDailyAmount = parseDbl(col(row, 4))
          ..startDate = DateTime.tryParse(col(row, 5)) ?? DateTime.now()
          ..endDate = DateTime.tryParse(col(row, 6)) ?? DateTime.now()
          ..category = TargetCategory.values.firstWhere(
            (e) => e.name == col(row, 7),
            orElse: () => TargetCategory.savings,
          )
          ..status = TargetStatus.values.firstWhere(
            (e) => e.name == col(row, 8),
            orElse: () => TargetStatus.active,
          )
          ..updatedAt = DateTime.tryParse(col(row, 9)) ?? DateTime.now()
          ..deleted = parseBool(col(row, 10));
        await db.incomeTargets.put(t);
        restored++;
      }

      // 5. DailyIncomeRecords
      for (final row in incomeRecRows) {
        if (row.isEmpty) continue;
        final id = parseInt(col(row, 0));
        final rec = DailyIncomeRecord()
          ..id = id ?? Isar.autoIncrement
          ..targetId = parseInt(col(row, 1)) ?? 0
          ..date = DateTime.tryParse(col(row, 2)) ?? DateTime.now()
          ..incomeAmount = parseDbl(col(row, 3))
          ..notes = col(row, 4)
          ..updatedAt = DateTime.tryParse(col(row, 5)) ?? DateTime.now();
        await db.dailyIncomeRecords.put(rec);
        restored++;
      }

      // 6. Reminders
      final existingReminders = await db.reminders.where().findAll();
      final remBySync = {for (final r in existingReminders) r.syncId: r};
      for (final row in reminderRows) {
        if (row.isEmpty) continue;
        final syncId = col(row, 0);
        final r = remBySync[syncId] ?? Reminder();
        r
          ..syncId = syncId
          ..updatedAt = DateTime.tryParse(col(row, 1)) ?? DateTime.now()
          ..deleted = parseBool(col(row, 2))
          ..title = col(row, 3)
          ..description = col(row, 4).isEmpty ? null : col(row, 4)
          ..category = ReminderCategory.values.firstWhere(
            (e) => e.name == col(row, 5),
            orElse: () => ReminderCategory.other,
          )
          ..priority = PriorityLevel.values.firstWhere(
            (e) => e.name == col(row, 6),
            orElse: () => PriorityLevel.medium,
          )
          ..targetDateTime = DateTime.tryParse(col(row, 7)) ?? DateTime.now()
          ..status = ReminderStatus.values.firstWhere(
            (e) => e.name == col(row, 8),
            orElse: () => ReminderStatus.pending,
          )
          ..createdAt = DateTime.tryParse(col(row, 9)) ?? DateTime.now()
          ..completedAt = DateTime.tryParse(col(row, 10))
          ..syncStatus = 'synced';
        await db.reminders.put(r);
        restored++;
      }

      // 7. ShoppingItems
      final existingShopping = await db.shoppingItems.where().findAll();
      final shopBySync = {for (final s in existingShopping) s.syncId: s};
      for (final row in shoppingRows) {
        if (row.isEmpty) continue;
        final syncId = col(row, 0);
        final s = shopBySync[syncId] ?? ShoppingItem();
        s
          ..syncId = syncId
          ..name = col(row, 1)
          ..isChecked = parseBool(col(row, 2))
          ..purchaseDate = DateTime.tryParse(col(row, 3))
          ..price = parseDbl(col(row, 4))
          ..realizationPrice = parseDbl(col(row, 5))
          ..category = col(row, 6).isEmpty ? null : col(row, 6)
          ..location = col(row, 7).isEmpty ? null : col(row, 7)
          ..purchasedBy = col(row, 8).isEmpty ? null : col(row, 8)
          ..notes = col(row, 9).isEmpty ? null : col(row, 9)
          ..updatedAt = DateTime.tryParse(col(row, 10)) ?? DateTime.now()
          ..deleted = parseBool(col(row, 11));
        await db.shoppingItems.put(s);
        restored++;
      }
    });

    return restored;
  }

  Future<Set<String>> _ensureRequiredSheetsExist(
      sheets.SheetsApi sheetsApi, String spreadsheetId) async {
    try {
      final spreadsheet = await sheetsApi.spreadsheets.get(spreadsheetId);
      final existingTitles = spreadsheet.sheets
              ?.map((s) => s.properties?.title)
              .whereType<String>()
              .toSet() ??
          <String>{};

      final Map<String, List<Object?>> requiredHeaders = {
        'Reminders': [
          'SyncID',
          'UpdatedAt',
          'Deleted',
          'Title',
          'Description',
          'Category',
          'Priority',
          'TargetDateTime',
          'Status',
          'CreatedAt',
          'CompletedAt'
        ],
        'FinancialNotes': ['ID', 'Title', 'Date', 'Notes', 'UpdatedAt'],
        'FinancialItems': [
          'ID',
          'NoteID',
          'Description',
          'Amount',
          'Type',
          'CreatedAt',
          'UpdatedAt'
        ],
        'Bills': [
          'ID',
          'Name',
          'Amount',
          'IsPaid',
          'DueDate',
          'RealizationAmount',
          'BillType',
          'PaidBy',
          'ReceivedBy',
          'Month',
          'UpdatedAt',
          'Deleted'
        ],
        'Targets': [
          'SyncID',
          'Name',
          'TargetAmount',
          'Mode',
          'FixedDailyAmount',
          'StartDate',
          'EndDate',
          'Category',
          'Status',
          'UpdatedAt',
          'Deleted'
        ],
        'ShoppingItems': [
          'SyncID',
          'Name',
          'IsChecked',
          'PurchaseDate',
          'Price',
          'RealizationPrice',
          'Category',
          'Location',
          'PurchasedBy',
          'Notes',
          'UpdatedAt',
          'Deleted'
        ],
        'DailyIncomeRecords': [
          'ID',
          'TargetID',
          'Date',
          'Amount',
          'Notes',
          'UpdatedAt'
        ],
        'AppSettings': ['Key', 'Value', 'UpdatedAt'],
        'SyncLogs': ['Timestamp', 'Status', 'Message'],
      };

      if (AppEnvironment.config.variant == AppVariant.beebee) {
        requiredHeaders.addAll({
          'FastingDebts': [
            'ID',
            'Year',
            'TotalDays',
            'DaysPaid',
            'Notes',
            'UpdatedAt'
          ],
          'QadhaRecords': ['ID', 'Date', 'Days', 'Notes', 'UpdatedAt'],
          'MenstruationRecords': [
            'ID',
            'StartDate',
            'EndDate',
            'PeriodType',
            'Notes',
            'UpdatedAt'
          ],
        });
      }

      final List<sheets.Request> requests = [];
      final Set<String> newlyCreated = {};
      for (final title in requiredHeaders.keys) {
        // If Targets or IncomeTargets already exists, don't re-create
        if (title == 'Targets' &&
            (existingTitles.contains('Targets') ||
                existingTitles.contains('IncomeTargets'))) {
          continue;
        }
        if (!existingTitles.contains(title)) {
          requests.add(sheets.Request(
            addSheet: sheets.AddSheetRequest(
              properties: sheets.SheetProperties(title: title),
            ),
          ));
          newlyCreated.add(title);
        }
      }

      if (requests.isNotEmpty) {
        final batchUpdateReq =
            sheets.BatchUpdateSpreadsheetRequest(requests: requests);
        await sheetsApi.spreadsheets.batchUpdate(batchUpdateReq, spreadsheetId);

        // Add header rows ONLY to the newly created sheets
        final List<sheets.ValueRange> headerRanges = [];
        for (final title in newlyCreated) {
          headerRanges.add(sheets.ValueRange(
            range: '$title!A1',
            values: [requiredHeaders[title]!],
          ));
          existingTitles.add(title);
        }
        if (headerRanges.isNotEmpty) {
          await sheetsApi.spreadsheets.values.batchUpdate(
            sheets.BatchUpdateValuesRequest(
              data: headerRanges,
              valueInputOption: 'RAW',
            ),
            spreadsheetId,
          );
        }
      }
      return existingTitles;
    } catch (e) {
      debugPrint('[SyncEngine] Error auto-provisioning missing sheets: $e');
      return <String>{};
    }
  }

  bool _isRowModified(List<Object?> localRow, List<Object?> cloudRow) {
    for (int i = 0; i < localRow.length; i++) {
      final localVal = localRow[i]?.toString() ?? '';
      final cloudVal =
          i < cloudRow.length ? (cloudRow[i]?.toString() ?? '') : '';
      if (localVal != cloudVal) return true;
    }
    return false;
  }

  // ── 1. Reminders Sync ──────────────────────────────────────────────────────
  Future<void> _syncReminders(
      sheets.SheetsApi sheetsApi, String spreadsheetId) async {
    final range = 'Reminders!A2:Z';
    sheets.ValueRange? cloudData;
    try {
      cloudData = await sheetsApi.spreadsheets.values.get(spreadsheetId, range);
    } catch (_) {}

    final localReminders = await db.reminders.where().findAll();
    final Map<String, Reminder> localMap = {
      for (var r in localReminders) r.syncId: r
    };

    final List<List<Object?>> rowsToAppend = [];
    final List<sheets.ValueRange> rowsToUpdate = [];
    final List<Reminder> localToUpdate = [];
    final Map<String, ({int sheetRow, List<Object?> row})> cloudMap = {};

    if (cloudData != null && cloudData.values != null) {
      for (int i = 0; i < cloudData.values!.length; i++) {
        final row = cloudData.values![i];
        if (row.isNotEmpty) {
          cloudMap[row[0].toString()] = (sheetRow: i + 2, row: row);
        }
      }
    }

    for (final local in localMap.values) {
      final localRow = _reminderToRow(local);
      if (cloudMap.containsKey(local.syncId)) {
        final cloudEntry = cloudMap[local.syncId]!;
        if (_isRowModified(localRow, cloudEntry.row)) {
          rowsToUpdate.add(sheets.ValueRange()
            ..range =
                'Reminders!A${cloudEntry.sheetRow}:Z${cloudEntry.sheetRow}'
            ..values = [localRow]);
        }
        local.syncStatus = 'synced';
        localToUpdate.add(local);
        cloudMap.remove(local.syncId);
      } else {
        rowsToAppend.add(localRow);
        local.syncStatus = 'synced';
        localToUpdate.add(local);
      }
    }

    if (rowsToAppend.isNotEmpty) {
      final appendRequest = sheets.ValueRange()..values = rowsToAppend;
      await sheetsApi.spreadsheets.values.append(
          appendRequest, spreadsheetId, range,
          valueInputOption: 'RAW');
    }
    if (rowsToUpdate.isNotEmpty) {
      final batchRequest = sheets.BatchUpdateValuesRequest()
        ..data = rowsToUpdate
        ..valueInputOption = 'USER_ENTERED';
      await sheetsApi.spreadsheets.values
          .batchUpdate(batchRequest, spreadsheetId);
    }

    await db.writeTxn(() async {
      await db.reminders.putAll(localToUpdate);
    });
  }

  List<Object?> _reminderToRow(Reminder r) {
    return [
      r.syncId,
      r.updatedAt.toIso8601String(),
      r.deleted.toString(),
      r.title,
      r.description ?? '',
      r.category.name,
      r.priority.name,
      r.targetDateTime.toIso8601String(),
      r.status.name,
      r.createdAt.toIso8601String(),
      r.completedAt?.toIso8601String() ?? '',
    ];
  }

  // ── 2. Financial Notes Sync ───────────────────────────────────────────────
  Future<void> _syncFinancialNotes(
      sheets.SheetsApi sheetsApi, String spreadsheetId) async {
    final range = 'FinancialNotes!A2:Z';
    sheets.ValueRange? cloudData;
    try {
      cloudData = await sheetsApi.spreadsheets.values.get(spreadsheetId, range);
    } catch (_) {}

    final localNotes = await db.financialNotes.where().findAll();
    final List<List<Object?>> rowsToAppend = [];
    final List<sheets.ValueRange> rowsToUpdate = [];
    final Map<String, ({int sheetRow, List<Object?> row})> cloudMap = {};

    if (cloudData != null && cloudData.values != null) {
      for (int i = 0; i < cloudData.values!.length; i++) {
        final row = cloudData.values![i];
        if (row.isNotEmpty) {
          cloudMap[row[0].toString()] = (sheetRow: i + 2, row: row);
        }
      }
    }

    for (final local in localNotes) {
      final localRow = [
        local.id.toString(),
        local.title,
        local.date.toIso8601String(),
        local.notes ?? '',
        local.updatedAt.toIso8601String()
      ];
      if (cloudMap.containsKey(local.id.toString())) {
        final cloudEntry = cloudMap[local.id.toString()]!;
        if (_isRowModified(localRow, cloudEntry.row)) {
          rowsToUpdate.add(sheets.ValueRange()
            ..range =
                'FinancialNotes!A${cloudEntry.sheetRow}:Z${cloudEntry.sheetRow}'
            ..values = [localRow]);
        }
      } else {
        rowsToAppend.add(localRow);
      }
    }

    if (rowsToAppend.isNotEmpty) {
      final appendRequest = sheets.ValueRange()..values = rowsToAppend;
      await sheetsApi.spreadsheets.values.append(
          appendRequest, spreadsheetId, range,
          valueInputOption: 'RAW');
    }
    if (rowsToUpdate.isNotEmpty) {
      final batchRequest = sheets.BatchUpdateValuesRequest()
        ..data = rowsToUpdate
        ..valueInputOption = 'USER_ENTERED';
      await sheetsApi.spreadsheets.values
          .batchUpdate(batchRequest, spreadsheetId);
    }
  }

  // ── 3. Financial Items Sync ───────────────────────────────────────────────
  Future<void> _syncFinancialItems(
      sheets.SheetsApi sheetsApi, String spreadsheetId) async {
    final range = 'FinancialItems!A2:Z';
    sheets.ValueRange? cloudData;
    try {
      cloudData = await sheetsApi.spreadsheets.values.get(spreadsheetId, range);
    } catch (_) {}

    final localItems = await db.financialItems.where().findAll();
    final List<List<Object?>> rowsToAppend = [];
    final List<sheets.ValueRange> rowsToUpdate = [];
    final Map<String, ({int sheetRow, List<Object?> row})> cloudMap = {};

    if (cloudData != null && cloudData.values != null) {
      for (int i = 0; i < cloudData.values!.length; i++) {
        final row = cloudData.values![i];
        if (row.isNotEmpty) {
          cloudMap[row[0].toString()] = (sheetRow: i + 2, row: row);
        }
      }
    }

    for (final local in localItems) {
      final localRow = [
        local.id.toString(),
        local.noteId.toString(),
        local.description,
        local.amount.toString(),
        local.type,
        local.createdAt.toIso8601String(),
        local.updatedAt.toIso8601String()
      ];
      if (cloudMap.containsKey(local.id.toString())) {
        final cloudEntry = cloudMap[local.id.toString()]!;
        if (_isRowModified(localRow, cloudEntry.row)) {
          rowsToUpdate.add(sheets.ValueRange()
            ..range =
                'FinancialItems!A${cloudEntry.sheetRow}:Z${cloudEntry.sheetRow}'
            ..values = [localRow]);
        }
      } else {
        rowsToAppend.add(localRow);
      }
    }

    if (rowsToAppend.isNotEmpty) {
      final appendRequest = sheets.ValueRange()..values = rowsToAppend;
      await sheetsApi.spreadsheets.values.append(
          appendRequest, spreadsheetId, range,
          valueInputOption: 'RAW');
    }
    if (rowsToUpdate.isNotEmpty) {
      final batchRequest = sheets.BatchUpdateValuesRequest()
        ..data = rowsToUpdate
        ..valueInputOption = 'USER_ENTERED';
      await sheetsApi.spreadsheets.values
          .batchUpdate(batchRequest, spreadsheetId);
    }
  }

  // ── 4. Bills Sync ─────────────────────────────────────────────────────────
  Future<void> _syncBills(
      sheets.SheetsApi sheetsApi, String spreadsheetId) async {
    final range = 'Bills!A2:Z';
    sheets.ValueRange? cloudData;
    try {
      cloudData = await sheetsApi.spreadsheets.values.get(spreadsheetId, range);
    } catch (_) {}

    final localBills = await db.bills.where().findAll();
    final List<List<Object?>> rowsToAppend = [];
    final List<sheets.ValueRange> rowsToUpdate = [];
    final Map<String, ({int sheetRow, List<Object?> row})> cloudMap = {};

    if (cloudData != null && cloudData.values != null) {
      for (int i = 0; i < cloudData.values!.length; i++) {
        final row = cloudData.values![i];
        if (row.isNotEmpty) {
          cloudMap[row[0].toString()] = (sheetRow: i + 2, row: row);
        }
      }
    }

    for (final local in localBills) {
      final localRow = _billToRow(local);
      if (cloudMap.containsKey(local.id.toString())) {
        final cloudEntry = cloudMap[local.id.toString()]!;
        if (_isRowModified(localRow, cloudEntry.row)) {
          rowsToUpdate.add(sheets.ValueRange()
            ..range = 'Bills!A${cloudEntry.sheetRow}:Z${cloudEntry.sheetRow}'
            ..values = [localRow]);
        }
      } else {
        rowsToAppend.add(localRow);
      }
    }

    if (rowsToAppend.isNotEmpty) {
      final appendRequest = sheets.ValueRange()..values = rowsToAppend;
      await sheetsApi.spreadsheets.values.append(
          appendRequest, spreadsheetId, range,
          valueInputOption: 'RAW');
    }
    if (rowsToUpdate.isNotEmpty) {
      final batchRequest = sheets.BatchUpdateValuesRequest()
        ..data = rowsToUpdate
        ..valueInputOption = 'USER_ENTERED';
      await sheetsApi.spreadsheets.values
          .batchUpdate(batchRequest, spreadsheetId);
    }
  }

  List<Object?> _billToRow(Bill local) {
    return [
      local.id.toString(),
      local.name,
      local.amount.toString(),
      local.isPaid.toString(),
      local.dueDate.toIso8601String(),
      local.realizationAmount?.toString() ?? '0',
      local.billType,
      local.paidBy ?? '',
      local.receivedBy ?? '',
      local.month,
      local.updatedAt.toIso8601String(),
      local.deleted.toString(),
    ];
  }

  // ── 5. Savings Targets Sync ───────────────────────────────────────────────
  Future<void> _syncTargets(sheets.SheetsApi sheetsApi, String spreadsheetId,
      Set<String> existingTitles) async {
    final targetSheet = existingTitles.contains('IncomeTargets')
        ? 'IncomeTargets'
        : 'Targets';
    final range = '$targetSheet!A2:Z';
    sheets.ValueRange? cloudData;
    try {
      cloudData = await sheetsApi.spreadsheets.values.get(spreadsheetId, range);
    } catch (_) {}

    final localTargets = await db.incomeTargets.where().findAll();
    final List<List<Object?>> rowsToAppend = [];
    final List<sheets.ValueRange> rowsToUpdate = [];
    final Map<String, ({int sheetRow, List<Object?> row})> cloudMap = {};

    if (cloudData != null && cloudData.values != null) {
      for (int i = 0; i < cloudData.values!.length; i++) {
        final row = cloudData.values![i];
        if (row.isNotEmpty) {
          cloudMap[row[0].toString()] = (sheetRow: i + 2, row: row);
        }
      }
    }

    for (final local in localTargets) {
      final localRow = [
        local.syncId,
        local.name,
        local.targetAmount.toString(),
        local.mode,
        local.fixedDailyAmount.toString(),
        local.startDate.toIso8601String(),
        local.endDate.toIso8601String(),
        local.category.name,
        local.status.name,
        local.updatedAt.toIso8601String(),
        local.deleted.toString(),
      ];
      if (cloudMap.containsKey(local.syncId)) {
        final cloudEntry = cloudMap[local.syncId]!;
        if (_isRowModified(localRow, cloudEntry.row)) {
          rowsToUpdate.add(sheets.ValueRange()
            ..range =
                '$targetSheet!A${cloudEntry.sheetRow}:Z${cloudEntry.sheetRow}'
            ..values = [localRow]);
        }
      } else {
        rowsToAppend.add(localRow);
      }
    }

    if (rowsToAppend.isNotEmpty) {
      final appendRequest = sheets.ValueRange()..values = rowsToAppend;
      await sheetsApi.spreadsheets.values.append(
          appendRequest, spreadsheetId, range,
          valueInputOption: 'RAW');
    }
    if (rowsToUpdate.isNotEmpty) {
      final batchRequest = sheets.BatchUpdateValuesRequest()
        ..data = rowsToUpdate
        ..valueInputOption = 'USER_ENTERED';
      await sheetsApi.spreadsheets.values
          .batchUpdate(batchRequest, spreadsheetId);
    }
  }

  // ── 5b. Daily Income Records (Setoran Tabungan) Sync ──────────────────────
  Future<void> _syncDailyIncomeRecords(
      sheets.SheetsApi sheetsApi, String spreadsheetId) async {
    final range = 'DailyIncomeRecords!A2:Z';
    final cloudData = await sheetsApi.spreadsheets.values.get(spreadsheetId, range);

    final localRecords = await db.dailyIncomeRecords.where().findAll();
    final List<List<Object?>> rowsToAppend = [];
    final List<sheets.ValueRange> rowsToUpdate = [];
    final Map<String, ({int sheetRow, List<Object?> row})> cloudMap = {};

    if (cloudData.values != null) {
      for (int i = 0; i < cloudData.values!.length; i++) {
        final row = cloudData.values![i];
        if (row.isNotEmpty) {
          cloudMap[row[0].toString()] = (sheetRow: i + 2, row: row);
        }
      }
    }

    for (final local in localRecords) {
      final localRow = [
        local.id.toString(),
        local.targetId.toString(),
        local.date.toIso8601String(),
        local.incomeAmount.toString(),
        local.notes ?? '',
        local.updatedAt.toIso8601String(),
      ];
      if (cloudMap.containsKey(local.id.toString())) {
        final cloudEntry = cloudMap[local.id.toString()]!;
        if (_isRowModified(localRow, cloudEntry.row)) {
          rowsToUpdate.add(sheets.ValueRange()
            ..range =
                'DailyIncomeRecords!A${cloudEntry.sheetRow}:Z${cloudEntry.sheetRow}'
            ..values = [localRow]);
        }
      } else {
        rowsToAppend.add(localRow);
      }
    }

    if (rowsToAppend.isNotEmpty) {
      final appendRequest = sheets.ValueRange()..values = rowsToAppend;
      await sheetsApi.spreadsheets.values
          .append(appendRequest, spreadsheetId, range, valueInputOption: 'RAW');
    }
    if (rowsToUpdate.isNotEmpty) {
      final batchRequest = sheets.BatchUpdateValuesRequest()
        ..data = rowsToUpdate
        ..valueInputOption = 'RAW';
      await sheetsApi.spreadsheets.values
          .batchUpdate(batchRequest, spreadsheetId);
    }
  }

  // ── 6. Shopping Items Sync ────────────────────────────────────────────────
  Future<void> _syncShoppingItems(
      sheets.SheetsApi sheetsApi, String spreadsheetId) async {
    final range = 'ShoppingItems!A2:Z';
    sheets.ValueRange? cloudData;
    try {
      cloudData = await sheetsApi.spreadsheets.values.get(spreadsheetId, range);
    } catch (_) {}

    final localShopping = await db.shoppingItems.where().findAll();
    final List<List<Object?>> rowsToAppend = [];
    final List<sheets.ValueRange> rowsToUpdate = [];
    final Map<String, ({int sheetRow, List<Object?> row})> cloudMap = {};

    if (cloudData != null && cloudData.values != null) {
      for (int i = 0; i < cloudData.values!.length; i++) {
        final row = cloudData.values![i];
        if (row.isNotEmpty) {
          cloudMap[row[0].toString()] = (sheetRow: i + 2, row: row);
        }
      }
    }

    for (final local in localShopping) {
      final localRow = _shoppingItemToRow(local);
      if (cloudMap.containsKey(local.syncId)) {
        final cloudEntry = cloudMap[local.syncId]!;
        if (_isRowModified(localRow, cloudEntry.row)) {
          rowsToUpdate.add(sheets.ValueRange()
            ..range =
                'ShoppingItems!A${cloudEntry.sheetRow}:Z${cloudEntry.sheetRow}'
            ..values = [localRow]);
        }
      } else {
        rowsToAppend.add(localRow);
      }
    }

    if (rowsToAppend.isNotEmpty) {
      final appendRequest = sheets.ValueRange()..values = rowsToAppend;
      await sheetsApi.spreadsheets.values.append(
          appendRequest, spreadsheetId, range,
          valueInputOption: 'RAW');
    }
    if (rowsToUpdate.isNotEmpty) {
      final batchRequest = sheets.BatchUpdateValuesRequest()
        ..data = rowsToUpdate
        ..valueInputOption = 'USER_ENTERED';
      await sheetsApi.spreadsheets.values
          .batchUpdate(batchRequest, spreadsheetId);
    }
  }

  List<Object?> _shoppingItemToRow(ShoppingItem local) {
    return [
      local.syncId,
      local.name,
      local.isChecked.toString(),
      local.purchaseDate?.toIso8601String() ?? '',
      local.price.toString(),
      local.realizationPrice?.toString() ?? '0',
      local.category ?? '',
      local.location ?? '',
      local.purchasedBy ?? '',
      local.notes ?? '',
      local.updatedAt.toIso8601String(),
      local.deleted.toString(),
    ];
  }

  // ── 7. BeeNest Fasting Debts Sync ─────────────────────────────────────────
  Future<void> _syncFastingDebts(
      sheets.SheetsApi sheetsApi, String spreadsheetId) async {
    final range = 'FastingDebts!A2:Z';
    sheets.ValueRange? cloudData;
    try {
      cloudData = await sheetsApi.spreadsheets.values.get(spreadsheetId, range);
    } catch (_) {}

    final localData = await db.fastingDebts.where().findAll();
    final List<List<Object?>> rowsToAppend = [];
    final List<sheets.ValueRange> rowsToUpdate = [];
    final Map<String, ({int sheetRow, List<Object?> row})> cloudMap = {};

    if (cloudData != null && cloudData.values != null) {
      for (int i = 0; i < cloudData.values!.length; i++) {
        final row = cloudData.values![i];
        if (row.isNotEmpty) {
          cloudMap[row[0].toString()] = (sheetRow: i + 2, row: row);
        }
      }
    }

    for (final local in localData) {
      final localRow = [
        local.syncId,
        local.ramadanYear.toString(),
        local.initialDebt.toString(),
        local.currentDebt.toString(),
        local.updatedAt.toIso8601String()
      ];
      if (cloudMap.containsKey(local.syncId)) {
        final cloudEntry = cloudMap[local.syncId]!;
        if (_isRowModified(localRow, cloudEntry.row)) {
          rowsToUpdate.add(sheets.ValueRange()
            ..range =
                'FastingDebts!A${cloudEntry.sheetRow}:Z${cloudEntry.sheetRow}'
            ..values = [localRow]);
        }
      } else {
        rowsToAppend.add(localRow);
      }
    }

    if (rowsToAppend.isNotEmpty) {
      final appendRequest = sheets.ValueRange()..values = rowsToAppend;
      await sheetsApi.spreadsheets.values.append(
          appendRequest, spreadsheetId, range,
          valueInputOption: 'RAW');
    }
    if (rowsToUpdate.isNotEmpty) {
      final batchRequest = sheets.BatchUpdateValuesRequest()
        ..data = rowsToUpdate
        ..valueInputOption = 'USER_ENTERED';
      await sheetsApi.spreadsheets.values
          .batchUpdate(batchRequest, spreadsheetId);
    }
  }

  // ── 8. BeeNest Qadha Records Sync ──────────────────────────────────────────
  Future<void> _syncQadhaRecords(
      sheets.SheetsApi sheetsApi, String spreadsheetId) async {
    final range = 'QadhaRecords!A2:Z';
    sheets.ValueRange? cloudData;
    try {
      cloudData = await sheetsApi.spreadsheets.values.get(spreadsheetId, range);
    } catch (_) {}

    final localData = await db.qadhaRecords.where().findAll();
    final List<List<Object?>> rowsToAppend = [];
    final List<sheets.ValueRange> rowsToUpdate = [];
    final Map<String, ({int sheetRow, List<Object?> row})> cloudMap = {};

    if (cloudData != null && cloudData.values != null) {
      for (int i = 0; i < cloudData.values!.length; i++) {
        final row = cloudData.values![i];
        if (row.isNotEmpty) {
          cloudMap[row[0].toString()] = (sheetRow: i + 2, row: row);
        }
      }
    }

    for (final local in localData) {
      final localRow = [
        local.syncId,
        local.fastingDebtId.toString(),
        local.date.toIso8601String(),
        local.amount.toString()
      ];
      if (cloudMap.containsKey(local.syncId)) {
        final cloudEntry = cloudMap[local.syncId]!;
        if (_isRowModified(localRow, cloudEntry.row)) {
          rowsToUpdate.add(sheets.ValueRange()
            ..range =
                'QadhaRecords!A${cloudEntry.sheetRow}:Z${cloudEntry.sheetRow}'
            ..values = [localRow]);
        }
      } else {
        rowsToAppend.add(localRow);
      }
    }

    if (rowsToAppend.isNotEmpty) {
      final appendRequest = sheets.ValueRange()..values = rowsToAppend;
      await sheetsApi.spreadsheets.values.append(
          appendRequest, spreadsheetId, range,
          valueInputOption: 'RAW');
    }
    if (rowsToUpdate.isNotEmpty) {
      final batchRequest = sheets.BatchUpdateValuesRequest()
        ..data = rowsToUpdate
        ..valueInputOption = 'USER_ENTERED';
      await sheetsApi.spreadsheets.values
          .batchUpdate(batchRequest, spreadsheetId);
    }
  }

  // ── 9. BeeNest Menstruation Records Sync ──────────────────────────────────
  Future<void> _syncMenstruationRecords(
      sheets.SheetsApi sheetsApi, String spreadsheetId) async {
    final range = 'MenstruationRecords!A2:Z';
    sheets.ValueRange? cloudData;
    try {
      cloudData = await sheetsApi.spreadsheets.values.get(spreadsheetId, range);
    } catch (_) {}

    final localData = await db.menstruationRecords.where().findAll();
    final List<List<Object?>> rowsToAppend = [];
    final List<sheets.ValueRange> rowsToUpdate = [];
    final Map<String, ({int sheetRow, List<Object?> row})> cloudMap = {};

    if (cloudData != null && cloudData.values != null) {
      for (int i = 0; i < cloudData.values!.length; i++) {
        final row = cloudData.values![i];
        if (row.isNotEmpty) {
          cloudMap[row[0].toString()] = (sheetRow: i + 2, row: row);
        }
      }
    }

    for (final local in localData) {
      final localRow = [
        local.syncId,
        local.startDate.toIso8601String(),
        local.endDate.toIso8601String(),
        local.duration.toString(),
        local.isRamadan.toString()
      ];
      if (cloudMap.containsKey(local.syncId)) {
        final cloudEntry = cloudMap[local.syncId]!;
        if (_isRowModified(localRow, cloudEntry.row)) {
          rowsToUpdate.add(sheets.ValueRange()
            ..range =
                'MenstruationRecords!A${cloudEntry.sheetRow}:Z${cloudEntry.sheetRow}'
            ..values = [localRow]);
        }
      } else {
        rowsToAppend.add(localRow);
      }
    }

    if (rowsToAppend.isNotEmpty) {
      final appendRequest = sheets.ValueRange()..values = rowsToAppend;
      await sheetsApi.spreadsheets.values.append(
          appendRequest, spreadsheetId, range,
          valueInputOption: 'RAW');
    }
    if (rowsToUpdate.isNotEmpty) {
      final batchRequest = sheets.BatchUpdateValuesRequest()
        ..data = rowsToUpdate
        ..valueInputOption = 'USER_ENTERED';
      await sheetsApi.spreadsheets.values
          .batchUpdate(batchRequest, spreadsheetId);
    }
  }
}
