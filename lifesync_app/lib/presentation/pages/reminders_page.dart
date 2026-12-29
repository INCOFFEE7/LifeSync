import 'package:lifesync_app/core/utils/translations.dart';
import 'package:lifesync_app/presentation/providers/localization_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifesync_app/domain/entities/reminder.dart';
import 'package:lifesync_app/domain/entities/bill.dart';
import 'package:lifesync_app/domain/entities/shopping_item.dart';
import 'package:lifesync_app/core/providers/core_providers.dart';
import 'package:lifesync_app/presentation/providers/repository_providers.dart';
import 'package:lifesync_app/presentation/providers/dashboard_provider.dart';
import 'package:lifesync_app/presentation/providers/shopping_providers.dart';
import 'package:lifesync_app/presentation/pages/create_reminder_page.dart';
import 'package:lifesync_app/presentation/pages/add_edit_bill_page.dart';
import 'package:lifesync_app/presentation/pages/create_shopping_page.dart';
import 'package:lifesync_app/presentation/widgets/ls_design.dart';
import 'package:lifesync_app/presentation/widgets/ls_date_time_picker_sheet.dart';
import 'package:lifesync_app/presentation/widgets/calculator_input_dialog.dart';
import 'package:lifesync_app/core/services/home_widget_service.dart';
import 'package:intl/intl.dart';
import 'dart:math' as math;
part 'reminders/shopping_tab.dart';
part 'reminders/agenda_tab.dart';
part 'reminders/bills_tab.dart';
part 'reminders/dashboard_tab.dart';

class RemindersPage extends ConsumerStatefulWidget {
  final int initialIndex;
  const RemindersPage({super.key, this.initialIndex = 0});

  @override
  ConsumerState<RemindersPage> createState() => _RemindersPageState();
}

