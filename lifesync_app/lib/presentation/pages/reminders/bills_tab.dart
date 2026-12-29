part of '../reminders_page.dart';

extension _RemindersBillsTab on _RemindersPageState {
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
      onSelected: (val) => _update(() => _billFilterMode = val),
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
            onChanged: (val) => _update(() => _billSearchQuery = val.trim()),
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
                        _update(() => _billSearchQuery = '');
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
}
