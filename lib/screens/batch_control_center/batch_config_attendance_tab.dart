// ignore_for_file: invalid_use_of_protected_member

part of '../batch_control_center_screen.dart';

extension _BatchConfigAttendanceTabPart on _BatchControlCenterScreenState {
  // ==========================================
  // CARD 2: CONFIGURE SESSION (DAILY SESSIONS & TEMPLATES)
  // ==========================================
  Widget _buildConfigureAttendanceCard() {
    return _buildDailySessionsTemplateCard();
  }

  void _updateDailySessionsCount(int cnt) {
    if (cnt < 1) cnt = 1;
    final newConfig = Map<String, dynamic>.from(_attendanceConfig);
    newConfig['daily_sessions_count'] = cnt;

    updateState(() {
      _attendanceConfig = newConfig;
      widget.batch['attendance_config'] = newConfig;
    });

    supabase.from('batches').update({'attendance_config': newConfig}).eq('id', widget.batch['id']).then((_) {}).catchError((e) {
      debugPrint('Error syncing daily_sessions_count: $e');
    });
  }

  // ==========================================
  // CARD 2A: DAILY SESSION SCHEDULE & SUBJECT TEMPLATES
  // ==========================================
  Widget _buildDailySessionsTemplateCard() {
    final effectiveTemplates = _getEffectiveDailySessionTemplates();
    final currentCount = _dailySessionsCount;

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.view_agenda_rounded, color: Color(0xFF1E40AF), size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Daily Class Sessions & Subject Sequence',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A)),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Configure how many sessions are conducted per day and their default subject names (e.g. Science, Maths, Social).',
                        style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Daily Sessions Count Selector
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Text(
                  'Sessions Per Day:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E293B)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ...[1, 2, 3, 4, 5, 6].map((cnt) {
                        final isSelected = cnt == currentCount;
                        return ChoiceChip(
                          label: Text('$cnt ${cnt == 1 ? "Session" : "Sessions"}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                color: isSelected ? Colors.white : const Color(0xFF1E40AF),
                              )),
                          selected: isSelected,
                          selectedColor: const Color(0xFF1E40AF),
                          backgroundColor: const Color(0xFFF1F5F9),
                          onSelected: (selected) {
                            if (selected && cnt != currentCount) {
                              _updateDailySessionsCount(cnt);
                            }
                          },
                        );
                      }),
                      if (currentCount > 6)
                        Chip(
                          label: Text('$currentCount Sessions',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                          backgroundColor: const Color(0xFF1E40AF),
                        ),
                      // Stepper: - [ count ] +
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.blueGrey.shade200),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.remove_rounded, size: 16, color: Color(0xFF334155)),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                              constraints: const BoxConstraints(),
                              tooltip: 'Decrease sessions per day',
                              onPressed: currentCount > 1
                                  ? () => _updateDailySessionsCount(currentCount - 1)
                                  : null,
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              child: Text(
                                '$currentCount',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E40AF)),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.add_rounded, size: 16, color: Color(0xFF334155)),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                              constraints: const BoxConstraints(),
                              tooltip: 'Increase sessions per day',
                              onPressed: currentCount < 24
                                  ? () => _updateDailySessionsCount(currentCount + 1)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          side: BorderSide(color: Colors.blueGrey.shade300),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        icon: const Icon(Icons.tune_rounded, size: 14, color: Color(0xFF1E40AF)),
                        label: const Text('Custom...', style: TextStyle(fontSize: 12, color: Color(0xFF1E40AF))),
                        onPressed: () async {
                          final ctrl = TextEditingController(text: '$currentCount');
                          final val = await showDialog<int>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              title: const Text('Custom Sessions Per Day', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Enter how many sessions or periods can be scheduled each day (1 to 24):', style: TextStyle(fontSize: 12, color: Colors.blueGrey)),
                                  const SizedBox(height: 12),
                                  TextField(
                                    controller: ctrl,
                                    keyboardType: TextInputType.number,
                                    autofocus: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Number of Sessions',
                                      border: OutlineInputBorder(),
                                      hintText: 'e.g. 7, 8, 10',
                                    ),
                                  ),
                                ],
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('Cancel'),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF1E40AF),
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () {
                                    final n = int.tryParse(ctrl.text.trim());
                                    if (n != null && n >= 1 && n <= 24) {
                                      Navigator.pop(ctx, n);
                                    } else {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Please enter a valid number between 1 and 24.')),
                                      );
                                    }
                                  },
                                  child: const Text('Set'),
                                ),
                              ],
                            ),
                          );
                          if (val != null && val != currentCount) {
                            _updateDailySessionsCount(val);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Dynamic Token Guide
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blueGrey.shade200),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 15, color: Color(0xFF1E40AF)),
                      SizedBox(width: 6),
                      Text(
                        'Dynamic Numbering Tokens (Place anywhere in title: beginning, middle, or end):',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                      ),
                    ],
                  ),
                  SizedBox(height: 6),
                  Text(
                    '• (auto): Continuous overall batch session count (e.g. "Session #(auto)" -> Session #1, Session #2, Session #30...)\n'
                    '• (subject_auto): Subject/Slot-specific count (e.g. "Science #(subject_auto)" -> Science #1, Science #2, "Maths #(subject_auto)" -> Maths #1)\n'
                    '• (day.sub): Main Day + Sub-sessions (e.g. "Session (day.sub)" -> Session 4 on Slot 1, Session 4.1 on Slot 2, Session 4.2 on Slot 3)\n'
                    '• (day.sub0): Main Day + 0-based Sub (e.g. "Session (day.sub0)" -> Session 4 on Slot 1, Session 4.0 on Slot 2, Session 4.1 on Slot 3)\n'
                    '• (day).(slot): Decimal notation (e.g. "(day).(slot)" -> 4.1, 4.2, 4.3)\n'
                    '• (day): Calendar class-day sequence number (counts class days: Day 1, Day 2, Day 3, Day 4)',
                    style: TextStyle(fontSize: 11, color: Colors.blueGrey, height: 1.45),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Slot Template Editors
            Text(
              currentCount == 1 ? 'Default Session Details:' : 'Daily Session Sequence ($currentCount Slots):',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF334155)),
            ),
            const SizedBox(height: 10),

            Column(
              children: List.generate(currentCount, (idx) {
                final slotNum = idx + 1;
                final tmpl = idx < effectiveTemplates.length ? effectiveTemplates[idx] : null;
                final defaultName = currentCount == 1 ? 'Session #(auto)' : 'Session #$slotNum';
                final initialName = tmpl?['name']?.toString() ?? defaultName;
                final ctrl = _getSlotNameController(slotNum, initialName);

                final currentText = ctrl.text.trim();
                final isDuplicate = currentCount > 1 && currentText.isNotEmpty && List.generate(currentCount, (otherIdx) {
                  if (otherIdx == idx) return false;
                  final otherSlot = otherIdx + 1;
                  final otherText = _getSlotNameController(otherSlot, '').text.trim();
                  return otherText.toLowerCase() == currentText.toLowerCase();
                }).contains(true);

                final previewTitle = resolveSessionTitle(
                  template: currentText.isEmpty ? defaultName : currentText,
                  slot: slotNum,
                  date: DateTime.now(),
                );

                final dateCfg = _getSlotDateConfig(slotNum, tmpl);
                final isRange = dateCfg['date_scope'] == 'range' && dateCfg['start_date'] != null && dateCfg['end_date'] != null;
                final startDateStr = dateCfg['start_date']?.toString();
                final endDateStr = dateCfg['end_date']?.toString();
                String rangeChipLabel = '';
                if (isRange) {
                  final sDt = DateTime.tryParse(startDateStr ?? '');
                  final eDt = DateTime.tryParse(endDateStr ?? '');
                  if (sDt != null && eDt != null) {
                    rangeChipLabel = '${sDt.day} ${kMonthsShort[sDt.month - 1]} – ${eDt.day} ${kMonthsShort[eDt.month - 1]}';
                  }
                }

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDuplicate ? const Color(0xFFFEF2F2) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: isDuplicate ? Colors.red.shade300 : Colors.blueGrey.shade100),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: isDuplicate ? Colors.red.shade700 : const Color(0xFF1E40AF),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Slot #$slotNum',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: ctrl,
                              onChanged: (_) => updateState(() {}),
                              decoration: InputDecoration(
                                labelText: currentCount == 1 ? 'Session Name (Auto-Increments: Session #(auto))' : 'Slot #$slotNum Subject / Name',
                                hintText: currentCount == 1 ? 'e.g. Session #(auto), Martial Arts' : (slotNum == 1 ? 'e.g. Science #(subject_auto)' : 'e.g. Mathematics #(subject_auto)'),
                                isDense: true,
                                border: const OutlineInputBorder(),
                                filled: true,
                                fillColor: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          _buildSlotDatePickerOption(slotNum, tmpl),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const SizedBox(width: 70),
                          const Icon(Icons.visibility_rounded, size: 13, color: Color(0xFF1E40AF)),
                          const SizedBox(width: 4),
                          Text(
                            'Sample Title: "$previewTitle"',
                            style: const TextStyle(fontSize: 11, color: Color(0xFF1E40AF), fontWeight: FontWeight.w600),
                          ),
                          if (isRange && rangeChipLabel.isNotEmpty) ...[
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: const Color(0xFF93C5FD)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.date_range_rounded, size: 11, color: Color(0xFF1E40AF)),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Active: $rangeChipLabel',
                                    style: const TextStyle(fontSize: 10, color: Color(0xFF1E40AF), fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (isDuplicate) ...[
                            const Spacer(),
                            Icon(Icons.warning_amber_rounded, size: 14, color: Colors.red.shade700),
                            const SizedBox(width: 4),
                            Text(
                              'Duplicate name! Each slot must be unique.',
                              style: TextStyle(fontSize: 11, color: Colors.red.shade700, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                );
              }),
            ),

            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E40AF),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                elevation: 1,
              ),
              icon: const Icon(Icons.check_circle_rounded, size: 19),
              label: const Text('Apply & Save', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              onPressed: _applyAndSaveTemplates,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlotDatePickerOption(int slotNum, Map<String, dynamic>? tmpl) {
    final cfg = _getSlotDateConfig(slotNum, tmpl);
    final isRange = cfg['date_scope'] == 'range' && cfg['start_date'] != null && cfg['end_date'] != null;
    final startDateStr = cfg['start_date']?.toString();
    final endDateStr = cfg['end_date']?.toString();

    String label = 'Forever';
    if (isRange) {
      final startDt = DateTime.tryParse(startDateStr ?? '');
      final endDt = DateTime.tryParse(endDateStr ?? '');
      if (startDt != null && endDt != null) {
        if (startDt.year == endDt.year) {
          label = '${startDt.day} ${kMonthsShort[startDt.month - 1]} – ${endDt.day} ${kMonthsShort[endDt.month - 1]}';
        } else {
          label = '${startDt.day} ${kMonthsShort[startDt.month - 1]} ${startDt.year} – ${endDt.day} ${kMonthsShort[endDt.month - 1]} ${endDt.year}';
        }
      }
    }

    return PopupMenuButton<String>(
      tooltip: 'Select active dates for Slot #$slotNum',
      offset: const Offset(0, 40),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      onSelected: (val) async {
        if (val == 'forever') {
          updateState(() {
            _slotDateConfigs[slotNum] = {
              'date_scope': 'forever',
              'start_date': null,
              'end_date': null,
            };
          });
        } else if (val == 'custom') {
          final batchStart = _getBatchStartDate();
          final effectiveFirst = batchStart ?? DateTime(2020);

          DateTime startDt = DateTime.tryParse(startDateStr ?? '') ?? (batchStart ?? DateTime.now());
          DateTime endDt = DateTime.tryParse(endDateStr ?? '') ?? (batchStart != null ? batchStart.add(const Duration(days: 3)) : DateTime.now().add(const Duration(days: 3)));
          if (startDt.isBefore(effectiveFirst)) startDt = effectiveFirst;
          if (endDt.isBefore(effectiveFirst)) endDt = effectiveFirst;

          final picked = await _showFlightStyleSlotDateRangePicker(
            context: context,
            title: 'Select Active Dates for Slot #$slotNum',
            subtitle: 'Choose the start date and end date for this session slot',
            initialStart: startDt,
            initialEnd: endDt,
          );
          if (picked != null) {
            final sStr = '${picked.start.year.toString().padLeft(4, '0')}-${picked.start.month.toString().padLeft(2, '0')}-${picked.start.day.toString().padLeft(2, '0')}';
            final eStr = '${picked.end.year.toString().padLeft(4, '0')}-${picked.end.month.toString().padLeft(2, '0')}-${picked.end.day.toString().padLeft(2, '0')}';
            updateState(() {
              _slotDateConfigs[slotNum] = {
                'date_scope': 'range',
                'start_date': sStr,
                'end_date': eStr,
              };
            });
          }
        }
      },
      itemBuilder: (ctx) => [
        PopupMenuItem(
          value: 'forever',
          child: Row(
            children: [
              Icon(Icons.all_inclusive_rounded, size: 18, color: !isRange ? const Color(0xFF1E40AF) : Colors.grey),
              const SizedBox(width: 10),
              Text(
                'Forever (From Today Onwards)',
                style: TextStyle(
                  fontWeight: !isRange ? FontWeight.bold : FontWeight.normal,
                  color: !isRange ? const Color(0xFF1E40AF) : const Color(0xFF1E293B),
                  fontSize: 13,
                ),
              ),
              if (!isRange) ...[
                const Spacer(),
                const Icon(Icons.check_rounded, size: 16, color: Color(0xFF1E40AF)),
              ],
            ],
          ),
        ),
        PopupMenuItem(
          value: 'custom',
          child: Row(
            children: [
              Icon(Icons.date_range_rounded, size: 18, color: isRange ? const Color(0xFF1E40AF) : Colors.grey),
              const SizedBox(width: 10),
              Text(
                isRange ? 'Change Date Range...' : 'Certain Date Range...',
                style: TextStyle(
                  fontWeight: isRange ? FontWeight.bold : FontWeight.normal,
                  color: isRange ? const Color(0xFF1E40AF) : const Color(0xFF1E293B),
                  fontSize: 13,
                ),
              ),
              if (isRange) ...[
                const Spacer(),
                const Icon(Icons.check_rounded, size: 16, color: Color(0xFF1E40AF)),
              ],
            ],
          ),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isRange ? const Color(0xFFEFF6FF) : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isRange ? const Color(0xFF3B82F6) : Colors.grey.shade300,
            width: isRange ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isRange ? Icons.event_available_rounded : Icons.all_inclusive_rounded,
              size: 15,
              color: isRange ? const Color(0xFF1E40AF) : Colors.blueGrey,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isRange ? FontWeight.bold : FontWeight.w600,
                color: isRange ? const Color(0xFF1E40AF) : const Color(0xFF334155),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.arrow_drop_down, size: 18, color: isRange ? const Color(0xFF1E40AF) : Colors.blueGrey),
          ],
        ),
      ),
    );
  }

  Future<DateTimeRange?> _showFlightStyleSlotDateRangePicker({
    required BuildContext context,
    required String title,
    required String subtitle,
    DateTime? initialStart,
    DateTime? initialEnd,
  }) async {
    final batchStart = _getBatchStartDate();
    final batchEnd = _getBatchEndDate();

    DateTime? tempStart = initialStart;
    DateTime? tempEnd = initialEnd;

    if (tempStart != null && batchStart != null && tempStart.isBefore(batchStart)) {
      tempStart = batchStart;
    }
    if (tempEnd != null && batchEnd != null && tempEnd.isAfter(batchEnd)) {
      tempEnd = batchEnd;
    }
    if (tempStart != null && tempEnd != null && tempStart.isAfter(tempEnd)) {
      final swap = tempStart;
      tempStart = tempEnd;
      tempEnd = swap;
    }
    tempStart = tempStart != null
        ? DateTime(tempStart.year, tempStart.month, tempStart.day)
        : (batchStart ?? DateTime.now());
    tempEnd = tempEnd != null
        ? DateTime(tempEnd.year, tempEnd.month, tempEnd.day)
        : (batchEnd ?? tempStart.add(const Duration(days: 7)));
    if (batchEnd != null && tempEnd.isAfter(batchEnd)) tempEnd = batchEnd;

    String activeTarget = 'start';
    DateTime displayedMonth = DateTime(tempStart.year, tempStart.month, 1);
    if (batchStart != null && displayedMonth.isBefore(DateTime(batchStart.year, batchStart.month, 1))) {
      displayedMonth = DateTime(batchStart.year, batchStart.month, 1);
    }

    return showDialog<DateTimeRange?>(
      context: context,
      barrierDismissible: true,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final curStart = tempStart;
          final curEnd = tempEnd;
          final startDay = curStart != null ? DateTime(curStart.year, curStart.month, curStart.day) : null;
          final endDay = curEnd != null ? DateTime(curEnd.year, curEnd.month, curEnd.day) : null;
          final bool hasRange = startDay != null && endDay != null;

          final daysInMonth = DateTime(displayedMonth.year, displayedMonth.month + 1, 0).day;
          final firstWeekday = DateTime(displayedMonth.year, displayedMonth.month, 1).weekday % 7;
          final numRows = ((firstWeekday + daysInMonth) / 7).ceil();

          final bool canGoPrevMonth = batchStart == null ||
              DateTime(displayedMonth.year, displayedMonth.month, 1)
                  .isAfter(DateTime(batchStart.year, batchStart.month, 1));
          final bool canGoNextMonth = batchEnd == null ||
              DateTime(displayedMonth.year, displayedMonth.month, 1)
                  .isBefore(DateTime(batchEnd.year, batchEnd.month, 1));

          return Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.date_range_rounded, color: Color(0xFF1E40AF), size: 20),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                ),
                                Text(
                                  subtitle,
                                  style: const TextStyle(fontSize: 11, color: Colors.blueGrey),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 20, color: Colors.blueGrey),
                            onPressed: () => Navigator.pop(ctx, null),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Connected Start/End Tabs
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Row(
                          children: [
                            // Start Date Tab
                            Expanded(
                              child: InkWell(
                                onTap: () => setDlgState(() => activeTarget = 'start'),
                                borderRadius: BorderRadius.circular(9),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: activeTarget == 'start' ? Colors.white : Colors.transparent,
                                    borderRadius: BorderRadius.circular(9),
                                    border: activeTarget == 'start'
                                        ? Border.all(color: const Color(0xFF1E40AF), width: 1.5)
                                        : null,
                                    boxShadow: activeTarget == 'start'
                                        ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4)]
                                        : null,
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'START DATE',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                          color: activeTarget == 'start' ? const Color(0xFF1E40AF) : Colors.blueGrey,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        tempStart != null ? _formatDateWithDay(tempStart) : 'Select Start Date',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: tempStart != null ? FontWeight.bold : FontWeight.normal,
                                          color: tempStart != null
                                              ? (activeTarget == 'start' ? const Color(0xFF1E40AF) : Colors.black87)
                                              : Colors.blueGrey.shade400,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 4),
                              child: Icon(Icons.arrow_forward_rounded, size: 16, color: Colors.blueGrey),
                            ),
                            // End Date Tab
                            Expanded(
                              child: InkWell(
                                onTap: () => setDlgState(() => activeTarget = 'end'),
                                borderRadius: BorderRadius.circular(9),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: activeTarget == 'end' ? Colors.white : Colors.transparent,
                                    borderRadius: BorderRadius.circular(9),
                                    border: activeTarget == 'end'
                                        ? Border.all(color: const Color(0xFF1E40AF), width: 1.5)
                                        : null,
                                    boxShadow: activeTarget == 'end'
                                        ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4)]
                                        : null,
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'END DATE',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                          color: activeTarget == 'end' ? const Color(0xFF1E40AF) : Colors.blueGrey,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        tempEnd != null ? _formatDateWithDay(tempEnd) : 'Select End Date',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: tempEnd != null ? FontWeight.bold : FontWeight.normal,
                                          color: tempEnd != null
                                              ? (activeTarget == 'end' ? const Color(0xFF1E40AF) : Colors.black87)
                                              : Colors.blueGrey.shade400,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Hint Banner
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFBFDBFE)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.info_outline_rounded, size: 15, color: Color(0xFF1E40AF)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                tempStart == null
                                    ? 'Tap any calendar date to select your START date.'
                                    : (tempEnd == null
                                        ? 'Tap any calendar date to select your END date.'
                                        : (activeTarget == 'start'
                                            ? 'Tap any calendar date to change your START date.'
                                            : 'Tap any calendar date to change your END date.')),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF1E40AF),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Month Navigation Bar
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.chevron_left_rounded, size: 24),
                            onPressed: canGoPrevMonth
                                ? () {
                                    setDlgState(() {
                                      displayedMonth = DateTime(displayedMonth.year, displayedMonth.month - 1, 1);
                                    });
                                  }
                                : null,
                          ),
                          Row(
                            children: [
                              Text(
                                '${kMonths[displayedMonth.month - 1]} ${displayedMonth.year}',
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                onTap: () {
                                  setDlgState(() {
                                    final now = DateTime.now();
                                    DateTime targetMonth = DateTime(now.year, now.month, 1);
                                    if (batchStart != null && targetMonth.isBefore(DateTime(batchStart.year, batchStart.month, 1))) {
                                      targetMonth = DateTime(batchStart.year, batchStart.month, 1);
                                    } else if (batchEnd != null && targetMonth.isAfter(DateTime(batchEnd.year, batchEnd.month, 1))) {
                                      targetMonth = DateTime(batchEnd.year, batchEnd.month, 1);
                                    }
                                    displayedMonth = targetMonth;
                                  });
                                },
                                borderRadius: BorderRadius.circular(4),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: Colors.grey.shade300),
                                  ),
                                  child: const Text('This Month', style: TextStyle(fontSize: 10, color: Colors.blueGrey)),
                                ),
                              ),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(Icons.chevron_right_rounded, size: 24),
                            onPressed: canGoNextMonth
                                ? () {
                                    setDlgState(() {
                                      displayedMonth = DateTime(displayedMonth.year, displayedMonth.month + 1, 1);
                                    });
                                  }
                                : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),

                      // Weekday Headers
                      Row(
                        children: const [
                          Expanded(child: Center(child: Text('S', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey)))),
                          Expanded(child: Center(child: Text('M', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey)))),
                          Expanded(child: Center(child: Text('T', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey)))),
                          Expanded(child: Center(child: Text('W', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey)))),
                          Expanded(child: Center(child: Text('T', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey)))),
                          Expanded(child: Center(child: Text('F', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey)))),
                          Expanded(child: Center(child: Text('S', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey)))),
                        ],
                      ),
                      const SizedBox(height: 4),

                      // Calendar Days Grid
                      Column(
                        children: List.generate(numRows, (rowIdx) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              children: List.generate(7, (colIdx) {
                                final cellIndex = rowIdx * 7 + colIdx;
                                final dayNum = cellIndex - firstWeekday + 1;

                                if (dayNum < 1 || dayNum > daysInMonth) {
                                  return const Expanded(child: SizedBox(height: 44));
                                }

                                final currentDay = DateTime(displayedMonth.year, displayedMonth.month, dayNum);
                                final bool isBeforeBatch = batchStart != null && currentDay.isBefore(batchStart);
                                final bool isAfterBatch = batchEnd != null && currentDay.isAfter(batchEnd);
                                final bool isDayDisabled = isBeforeBatch || isAfterBatch;

                                final bool isStart = !isDayDisabled && tempStart != null &&
                                    currentDay.year == tempStart!.year &&
                                    currentDay.month == tempStart!.month &&
                                    currentDay.day == tempStart!.day;
                                final bool isEnd = !isDayDisabled && tempEnd != null &&
                                    currentDay.year == tempEnd!.year &&
                                    currentDay.month == tempEnd!.month &&
                                    currentDay.day == tempEnd!.day;
                                final bool inRange = !isDayDisabled && hasRange &&
                                    !currentDay.isBefore(startDay) &&
                                    !currentDay.isAfter(endDay);

                                BoxDecoration? stripDecor;
                                if (inRange) {
                                  const bg = Color(0xFFDBEAFE);
                                  if (isStart && isEnd) {
                                    stripDecor = BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22));
                                  } else if (isStart || colIdx == 0) {
                                    stripDecor = const BoxDecoration(
                                      color: bg,
                                      borderRadius: BorderRadius.horizontal(left: Radius.circular(22)),
                                    );
                                  } else if (isEnd || colIdx == 6) {
                                    stripDecor = const BoxDecoration(
                                      color: bg,
                                      borderRadius: BorderRadius.horizontal(right: Radius.circular(22)),
                                    );
                                  } else {
                                    stripDecor = const BoxDecoration(color: bg);
                                  }
                                }

                                return Expanded(
                                  child: Container(
                                    height: 44,
                                    decoration: stripDecor,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(22),
                                      onTap: isDayDisabled
                                          ? null
                                          : () {
                                              setDlgState(() {
                                                if (tempStart == null) {
                                                  tempStart = currentDay;
                                                  activeTarget = 'end';
                                                  return;
                                                }
                                                if (tempEnd == null) {
                                                  if (currentDay.isBefore(tempStart!)) {
                                                    tempStart = currentDay;
                                                    activeTarget = 'end';
                                                  } else {
                                                    tempEnd = currentDay;
                                                    activeTarget = 'end';
                                                  }
                                                  return;
                                                }
                                                if (activeTarget == 'start') {
                                                  if (currentDay.isAfter(tempEnd!)) {
                                                    tempStart = currentDay;
                                                    tempEnd = currentDay;
                                                    activeTarget = 'end';
                                                  } else {
                                                    tempStart = currentDay;
                                                    activeTarget = 'end';
                                                  }
                                                } else if (activeTarget == 'end') {
                                                  if (currentDay.isBefore(tempStart!)) {
                                                    tempStart = currentDay;
                                                    activeTarget = 'end';
                                                  } else {
                                                    tempEnd = currentDay;
                                                    activeTarget = 'start';
                                                  }
                                                }
                                              });
                                            },
                                      child: Center(
                                        child: (isStart || isEnd)
                                            ? Container(
                                                width: 36,
                                                height: 36,
                                                decoration: const BoxDecoration(
                                                  color: Color(0xFF1E40AF),
                                                  shape: BoxShape.circle,
                                                ),
                                                child: Center(
                                                  child: Text(
                                                    '$dayNum',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.bold,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ),
                                              )
                                            : Text(
                                                '$dayNum',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: inRange ? FontWeight.bold : FontWeight.normal,
                                                  color: isDayDisabled
                                                      ? Colors.grey.shade300
                                                      : (inRange
                                                          ? const Color(0xFF1E3A8A)
                                                          : Colors.blueGrey.shade800),
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 16),
                      const Divider(height: 1),
                      const SizedBox(height: 12),

                      // Footer Actions
                      Row(
                        children: [
                          TextButton(
                            onPressed: () {
                              setDlgState(() {
                                tempStart = batchStart ?? DateTime.now();
                                tempEnd = batchEnd ?? tempStart!.add(const Duration(days: 7));
                                activeTarget = 'start';
                              });
                            },
                            child: const Text('Reset', style: TextStyle(color: Colors.blueGrey, fontWeight: FontWeight.bold)),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, null),
                            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1E40AF),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: const Icon(Icons.check_rounded, size: 16),
                            label: const Text('Set Range', style: TextStyle(fontWeight: FontWeight.bold)),
                            onPressed: (tempStart != null && tempEnd != null)
                                ? () {
                                    if (batchStart != null && tempStart!.isBefore(batchStart)) tempStart = batchStart;
                                    if (batchEnd != null && tempEnd!.isAfter(batchEnd)) tempEnd = batchEnd;
                                    Navigator.pop(ctx, DateTimeRange(start: tempStart!, end: tempEnd!));
                                  }
                                : null,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _applyAndSaveTemplates() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(
          children: [
            Icon(Icons.help_outline_rounded, color: Color(0xFF1E40AF), size: 24),
            SizedBox(width: 8),
            Text('Apply & Save Templates?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
        content: const Text(
          'This will save your session templates and apply them:\n\n'
          '• "Forever" applies from today onwards into the future (past / yesterday sessions will NOT be changed).\n'
          '• "Certain Date Range" updates sessions within that date range. If the range is over, sessions are kept as e.g. "24 Nov Session 3".\n\n'
          'Do you want to proceed?',
          style: TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('No', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1E40AF),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Yes, Apply & Save', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final currentCount = _dailySessionsCount;
      final newTemplates = <Map<String, dynamic>>[];
      final currentTmpls = _getEffectiveDailySessionTemplates();
      for (int i = 0; i < currentCount; i++) {
        final slotNum = i + 1;
        final fallbackName = currentCount == 1 ? 'Session #(auto)' : 'Session #$slotNum';
        final name = _getSlotNameController(slotNum, fallbackName).text.trim();
        final dur = i < currentTmpls.length ? (currentTmpls[i]['duration'] ?? 60) : 60;
        final dateCfg = _getSlotDateConfig(slotNum, i < currentTmpls.length ? currentTmpls[i] : null);
        newTemplates.add({
          'slot': slotNum,
          'name': name.isEmpty ? fallbackName : name,
          'duration': dur,
          'date_scope': dateCfg['date_scope'] ?? 'forever',
          'start_date': dateCfg['start_date'],
          'end_date': dateCfg['end_date'],
        });
      }

      if (currentCount > 1) {
        final namesList = newTemplates.map((t) => t['name'].toString().trim().toLowerCase()).toList();
        final duplicateNames = namesList.where((name) => namesList.where((n) => n == name).length > 1).toSet();
        if (duplicateNames.isNotEmpty) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Each daily session slot must have a unique default name or subject before saving.'),
                backgroundColor: Colors.orange,
              ),
            );
          }
          return;
        }
      }

      final newConfig = Map<String, dynamic>.from(_attendanceConfig);
      newConfig['daily_sessions_count'] = currentCount;
      newConfig['daily_session_templates'] = newTemplates;

      await supabase.from('batches').update({
        'attendance_config': newConfig,
      }).eq('id', widget.batch['id']);

      final sorted = _chronologicalSessions;
      int updatedCount = 0;

      if (sorted.isNotEmpty) {
        final uniqueDatesList = sorted
            .map((s) => s['session_date']?.toString())
            .whereType<String>()
            .toSet()
            .toList()
          ..sort();

        final now = DateTime.now();
        final todayStr = '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
        int globalCount = 0;
        final subjectCounts = <int, int>{};
        final updateFutures = <Future>[];

        for (final s in sorted) {
          globalCount++;
          final slot = (s['slot_index'] as num?)?.toInt() ?? 1;
          final tmpl = newTemplates.firstWhere(
            (t) => t['slot'] == slot,
            orElse: () => {'name': currentCount == 1 ? 'Session #(auto)' : 'Session #$slot'},
          );
          String templatePattern = tmpl['name']?.toString() ?? 'Session #$slot';

          final currentSubjCount = (subjectCounts[slot] ?? 0) + 1;
          subjectCounts[slot] = currentSubjCount;

          // Check Date Scope Filter:
          final dateScope = tmpl['date_scope']?.toString() ?? 'forever';
          final sDate = s['session_date']?.toString() ?? '';
          final sDt = DateTime.tryParse(sDate) ?? now;

          if (dateScope == 'forever') {
            // "forever means from today to forever it should not change yesterdays......"
            if (sDate.isNotEmpty && sDate.compareTo(todayStr) < 0) {
              // Past session before today: keep untouched!
              continue;
            }
          } else if (dateScope == 'range') {
            final startStr = tmpl['start_date']?.toString();
            final endStr = tmpl['end_date']?.toString();
            if (startStr != null && endStr != null && sDate.isNotEmpty) {
              if (sDate.compareTo(startStr) < 0) {
                // Before the specified range began: keep untouched!
                continue;
              } else if (sDate.compareTo(endStr) > 0) {
                // "lets say certain range is over for specified session...... then we shall keep it like 24 nov session 3 something like that"
                templatePattern = '${sDt.day} ${kMonthsShort[sDt.month - 1]} Session $slot';
              }
            }
          }

          int dayNumber = uniqueDatesList.indexOf(sDate) + 1;
          if (dayNumber == 0) dayNumber = 1;

          final daySub = (slot == 1) ? '$dayNumber' : '$dayNumber.${slot - 1}';
          final daySub0 = (slot == 1) ? '$dayNumber' : (slot == 2 ? '$dayNumber.0' : '$dayNumber.${slot - 2}');
          final slotSub = (slot == 1) ? '' : '.${slot - 1}';
          final slotSub0 = (slot == 1) ? '' : (slot == 2 ? '.0' : '.${slot - 2}');

          String resolvedTitle = templatePattern
              .replaceAll('(day.sub0)', daySub0)
              .replaceAll('{day.sub0}', daySub0)
              .replaceAll('(day.sub)', daySub)
              .replaceAll('{day.sub}', daySub)
              .replaceAll('(day).(slot0)', '$dayNumber.${slot - 1}')
              .replaceAll('(day).(slot)', '$dayNumber.$slot')
              .replaceAll('{day}.{slot0}', '$dayNumber.${slot - 1}')
              .replaceAll('{day}.{slot}', '$dayNumber.$slot')
              .replaceAll('(slot_sub0)', slotSub0)
              .replaceAll('{slot_sub0}', slotSub0)
              .replaceAll('(slot_sub)', slotSub)
              .replaceAll('{slot_sub}', slotSub)
              .replaceAll('(day)', '$dayNumber')
              .replaceAll('{day}', '$dayNumber')
              .replaceAll('(slot0)', '${slot - 1}')
              .replaceAll('(slot)', '$slot')
              .replaceAll('{slot0}', '${slot - 1}')
              .replaceAll('{slot}', '$slot')
              .replaceAll('#(subject_auto)', '#$currentSubjCount')
              .replaceAll('(subject_auto)', '$currentSubjCount')
              .replaceAll('#{subject_auto}', '#$currentSubjCount')
              .replaceAll('{subject_auto}', '$currentSubjCount')
              .replaceAll('#(subject_count)', '#$currentSubjCount')
              .replaceAll('(subject_count)', '$currentSubjCount')
              .replaceAll('#{subject_count}', '#$currentSubjCount')
              .replaceAll('{subject_count}', '$currentSubjCount')
              .replaceAll('#(sub_auto)', '#$currentSubjCount')
              .replaceAll('(sub_auto)', '$currentSubjCount')
              .replaceAll('#{sub_auto}', '#$currentSubjCount')
              .replaceAll('{sub_auto}', '$currentSubjCount')
              .replaceAll('#(auto)', '#$globalCount')
              .replaceAll('(auto)', '$globalCount')
              .replaceAll('#{auto}', '#$globalCount')
              .replaceAll('{auto}', '$globalCount')
              .trim();

          if (resolvedTitle.isEmpty) {
            resolvedTitle = currentCount > 1 ? 'Slot #$slot' : 'Session #$globalCount';
          }

          s['title'] = resolvedTitle;
          s['slot_name'] = templatePattern;
          updatedCount++;

          updateFutures.add(
            supabase.from('class_sessions').update({
              'title': resolvedTitle,
              'slot_name': templatePattern,
            }).eq('id', s['id']),
          );
        }

        if (updateFutures.isNotEmpty) {
          await Future.wait(updateFutures);
        }
      }

      updateState(() {
        _slotNameControllers.clear();
        _slotDateConfigs.clear();
        _attendanceConfig = newConfig;
        widget.batch['attendance_config'] = newConfig;
        if (_selectedSession != null && sorted.isNotEmpty) {
          final matched = sorted.firstWhere(
            (sess) => sess['id'] == _selectedSession!['id'],
            orElse: () => _selectedSession!,
          );
          _selectedSession!['title'] = matched['title'];
          _selectedSession!['slot_name'] = matched['slot_name'];
        }
      });

      _invalidateOptimizationCaches();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Templates saved and applied to $updatedCount matching class sessions!'),
            backgroundColor: const Color(0xFF15803D),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save & apply templates: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }


  // Primary Key Validation Rule: Any attribute used as Primary Key must have all rows filled (non-null) and unique!
  void _onToggleRollNumberAsPrimaryKey() {
    // 1. If no students are enrolled yet, it is completely valid to enable
    if (_students.isEmpty) {
      updateState(() => _registrationConfig['roll_number_as_id'] = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Roll Number enabled as Primary Key! 🔑')),
      );
      return;
    }

    // 2. Check if ANY enrolled student has a null / empty roll number
    final missing = _students.where((s) {
      final roll = (s['roll_number'] ?? '').toString().trim();
      return roll.isEmpty;
    }).toList();

    if (missing.isNotEmpty) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 26),
              SizedBox(width: 8),
              Expanded(child: Text('Cannot Set as Primary Key')),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'A Primary Key requires every single row to be filled and unique.\n'
                  'Currently, the following student(s) do not have a Roll Number assigned (NULL / Empty):',
                  style: TextStyle(fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 12),
                Container(
                  constraints: const BoxConstraints(maxHeight: 180),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: missing.length,
                    separatorBuilder: (c, i) => const Divider(height: 1),
                    itemBuilder: (c, i) {
                      final s = missing[i];
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.person_off_rounded, color: Colors.red, size: 18),
                        title: Text(s['full_name'] ?? 'Student', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        subtitle: Text('Email: ${s['email'] ?? 'N/A'} • Roll: NULL', style: const TextStyle(fontSize: 11, color: Colors.red)),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.blue.shade200),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.lightbulb_outline, color: Color(0xFF1E40AF), size: 18),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Go to "Students & Teachers" and click the ✏️ Edit icon on each student above to assign them a Roll Number first.',
                          style: TextStyle(fontSize: 12, color: Color(0xFF1E40AF), fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK, I Understand'),
            ),
          ],
        ),
      );
      return;
    }

    // 3. Check for duplicates
    final seen = <String>{};
    final duplicates = <String>{};
    for (final s in _students) {
      final roll = (s['roll_number'] ?? '').toString().trim().toLowerCase();
      if (seen.contains(roll)) {
        duplicates.add(roll);
      } else {
        seen.add(roll);
      }
    }

    if (duplicates.isNotEmpty) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Duplicate Roll Numbers Found'),
          content: Text(
            'The following Roll Numbers are shared by multiple students: ${duplicates.join(", ")}.\n\n'
            'A Primary Key must be completely unique for every student. Please edit them to be unique before enabling.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );
      return;
    }

    // All clear!
    updateState(() => _registrationConfig['roll_number_as_id'] = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('All enrolled students validated! Roll Number enabled as Primary Key 🔑')),
    );
  }
}