class _RemindersPageState extends ConsumerState<RemindersPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  void _update(VoidCallback fn) => setState(fn);
  late TabController _tabController;
  DateTime _selectedDate = DateTime.now();
  String _periodScope = 'month'; // 'month', 'all', 'range'
  DateTimeRange? _selectedDateRange;
  String _agendaFilterMode = 'upcoming'; // 'upcoming', 'completed', 'all'
  String _shoppingFilterMode = 'unbought'; // 'unbought', 'bought', 'all'
  String _shoppingCategoryFilter = 'all';
  String _billFilterMode = 'all'; // 'all', 'unpaid', 'paid'
  final TextEditingController _agendaSearchController = TextEditingController();
  final TextEditingController _billSearchController = TextEditingController();
  final TextEditingController _shoppingSearchController =
      TextEditingController();
  String _agendaSearchQuery = '';
  String _billSearchQuery = '';
  String _shoppingSearchQuery = '';
  bool _pendingExpanded = true;
  bool _purchasedExpanded = false;
  Set<int> _pinnedReminderIds = {};
  Set<int> _pinnedBillIds = {};
  Set<int> _pinnedShoppingIds = {};

  @override
  void initState() {
    super.initState();
    _loadPinnedReminders();
    _tabController = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialIndex.clamp(0, 3),
    );
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> _loadPinnedReminders() async {
    final ids = await HomeWidgetService.getPinnedReminderIds();
    final billIds = await HomeWidgetService.getPinnedBillIds();
    final shoppingIds = await HomeWidgetService.getPinnedShoppingIds();
    if (mounted) {
      setState(() {
        _pinnedReminderIds = ids.toSet();
        _pinnedBillIds = billIds.toSet();
        _pinnedShoppingIds = shoppingIds.toSet();
      });
    }
  }

  Future<void> _togglePinReminder(int id) async {
    final result = await HomeWidgetService.togglePinReminder(id);
    if (result == null) {
      if (mounted) {
        showLsToast(
          context,
          AppTranslations.get(lang, 'maksimal_3_pin_widget'),
          type: LsToastType.warning,
        );
      }
    } else {
      if (mounted) {
        setState(() => _pinnedReminderIds = result.toSet());
        ref.invalidate(dashboardDataProvider);
      }
    }
  }

  Future<void> _togglePinBill(int id) async {
    final result = await HomeWidgetService.togglePinBill(id);
    if (result == null) {
      if (mounted) {
        showLsToast(
          context,
          AppTranslations.get(lang, 'maksimal_3_pin_widget'),
          type: LsToastType.warning,
        );
      }
    } else {
      if (mounted) {
        setState(() => _pinnedBillIds = result.toSet());
        ref.invalidate(dashboardDataProvider);
      }
    }
  }

  Future<void> _togglePinShopping(int id) async {
    final result = await HomeWidgetService.togglePinShopping(id);
    if (result == null) {
      if (mounted) {
        showLsToast(
          context,
          AppTranslations.get(lang, 'maksimal_3_pin_widget'),
          type: LsToastType.warning,
        );
      }
    } else {
      if (mounted) {
        setState(() => _pinnedShoppingIds = result.toSet());
        ref.invalidate(dashboardDataProvider);
      }
    }
  }

  void resetToDashboard() {
    if (_tabController.index != 0) {
      _tabController.animateTo(0);
    }
  }

  void switchToTab(int index) {
    if (index >= 0 && index < _tabController.length) {
      _tabController.animateTo(index);
    }
  }

  int get currentTabIndex => _tabController.index;
  String get lang => ref.watch(localeProvider).languageCode;
  String get dateLocale => lang == 'en' ? 'en_US' : 'id_ID';

  @override
  void dispose() {
    _tabController.dispose();
    _agendaSearchController.dispose();
    _billSearchController.dispose();
    _shoppingSearchController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {});
    }
  }

  // â”€â”€ Modal Konfirmasi Ceklist Item Belanja (Dengan Form Opsional) â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Future<void> _showShoppingCheckoffDialog(ShoppingItem item) async {
    final purchasedByController =
        TextEditingController(text: item.purchasedBy ?? '');
    final locationController = TextEditingController(text: item.location ?? '');
    double enteredPrice =
        (item.realizationPrice != null && item.realizationPrice! > 0)
            ? item.realizationPrice!
            : item.price;
    DateTime selectedDate = item.purchaseDate ?? DateTime.now();
    final currencyFmt = NumberFormat('#,###', 'id_ID');
    final priceController = TextEditingController(
      text: enteredPrice > 0 ? currencyFmt.format(enteredPrice.toInt()) : '',
    );

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;

            return Container(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
                top: 24,
                left: 24,
                right: 24,
              ),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981)
                                    .withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.shopping_bag_outlined,
                                  color: Color(0xFF10B981), size: 24),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              AppTranslations.get(lang, 'konfirmasi_dibeli'),
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      item.name,
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2563EB)),
                    ),
                    if (item.notes != null && item.notes!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                          '${AppTranslations.get(lang, 'catatan_label')} ${item.notes}',
                          style: const TextStyle(
                              fontSize: 12,
                              fontStyle: FontStyle.italic,
                              color: Colors.grey)),
                    ],
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: purchasedByController,
                      decoration: InputDecoration(
                        labelText:
                            AppTranslations.get(lang, 'dibeli_oleh_siapa'),
                        hintText: 'e.g. Ibu, Ayah, Siska',
                        filled: true,
                        fillColor: isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: locationController,
                      decoration: InputDecoration(
                        labelText: AppTranslations.get(lang, 'tempat_membeli'),
                        hintText: 'e.g. Pasar Tradisional, Minimarket',
                        filled: true,
                        fillColor: isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      readOnly: true,
                      controller: priceController,
                      onTap: () async {
                        final val = await showCalculatorInputDialog(
                          context: ctx,
                          title: lang == 'en'
                              ? 'Input Actual Price'
                              : 'Input Harga Realisasi',
                          initialValue: enteredPrice,
                        );
                        if (val != null) {
                          setModalState(() {
                            enteredPrice = val;
                            priceController.text = enteredPrice > 0
                                ? currencyFmt.format(enteredPrice.toInt())
                                : '';
                          });
                        }
                      },
                      decoration: InputDecoration(
                        labelText: lang == 'en'
                            ? 'Actual Price (Realization)'
                            : 'Harga Realisasi (Rp)',
                        prefixText: 'Rp ',
                        suffixIcon: const Icon(Icons.calculate,
                            color: Color(0xFF10B981)),
                        filled: true,
                        fillColor: isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                      ),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Color(0xFF10B981)),
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 2),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: Colors.grey.shade300),
                      ),
                      title: Text(AppTranslations.get(lang, 'waktu_pembelian'),
                          style: const TextStyle(
                              fontSize: 11, color: Colors.grey)),
                      subtitle: Text(
                        DateFormat('dd MMMM yyyy, HH:mm', dateLocale)
                            .format(selectedDate),
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: isDark ? Colors.white : Colors.black87),
                      ),
                      trailing: const Icon(Icons.calendar_today,
                          color: Color(0xFF2563EB), size: 18),
                      onTap: () async {
                        final pDate = await showLsDateTimePickerSheet(
                          context: ctx,
                          initialDateTime: selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                          enableTime: true,
                          title: AppTranslations.get(
                              lang, 'pilih_waktu_pembelian'),
                        );
                        if (pDate != null) {
                          setModalState(() {
                            selectedDate = pDate;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                              side: BorderSide(color: Colors.grey.shade300),
                            ),
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(AppTranslations.get(lang, 'batal'),
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.grey)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF10B981),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () async {
                              item.isChecked = true;
                              item.purchaseDate = selectedDate;
                              item.realizationPrice =
                                  enteredPrice > 0 ? enteredPrice : null;
                              item.purchasedBy =
                                  purchasedByController.text.trim().isEmpty
                                      ? null
                                      : purchasedByController.text.trim();
                              item.location =
                                  locationController.text.trim().isEmpty
                                      ? null
                                      : locationController.text.trim();
                              item.updatedAt = DateTime.now();

                              final dbService =
                                  ref.read(databaseServiceProvider);
                              if (!kIsWeb) {
                                await dbService.db.writeTxn(() async {
                                  await dbService.db.shoppingItems.put(item);
                                });
                                ref.invalidate(shoppingItemsProvider);
                              }

                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                            child: Text(
                                AppTranslations.get(lang, 'konfirmasi_selesai'),
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    purchasedByController.dispose();
    locationController.dispose();
    priceController.dispose();
  }

  String _formatReminderTime(Reminder r) {
    if (r.isRange) {
      final startStr =
          DateFormat('dd MMM yyyy', 'id_ID').format(r.targetDateTime);
      final endStr =
          DateFormat('dd MMM yyyy', 'id_ID').format(r.effectiveEndTime);
      if (r.isAllDay) {
        return '$startStr - $endStr (Full Day)';
      } else {
        final startHour = DateFormat('HH:mm', 'id_ID').format(r.targetDateTime);
        final endHour = DateFormat('HH:mm', 'id_ID').format(r.effectiveEndTime);
        return '$startStr $startHour - $endStr $endHour';
      }
    } else {
      final dateStr =
          DateFormat('dd MMM yyyy', 'id_ID').format(r.targetDateTime);
      if (r.isAllDay) {
        return '$dateStr (Full Day)';
      } else {
        final startHour = DateFormat('HH:mm', 'id_ID').format(r.targetDateTime);
        final endHour = DateFormat('HH:mm', 'id_ID').format(r.effectiveEndTime);
        return '$dateStr, $startHour - $endHour';
      }
    }
  }

  Color _getAgendaColor(Reminder r) {
    if (r.isRange) return const Color(0xFF8B5CF6); // Ungu untuk rentang waktu
    if (r.isAllDay)
      return Colors.amber.shade700; // Amber untuk seharian/full day
    return const Color(0xFF2563EB); // Biru untuk 1 hari dengan waktu
  }

  // â”€â”€ View-Only Pop-Up Detail Agenda (Card yang Diperbesar) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  void _showReminderDetailBottomSheet(Reminder r) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            final timeDisplay = _formatReminderTime(r);
            final agendaColor = _getAgendaColor(r);
            final isCompleted = r.realtimeStatus == 'Selesai';

            return Container(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
                top: 24,
                left: 24,
                right: 24,
              ),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: agendaColor.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(Icons.event_note_outlined,
                                  color: agendaColor, size: 24),
                            ),
                            const SizedBox(width: 12),
                            Text(AppTranslations.get(lang, 'detail_agenda'),
                                style: const TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.bold)),
                          ],
                        ),
                        IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                    const SizedBox(height: 16),

                    Text(r.title,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),

                    Row(
                      children: [
                        Icon(Icons.access_time, size: 16, color: agendaColor),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            timeDisplay,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: agendaColor),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Badges: Kategori, Prioritas, Full Day / Rentang, Status
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF2563EB).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Kategori: ${r.category == ReminderCategory.other && (r.customCategory?.isNotEmpty ?? false) ? r.customCategory! : r.category.name.toUpperCase()}',
                            style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF2563EB)),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: (r.priority == PriorityLevel.high
                                    ? Colors.red
                                    : (r.priority == PriorityLevel.medium
                                        ? Colors.orange
                                        : Colors.green))
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Prioritas: ${r.priority.name.toUpperCase()}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: r.priority == PriorityLevel.high
                                  ? Colors.red
                                  : (r.priority == PriorityLevel.medium
                                      ? Colors.orange
                                      : Colors.green),
                            ),
                          ),
                        ),
                        if (r.isAllDay)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color:
                                  Colors.amber.shade700.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Full Day',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.amber.shade700),
                            ),
                          ),
                        if (r.isRange)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF8B5CF6)
                                  .withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Rentang Waktu',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF8B5CF6)),
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: (isCompleted
                                    ? Colors.green
                                    : (r.realtimeStatus == 'Sedang Berjalan'
                                        ? Colors.blue
                                        : Colors.grey))
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Status: ${r.realtimeStatus}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isCompleted
                                  ? Colors.green
                                  : (r.realtimeStatus == 'Sedang Berjalan'
                                      ? Colors.blue
                                      : Colors.grey.shade700),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    if (r.description != null &&
                        r.description!.trim().isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F172A)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Text(
                          r.description!.trim(),
                          style: TextStyle(
                              fontSize: 13,
                              color: isDark
                                  ? Colors.white70
                                  : const Color(0xFF334155)),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (!isCompleted) ...[
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: LsColors.income,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                            elevation: 0,
                          ),
                          onPressed: () async {
                            r.status = ReminderStatus.completed;
                            r.completedAt = DateTime.now();
                            r.updatedAt = DateTime.now();
                            await ref
                                .read(reminderRepositoryProvider)
                                .saveReminder(r);
                            if (_pinnedReminderIds.contains(r.id)) {
                              final updatedPins =
                                  await HomeWidgetService.togglePinReminder(
                                      r.id);
                              if (updatedPins != null && mounted) {
                                setState(() =>
                                    _pinnedReminderIds = updatedPins.toSet());
                              }
                            }
                            ref.invalidate(remindersStreamProvider);
                            ref.invalidate(dashboardDataProvider);
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              showLsToast(
                                context,
                                'Agenda "${r.title}" berhasil diselesaikan!',
                                type: LsToastType.success,
                              );
                            }
                          },
                          icon:
                              const Icon(Icons.check_circle_rounded, size: 20),
                          label: Text(
                            AppTranslations.get(lang, 'agenda_selesai'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ] else if (r.canRevertToPending) ...[
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: LsColors.amber,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                            elevation: 0,
                          ),
                          onPressed: () async {
                            r.status = ReminderStatus.pending;
                            r.completedAt = null;
                            r.updatedAt = DateTime.now();
                            await ref
                                .read(reminderRepositoryProvider)
                                .saveReminder(r);
                            if (_pinnedReminderIds.contains(r.id)) {
                              final updatedPins =
                                  await HomeWidgetService.togglePinReminder(
                                      r.id);
                              if (updatedPins != null && mounted) {
                                setState(() =>
                                    _pinnedReminderIds = updatedPins.toSet());
                              }
                            }
                            ref.invalidate(remindersStreamProvider);
                            ref.invalidate(dashboardDataProvider);
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              showLsToast(
                                context,
                                lang == 'en'
                                    ? 'Schedule "${r.title}" status reverted to pending.'
                                    : 'Status agenda "${r.title}" dikembalikan menjadi Belum Selesai.',
                                type: LsToastType.warning,
                              );
                            }
                          },
                          icon: const Icon(Icons.undo_rounded, size: 20),
                          label: Text(
                            AppTranslations.get(lang, 'kembalikan_berjalan'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                              side: BorderSide(color: Colors.grey.shade400),
                            ),
                            onPressed: () {
                              Navigator.pop(ctx);
                              Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => CreateReminderPage(
                                          existingReminder: r)));
                            },
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: Text(
                                AppTranslations.get(lang, 'edit_agenda'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: Icon(
                            _pinnedReminderIds.contains(r.id)
                                ? Icons.push_pin
                                : Icons.push_pin_outlined,
                            color: _pinnedReminderIds.contains(r.id)
                                ? LsColors.brand
                                : LsColors.mute(context),
                          ),
                          tooltip: _pinnedReminderIds.contains(r.id)
                              ? 'Lepas Pin Widget'
                              : 'Pin ke Widget',
                          onPressed: () async {
                            await _togglePinReminder(r.id);
                            if (ctx.mounted) {
                              setModalState(() {});
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // â”€â”€ Modal Bayar / Batalkan Tagihan â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Future<void> _handleBillToggle(Bill bill) async {
    final isPaid = bill.isPaid;

    if (!isPaid) {
      double enteredRealization = bill.amount;
      DateTime selectedPaymentDate = DateTime.now();
      final notesController = TextEditingController();
      final currencyFmt = NumberFormat('#,###', 'id_ID');
      final realizationController = TextEditingController(
        text: currencyFmt.format(enteredRealization.toInt()),
      );

      final confirm = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) {
          return StatefulBuilder(
            builder: (ctx, setDialogState) {
              final isDark = Theme.of(ctx).brightness == Brightness.dark;
              final diff = enteredRealization - bill.amount;

              return Container(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
                  top: 24,
                  left: 24,
                  right: 24,
                ),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981)
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(Icons.payments_outlined,
                                    color: Color(0xFF10B981), size: 24),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Bayar: ${bill.name}',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(ctx, false),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F172A)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                                AppTranslations.get(
                                    lang, 'nominal_rencana_tagihan_titik'),
                                style: TextStyle(
                                    fontSize: 13,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.grey.shade600,
                                    fontWeight: FontWeight.w600)),
                            Text(
                                'Rp ${currencyFmt.format(bill.amount.toInt())}',
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF2563EB))),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        readOnly: true,
                        controller: realizationController,
                        onTap: () async {
                          final val = await showCalculatorInputDialog(
                            context: ctx,
                            title: AppTranslations.get(
                                lang, 'input_realisasi_pembayaran'),
                            initialValue: enteredRealization,
                          );
                          if (val != null && val >= 0) {
                            setDialogState(() {
                              enteredRealization = val;
                              realizationController.text = currencyFmt
                                  .format(enteredRealization.toInt());
                            });
                          }
                        },
                        decoration: InputDecoration(
                          labelText: AppTranslations.get(
                              lang, 'nominal_realisasi_pembayaran_rp'),
                          prefixText: 'Rp ',
                          suffixIcon: const Icon(Icons.calculate,
                              color: Color(0xFF10B981)),
                          filled: true,
                          fillColor:
                              isDark ? const Color(0xFF0F172A) : Colors.white,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14)),
                          enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide:
                                  BorderSide(color: Colors.grey.shade300)),
                        ),
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Color(0xFF10B981)),
                      ),
                      const SizedBox(height: 10),
                      if (diff < 0) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.amber.shade300),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline,
                                  color: Colors.amber, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Kurang (Sisa): Rp ${currencyFmt.format(diff.abs().toInt())}',
                                  style: TextStyle(
                                      color: Colors.amber.shade900,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else if (diff > 0) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.blue.shade300),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.add_circle_outline,
                                  color: Colors.blue, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Kelebihan: Rp ${currencyFmt.format(diff.toInt())}',
                                  style: TextStyle(
                                      color: Colors.blue.shade900,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.green.shade300),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle_outline,
                                  color: Colors.green, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Lunas Sesuai Rencana',
                                  style: TextStyle(
                                      color: Colors.green.shade900,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: Colors.grey.shade300),
                        ),
                        title: Text(
                            AppTranslations.get(lang, 'tanggal_pembayaran'),
                            style: const TextStyle(
                                fontSize: 12, color: Colors.grey)),
                        subtitle: Text(
                          DateFormat('dd MMMM yyyy, HH:mm', dateLocale)
                              .format(selectedPaymentDate),
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: isDark ? Colors.white : Colors.black87),
                        ),
                        trailing: const Icon(Icons.calendar_today,
                            color: Color(0xFF2563EB), size: 20),
                        onTap: () async {
                          final pDate = await showLsDateTimePickerSheet(
                            context: ctx,
                            initialDateTime: selectedPaymentDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                            enableTime: true,
                            title: AppTranslations.get(
                                lang, 'pilih_waktu_pembayaran'),
                          );
                          if (pDate != null) {
                            setDialogState(() {
                              selectedPaymentDate = pDate;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: notesController,
                        decoration: InputDecoration(
                          labelText: AppTranslations.get(
                              lang, 'catatan_realisasi_opsional'),
                          hintText: AppTranslations.get(
                              lang, 'contoh_catatan_realisasi'),
                          filled: true,
                          fillColor:
                              isDark ? const Color(0xFF0F172A) : Colors.white,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14)),
                          enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide:
                                  BorderSide(color: Colors.grey.shade300)),
                        ),
                        maxLines: 2,
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12)),
                                side: BorderSide(color: Colors.grey.shade300),
                              ),
                              onPressed: () => Navigator.pop(ctx, false),
                              child: Text(AppTranslations.get(lang, 'batal'),
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.grey)),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF10B981),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: () => Navigator.pop(ctx, true),
                              child: Text(
                                  AppTranslations.get(lang, 'konfirmasi_bayar'),
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );

      if (confirm == true) {
        final enteredNotes = notesController.text.trim();

        bill.isPaid = true;
        bill.realizationAmount = enteredRealization;
        bill.paidAt = selectedPaymentDate;
        bill.updatedAt = DateTime.now();
        if (enteredNotes.isNotEmpty) {
          bill.notes = (bill.notes != null && bill.notes!.isNotEmpty)
              ? '${bill.notes}\n[Bayar ${DateFormat('dd/MM/yy').format(selectedPaymentDate)}]: $enteredNotes'
              : '[Bayar ${DateFormat('dd/MM/yy').format(selectedPaymentDate)}]: $enteredNotes';
        }

        await ref.read(billRepositoryProvider).saveBill(bill);

        if (mounted) {
          showLsToast(
            context,
            lang == 'en'
                ? 'Bill "${bill.name}" marked as paid!'
                : 'Tagihan "${bill.name}" berhasil dibayar!',
            type: LsToastType.success,
          );
        }
      }
      notesController.dispose();
      realizationController.dispose();
    } else {
      final lang = ref.watch(localeProvider).languageCode;
      final confirm = await showLsConfirmDialog(
        context: context,
        title: AppTranslations.get(lang, 'batalkan_pembayaran'),
        message: lang == 'en'
            ? 'Bill "${bill.name}" will be reverted to Unpaid.'
            : 'Status tagihan "${bill.name}" akan dikembalikan menjadi Belum Dibayar.',
        confirmLabel: AppTranslations.get(lang, 'batal_bayar'),
        cancelLabel: AppTranslations.get(lang, 'batal'),
        isDanger: true,
        customIcon: Icons.cancel_outlined,
      );

      if (confirm == true) {
        bill.isPaid = false;
        bill.realizationAmount = 0.0;
        bill.paidAt = null;
        bill.updatedAt = DateTime.now();

        await ref.read(billRepositoryProvider).saveBill(bill);

        if (mounted) {
          showLsToast(
            context,
            lang == 'en'
                ? 'Bill "${bill.name}" reverted to Unpaid.'
                : 'Status tagihan "${bill.name}" dikembalikan ke Belum Dibayar.',
            type: LsToastType.warning,
          );
        }
      }
    }
  }

  List<int> _computeStats(
    AsyncValue<List<Reminder>> remindersAsync,
    AsyncValue<List<Bill>> billsAsync,
    AsyncValue<List<ShoppingItem>> shoppingAsync,
  ) {
    final reminders = (remindersAsync.valueOrNull ?? const <Reminder>[])
        .where((r) => !r.deleted)
        .toList();
    final bills = billsAsync.valueOrNull ?? const <Bill>[];
    final shopping = (shoppingAsync.valueOrNull ?? const <ShoppingItem>[])
        .where((i) => !i.deleted)
        .toList();
    return [
      reminders.length,
      reminders.where((r) => r.realtimeStatus == 'Selesai').length,
      bills.length,
      bills.where((b) => b.isPaid).length,
      shopping.length,
      shopping.where((i) => i.isChecked).length,
    ];
  }

  // â”€â”€ Navigasi periode & filter â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  bool _matchesPeriod(DateTime date) {
    if (_periodScope == 'all') return true;
    if (_periodScope == 'range' && _selectedDateRange != null) {
      final start = DateTime(_selectedDateRange!.start.year,
          _selectedDateRange!.start.month, _selectedDateRange!.start.day);
      final end = DateTime(
          _selectedDateRange!.end.year,
          _selectedDateRange!.end.month,
          _selectedDateRange!.end.day,
          23,
          59,
          59);
      return date.isAfter(start.subtract(const Duration(seconds: 1))) &&
          date.isBefore(end.add(const Duration(seconds: 1)));
    }
    return date.year == _selectedDate.year && date.month == _selectedDate.month;
  }

  void _shiftMonth(int delta) {
    setState(() {
      _selectedDate =
          DateTime(_selectedDate.year, _selectedDate.month + delta, 1);
    });
  }

  Future<void> _pickMonth() async {
    final picked = await showLsDateTimePickerSheet(
      context: context,
      initialDateTime: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      enableTime: false,
      title: AppTranslations.get(lang, 'pilih_bulan_tanggal'),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = picked;
        _periodScope = 'month';
      });
    }
  }

  Future<void> _pickDateRange() async {
    final picked = await showLsDateRangePickerSheet(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      initialDateRange: _selectedDateRange ??
          DateTimeRange(
            start: DateTime(_selectedDate.year, _selectedDate.month, 1),
            end: DateTime(_selectedDate.year, _selectedDate.month + 1, 0),
          ),
      title: AppTranslations.get(lang, 'pilih_rentang_tanggal_agenda'),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDateRange = picked;
        _periodScope = 'range';
      });
    }
  }

  Widget _buildIconFilterButton<T>({
    required T value,
    required IconData icon,
    required Color color,
    required bool isHighlighted,
    required String tooltip,
    required List<LsDropdownOption<T>> options,
    required ValueChanged<T> onSelected,
  }) {
    return Theme(
      data: Theme.of(context).copyWith(
        popupMenuTheme: PopupMenuThemeData(
          color: LsColors.surface(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: LsColors.line(context)),
          ),
          elevation: 6,
        ),
      ),
      child: PopupMenuButton<T>(
        tooltip: tooltip,
        initialValue: value,
        onSelected: onSelected,
        offset: const Offset(0, 40),
        itemBuilder: (ctx) => options.map((opt) {
          final isSelected = opt.value == value;
          final itemColor =
              opt.color ?? (isSelected ? LsColors.brand : LsColors.ink(ctx));
          return PopupMenuItem<T>(
            value: opt.value,
            child: Row(
              children: [
                Icon(opt.icon, size: 18, color: itemColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    opt.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          isSelected ? FontWeight.w800 : FontWeight.w600,
                      color: itemColor,
                    ),
                  ),
                ),
                if (isSelected)
                  Icon(Icons.check_rounded, size: 16, color: itemColor),
              ],
            ),
          );
        }).toList(),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: isHighlighted
                ? color.withValues(alpha: 0.12)
                : LsColors.paper(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isHighlighted ? color : LsColors.line(context),
              width: isHighlighted ? 1.5 : 1.0,
            ),
          ),
          child: Icon(icon,
              size: 18, color: isHighlighted ? color : LsColors.ink(context)),
        ),
      ),
    );
  }

  Widget _filterHeader({Widget? extraAction}) {
    String label;
    if (_periodScope == 'all') {
      label = 'Semua Data';
    } else if (_periodScope == 'range' && _selectedDateRange != null) {
      final s = _selectedDateRange!.start;
      final e = _selectedDateRange!.end;
      label =
          '${DateFormat('d MMM', 'id_ID').format(s)} – ${DateFormat('d MMM yyyy', 'id_ID').format(e)}';
    } else {
      label = DateFormat('MMMM yyyy', 'id_ID').format(_selectedDate);
    }

    final isMonth = _periodScope == 'month';

    Widget arrow(IconData icon, int delta) => InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: isMonth ? () => _shiftMonth(delta) : null,
          child: Opacity(
            opacity: isMonth ? 1.0 : 0.25,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: LsColors.paper(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: LsColors.line(context)),
              ),
              child: Icon(icon, size: 18, color: LsColors.ink(context)),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: LsColors.surface(context),
        border: Border(bottom: BorderSide(color: LsColors.line(context))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // KIRI: Dropdown 1 (Filter Periode)
          _buildIconFilterButton<String>(
            value: _periodScope,
            icon: _periodScope == 'range'
                ? Icons.date_range_rounded
                : (_periodScope == 'all'
                    ? Icons.all_inclusive_rounded
                    : Icons.calendar_today_rounded),
            color: LsColors.brand,
            isHighlighted: _periodScope != 'month',
            tooltip: 'Filter Periode',
            options: const [
              LsDropdownOption(
                  value: 'month',
                  label: 'Bulan Ini',
                  icon: Icons.calendar_today_outlined),
              LsDropdownOption(
                  value: 'all',
                  label: 'Semua Data',
                  icon: Icons.all_inclusive_outlined),
              LsDropdownOption(
                  value: 'range',
                  label: 'Pilih Rentang',
                  icon: Icons.date_range_outlined),
            ],
            onSelected: (val) {
              if (val == 'range') {
                _pickDateRange();
              } else {
                setState(() {
                  _periodScope = val;
                  if (val == 'month') _selectedDate = DateTime.now();
                });
              }
            },
          ),

          // TENGAH: Navigasi Bulan yang Diapit
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              arrow(Icons.chevron_left_rounded, -1),
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  if (_periodScope == 'range') {
                    _pickDateRange();
                  } else {
                    _pickMonth();
                  }
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: LsColors.paper(context),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: LsColors.line(context)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: LsColors.ink(context),
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.arrow_drop_down_rounded,
                          size: 18, color: LsColors.mute(context)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              arrow(Icons.chevron_right_rounded, 1),
            ],
          ),

          // KANAN: Dropdown 2 (Filter Tambahan) atau Penyeimbang Simetris
          if (extraAction != null) extraAction else const SizedBox(width: 38),
        ],
      ),
    );
  }

  Widget _emptyState(IconData icon, String text) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
                color: LsColors.brand.withValues(alpha: 0.1),
                shape: BoxShape.circle),
            child: Icon(icon, size: 32, color: LsColors.brand),
          ),
          const SizedBox(height: 12),
          Text(text,
              style: TextStyle(
                  color: LsColors.mute(context),
                  fontSize: 14,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _pillTabBar(List<int> counts) {
    final lang = ref.watch(localeProvider).languageCode;
    final labels = [
      AppTranslations.get(lang, 'ringkasan'),
      AppTranslations.get(lang, 'agenda'),
      AppTranslations.get(lang, 'tagihan'),
      AppTranslations.get(lang, 'belanja'),
    ];
    final badge = [
      null,
      counts[0] - counts[1],
      counts[2] - counts[3],
      counts[4] - counts[5]
    ];
    final anim = _tabController.animation ?? _tabController;

    return Container(
      color: LsColors.surface(context),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: LsColors.paper(context),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: LsColors.line(context)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final itemWidth = constraints.maxWidth / 4;

            return Stack(
              children: [
                // Gliding fluid droplet indicator ("mengecil -> tetesan menjalar -> membesar")
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: anim,
                    builder: (context, _) {
                      final animVal = _tabController.animation?.value ??
                          _tabController.index.toDouble();

                      // Liquid droplet shrink & stretch factor (0.0 at rest, 1.0 at midpoint between tabs)
                      final distFromInt = (animVal - animVal.round()).abs();
                      final transit = math.sin(distFromInt *
                          math.pi); // 0.0 at rest, 1.0 at midpoint

                      // Direction of travel (positive if moving right, negative if moving left)
                      final targetInt = animVal.round();
                      final movingDiff = animVal - targetInt;
                      final moveSign = movingDiff >= 0 ? 1.0 : -1.0;

                      // When moving, the fluid droplet contracts ("mengecil") from itemWidth down to a tight bead
                      final currentWidth =
                          itemWidth - (itemWidth * 0.42 * transit);
                      final center = (animVal + 0.5) * itemWidth;
                      final left = (center - currentWidth / 2).clamp(
                        0.0,
                        constraints.maxWidth - currentWidth,
                      );

                      final verticalInset = 3.5 * transit;
                      final dropletRadius = 20.0 - (4.0 * transit);

                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // Trailing micro-droplet 2 (tetesan kecil kedua)
                          if (transit > 0.25)
                            Positioned(
                              left: (center -
                                      (moveSign *
                                          (currentWidth * 0.5 +
                                              16.0 * transit)))
                                  .clamp(
                                0.0,
                                constraints.maxWidth - 5.0,
                              ),
                              top: 13.0,
                              child: Opacity(
                                opacity:
                                    ((transit - 0.25) / 0.75).clamp(0.0, 1.0),
                                child: Container(
                                  width: 4.5,
                                  height: 4.5,
                                  decoration: const BoxDecoration(
                                    color: LsColors.brand,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ),

                          // Trailing micro-droplet 1 (tetesan kecil pertama)
                          if (transit > 0.15)
                            Positioned(
                              left: (center -
                                      (moveSign *
                                          (currentWidth * 0.5 + 8.5 * transit)))
                                  .clamp(
                                0.0,
                                constraints.maxWidth - 7.0,
                              ),
                              top: 12.0,
                              child: Opacity(
                                opacity:
                                    ((transit - 0.15) / 0.85).clamp(0.0, 1.0),
                                child: Container(
                                  width: 6.5,
                                  height: 6.5,
                                  decoration: const BoxDecoration(
                                    color: LsColors.brand,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ),

                          // Main fluid droplet (lingkaran utama yang mengecil saat jalan, membesar di tujuan)
                          Positioned(
                            left: left,
                            top: verticalInset,
                            bottom: verticalInset,
                            width: currentWidth,
                            child: Container(
                              decoration: BoxDecoration(
                                // Solid clean brand color, NO AI neon gradient!
                                color: LsColors.brand,
                                borderRadius:
                                    BorderRadius.circular(dropletRadius),
                                boxShadow: [
                                  BoxShadow(
                                    color: LsColors.brand.withValues(
                                        alpha: 0.28 + (0.08 * transit)),
                                    blurRadius: 6 + (4 * transit),
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                // Tab items
                Row(
                  children: List.generate(4, (i) {
                    final n = badge[i];
                    return Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          _tabController.animateTo(
                            i,
                            duration: const Duration(milliseconds: 320),
                            curve: Curves
                                .easeOutBack, // snappy elastic liquid rebound
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          color: Colors.transparent,
                          child: AnimatedBuilder(
                            animation: anim,
                            builder: (context, _) {
                              final animVal = _tabController.animation?.value ??
                                  _tabController.index.toDouble();
                              final dist = (animVal - i).abs().clamp(0.0, 1.0);
                              final activeFactor = 1.0 - dist;

                              final textColor = Color.lerp(
                                LsColors.mute(context),
                                Colors.white,
                                activeFactor,
                              )!;
                              final isSelected = activeFactor > 0.5;

                              return Transform.scale(
                                scale: 1.0 + (0.05 * activeFactor),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        labels[i],
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: isSelected
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: textColor,
                                          letterSpacing:
                                              isSelected ? -0.2 : 0.0,
                                        ),
                                      ),
                                    ),
                                    if (n != null && n > 0) ...[
                                      const SizedBox(width: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 5, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: Color.lerp(
                                            LsColors.brand
                                                .withValues(alpha: 0.14),
                                            Colors.white
                                                .withValues(alpha: 0.25),
                                            activeFactor,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          '$n',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: Color.lerp(
                                              LsColors.brand,
                                              Colors.white,
                                              activeFactor,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final remindersAsync = ref.watch(remindersStreamProvider);
    final shoppingAsync = ref.watch(shoppingItemsProvider);
    final monthKey = DateFormat('yyyy-MM').format(_selectedDate);
    final billsAsync = ref.watch(billsStreamProvider(monthKey));

    final currencyFmt = NumberFormat('#,###', 'id_ID');
    final counts = _computeStats(remindersAsync, billsAsync, shoppingAsync);

    return Scaffold(
      backgroundColor: LsColors.paper(context),
      appBar: AppBar(
        backgroundColor: LsColors.surface(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 20,
        title: const Padding(
          padding: EdgeInsets.symmetric(vertical: 6.0),
          child: LsBrandLogo(
            variant: LsLogoVariant.full,
            width: 175,
            height: 42,
            alignment: Alignment.centerLeft,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: _pillTabBar(counts),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildRemindersDashboard7Days(
              remindersAsync, billsAsync, shoppingAsync, currencyFmt),
          _buildAgendaTab(remindersAsync),
          _buildBillsTab(billsAsync, currencyFmt),
          _buildShoppingTab(shoppingAsync, currencyFmt),
        ],
      ),
    );
  }

  // â”€â”€ Tab Agenda â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _buildAgendaFilterIcon() {
    return _buildIconFilterButton<String>(
      value: _agendaFilterMode,
      icon: _agendaFilterMode == 'upcoming'
          ? Icons.upcoming_outlined
          : (_agendaFilterMode == 'completed'
              ? Icons.check_circle_outline
              : Icons.list_alt_rounded),
      color:
          _agendaFilterMode == 'completed' ? LsColors.income : LsColors.brand,
      isHighlighted: _agendaFilterMode != 'all',
      tooltip: 'Status Agenda',
      options: const [
        LsDropdownOption(
            value: 'upcoming',
            label: 'Mendatang',
            icon: Icons.upcoming_outlined),
        LsDropdownOption(
            value: 'completed',
            label: 'Selesai',
            icon: Icons.check_circle_outline),
        LsDropdownOption(
            value: 'all', label: 'Semua Agenda', icon: Icons.list_alt_rounded),
      ],
      onSelected: (val) => setState(() => _agendaFilterMode = val),
    );
  }
}
