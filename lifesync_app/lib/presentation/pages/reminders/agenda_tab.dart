part of '../reminders_page.dart';

extension _RemindersAgendaTab on _RemindersPageState {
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
                      _update(() => _agendaSearchQuery = val.trim()),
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
                              _update(() => _agendaSearchQuery = '');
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
}
