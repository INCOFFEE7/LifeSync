part of '../reminders_page.dart';

extension _RemindersDashboardTab on _RemindersPageState {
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
