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

class RemindersPage extends ConsumerStatefulWidget {
  final int initialIndex;
  const RemindersPage({super.key, this.initialIndex = 0});

  @override
  ConsumerState<RemindersPage> createState() => _RemindersPageState();
}

class _RemindersPageState extends ConsumerState<RemindersPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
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

  Widget _buildAgendaTab(AsyncValue<List<Reminder>> remindersAsync) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _agendaSearchController,
                  onChanged: (val) =>
                      setState(() => _agendaSearchQuery = val.trim()),
                  decoration: InputDecoration(
                    hintText: AppTranslations.get(
                        ref.watch(localeProvider).languageCode, 'cari_agenda'),
                    hintStyle:
                        TextStyle(fontSize: 13, color: LsColors.mute(context)),
                    prefixIcon: const Icon(Icons.search,
                        size: 20, color: LsColors.brand),
                    suffixIcon: _agendaSearchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _agendaSearchController.clear();
                              FocusScope.of(context).unfocus();
                              setState(() => _agendaSearchQuery = '');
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
              _buildAgendaFilterIcon(),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: LsHintCard(
            title: lang == 'en' ? 'Agenda Guide' : 'Panduan Agenda',
            lines: [
              lang == 'en'
                  ? '• Sorted by priority: HIGH → MEDIUM → LOW, then nearest time.'
                  : '• Urutan otomatis: HIGH → MEDIUM → LOW, lalu waktu terdekat.',
              lang == 'en'
                  ? '• Tap an agenda to mark Completed or revert to Pending.'
                  : '• Ketuk agenda untuk menandai Selesai atau mengembalikan ke Aktif.',
            ],
          ),
        ),
        Expanded(
          child: remindersAsync.when(
            data: (reminders) {
              final activeReminders =
                  reminders.where((r) => !r.deleted).toList();
              final searched = activeReminders.where((r) {
                if (_agendaSearchQuery.isNotEmpty) {
                  final q = _agendaSearchQuery.toLowerCase();
                  final matchTitle = r.title.toLowerCase().contains(q);
                  final matchDesc =
                      (r.description ?? '').toLowerCase().contains(q);
                  if (!matchTitle && !matchDesc) return false;
                }
                return true;
              }).toList();

              final filtered = searched.where((r) {
                if (_agendaFilterMode == 'upcoming') {
                  return r.realtimeStatus != 'Selesai';
                } else if (_agendaFilterMode == 'completed') {
                  return r.realtimeStatus == 'Selesai';
                }
                return true;
              }).toList()
                ..sort((a, b) => a.targetDateTime.compareTo(b.targetDateTime));

              return _buildAgendaList(filtered);
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, st) => Center(child: Text('Error: $e')),
          ),
        ),
      ],
    );
  }

  Widget _buildAgendaList(List<Reminder> items) {
    if (items.isEmpty) {
      return _emptyState(Icons.event_note_outlined, 'Belum ada agenda.');
    }

    final ongoing = items.where((r) => r.realtimeStatus != 'Selesai').toList()
      ..sort(Reminder.compareByPriorityAndTime);
    final completed = items.where((r) => r.realtimeStatus == 'Selesai').toList()
      ..sort((a, b) {
        final at = a.completedAt ?? a.targetDateTime;
        final bt = b.completedAt ?? b.targetDateTime;
        return bt.compareTo(at);
      });

    final entries = <Object>[];
    final perDay = <DateTime, int>{};
    void appendGrouped(List<Reminder> list, String sectionHeader) {
      if (list.isEmpty) return;
      entries.add(sectionHeader);
      DateTime? lastDay;
      for (final r in list) {
        final d = DateTime(r.targetDateTime.year, r.targetDateTime.month,
            r.targetDateTime.day);
        if (lastDay == null || d != lastDay) {
          entries.add(d);
          lastDay = d;
        }
        entries.add(r);
        perDay[d] = (perDay[d] ?? 0) + 1;
      }
    }

    if (ongoing.isNotEmpty) {
      entries.add('__section_ongoing__:${ongoing.length}');
      entries.addAll(ongoing);
    }
    if (completed.isNotEmpty) {
      appendGrouped(completed, '__section_completed__:${completed.length}');
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 84),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final e = entries[index];
        if (e is String && e.startsWith('__section_')) {
          final isOngoing = e.startsWith('__section_ongoing__:');
          final count = e.split(':').last;
          final color = isOngoing ? LsColors.brand : LsColors.income;
          return Padding(
            padding: EdgeInsets.only(top: index == 0 ? 4 : 18, bottom: 4),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  isOngoing ? 'Aktif / Mendatang ($count)' : 'Selesai ($count)',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
          );
        }
        if (e is DateTime) {
          final isToday = e == today;
          return Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Row(
              children: [
                Expanded(
                    child: LsEyebrow(
                        DateFormat('EEEE, dd MMM yyyy', 'id_ID').format(e),
                        color: isToday ? LsColors.brand : null)),
                if (isToday) ...[
                  const LsChip('Hari Ini', color: LsColors.brand),
                  const SizedBox(width: 6)
                ],
                LsChip('${perDay[e]} agenda', color: LsColors.mute(context)),
              ],
            ),
          );
        }
        return _buildAgendaRow(e as Reminder);
      },
    );
  }

  // â”€â”€ Tab Tagihan â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Future<void> _copyBillToNextMonth(Bill bill) async {
    final nextMonthDate = DateTime(_selectedDate.year, _selectedDate.month + 1);
    final nextMonthKey = DateFormat('yyyy-MM').format(nextMonthDate);

    final newDay = bill.dueDate.day.clamp(1, 28);
    final nextDueDate =
        DateTime(nextMonthDate.year, nextMonthDate.month, newDay);

    final repo = ref.read(billRepositoryProvider);

    final isDup = await repo.checkDuplicateBill(bill.name, nextMonthKey);
    if (isDup && mounted) {
      final confirm = await showLsConfirmDialog(
        context: context,
        title: AppTranslations.get(lang, 'duplikasi_tagihan'),
        message: lang == 'en'
            ? 'Bill "${bill.name}" for ${DateFormat('MMMM yyyy', dateLocale).format(nextMonthDate)} already exists.\n\nDo you want to create a new copy?'
            : 'Tagihan "${bill.name}" untuk bulan ${DateFormat('MMMM yyyy', dateLocale).format(nextMonthDate)} sudah tersedia.\n\nApakah Anda ingin membuat salinan baru?',
        confirmLabel: AppTranslations.get(lang, 'ya_salin'),
        cancelLabel: AppTranslations.get(lang, 'batal'),
      );

      if (confirm != true) return;
    }

    await repo.copyBillToMonth(bill, nextMonthKey, nextDueDate);

    if (mounted) {
      showLsToast(
        context,
        lang == 'en'
            ? 'Bill "${bill.name}" copied to ${DateFormat('MMMM yyyy', dateLocale).format(nextMonthDate)}'
            : 'Tagihan "${bill.name}" berhasil disalin ke ${DateFormat('MMMM yyyy', dateLocale).format(nextMonthDate)}',
        type: LsToastType.success,
      );
    }
  }

  Future<void> _confirmDeleteBill(Bill bill) async {
    final repo = ref.read(billRepositoryProvider);
    if (bill.billType == 'receivable') {
      final confirm = await showLsConfirmDialog(
        context: context,
        title: AppTranslations.get(lang, 'hapus_piutang_tanya'),
        message: lang == 'en'
            ? 'Are you sure you want to delete receivable "${bill.name}"?'
            : 'Apakah Anda yakin ingin menghapus piutang "${bill.name}"?',
        confirmLabel: AppTranslations.get(lang, 'hapus'),
        cancelLabel: AppTranslations.get(lang, 'batal'),
        isDanger: true,
      );
      if (confirm == true) {
        await repo.deleteBill(bill.id);
      }
      return;
    }

    final monthLabel = DateFormat('MMMM yyyy', dateLocale).format(bill.dueDate);
    final scope = await showLsBillDeleteDialog(
      context: context,
      billName: bill.name,
      monthLabel: monthLabel,
    );
    if (scope == null || !mounted) return;

    if (scope == LsBillDeleteScope.thisMonthOnly) {
      await repo.deleteBillThisMonthOnly(bill);
      if (mounted) {
        showLsToast(
          context,
          lang == 'en'
              ? 'Bill "${bill.name}" deleted for $monthLabel only.'
              : 'Tagihan "${bill.name}" dihapus untuk bulan $monthLabel saja.',
          type: LsToastType.warning,
        );
      }
    } else if (scope == LsBillDeleteScope.thisAndFutureMonths) {
      await repo.deleteBillThisAndFutureMonths(bill);
      if (mounted) {
        showLsToast(
          context,
          lang == 'en'
              ? 'Bill "${bill.name}" deleted for $monthLabel and future months.'
              : 'Tagihan "${bill.name}" dihapus untuk $monthLabel dan bulan-bulan berikutnya.',
          type: LsToastType.error,
        );
      }
    }
  }

  Widget _buildBillFilterIcon() {
    return _buildIconFilterButton<String>(
      value: _billFilterMode,
      icon: _billFilterMode == 'unpaid'
          ? Icons.hourglass_empty_rounded
          : (_billFilterMode == 'paid'
              ? Icons.check_circle_outline
              : Icons.receipt_long_outlined),
      color: _billFilterMode == 'paid'
          ? LsColors.income
          : (_billFilterMode == 'unpaid' ? LsColors.expense : LsColors.brand),
      isHighlighted: _billFilterMode != 'all',
      tooltip: 'Status Tagihan',
      options: const [
        LsDropdownOption(
            value: 'all',
            label: 'Semua Tagihan',
            icon: Icons.receipt_long_outlined),
        LsDropdownOption(
            value: 'unpaid',
            label: 'Belum Lunas',
            icon: Icons.hourglass_empty_rounded,
            color: LsColors.expense),
        LsDropdownOption(
            value: 'paid',
            label: 'Lunas',
            icon: Icons.check_circle_outline,
            color: LsColors.income),
      ],
      onSelected: (val) => setState(() => _billFilterMode = val),
    );
  }

  Widget _buildBillsTab(AsyncValue<List<Bill>> billsAsync, NumberFormat fmt) {
    return Column(
      children: [
        _filterHeader(extraAction: _buildBillFilterIcon()),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _billSearchController,
            onChanged: (val) => setState(() => _billSearchQuery = val.trim()),
            decoration: InputDecoration(
              hintText: lang == 'en' ? 'Search bills...' : 'Cari tagihan...',
              hintStyle: TextStyle(fontSize: 13, color: LsColors.mute(context)),
              prefixIcon:
                  const Icon(Icons.search, size: 20, color: LsColors.brand),
              suffixIcon: _billSearchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _billSearchController.clear();
                        FocusScope.of(context).unfocus();
                        setState(() => _billSearchQuery = '');
                      },
                    )
                  : null,
              isDense: true,
              filled: true,
              fillColor: LsColors.surface(context),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: LsHintCard(
            title: lang == 'en'
                ? 'Bills & Receivables'
                : 'Panduan Tagihan & Piutang',
            lines: [
              lang == 'en'
                  ? '• Unpaid items stay on top (red), paid items move below (green).'
                  : '• Belum Lunas selalu di atas (merah), Sudah Lunas di bawah (hijau).',
              lang == 'en'
                  ? '• Tap any card to record payment. Receivables stay separate from Finance.'
                  : '• Ketuk kartu untuk catat pembayaran. Piutang tidak masuk ke catatan keuangan utama.',
            ],
          ),
        ),
        Expanded(
          child: billsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('Error: $err')),
            data: (bills) {
              final periodFiltered = bills.where((b) {
                if (b.deleted || !_matchesPeriod(b.dueDate)) return false;
                if (_billSearchQuery.isNotEmpty) {
                  final q = _billSearchQuery.toLowerCase();
                  final matchName = b.name.toLowerCase().contains(q);
                  final matchNotes = (b.notes ?? '').toLowerCase().contains(q);
                  final matchPaidBy =
                      (b.paidBy ?? '').toLowerCase().contains(q);
                  final matchRecvBy =
                      (b.receivedBy ?? '').toLowerCase().contains(q);
                  if (!matchName &&
                      !matchNotes &&
                      !matchPaidBy &&
                      !matchRecvBy) {
                    return false;
                  }
                }
                return true;
              }).toList();
              final displayBills = periodFiltered.where((b) {
                if (_billFilterMode == 'unpaid') return !b.isPaid;
                if (_billFilterMode == 'paid') return b.isPaid;
                return true;
              }).toList()
                ..sort((a, b) {
                  if (a.isPaid != b.isPaid) {
                    return a.isPaid ? 1 : -1;
                  }
                  return a.dueDate.compareTo(b.dueDate);
                });

              if (displayBills.isEmpty) {
                return _emptyState(
                    Icons.receipt_long_outlined, 'Belum ada data tagihan.');
              }

              final unpaidBills = displayBills.where((b) => !b.isPaid).toList();
              final paidBills = displayBills.where((b) => b.isPaid).toList();

              double totalPlan = 0, totalReal = 0, totalRemaining = 0;
              int paid = 0;
              for (final b in displayBills) {
                final real = b.realizationAmount ?? 0.0;
                totalPlan += b.amount;
                totalReal += real;
                if (b.isPaid) {
                  paid++;
                } else {
                  totalRemaining +=
                      (b.amount - real).clamp(0.0, double.infinity);
                }
              }
              final progress =
                  displayBills.isEmpty ? 0.0 : paid / displayBills.length;

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                children: [
                  LsHeroCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                                child: LsEyebrow('Sisa Tagihan',
                                    color: Colors.white70)),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(20)),
                              child: Text(
                                  '$paid / ${displayBills.length} Lunas',
                                  style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Rp ${fmt.format(totalRemaining.toInt())}',
                            style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                height: 1.1,
                                letterSpacing: -0.5),
                          ),
                        ),
                        const SizedBox(height: 14),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 8,
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.2),
                            color: LsColors.income,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                                child: _heroStat('Total Rencana',
                                    'Rp ${fmt.format(totalPlan.toInt())}')),
                            const SizedBox(width: 10),
                            Expanded(
                                child: _heroStat('Total Realisasi',
                                    'Rp ${fmt.format(totalReal.toInt())}')),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (unpaidBills.isNotEmpty) ...[
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                            color: LsColors.expense,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            lang == 'en'
                                ? 'Unpaid (${unpaidBills.length})'
                                : 'Belum Lunas (${unpaidBills.length})',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: LsColors.expense,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final bill in unpaidBills) _buildBillCard(bill, fmt),
                  ],
                  if (unpaidBills.isNotEmpty && paidBills.isNotEmpty)
                    const SizedBox(height: 14),
                  if (paidBills.isNotEmpty) ...[
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                            color: LsColors.income,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            lang == 'en'
                                ? 'Paid (${paidBills.length})'
                                : 'Sudah Lunas (${paidBills.length})',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: LsColors.income,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final bill in paidBills) _buildBillCard(bill, fmt),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _heroStat(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white70)),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildBillCard(Bill bill, NumberFormat fmt) {
    final realization = bill.realizationAmount ?? 0.0;
    final diff = realization - bill.amount;
    final remaining = (bill.amount - realization).clamp(0.0, double.infinity);
    final today = DateTime.now();
    final overdue = !bill.isPaid &&
        bill.dueDate.isBefore(DateTime(today.year, today.month, today.day));

    String statusText;
    Color statusColor;
    if (bill.isPaid) {
      if (diff > 0) {
        statusText = 'Kelebihan: Rp ${fmt.format(diff.toInt())}';
        statusColor = LsColors.brand;
      } else if (diff < 0) {
        statusText = 'Hemat: Rp ${fmt.format(diff.abs().toInt())}';
        statusColor = LsColors.amber;
      } else {
        statusText = 'Lunas Sesuai Rencana';
        statusColor = LsColors.income;
      }
    } else {
      statusText = realization > 0
          ? 'Sisa Tagihan: Rp ${fmt.format(remaining.toInt())}'
          : (lang == 'en' ? 'Unpaid' : 'Belum Lunas');
      statusColor = LsColors.expense;
    }
    final accent = bill.isPaid ? LsColors.income : LsColors.expense;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: LsCard(
        onTap: () => _handleBillToggle(bill),
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle),
              child: Icon(
                  bill.isPaid
                      ? Icons.check_circle_rounded
                      : Icons.receipt_long_rounded,
                  color: accent,
                  size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          bill.name,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              color: LsColors.ink(context)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (bill.isPaid)
                        const LsChip('Lunas', color: LsColors.income)
                      else if (overdue)
                        const LsChip('Terlambat', color: LsColors.expense),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      LsChip(
                        bill.billType == 'receivable' ? 'Piutang' : 'Tagihan',
                        color: bill.billType == 'receivable'
                            ? LsColors.violet
                            : LsColors.brand,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Jatuh tempo: ${DateFormat('dd MMM yyyy').format(bill.dueDate)}',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11.5, color: LsColors.mute(context)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(statusText,
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: statusColor)),
                ],
              ),
            ),
            Text(
              'Rp ${fmt.format(bill.amount.toInt())}',
              style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: LsColors.brand),
            ),
            IconButton(
              icon: Icon(
                _pinnedBillIds.contains(bill.id)
                    ? Icons.push_pin
                    : Icons.push_pin_outlined,
                color: _pinnedBillIds.contains(bill.id)
                    ? LsColors.amber
                    : LsColors.mute(context),
                size: 20,
              ),
              tooltip: _pinnedBillIds.contains(bill.id)
                  ? 'Lepas Pin Widget'
                  : 'Pin ke Widget',
              onPressed: () => _togglePinBill(bill.id),
            ),
            const SizedBox(width: 4),
            LsPopupMenuButton<String>(
              tooltip: 'Menu Tagihan',
              options: const [
                LsPopupMenuOption(
                  value: 'copy',
                  label: 'Copy ke Bulan Berikutnya',
                  icon: Icons.copy_rounded,
                  color: LsColors.brand,
                ),
                LsPopupMenuOption(
                  value: 'edit',
                  label: 'Edit Tagihan',
                  icon: Icons.edit_outlined,
                  color: LsColors.violet,
                ),
                LsPopupMenuOption(
                  value: 'delete',
                  label: 'Hapus Tagihan',
                  icon: Icons.delete_outline_rounded,
                  isDanger: true,
                ),
              ],
              onSelected: (val) async {
                if (val == 'copy') {
                  await _copyBillToNextMonth(bill);
                } else if (val == 'edit') {
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => AddEditBillPage(existingBill: bill)));
                } else if (val == 'delete') {
                  await _confirmDeleteBill(bill);
                }
              },
            ),
            const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }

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
      onSelected: (val) => setState(() {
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
        setState(() => _shoppingCategoryFilter = val);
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
                      setState(() => _shoppingSearchQuery = val.trim()),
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
                              setState(() => _shoppingSearchQuery = '');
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
                          setState(() => _pendingExpanded = !_pendingExpanded),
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
                      onToggle: () => setState(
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

  Widget _buildRemindersDashboard7Days(
    AsyncValue<List<Reminder>> remindersAsync,
    AsyncValue<List<Bill>> billsAsync,
    AsyncValue<List<ShoppingItem>> shoppingAsync,
    NumberFormat fmt,
  ) {
    final s = _computeStats(remindersAsync, billsAsync, shoppingAsync);
    final totalAll = s[0] + s[2] + s[4];
    final doneAll = s[1] + s[3] + s[5];
    final progress = totalAll > 0 ? doneAll / totalAll : 0.0;

    Widget heroPill(int tab, String label, int done, int total) => Expanded(
          child: Material(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _tabController.animateTo(tab),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white70)),
                        ),
                        const Icon(Icons.chevron_right_rounded,
                            size: 14, color: Colors.white70),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text('$done / $total',
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Colors.white)),
                  ],
                ),
              ),
            ),
          ),
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LsHeroCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    LsRing(
                      progress: progress,
                      size: 72,
                      stroke: 8,
                      color: LsColors.income,
                      child: Text('${(progress * 100).round()}%',
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: Colors.white)),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LsEyebrow(
                              lang == 'en'
                                  ? 'Remaining Reminders'
                                  : 'Pengingat Tersisa',
                              color: Colors.white70),
                          const SizedBox(height: 4),
                          Text('${totalAll - doneAll}',
                              style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  height: 1.1,
                                  letterSpacing: -0.5)),
                          Text(
                              lang == 'en'
                                  ? '$doneAll of $totalAll completed'
                                  : '$doneAll dari $totalAll selesai',
                              style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white70)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    heroPill(1, 'Agenda', s[1], s[0]),
                    const SizedBox(width: 8),
                    heroPill(2, lang == 'en' ? 'Bills' : 'Tagihan', s[3], s[2]),
                    const SizedBox(width: 8),
                    heroPill(
                        3, lang == 'en' ? 'Shopping' : 'Belanja', s[5], s[4]),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _buildSplitBillSummaryCards(billsAsync, fmt),
          const SizedBox(height: 24),
          remindersAsync.when(
            data: (reminders) {
              final active = reminders
                  .where((r) => !r.deleted && r.realtimeStatus != 'Selesai')
                  .toList()
                ..sort(Reminder.compareByPriorityAndTime);
              final top10 = active.take(10).toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                          child: LsSectionHeader(
                              title: AppTranslations.get(
                                  lang, 'agenda_terdekat'))),
                      LsChip(
                          '${AppTranslations.get(lang, 'total_agenda_prefix')} ${active.length} ${AppTranslations.get(lang, 'agenda_unit')}',
                          color: LsColors.brand),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (top10.isEmpty)
                    LsCard(
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle_rounded,
                              color: LsColors.income),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              AppTranslations.get(
                                  lang, 'tidak_ada_agenda_mendatang'),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: LsColors.mute(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    LsCard(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      child: Column(
                        children: [
                          for (int i = 0; i < top10.length; i++) ...[
                            if (i > 0)
                              Divider(height: 1, color: LsColors.line(context)),
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () =>
                                  _showReminderDetailBottomSheet(top10[i]),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 5),
                                      decoration: BoxDecoration(
                                        color: (top10[i].priority ==
                                                    PriorityLevel.high
                                                ? LsColors.expense
                                                : (top10[i].priority ==
                                                        PriorityLevel.medium
                                                    ? LsColors.amber
                                                    : LsColors.brand))
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Column(
                                        children: [
                                          Text(
                                            DateFormat('dd').format(
                                                top10[i].targetDateTime),
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                              color: top10[i].priority ==
                                                      PriorityLevel.high
                                                  ? LsColors.expense
                                                  : (top10[i].priority ==
                                                          PriorityLevel.medium
                                                      ? LsColors.amber
                                                      : LsColors.brand),
                                              height: 1,
                                            ),
                                          ),
                                          Text(
                                            DateFormat('MMM', 'id_ID')
                                                .format(top10[i].targetDateTime)
                                                .toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w800,
                                              color: top10[i].priority ==
                                                      PriorityLevel.high
                                                  ? LsColors.expense
                                                  : (top10[i].priority ==
                                                          PriorityLevel.medium
                                                      ? LsColors.amber
                                                      : LsColors.brand),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            top10[i].title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13.5,
                                              color: LsColors.ink(context),
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Row(
                                            children: [
                                              Text(
                                                top10[i].isAllDay
                                                    ? 'Seharian (Full Day)'
                                                    : DateFormat(
                                                            'HH:mm', 'id_ID')
                                                        .format(top10[i]
                                                            .targetDateTime),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: LsColors.mute(context),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              LsChip(
                                                top10[i]
                                                    .priority
                                                    .name
                                                    .toUpperCase(),
                                                color: top10[i].priority ==
                                                        PriorityLevel.high
                                                    ? LsColors.expense
                                                    : (top10[i].priority ==
                                                            PriorityLevel.medium
                                                        ? LsColors.amber
                                                        : LsColors.brand),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    LsChip(
                                      top10[i].realtimeStatus,
                                      color: top10[i].realtimeStatus ==
                                              'Sedang Berjalan'
                                          ? LsColors.amber
                                          : LsColors.brand,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, st) => Text('Error: $e'),
          ),
          const SizedBox(height: 24),
          LsSectionHeader(
              title: AppTranslations.get(lang, 'daftar_belanja_belum_dibeli')),
          const SizedBox(height: 12),
          shoppingAsync.when(
            data: (items) {
              final activeShopping = items
                  .where((i) => !i.deleted && !i.isChecked)
                  .take(15)
                  .toList();

              if (activeShopping.isEmpty) {
                return LsCard(
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle_rounded,
                          color: LsColors.income),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          AppTranslations.get(
                              lang, 'tidak_ada_belanja_pending'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: LsColors.mute(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }
              return Column(
                children: activeShopping
                    .map((item) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: LsCard(
                            padding: const EdgeInsets.fromLTRB(6, 4, 14, 4),
                            onTap: () => _showShoppingCheckoffDialog(item),
                            child: Row(
                              children: [
                                Checkbox(
                                  activeColor: LsColors.income,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6)),
                                  value: item.isChecked,
                                  onChanged: (val) =>
                                      _showShoppingCheckoffDialog(item),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(item.name,
                                          style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14,
                                              color: LsColors.ink(context))),
                                      if (item.category != null &&
                                          item.category!.trim().isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        LsChip(item.category!.trim(),
                                            color: LsColors.brand),
                                      ],
                                      if (item.notes != null &&
                                          item.notes!.trim().isNotEmpty)
                                        Text(item.notes!,
                                            style: const TextStyle(
                                                fontSize: 11,
                                                color: LsColors.brand,
                                                fontStyle: FontStyle.italic)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ))
                    .toList(),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, st) => Text('Error: $e'),
          ),
        ],
      ),
    );
  }

  Widget _buildSplitBillSummaryCards(
      AsyncValue<List<Bill>> billsAsync, NumberFormat fmt) {
    return billsAsync.when(
      data: (bills) {
        final top3 = (bills.where((b) => !b.isPaid).toList()
              ..sort((a, b) => a.dueDate.compareTo(b.dueDate)))
            .take(3)
            .toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LsSectionHeader(
                title: AppTranslations.get(
                    lang, 'tiga_tagihan_terdekat_jatuh_tempo')),
            const SizedBox(height: 12),
            if (top3.isEmpty)
              LsCard(
                child: Row(
                  children: [
                    const Icon(Icons.check_circle_rounded,
                        color: LsColors.income),
                    const SizedBox(width: 10),
                    Text(AppTranslations.get(lang, 'tidak_ada_tagihan_unpaid'),
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: LsColors.mute(context))),
                  ],
                ),
              )
            else
              LsCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Column(
                  children: [
                    for (int i = 0; i < top3.length; i++) ...[
                      if (i > 0)
                        Divider(height: 1, color: LsColors.line(context)),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              decoration: BoxDecoration(
                                  color:
                                      LsColors.expense.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12)),
                              child: Column(
                                children: [
                                  Text(DateFormat('dd').format(top3[i].dueDate),
                                      style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: LsColors.expense,
                                          height: 1)),
                                  Text(
                                      DateFormat('MMM', 'id_ID')
                                          .format(top3[i].dueDate)
                                          .toUpperCase(),
                                      style: const TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w800,
                                          color: LsColors.expense)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(top3[i].name,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                          color: LsColors.ink(context))),
                                  const SizedBox(height: 2),
                                  Text(
                                      'Jatuh tempo: ${DateFormat('dd MMM yyyy', 'id_ID').format(top3[i].dueDate)}',
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: LsColors.mute(context))),
                                ],
                              ),
                            ),
                            Text('Rp ${fmt.format(top3[i].amount.toInt())}',
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: LsColors.brand)),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, s) => const SizedBox(),
    );
  }

  Widget _buildAgendaRow(Reminder r, {bool showDelete = true}) {
    final prio = r.priority == PriorityLevel.high
        ? LsColors.expense
        : (r.priority == PriorityLevel.medium
            ? LsColors.amber
            : LsColors.income);
    final status = r.realtimeStatus;
    final statusColor = status == 'Selesai'
        ? LsColors.income
        : (status == 'Sedang Berjalan' ? LsColors.amber : LsColors.brand);
    final category = r.category == ReminderCategory.other &&
            (r.customCategory?.isNotEmpty ?? false)
        ? r.customCategory!
        : '${r.category.name[0].toUpperCase()}${r.category.name.substring(1)}';
    final mute = LsColors.mute(context);

    final String timeTop;
    final String timeBottom;
    if (r.isRange) {
      timeTop = DateFormat('dd MMM', 'id_ID').format(r.targetDateTime);
      timeBottom =
          's/d ${DateFormat('dd MMM', 'id_ID').format(r.effectiveEndTime)}';
    } else if (r.isAllDay) {
      timeTop = 'Seharian';
      timeBottom = 'Full Day';
    } else {
      timeTop = DateFormat('HH:mm', 'id_ID').format(r.targetDateTime);
      timeBottom = DateFormat('HH:mm', 'id_ID').format(r.effectiveEndTime);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: LsCard(
        padding: EdgeInsets.zero,
        onTap: () => _showReminderDetailBottomSheet(r),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 5,
                decoration: BoxDecoration(
                    color: prio,
                    borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(19))),
              ),
              Container(
                width: 68,
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(timeTop,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: r.isAllDay && !r.isRange ? 12 : 15,
                            fontWeight: FontWeight.w800,
                            color: LsColors.ink(context))),
                    const SizedBox(height: 2),
                    Text(timeBottom,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: mute)),
                  ],
                ),
              ),
              VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: LsColors.line(context),
                  indent: 10,
                  endIndent: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(r.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: LsColors.ink(context))),
                      if (r.description != null &&
                          r.description!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(r.description!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: mute,
                                fontSize: 11.5,
                                fontStyle: FontStyle.italic)),
                      ],
                      if (r.completedAt != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          '${AppTranslations.get(lang, 'selesai')}: ${DateFormat('dd MMM yyyy, HH:mm', dateLocale).format(r.completedAt!)}',
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: LsColors.income),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          LsChip(category, color: LsColors.violet),
                          LsChip(status, color: statusColor),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                icon: Icon(
                  _pinnedReminderIds.contains(r.id)
                      ? Icons.push_pin
                      : Icons.push_pin_outlined,
                  color: _pinnedReminderIds.contains(r.id)
                      ? LsColors.brand
                      : LsColors.mute(context),
                  size: 18,
                ),
                tooltip: _pinnedReminderIds.contains(r.id)
                    ? 'Lepas Pin Widget'
                    : 'Pin ke Widget',
                onPressed: () => _togglePinReminder(r.id),
              ),
              if (showDelete)
                LsPopupMenuButton<String>(
                  tooltip: 'Menu Agenda',
                  options: [
                    LsPopupMenuOption<String>(
                      value: 'edit',
                      label: lang == 'en' ? 'Edit Agenda' : 'Edit Agenda',
                      icon: Icons.edit_outlined,
                    ),
                    LsPopupMenuOption<String>(
                      value: 'delete',
                      label: lang == 'en' ? 'Delete Agenda' : 'Hapus Agenda',
                      icon: Icons.delete_outline_rounded,
                      isDanger: true,
                    ),
                  ],
                  onSelected: (val) async {
                    if (val == 'edit') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              CreateReminderPage(existingReminder: r),
                        ),
                      );
                    } else if (val == 'delete') {
                      final confirm = await showLsConfirmDialog(
                        context: context,
                        title: AppTranslations.get(lang, 'hapus_agenda_tanya'),
                        message: lang == 'en'
                            ? 'Are you sure you want to delete agenda "${r.title}"?'
                            : 'Apakah Anda yakin ingin menghapus agenda "${r.title}"?',
                        confirmLabel: AppTranslations.get(lang, 'hapus'),
                        cancelLabel: AppTranslations.get(lang, 'batal'),
                        isDanger: true,
                      );
                      if (confirm == true) {
                        await ref
                            .read(reminderRepositoryProvider)
                            .deleteReminder(r.id);
                        ref.invalidate(dashboardDataProvider);
                      }
                    }
                  },
                )
              else
                const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }
}
