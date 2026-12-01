// ignore_for_file: invalid_use_of_protected_member

part of '../batch_control_center_screen.dart';

extension _BatchPaymentsTabPart on _BatchControlCenterScreenState {
  // ==========================================
  // CARD 4: PAYMENTS & FEE MANAGEMENT
  // ==========================================

  List<Map<String, dynamic>> _getBatchPlans() {
    final rawPlans = _feeConfig['plans'];
    if (rawPlans is List && rawPlans.isNotEmpty) {
      return rawPlans.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return [
      {'id': 'monthly_1m', 'name': 'Monthly (1 Month)', 'months': 1, 'days': 0, 'amount': 2000, 'is_default': true},
      {'id': 'quarterly_3m', 'name': 'Quarterly (3 Months)', 'months': 3, 'days': 0, 'amount': 5500, 'is_default': false},
      {'id': 'half_yearly_6m', 'name': 'Half-Yearly (6 Months)', 'months': 6, 'days': 0, 'amount': 10000, 'is_default': false},
      {'id': 'intensive_3m_10d', 'name': 'Intensive (3 Months 10 Days)', 'months': 3, 'days': 10, 'amount': 6200, 'is_default': false},
    ];
  }

  DateTime? _getBatchStartDate() {
    final startStr = widget.batch['start_date']?.toString() ?? widget.batch['term_start_date']?.toString();
    if (startStr != null && startStr.isNotEmpty) {
      final dt = DateTime.tryParse(startStr);
      if (dt != null) return DateTime(dt.year, dt.month, dt.day);
    }
    return null;
  }

  DateTime? _getBatchEndDate() {
    final endStr = widget.batch['end_date']?.toString();
    if (endStr != null && endStr.isNotEmpty) {
      return DateTime.tryParse(endStr);
    }
    return null;
  }

  DateTime _calculateEndDate(DateTime? startDate, int months, int days) {
    final sDate = startDate ?? DateTime.now();
    int targetYear = sDate.year;
    int targetMonth = sDate.month + months;
    while (targetMonth > 12) {
      targetYear++;
      targetMonth -= 12;
    }
    int daysInMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    int targetDay = sDate.day > daysInMonth ? daysInMonth : sDate.day;
    DateTime afterMonths = DateTime(targetYear, targetMonth, targetDay);
    return afterMonths.add(Duration(days: days));
  }

  Map<String, dynamic>? _getStudentFeePlan(String studentId) {
    if (_studentLatestFeePlanCache == null) {
      final map = <String, Map<String, dynamic>>{};
      for (final r in _feeRecords) {
        final sId = r['student_id']?.toString();
        if (sId != null && !map.containsKey(sId)) {
          map[sId] = r;
        }
      }
      _studentLatestFeePlanCache = map;
    }
    return _studentLatestFeePlanCache![studentId];
  }

  Map<String, dynamic>? _getStudentActivePlanForDate(String studentId, DateTime? sessionDate) {
    final rawRecords = _feeRecordsByStudentMap[studentId];
    if (rawRecords == null || rawRecords.isEmpty) return null;
    final records = List<Map<String, dynamic>>.from(rawRecords);

    final sDate = sessionDate ?? DateTime.now();
    final sessionDateStr = '${sDate.year}-${sDate.month.toString().padLeft(2, '0')}-${sDate.day.toString().padLeft(2, '0')}';
    for (final r in records) {
      final start = r['start_date']?.toString();
      final end = r['end_date']?.toString();
      if (start != null && end != null) {
        if (start.compareTo(sessionDateStr) <= 0 && end.compareTo(sessionDateStr) >= 0) {
          return r;
        }
      }
    }

    records.sort((a, b) {
      final aEnd = a['end_date']?.toString() ?? a['updated_at']?.toString() ?? '';
      final bEnd = b['end_date']?.toString() ?? b['updated_at']?.toString() ?? '';
      return bEnd.compareTo(aEnd);
    });
    return records.first;
  }

  Widget _buildPaymentStatusBadgeForSession(Map<String, dynamic>? record, DateTime? sessionDate) {
    if (record == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: const Text('NO PLAN ⚪', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
      );
    }

    final sDate = sessionDate ?? DateTime.now();
    final status = (record['status'] ?? 'unpaid').toString().toLowerCase();
    final endStr = record['end_date']?.toString();
    final endDt = endStr != null ? DateTime.tryParse(endStr) : null;
    final sessionDateMidnight = DateTime(sDate.year, sDate.month, sDate.day);
    final isExpired = endDt != null && sessionDateMidnight.isAfter(DateTime(endDt.year, endDt.month, endDt.day));

    if (isExpired) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.red.shade300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.history_toggle_off_rounded, size: 12, color: Colors.red.shade700),
            const SizedBox(width: 4),
            Text(
              'EXPIRED 🔴 (ended ${_formatDateString(endStr)})',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.red.shade900),
            ),
          ],
        ),
      );
    }

    if (status == 'paid') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.green.shade50,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.green.shade300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded, size: 12, color: Colors.green.shade700),
            const SizedBox(width: 4),
            Text(
              endStr != null ? 'PAID 🟢 (Till ${_formatDateString(endStr)})' : 'PAID 🟢',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green.shade800),
            ),
          ],
        ),
      );
    } else if (status == 'pending') {
      final due = record['balance_due'] ?? 0;
      final promised = record['promised_due_date']?.toString();
      final promisedFmt = promised != null && promised.isNotEmpty ? 'due ${_formatDateString(promised)}' : '';

      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.amber.shade50,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.amber.shade300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.hourglass_bottom_rounded, size: 12, color: Colors.amber.shade800),
            const SizedBox(width: 4),
            Text(
              'PENDING 🟡 ($_batchCurrencySymbol$due ${promisedFmt.isNotEmpty ? "• $promisedFmt" : ""})',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
            ),
          ],
        ),
      );
    } else {
      final total = record['total_fee'] ?? 2000;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.red.shade200),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cancel_outlined, size: 12, color: Colors.red.shade700),
            const SizedBox(width: 4),
            Text(
              'UNPAID 🔴 ($_batchCurrencySymbol$total)',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.red.shade800),
            ),
          ],
        ),
      );
    }
  }

  void _showManageBatchPlansDialog() {
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setPlanDlgState) {
          final plans = _getBatchPlans();
          final currencySymbol = _batchCurrencySymbol;

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.style_rounded, color: Color(0xFF1E40AF)),
                    SizedBox(width: 8),
                    Text('Batch Fee Plans & Presets', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ],
                ),
                TextButton.icon(
                  onPressed: () => _showAddOrEditPlanDialog(
                    onSaved: (newPlan) async {
                      final updatedPlans = List<Map<String, dynamic>>.from(plans)..add(newPlan);
                      final newConfig = Map<String, dynamic>.from(_feeConfig);
                      newConfig['plans'] = updatedPlans;
                      await supabase.from('batches').update({'fee_config': newConfig}).eq('id', widget.batch['id']);
                      updateState(() => _feeConfig = newConfig);
                      setPlanDlgState(() {});
                    },
                  ),
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                  label: const Text('Add Plan'),
                ),
              ],
            ),
            content: SizedBox(
              width: 500,
              child: plans.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24.0),
                      child: Center(child: Text('No fee plans created yet. Click "+ Add Plan" above!')),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: plans.length,
                      separatorBuilder: (c, i) => const Divider(height: 1),
                      itemBuilder: (c, i) {
                        final p = plans[i];
                        final m = p['months'] ?? 1;
                        final d = p['days'] ?? 0;
                        final amt = p['amount'] ?? 0;
                        final isDef = p['is_default'] == true;

                        String durationLabel = '$m month${m == 1 ? '' : 's'}';
                        if (d > 0) durationLabel += ', $d day${d == 1 ? '' : 's'}';

                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          leading: CircleAvatar(
                            backgroundColor: const Color(0xFFEFF6FF),
                            child: const Icon(Icons.confirmation_number_outlined, color: Color(0xFF1E40AF), size: 18),
                          ),
                          title: Row(
                            children: [
                              Text(p['name'] ?? 'Plan', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              if (isDef) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(4)),
                                  child: const Text('DEFAULT', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Text('Duration: $durationLabel • Price: $currencySymbol$amt', style: const TextStyle(fontSize: 11)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_rounded, size: 16),
                                tooltip: 'Edit Plan',
                                onPressed: () {
                                  _showAddOrEditPlanDialog(
                                    existingPlan: p,
                                    onSaved: (editedPlan) async {
                                      final updatedPlans = List<Map<String, dynamic>>.from(plans);
                                      final idx = updatedPlans.indexWhere((item) => item['id'] == p['id']);
                                      if (idx != -1) {
                                        updatedPlans[idx] = editedPlan;
                                      }
                                      final newConfig = Map<String, dynamic>.from(_feeConfig);
                                      newConfig['plans'] = updatedPlans;
                                      await supabase.from('batches').update({'fee_config': newConfig}).eq('id', widget.batch['id']);
                                      updateState(() => _feeConfig = newConfig);
                                      setPlanDlgState(() {});
                                    },
                                  );
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Colors.red),
                                tooltip: 'Delete Plan',
                                onPressed: () async {
                                  final updatedPlans = List<Map<String, dynamic>>.from(plans)..removeWhere((item) => item['id'] == p['id']);
                                  final newConfig = Map<String, dynamic>.from(_feeConfig);
                                  newConfig['plans'] = updatedPlans;
                                  await supabase.from('batches').update({'fee_config': newConfig}).eq('id', widget.batch['id']);
                                  updateState(() => _feeConfig = newConfig);
                                  setPlanDlgState(() {});
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ],
          );
        },
      ),
    );
  }

  void _showAddOrEditPlanDialog({
    Map<String, dynamic>? existingPlan,
    required Future<void> Function(Map<String, dynamic> plan) onSaved,
  }) {
    final nameCtrl = TextEditingController(text: existingPlan?['name']?.toString() ?? '');
    final monthsCtrl = TextEditingController(text: (existingPlan?['months'] ?? 1).toString());
    final daysCtrl = TextEditingController(text: (existingPlan?['days'] ?? 0).toString());
    final amountCtrl = TextEditingController(text: (existingPlan?['amount'] ?? 2000).toString());
    bool isDefault = existingPlan?['is_default'] == true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(existingPlan != null ? 'Edit Fee Plan' : 'Create New Fee Plan', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Configure plan name, duration, and default fee. This plan will appear in student registration dropdowns.', style: TextStyle(fontSize: 11, color: Colors.black87)),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: 'Plan Name (e.g. "3 Months 10 Days Intensive")',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: monthsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Months',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: daysCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Extra Days',
                            helperText: 'e.g. 5 or 10 days',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Plan Price / Fee ($_batchCurrencySymbol)',
                      prefixText: '$_batchCurrencySymbol ',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    dense: true,
                    title: const Text('Set as default plan for new registrations', style: TextStyle(fontSize: 12)),
                    value: isDefault,
                    onChanged: (val) => setDlgState(() => isDefault = val ?? false),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E40AF), foregroundColor: Colors.white),
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final months = int.tryParse(monthsCtrl.text.trim()) ?? 1;
                final days = int.tryParse(daysCtrl.text.trim()) ?? 0;
                final amount = num.tryParse(amountCtrl.text.trim()) ?? 2000;
                if (name.isEmpty) return;

                Navigator.pop(ctx);
                final plan = {
                  'id': existingPlan?['id'] ?? 'plan_${DateTime.now().millisecondsSinceEpoch}',
                  'name': name,
                  'months': months,
                  'days': days,
                  'amount': amount,
                  'is_default': isDefault,
                };
                await onSaved(plan);
              },
              child: const Text('Save Plan'),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditPaymentDialog(Map<String, dynamic> student) {
    final existing = _getStudentFeePlan(student['id'].toString());
    final batchPlans = _getBatchPlans();
    final batchEnd = _getBatchEndDate();

    // Determine initial plan selection
    String? selectedPlanId;
    if (existing?['plan_name'] != null) {
      for (final p in batchPlans) {
        if (p['name'] == existing!['plan_name']) {
          selectedPlanId = p['id'].toString();
          break;
        }
      }
    }
    selectedPlanId ??= 'custom';

    int months = (existing?['plan_duration_months'] as num?)?.toInt() ?? 1;
    int days = (existing?['plan_duration_days'] as num?)?.toInt() ?? 0;
    num totalFee = (existing?['total_fee'] as num?) ?? 2000;
    num amountPaid = (existing?['amount_paid'] as num?) ?? 0;
    String status = (existing?['status'] ?? 'unpaid').toString().toLowerCase();

    DateTime startDate = existing?['start_date'] != null
        ? (DateTime.tryParse(existing!['start_date']) ?? DateTime.now())
        : DateTime.now();

    final planNameCtrl = TextEditingController(text: existing?['plan_name']?.toString() ?? 'Monthly Plan');
    final monthsCtrl = TextEditingController(text: months.toString());
    final daysCtrl = TextEditingController(text: days.toString());
    final amountCtrl = TextEditingController(text: totalFee.toString());
    final paidCtrl = TextEditingController(text: amountPaid.toString());
    final refCtrl = TextEditingController(text: existing?['reference_note']?.toString() ?? '');
    String paymentMethod = (existing?['payment_method'] ?? 'upi').toString().toLowerCase();
    DateTime? promisedDate = existing?['promised_due_date'] != null ? DateTime.tryParse(existing!['promised_due_date']) : null;

    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final curMonths = int.tryParse(monthsCtrl.text.trim()) ?? 1;
          final curDays = int.tryParse(daysCtrl.text.trim()) ?? 0;
          DateTime calculatedEnd = _calculateEndDate(startDate, curMonths, curDays);
          bool isCappedByBatchEnd = false;

          if (batchEnd != null && calculatedEnd.isAfter(batchEnd)) {
            calculatedEnd = batchEnd;
            isCappedByBatchEnd = true;
          }

          final curTotal = num.tryParse(amountCtrl.text.trim()) ?? totalFee;
          final curPaid = num.tryParse(paidCtrl.text.trim()) ?? 0;
          final computedBalance = (curTotal - curPaid).clamp(0, curTotal);

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                const Icon(Icons.confirmation_number_rounded, color: Color(0xFF1E40AF)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Assign / Edit Plan: ${student['full_name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      Text('Batch Term Ends: ${batchEnd != null ? _formatDate(batchEnd) : "Not set"} (Max Allowed Date)', style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600)),
                    ],
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 460,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Student contact pill
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(8)),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: const Color(0xFF1E40AF),
                            child: Text(
                              (student['full_name'] ?? 'S')[0].toUpperCase(),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${student['phone'] ?? 'No phone'} • ${student['email'] ?? 'No email'}',
                              style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade800),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Plan Selector Dropdown
                    const Text('Choose Fee Plan Preset or Custom:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: selectedPlanId,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                      items: [
                        ...batchPlans.map((p) {
                          final m = p['months'] ?? 1;
                          final d = p['days'] ?? 0;
                          String dur = '$m mo';
                          if (d > 0) dur += ', $d d';
                          return DropdownMenuItem(
                            value: p['id'].toString(),
                            child: Text('${p['name']} ($dur) - $_batchCurrencySymbol${p['amount']}'),
                          );
                        }),
                        const DropdownMenuItem(
                          value: 'custom',
                          child: Text('✨ + Custom Plan for this student', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setDlgState(() {
                            selectedPlanId = val;
                            if (val == 'custom') {
                              planNameCtrl.text = 'Custom Plan';
                            } else {
                              final chosen = batchPlans.firstWhere((p) => p['id'] == val);
                              planNameCtrl.text = chosen['name'] ?? 'Plan';
                              monthsCtrl.text = (chosen['months'] ?? 1).toString();
                              daysCtrl.text = (chosen['days'] ?? 0).toString();
                              amountCtrl.text = (chosen['amount'] ?? 2000).toString();
                              if (status == 'paid') {
                                paidCtrl.text = amountCtrl.text;
                              }
                            }
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),

                    // Start Date & Duration Details
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Start Date:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                              const SizedBox(height: 4),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                  side: BorderSide(color: Colors.grey.shade400),
                                ),
                                icon: const Icon(Icons.date_range_rounded, size: 14),
                                label: Text(_formatDate(startDate), style: const TextStyle(fontSize: 12)),
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: startDate,
                                    firstDate: DateTime(2020),
                                    lastDate: batchEnd ?? DateTime(2035),
                                  );
                                  if (picked != null) {
                                    setDlgState(() => startDate = picked);
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: monthsCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Months',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            onChanged: (_) => setDlgState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: daysCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Extra Days',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            onChanged: (_) => setDlgState(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // End Date Banner with Batch Boundary Constraint Display
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isCappedByBatchEnd ? Colors.amber.shade50 : Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: isCappedByBatchEnd ? Colors.amber.shade300 : Colors.blue.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                isCappedByBatchEnd ? Icons.warning_amber_rounded : Icons.event_available_rounded,
                                size: 16,
                                color: isCappedByBatchEnd ? Colors.amber.shade900 : const Color(0xFF1E40AF),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Subscription Period: ${_formatDate(startDate)}  ➔  ${_formatDate(calculatedEnd)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: isCappedByBatchEnd ? Colors.amber.shade900 : const Color(0xFF1E40AF),
                                ),
                              ),
                            ],
                          ),
                          if (isCappedByBatchEnd) ...[
                            const SizedBox(height: 4),
                            Text(
                              '⚠️ Notice: This plan duration exceeds batch end date (${batchEnd != null ? _formatDate(batchEnd) : ""}). The end date has been capped. Extend the batch term in "Edit Term" to allow dates beyond this.',
                              style: TextStyle(fontSize: 10, color: Colors.amber.shade900, height: 1.2),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Payment Status Buttons (PAID, PENDING, UNPAID)
                    const Text('Payment Status:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setDlgState(() {
                                status = 'paid';
                                paidCtrl.text = amountCtrl.text;
                              });
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: status == 'paid' ? Colors.green.shade50 : Colors.grey.shade50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: status == 'paid' ? Colors.green.shade600 : Colors.grey.shade300,
                                  width: status == 'paid' ? 2 : 1,
                                ),
                              ),
                              child: Text(
                                'PAID 🟢',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                  color: status == 'paid' ? Colors.green.shade900 : Colors.grey.shade700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setDlgState(() {
                                status = 'pending';
                                if (paidCtrl.text == amountCtrl.text) {
                                  paidCtrl.text = ((num.tryParse(amountCtrl.text.trim()) ?? 2000) / 2).toStringAsFixed(0);
                                }
                              });
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: status == 'pending' ? Colors.amber.shade50 : Colors.grey.shade50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: status == 'pending' ? Colors.amber.shade600 : Colors.grey.shade300,
                                  width: status == 'pending' ? 2 : 1,
                                ),
                              ),
                              child: Text(
                                'PENDING 🟡',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                  color: status == 'pending' ? Colors.amber.shade900 : Colors.grey.shade700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setDlgState(() {
                                status = 'unpaid';
                                paidCtrl.text = '0';
                              });
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: status == 'unpaid' ? Colors.red.shade50 : Colors.grey.shade50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: status == 'unpaid' ? Colors.red.shade600 : Colors.grey.shade300,
                                  width: status == 'unpaid' ? 2 : 1,
                                ),
                              ),
                              child: Text(
                                'UNPAID 🔴',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                  color: status == 'unpaid' ? Colors.red.shade900 : Colors.grey.shade700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Fee Inputs
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: amountCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Total Plan Fee ($_batchCurrencySymbol)',
                              prefixText: '$_batchCurrencySymbol ',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            onChanged: (_) => setDlgState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: paidCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Amount Paid ($_batchCurrencySymbol)',
                              prefixText: '$_batchCurrencySymbol ',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            onChanged: (val) {
                              setDlgState(() {
                                final p = num.tryParse(val.trim()) ?? 0;
                                final t = num.tryParse(amountCtrl.text.trim()) ?? curTotal;
                                if (p >= t && t > 0) {
                                  status = 'paid';
                                } else if (p > 0 && p < t) {
                                  status = 'pending';
                                } else if (p == 0) {
                                  status = 'unpaid';
                                }
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Balance Due Banner
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: computedBalance > 0 ? Colors.orange.shade50 : Colors.green.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: computedBalance > 0 ? Colors.orange.shade200 : Colors.green.shade200),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Remaining Balance Due:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                          Text('$_batchCurrencySymbol$computedBalance', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: computedBalance > 0 ? Colors.orange.shade900 : Colors.green.shade900)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Promised date (if pending / unpaid)
                    if (status != 'paid') ...[
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Promised Due Date:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                                const SizedBox(height: 4),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    side: BorderSide(color: Colors.grey.shade400),
                                  ),
                                  icon: const Icon(Icons.calendar_today_rounded, size: 14),
                                  label: Text(
                                    promisedDate != null ? _formatDate(promisedDate!) : 'Select Promised Date',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: promisedDate != null ? const Color(0xFF1E40AF) : Colors.grey.shade700,
                                    ),
                                  ),
                                  onPressed: () async {
                                    final picked = await showDatePicker(
                                      context: context,
                                      initialDate: promisedDate ?? DateTime.now().add(const Duration(days: 7)),
                                      firstDate: DateTime(2020),
                                      lastDate: batchEnd ?? DateTime(2035),
                                    );
                                    if (picked != null) {
                                      setDlgState(() => promisedDate = picked);
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                          if (promisedDate != null)
                            IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              tooltip: 'Clear Date',
                              onPressed: () => setDlgState(() => promisedDate = null),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Payment Method & Ref
                    if (status != 'unpaid' || curPaid > 0) ...[
                      DropdownButtonFormField<String>(
                        initialValue: ['upi', 'cash', 'bank transfer', 'card', 'cheque', 'other'].contains(paymentMethod)
                            ? paymentMethod
                            : 'upi',
                        decoration: InputDecoration(
                          labelText: 'Payment Method',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'upi', child: Text('UPI (GPay / PhonePe / Paytm)')),
                          DropdownMenuItem(value: 'cash', child: Text('Cash at Reception')),
                          DropdownMenuItem(value: 'bank transfer', child: Text('Bank Transfer (NEFT / IMPS)')),
                          DropdownMenuItem(value: 'card', child: Text('Debit / Credit Card')),
                          DropdownMenuItem(value: 'cheque', child: Text('Cheque')),
                          DropdownMenuItem(value: 'other', child: Text('Other')),
                        ],
                        onChanged: (val) {
                          if (val != null) setDlgState(() => paymentMethod = val);
                        },
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: refCtrl,
                        decoration: InputDecoration(
                          labelText: 'Reference Note (UTR, receipt #, remarks)',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: isSubmitting ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E40AF), foregroundColor: Colors.white),
                onPressed: isSubmitting
                    ? null
                    : () async {
                        setDlgState(() => isSubmitting = true);

                        final finalMonths = int.tryParse(monthsCtrl.text.trim()) ?? 1;
                        final finalDays = int.tryParse(daysCtrl.text.trim()) ?? 0;
                        DateTime end = _calculateEndDate(startDate, finalMonths, finalDays);
                        if (batchEnd != null && end.isAfter(batchEnd)) {
                          end = batchEnd;
                        }

                        final finalTotal = num.tryParse(amountCtrl.text.trim()) ?? curTotal;
                        final finalPaid = num.tryParse(paidCtrl.text.trim()) ?? 0;
                        final finalBalance = (finalTotal - finalPaid).clamp(0, finalTotal);

                        final startStr = '${startDate.year}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}';
                        final endStr = '${end.year}-${end.month.toString().padLeft(2, '0')}-${end.day.toString().padLeft(2, '0')}';
                        final pDateStr = (status != 'paid' && promisedDate != null)
                            ? '${promisedDate!.year}-${promisedDate!.month.toString().padLeft(2, '0')}-${promisedDate!.day.toString().padLeft(2, '0')}'
                            : null;

                        final payload = {
                          'organization_id': widget.organization['id'],
                          'batch_id': widget.batch['id'],
                          'student_id': student['id'],
                          'cycle_period_key': '${startDate.year}-${startDate.month.toString().padLeft(2, '0')}',
                          'plan_name': planNameCtrl.text.trim().isNotEmpty ? planNameCtrl.text.trim() : 'Subscription Plan',
                          'plan_duration_months': finalMonths,
                          'plan_duration_days': finalDays,
                          'start_date': startStr,
                          'end_date': endStr,
                          'fee_frequency': finalMonths >= 12 ? 'yearly' : 'monthly',
                          'status': status,
                          'total_fee': finalTotal,
                          'amount_paid': finalPaid,
                          'balance_due': finalBalance,
                          'promised_due_date': pDateStr,
                          'payment_method': finalPaid > 0 ? paymentMethod : null,
                          'reference_note': refCtrl.text.trim().isNotEmpty ? refCtrl.text.trim() : null,
                          'updated_at': DateTime.now().toIso8601String(),
                        };

                        try {
                          await supabase.from('batch_fee_records').upsert(
                                payload,
                                onConflict: 'batch_id,student_id,cycle_period_key',
                              );

                          final updatedFeeData = await supabase
                              .from('batch_fee_records')
                              .select()
                              .eq('batch_id', widget.batch['id']);

                          if (mounted) {
                            updateState(() {
                              _feeRecords = (updatedFeeData as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
                            });
                            if (ctx.mounted) Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Subscription plan for ${student['full_name']} updated! 🎉')),
                            );
                          }
                        } catch (e) {
                          setDlgState(() => isSubmitting = false);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Error updating plan: $e')),
                            );
                          }
                        }
                      },
                child: isSubmitting
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Save Subscription'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPaymentsCard() {
    final currencySymbol = _batchCurrencySymbol;
    final batchEnd = _getBatchEndDate();
    final batchPlans = _getBatchPlans();
    final now = DateTime.now();
    final todayMidnight = DateTime(now.year, now.month, now.day);

    // Calculate aggregated KPIs across all enrolled students
    num totalExpected = 0;
    num totalCollected = 0;
    num totalBalanceDue = 0;
    int paidCount = 0;
    int pendingCount = 0;
    int unpaidCount = 0;
    int expiredCount = 0;

    for (final s in _students) {
      final sId = s['id'].toString();
      final plan = _getStudentFeePlan(sId);
      final sTotal = (plan?['total_fee'] as num?) ?? 2000;
      final sPaid = (plan?['amount_paid'] as num?) ?? 0;
      final sDue = (plan?['balance_due'] as num?) ?? sTotal - sPaid;
      final sStatus = (plan?['status'] ?? 'unpaid').toString().toLowerCase();

      final endStr = plan?['end_date']?.toString();
      final endDt = endStr != null ? DateTime.tryParse(endStr) : null;
      final isExpired = endDt != null && todayMidnight.isAfter(DateTime(endDt.year, endDt.month, endDt.day));

      totalExpected += sTotal;
      totalCollected += sPaid;
      totalBalanceDue += sDue;

      if (isExpired) {
        expiredCount++;
      } else if (sStatus == 'paid') {
        paidCount++;
      } else if (sStatus == 'pending') {
        pendingCount++;
      } else {
        unpaidCount++;
      }
    }

    final collectionPct = totalExpected > 0 ? (totalCollected / totalExpected * 100).toStringAsFixed(1) : '0';

    // Filter students
    final filteredStudents = _students.where((s) {
      if (_paymentFilterStatus == 'all') return true;
      final plan = _getStudentFeePlan(s['id'].toString());
      final sStatus = (plan?['status'] ?? 'unpaid').toString().toLowerCase();
      final endStr = plan?['end_date']?.toString();
      final endDt = endStr != null ? DateTime.tryParse(endStr) : null;
      final isExpired = endDt != null && todayMidnight.isAfter(DateTime(endDt.year, endDt.month, endDt.day));

      if (_paymentFilterStatus == 'expired') return isExpired;
      if (_paymentFilterStatus == 'paid') return sStatus == 'paid' && !isExpired;
      if (_paymentFilterStatus == 'pending') return sStatus == 'pending' && !isExpired;
      if (_paymentFilterStatus == 'unpaid') return sStatus == 'unpaid' && !isExpired;
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Header Card & Manage Batch Fee Plans Button
        Card(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: const Icon(Icons.card_membership_rounded, color: Color(0xFF1E40AF), size: 30),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Batch Subscriptions & Fee Register',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              side: const BorderSide(color: Color(0xFF1E40AF)),
                            ),
                            icon: const Icon(Icons.tune_rounded, size: 16, color: Color(0xFF1E40AF)),
                            label: Text(
                              'Manage Fee Plans (${batchPlans.length})',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF1E40AF)),
                            ),
                            onPressed: _showManageBatchPlansDialog,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Gym/Dojo-style memberships: Assign custom durations (e.g. 1m, 3m, 6m, or 3m 5d) per student, strictly bounded by the batch completion date.',
                        style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade700),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: Colors.indigo.shade50, borderRadius: BorderRadius.circular(6)),
                            child: Text(
                              'Batch Term Ends: ${batchEnd != null ? _formatDate(batchEnd) : "Not set"} (Strict Cap)',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.indigo.shade900),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(6)),
                            child: Text(
                              'Enrolled: ${_students.length} Students',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blue.shade900),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(6)),
                            child: Text(
                              'Collected: $collectionPct%',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green.shade900),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 2. KPI Metric Cards
        Row(
          children: [
            Expanded(
              child: _buildFeeMetricCard(
                icon: Icons.receipt_long_rounded,
                title: 'Total Subscriptions',
                value: '$currencySymbol$totalExpected',
                subtitle: '${_students.length} students enrolled',
                color: const Color(0xFF1E40AF),
                bgColor: const Color(0xFFEFF6FF),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildFeeMetricCard(
                icon: Icons.check_circle_outline_rounded,
                title: 'Total Collected',
                value: '$currencySymbol$totalCollected',
                subtitle: '$collectionPct% collection rate',
                color: Colors.green.shade800,
                bgColor: Colors.green.shade50,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildFeeMetricCard(
                icon: Icons.pending_actions_rounded,
                title: 'Pending & Due',
                value: '$currencySymbol$totalBalanceDue',
                subtitle: '$pendingCount pending, $unpaidCount unpaid',
                color: totalBalanceDue > 0 ? Colors.orange.shade800 : Colors.green.shade800,
                bgColor: totalBalanceDue > 0 ? Colors.orange.shade50 : Colors.green.shade50,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildFeeMetricCard(
                icon: Icons.pie_chart_outline_rounded,
                title: 'Membership Health',
                value: '$paidCount Active Paid',
                subtitle: '🟡 $pendingCount • 🔴 $unpaidCount • ⏰ $expiredCount Expired',
                color: Colors.indigo.shade800,
                bgColor: Colors.indigo.shade50,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // 3. Filter Chips
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Enrolled Students Subscriptions (${filteredStudents.length}):',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.blueGrey.shade900),
            ),
            Wrap(
              spacing: 8,
              children: [
                _buildFilterChip('all', 'All (${_students.length})'),
                _buildFilterChip('paid', 'Active Paid ($paidCount)'),
                _buildFilterChip('pending', 'Pending ($pendingCount)'),
                _buildFilterChip('unpaid', 'Unpaid ($unpaidCount)'),
                if (expiredCount > 0)
                  _buildFilterChip('expired', 'Expired ($expiredCount)'),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 4. Student Subscriptions List
        if (filteredStudents.isEmpty)
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: Center(
                child: Text('No students match the "$_paymentFilterStatus" filter.'),
              ),
            ),
          )
        else
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredStudents.length,
              separatorBuilder: (ctx, idx) => const Divider(height: 1),
              itemBuilder: (ctx, idx) {
                final student = filteredStudents[idx];
                final sId = student['id'].toString();
                final sName = student['full_name'] ?? 'Student';
                final sPhone = student['phone'] ?? 'No phone';
                final sRoll = student['roll_number'];

                final plan = _getStudentFeePlan(sId);
                final planName = plan?['plan_name'] ?? 'Custom Plan';
                final planMonths = plan?['plan_duration_months'] ?? 1;
                final planDays = plan?['plan_duration_days'] ?? 0;
                final startStr = plan?['start_date']?.toString();
                final endStr = plan?['end_date']?.toString();

                final endDt = endStr != null ? DateTime.tryParse(endStr) : null;
                final isExpired = endDt != null && todayMidnight.isAfter(DateTime(endDt.year, endDt.month, endDt.day));
                final daysRemaining = endDt != null ? DateTime(endDt.year, endDt.month, endDt.day).difference(todayMidnight).inDays : null;

                final sTotal = (plan?['total_fee'] as num?) ?? 2000;
                final sPaid = (plan?['amount_paid'] as num?) ?? 0;
                final sDue = (plan?['balance_due'] as num?) ?? sTotal - sPaid;
                final status = (plan?['status'] ?? 'unpaid').toString().toLowerCase();
                final pMethod = plan?['payment_method']?.toString().toUpperCase();
                final refNote = plan?['reference_note']?.toString();
                final promisedStr = plan?['promised_due_date']?.toString();

                String durationBadge = '$planMonths mo';
                if (planDays > 0) durationBadge += ', $planDays d';

                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  leading: CircleAvatar(
                    backgroundColor: isExpired
                        ? Colors.red.shade100
                        : (status == 'paid' ? Colors.green.shade50 : (status == 'pending' ? Colors.amber.shade50 : Colors.red.shade50)),
                    child: Text(
                      sName.isNotEmpty ? sName[0].toUpperCase() : 'S',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isExpired
                            ? Colors.red.shade900
                            : (status == 'paid' ? Colors.green.shade800 : (status == 'pending' ? Colors.amber.shade900 : Colors.red.shade800)),
                      ),
                    ),
                  ),
                  title: Row(
                    children: [
                      Text(sName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      if (sRoll != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(4)),
                          child: Text('Roll #$sRoll', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                        ),
                      ],
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(4)),
                        child: Text('$planName ($durationBadge)', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                      ),
                      const SizedBox(width: 8),
                      _buildPaymentStatusBadgeForSession(plan, now),
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text(
                        'Period: ${startStr != null ? _formatDateString(startStr) : "Not set"}  ➔  ${endStr != null ? _formatDateString(endStr) : "Not set"}${daysRemaining != null ? (daysRemaining >= 0 ? " ($daysRemaining days remaining)" : " (Expired ${daysRemaining.abs()} days ago)") : ""} • $sPhone',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isExpired ? Colors.red.shade800 : Colors.blueGrey.shade800),
                      ),
                      const SizedBox(height: 2),
                      if (status == 'paid')
                        Text(
                          'Collected $currencySymbol$sPaid via ${pMethod ?? "DIRECT"}${refNote != null && refNote.isNotEmpty ? " • $refNote" : ""}',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.green.shade800),
                        )
                      else if (status == 'pending')
                        Text(
                          'Paid: $currencySymbol$sPaid • Balance Due: $currencySymbol$sDue${promisedStr != null ? " • Promised by ${_formatDateString(promisedStr)}" : ""}${refNote != null && refNote.isNotEmpty ? " • $refNote" : ""}',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.amber.shade900),
                        )
                      else
                        Text(
                          'Balance Due: $currencySymbol$sDue • No payment recorded yet',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Colors.red.shade700),
                        ),
                    ],
                  ),
                  trailing: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      backgroundColor: status == 'paid' && !isExpired ? Colors.grey.shade100 : const Color(0xFF1E40AF),
                      foregroundColor: status == 'paid' && !isExpired ? const Color(0xFF1E40AF) : Colors.white,
                      elevation: 0,
                      side: BorderSide(color: status == 'paid' && !isExpired ? const Color(0xFF1E40AF) : Colors.transparent),
                    ),
                    icon: Icon(status == 'paid' && !isExpired ? Icons.edit_rounded : Icons.add_card_rounded, size: 14),
                    label: Text(
                      isExpired ? 'Renew Plan' : (status == 'paid' ? 'Edit Plan' : 'Assign / Pay'),
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                    onPressed: () => _showEditPaymentDialog(student),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildFilterChip(String filter, String label) {
    final isSelected = _paymentFilterStatus == filter;
    return InkWell(
      onTap: () => updateState(() => _paymentFilterStatus = filter),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF1E40AF) : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isSelected ? const Color(0xFF1E40AF) : Colors.grey.shade300),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : Colors.blueGrey.shade800,
          ),
        ),
      ),
    );
  }

  Widget _buildFeeMetricCard({
    required IconData icon,
    required String title,
    required String value,
    required String subtitle,
    required Color color,
    required Color bgColor,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(fontSize: 10, color: Colors.blueGrey.shade700)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
