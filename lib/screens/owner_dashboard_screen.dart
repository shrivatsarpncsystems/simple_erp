import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/verification_words.dart';
import '../main.dart'; // Access global 'supabase' client
import 'batch_control_center_screen.dart';

class OwnerDashboardScreen extends StatefulWidget {
  final Map<String, dynamic> organization;

  const OwnerDashboardScreen({super.key, required this.organization});

  @override
  State<OwnerDashboardScreen> createState() => _OwnerDashboardScreenState();
}

class _OwnerDashboardScreenState extends State<OwnerDashboardScreen> {
  int _selectedTab = 0;
  List<Map<String, dynamic>> _batches = [];
  List<Map<String, dynamic>> _levels = [];
  bool _isLoading = true;
  late Map<String, dynamic> _organization;

  @override
  void initState() {
    super.initState();
    _organization = Map<String, dynamic>.from(widget.organization);
    _fetchDashboardData();
  }

  // Safe helper to extract terminology
  Map<String, dynamic> _getTerminology() {
    final term = _organization['terminology'];
    if (term is Map) {
      return Map<String, dynamic>.from(term);
    } else if (term is String && term.isNotEmpty) {
      try {
        final decoded = jsonDecode(term);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return {};
  }

  Future<void> _fetchDashboardData() async {
    setState(() => _isLoading = true);
    final orgId = _organization['id'] ?? widget.organization['id'];

    try {
      final orgFresh = await supabase
          .from('organizations')
          .select()
          .eq('id', orgId)
          .maybeSingle();

      final batchesData = await supabase
          .from('batches')
          .select()
          .eq('organization_id', orgId)
          .order('created_at', ascending: false);

      final levelsData = await supabase
          .from('organization_levels')
          .select()
          .eq('organization_id', orgId)
          .order('level_order', ascending: true);

      if (mounted) {
        setState(() {
          if (orgFresh != null) {
            _organization = Map<String, dynamic>.from(orgFresh);
          }
          _batches = (batchesData as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _levels = (levelsData as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _isLoading = false;
        });

        // Silently pre-warm the top 2 batches in the background so opening
        // a batch feels instantaneous.
        for (final b in _batches.take(2)) {
          final bId = b['id']?.toString() ?? '';
          final oId = (_organization['id'] ?? widget.organization['id'])?.toString() ?? '';
          if (bId.isNotEmpty && oId.isNotEmpty) {
            BatchControlCenterScreen.prefetchBatch(bId, oId);
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load data: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  static String _formatDate(DateTime? dt) {
    if (dt == null) return 'Not set';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  static String _formatDateString(String? str) {
    if (str == null || str.isEmpty) return 'Not set';
    final parsed = DateTime.tryParse(str);
    if (parsed == null) return str;
    return _formatDate(parsed);
  }

  static String _calculateRemainingTime(DateTime? now, DateTime? endDate) {
    if (endDate == null) return 'Duration not set';
    final safeNow = now ?? DateTime.now();
    final nowDate = DateTime(safeNow.year, safeNow.month, safeNow.day);
    final targetDate = DateTime(endDate.year, endDate.month, endDate.day);

    if (targetDate.isBefore(nowDate)) {
      final daysAgo = nowDate.difference(targetDate).inDays;
      return daysAgo == 0 ? 'Ends today' : 'Term ended ($daysAgo d ago)';
    }
    if (targetDate.isAtSameMomentAs(nowDate)) {
      return 'Ends today';
    }

    int months = 0;
    DateTime temp = nowDate;

    while (true) {
      int nextYear = temp.year;
      int nextMonth = temp.month + 1;
      if (nextMonth > 12) {
        nextYear++;
        nextMonth = 1;
      }
      final daysInNextMonth = DateTime(nextYear, nextMonth + 1, 0).day;
      final targetDay = temp.day > daysInNextMonth ? daysInNextMonth : temp.day;
      final nextDate = DateTime(nextYear, nextMonth, targetDay);

      if (nextDate.isAfter(targetDate)) {
        break;
      }
      temp = nextDate;
      months++;
    }

    final days = targetDate.difference(temp).inDays;
    final parts = <String>[];
    if (months > 0) {
      parts.add('$months mo${months != 1 ? "s" : ""}');
    }
    if (days > 0 || months == 0) {
      parts.add('$days d');
    }
    return '${parts.join(", ")} left';
  }

  // Dialog to create or edit a batch with multi-select Days & Time Picker (no forced cap 30)
  void _showBatchDialog(String batchLabel, {Map<String, dynamic>? batch}) async {
    final isEditing = batch != null;
    final nameController = TextEditingController(text: batch?['name'] ?? '');
    final capacityController = TextEditingController(
      text: batch?['max_capacity'] != null ? batch!['max_capacity'].toString() : '',
    );
    String classMode = batch?['class_mode'] ?? 'physical';

    final now = DateTime.now();
    DateTime startDate = (isEditing && batch['start_date'] != null)
        ? (DateTime.tryParse(batch['start_date'].toString()) ?? DateTime(now.year, now.month, now.day))
        : DateTime(now.year, now.month, now.day);
    DateTime endDate = (isEditing && batch['end_date'] != null)
        ? (DateTime.tryParse(batch['end_date'].toString()) ?? DateTime(startDate.year + 1, startDate.month, startDate.day))
        : DateTime(startDate.year + 1, startDate.month, startDate.day);

    DateTime? minAllowedEndDate;
    String? maxStudentName;
    DateTime? maxAllowedStartDate;
    String? earliestItemDesc;

    if (isEditing) {
      try {
        final feeRes = await supabase
            .from('batch_fee_records')
            .select('start_date, end_date, student_id')
            .eq('batch_id', batch['id']);
        final List feeList = feeRes as List;
        if (feeList.isNotEmpty) {
          final studentIds = feeList.map((f) => f['student_id']).where((id) => id != null).toSet().toList();
          if (studentIds.isNotEmpty) {
            final studentsRes = await supabase
                .from('students')
                .select('id, full_name')
                .inFilter('id', studentIds);
            final studentNameMap = {
              for (final s in (studentsRes as List)) s['id'].toString(): s['full_name']?.toString() ?? 'Student'
            };
            for (final f in feeList) {
              final endStr = f['end_date']?.toString();
              if (endStr != null) {
                final dt = DateTime.tryParse(endStr);
                if (dt != null) {
                  final midnight = DateTime(dt.year, dt.month, dt.day);
                  if (minAllowedEndDate == null || midnight.isAfter(minAllowedEndDate)) {
                    minAllowedEndDate = midnight;
                    maxStudentName = studentNameMap[f['student_id']?.toString()] ?? 'Enrolled student';
                  }
                }
              }
              final startStr = f['start_date']?.toString();
              if (startStr != null) {
                final dt = DateTime.tryParse(startStr);
                if (dt != null) {
                  final midnight = DateTime(dt.year, dt.month, dt.day);
                  if (maxAllowedStartDate == null || midnight.isBefore(maxAllowedStartDate)) {
                    maxAllowedStartDate = midnight;
                    earliestItemDesc = 'Student enrollment (${studentNameMap[f['student_id']?.toString()] ?? 'Student'})';
                  }
                }
              }
            }
          }
        }

        final sessRes = await supabase
            .from('class_sessions')
            .select('session_date, title')
            .eq('batch_id', batch['id']);
        final List sessList = sessRes as List;
        for (final sess in sessList) {
          final sDateStr = sess['session_date']?.toString();
          if (sDateStr != null) {
            final dt = DateTime.tryParse(sDateStr);
            if (dt != null) {
              final midnight = DateTime(dt.year, dt.month, dt.day);
              if (minAllowedEndDate == null || midnight.isAfter(minAllowedEndDate)) {
                minAllowedEndDate = midnight;
                maxStudentName = 'Scheduled class session';
              }
              if (maxAllowedStartDate == null || midnight.isBefore(maxAllowedStartDate)) {
                maxAllowedStartDate = midnight;
                final sTitle = sess['title']?.toString();
                earliestItemDesc = 'Class session "${(sTitle != null && sTitle.isNotEmpty) ? sTitle : "Class"}"';
              }
            }
          }
        }
      } catch (_) {}
    }

    if (!mounted) return;

    // Parse existing days or default to Mon, Wed, Fri
    final Set<String> allDays = {'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'};
    final Set<String> selectedDays = {};
    if (isEditing && batch['schedule_description'] != null) {
      final desc = batch['schedule_description'].toString();
      for (final d in allDays) {
        if (desc.contains(d)) selectedDays.add(d);
      }
    }
    if (selectedDays.isEmpty) {
      selectedDays.addAll({'Mon', 'Wed', 'Fri'});
    }

    TimeOfDay selectedTime = const TimeOfDay(hour: 6, minute: 30);
    if (isEditing && batch['schedule_description'] != null) {
      final desc = batch['schedule_description'].toString();
      final match = RegExp(r'(\d{1,2}):(\d{2})\s*(AM|PM)?', caseSensitive: false).firstMatch(desc);
      if (match != null) {
        int hour = int.parse(match.group(1)!);
        final minute = int.parse(match.group(2)!);
        final period = match.group(3)?.toUpperCase();
        if (period == 'PM' && hour < 12) hour += 12;
        if (period == 'AM' && hour == 12) hour = 0;
        selectedTime = TimeOfDay(hour: hour, minute: minute);
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isBlocked = minAllowedEndDate != null && endDate.isBefore(minAllowedEndDate);
          final isStartBlocked = maxAllowedStartDate != null && startDate.isAfter(maxAllowedStartDate);

          return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          clipBehavior: Clip.antiAlias,
          titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
          actionsPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.class_rounded, color: Color(0xFF1E40AF), size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isEditing ? 'Edit $batchLabel' : 'Add New $batchLabel',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
            ],
          ),
          content: Container(
            width: 480,
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.62,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blueGrey.shade100),
            ),
            clipBehavior: Clip.antiAlias,
            child: Scrollbar(
              thumbVisibility: true,
              child: SingleChildScrollView(
                clipBehavior: Clip.antiAlias,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(
                        labelText: '$batchLabel Name',
                        hintText: 'e.g. Morning Batch, Weekend Advanced',
                        border: const OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // 1. Selectable Days of the Week
                    Text(
                      'Class Days (Select all that apply):',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Colors.grey.shade800),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].map((day) {
                        final isSelected = selectedDays.contains(day);
                        return FilterChip(
                          label: Text(day),
                          selected: isSelected,
                          selectedColor: Colors.blue.shade100,
                          backgroundColor: Colors.white,
                          checkmarkColor: const Color(0xFF1E40AF),
                          labelStyle: TextStyle(
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            color: isSelected ? const Color(0xFF1E40AF) : Colors.black87,
                          ),
                          onSelected: (selected) {
                            setDialogState(() {
                              if (selected) {
                                selectedDays.add(day);
                              } else {
                                selectedDays.remove(day);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),

                    // 2. Interactive Time Picker
                    Text(
                      'Class Start Time:',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Colors.grey.shade800),
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: ctx,
                          initialTime: selectedTime,
                        );
                        if (picked != null) {
                          setDialogState(() => selectedTime = picked);
                        }
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: Colors.grey.shade300),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.access_time_rounded, color: Color(0xFF1E40AF)),
                            const SizedBox(width: 10),
                            Text(
                              selectedTime.format(ctx),
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            const Spacer(),
                            const Text(
                              'Pick Time',
                              style: TextStyle(color: Color(0xFF1E40AF), fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // 3. Class Delivery Mode
                    DropdownButtonFormField<String>(
                      initialValue: classMode,
                      decoration: const InputDecoration(
                        labelText: 'Default Delivery Mode',
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'physical', child: Text('Physical / Offline Only')),
                        DropdownMenuItem(value: 'online', child: Text('Online Sessions Available')),
                        DropdownMenuItem(value: 'hybrid', child: Text('Hybrid (Both Physical & Online)')),
                      ],
                      onChanged: (val) => setDialogState(() => classMode = val!),
                    ),
                    const SizedBox(height: 18),

                    // 4. Batch Term (Start Date & End Date - default 1 year)
                    Text(
                      'Batch Term / Duration (Start & End Date):',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Colors.grey.shade800),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                              side: BorderSide(
                                color: isStartBlocked ? Colors.red.shade400 : Colors.grey.shade300,
                                width: isStartBlocked ? 1.5 : 1.0,
                              ),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: Icon(
                              Icons.calendar_today_rounded,
                              size: 16,
                              color: isStartBlocked ? Colors.red : const Color(0xFF1E40AF),
                            ),
                            label: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Start Date', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                Text(
                                  _formatDate(startDate),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: isStartBlocked ? Colors.red.shade900 : Colors.black87,
                                  ),
                                ),
                              ],
                            ),
                            onPressed: () async {
                              final pickerLastDate = (maxAllowedStartDate != null && maxAllowedStartDate.isBefore(endDate))
                                  ? maxAllowedStartDate
                                  : endDate;
                              final initial = startDate.isAfter(pickerLastDate) ? pickerLastDate : startDate;
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: initial,
                                firstDate: DateTime(2020),
                                lastDate: pickerLastDate,
                              );
                              if (picked != null) {
                                setDialogState(() {
                                  startDate = picked;
                                  if (endDate.isBefore(startDate)) {
                                    endDate = DateTime(startDate.year + 1, startDate.month, startDate.day);
                                  }
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.arrow_forward_rounded, size: 14, color: Colors.blueGrey),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                              side: BorderSide(
                                color: isBlocked ? Colors.red.shade400 : Colors.grey.shade300,
                                width: isBlocked ? 1.5 : 1.0,
                              ),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: Icon(
                              Icons.event_available_rounded,
                              size: 16,
                              color: isBlocked ? Colors.red : const Color(0xFF1E40AF),
                            ),
                            label: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('End Date (1 Year)', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                Text(
                                  _formatDate(endDate),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: isBlocked ? Colors.red.shade900 : Colors.black87,
                                  ),
                                ),
                              ],
                            ),
                            onPressed: () async {
                              final pickerFirstDate = (minAllowedEndDate != null && minAllowedEndDate.isAfter(startDate))
                                  ? minAllowedEndDate
                                  : startDate;
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: endDate.isAfter(pickerFirstDate) ? endDate : pickerFirstDate,
                                firstDate: pickerFirstDate,
                                lastDate: DateTime(2045),
                              );
                              if (picked != null) {
                                setDialogState(() => endDate = picked);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    if (isStartBlocked) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.warning_amber_rounded, size: 18, color: Colors.red),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Cannot move batch start date forward to ${_formatDate(startDate)}. $earliestItemDesc already exists on ${_formatDate(maxAllowedStartDate)}. The batch start date must be on or before ${_formatDate(maxAllowedStartDate)} (or delete that item first).',
                                style: const TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.w600, height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (maxAllowedStartDate != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.blueGrey.shade200),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.shield_outlined, size: 15, color: Color(0xFF1E40AF)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Maximum allowed start date: ${_formatDate(maxAllowedStartDate)} ($earliestItemDesc scheduled on this date)',
                                style: const TextStyle(fontSize: 11, color: Color(0xFF1E293B), fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (isBlocked) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.warning_amber_rounded, size: 18, color: Colors.red),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Cannot reduce batch end date to ${_formatDate(endDate)}. Student "$maxStudentName" has an active plan enrolled until ${_formatDate(minAllowedEndDate)}.',
                                style: const TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.w600, height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (minAllowedEndDate != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.blueGrey.shade200),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.shield_outlined, size: 15, color: Color(0xFF1E40AF)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Minimum allowed end date: ${_formatDate(minAllowedEndDate)} ($maxStudentName enrolled up to this date)',
                                style: const TextStyle(fontSize: 11, color: Color(0xFF1E293B), fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.hourglass_top_rounded, size: 14, color: Color(0xFF1E40AF)),
                          const SizedBox(width: 6),
                          Text(
                            '${_calculateRemainingTime(DateTime.now(), endDate)} remaining',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // 5. Max Student Capacity (Admin decides, optional)
                    TextField(
                      controller: capacityController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Student Capacity (Optional)',
                        hintText: 'e.g. 20, 50 (leave blank for unlimited)',
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: (isBlocked || isStartBlocked) ? Colors.grey : const Color(0xFF1E40AF),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: (isBlocked || isStartBlocked)
                  ? null
                  : () async {
                final name = nameController.text.trim();
                if (name.isEmpty) return;

                final orgId = widget.organization['id'];
                final capText = capacityController.text.trim();
                final int? maxCap = capText.isNotEmpty ? int.tryParse(capText) : null;

                final daysStr = selectedDays.isEmpty
                    ? 'Flexible Days'
                    : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
                        .where((d) => selectedDays.contains(d))
                        .join(', ');
                final timeStr = selectedTime.format(ctx);
                final scheduleDesc = '$daysStr • $timeStr';

                final startStr = '${startDate.year.toString().padLeft(4, '0')}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}';
                final endStr = '${endDate.year.toString().padLeft(4, '0')}-${endDate.month.toString().padLeft(2, '0')}-${endDate.day.toString().padLeft(2, '0')}';

                Navigator.pop(ctx);

                try {
                  if (isEditing) {
                    await supabase.from('batches').update({
                      'name': name,
                      'schedule_description': scheduleDesc,
                      'class_mode': classMode,
                      'max_capacity': maxCap,
                      'start_date': startStr,
                      'end_date': endStr,
                    }).eq('id', batch['id']);

                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Updated $batchLabel "$name" successfully.')),
                      );
                      _fetchDashboardData();
                    }
                  } else {
                    await supabase.from('batches').insert({
                      'organization_id': orgId,
                      'name': name,
                      'schedule_description': scheduleDesc,
                      'class_mode': classMode,
                      'max_capacity': maxCap,
                      'start_date': startStr,
                      'end_date': endStr,
                    });

                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Created $batchLabel "$name" successfully.')),
                      );
                      _fetchDashboardData();
                    }
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed to save $batchLabel: $e'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              child: Text(isEditing ? 'Save Changes' : 'Create $batchLabel'),
            ),
          ],
        );
      },
    ),
  );
}

  // Dialog to edit organization name and auto-updating URL slug
  void _showEditOrganizationDialog() {
    final nameController = TextEditingController(text: _organization['name']?.toString() ?? '');
    final slugController = TextEditingController(text: _organization['slug']?.toString() ?? '');
    bool autoSyncSlug = true;
    String? errorMessage;
    bool isSaving = false;

    String cleanSlug(String val) {
      return val
          .toLowerCase()
          .trim()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
          .replaceAll(RegExp(r'^-+|-+$'), '');
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          clipBehavior: Clip.antiAlias,
          titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
          actionsPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.business_rounded, color: Color(0xFF1E40AF), size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Edit Organization',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
            ],
          ),
          content: Container(
            width: 480,
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.65,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blueGrey.shade100),
            ),
            clipBehavior: Clip.antiAlias,
            child: Scrollbar(
              thumbVisibility: true,
              child: SingleChildScrollView(
                clipBehavior: Clip.antiAlias,
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Organization Name
                    const Text(
                      'Organization Name:',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF1E293B)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        hintText: 'e.g. Zenith Martial Arts, Apex Academy',
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                      onChanged: (val) {
                        setDialogState(() {
                          errorMessage = null;
                          if (autoSyncSlug) {
                            slugController.text = cleanSlug(val);
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 18),

                    // Organization URL Slug
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Shareable Portal URL (Slug):',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF1E293B)),
                        ),
                        if (!autoSyncSlug)
                          InkWell(
                            onTap: () {
                              setDialogState(() {
                                autoSyncSlug = true;
                                slugController.text = cleanSlug(nameController.text);
                              });
                            },
                            child: const Text(
                              'Auto-sync with Name',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: slugController,
                      decoration: const InputDecoration(
                        prefixText: 'yourapp.com/',
                        prefixStyle: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                        hintText: 'zenith-martial-arts',
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                      onChanged: (val) {
                        setDialogState(() {
                          errorMessage = null;
                          autoSyncSlug = false;
                        });
                      },
                    ),
                    const SizedBox(height: 12),

                    // Live Preview Banner
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.link_rounded, size: 18, color: Color(0xFF1E40AF)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Live URL Preview',
                                  style: TextStyle(fontSize: 10, color: Colors.blueGrey, fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'yourapp.com/${cleanSlug(slugController.text)}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Warning / Note
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.amber.shade200),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline_rounded, size: 15, color: Colors.amber.shade900),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Changing the organization name will update the URL slug. Existing bookmarks and student links will automatically point to the updated URL.',
                              style: TextStyle(fontSize: 11, color: Colors.amber.shade900, height: 1.35),
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline_rounded, size: 16, color: Colors.red),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                errorMessage!,
                                style: const TextStyle(fontSize: 12, color: Colors.red, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E40AF),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: isSaving
                  ? null
                  : () async {
                      final newName = nameController.text.trim();
                      if (newName.isEmpty) {
                        setDialogState(() => errorMessage = 'Please enter an organization name.');
                        return;
                      }

                      var finalSlug = cleanSlug(slugController.text);
                      if (finalSlug.isEmpty) {
                        finalSlug = cleanSlug(newName);
                      }
                      if (finalSlug.isEmpty) {
                        setDialogState(() => errorMessage = 'Please enter a valid URL slug.');
                        return;
                      }

                      setDialogState(() {
                        isSaving = true;
                        errorMessage = null;
                      });

                      try {
                        final orgId = _organization['id'] ?? widget.organization['id'];
                        final existing = await supabase
                            .from('organizations')
                            .select('id')
                            .eq('slug', finalSlug)
                            .neq('id', orgId)
                            .maybeSingle();

                        if (existing != null) {
                          setDialogState(() {
                            isSaving = false;
                            errorMessage = 'The URL "yourapp.com/$finalSlug" is already taken. Please choose another.';
                          });
                          return;
                        }

                        await supabase.from('organizations').update({
                          'name': newName,
                          'slug': finalSlug,
                        }).eq('id', orgId);

                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                        }

                        if (mounted) {
                          setState(() {
                            _organization['name'] = newName;
                            _organization['slug'] = finalSlug;
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Updated organization "$newName" (yourapp.com/$finalSlug) successfully.'),
                            ),
                          );
                          _fetchDashboardData();
                        }
                      } catch (e) {
                        setDialogState(() {
                          isSaving = false;
                          errorMessage = 'Failed to update organization: $e';
                        });
                      }
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  // Dialog to add a universal progression Rank/Level
  void _showAddLevelDialog(String levelLabel) {
    final nameController = TextEditingController();
    int levelOrder = _levels.length + 1;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Add New $levelLabel'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Text(
                'Progression Rank #$levelOrder',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.amber.shade900),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: nameController,
              decoration: InputDecoration(
                labelText: '$levelLabel Name',
                hintText: 'e.g. Rank 1, Level 1, Beginner, Junior Tier',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1E40AF),
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              final name = nameController.text.trim();
              if (name.isEmpty) return;

              final orgId = widget.organization['id'];
              Navigator.pop(ctx);

              try {
                await supabase.from('organization_levels').insert({
                  'organization_id': orgId,
                  'level_order': levelOrder,
                  'name': name,
                });

                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Added $levelLabel "$name" successfully! 🎖️')),
                  );
                  _fetchDashboardData();
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Failed to add $levelLabel: $e'), backgroundColor: Colors.red),
                  );
                }
              }
            },
            child: Text('Add $levelLabel'),
          ),
        ],
      ),
    );
  }

  // Delete batch with security word challenge confirmation
  Future<void> _deleteBatch(Map<String, dynamic> batch) async {
    final challengeWord = getRandomVerificationWord();
    final wordController = TextEditingController();
    bool isMatch = false;

    final confirm = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.warning_amber_rounded, color: Colors.red.shade700, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Delete "${batch['name']}"?',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'This action is irreversible. All class sessions, student assignments, and records for this batch will be permanently removed.',
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'To confirm permanent deletion, please enter this security word:',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Center(
                      child: SelectableText(
                        challengeWord,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2.0,
                          color: Colors.red.shade900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: wordController,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Type "$challengeWord" to confirm',
                      hintText: 'Enter "$challengeWord"',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                    ),
                    onChanged: (val) {
                      final match = val.trim().toLowerCase() == challengeWord.toLowerCase();
                      if (match != isMatch) {
                        setDialogState(() => isMatch = match);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isMatch ? Colors.red.shade700 : Colors.grey.shade300,
                foregroundColor: Colors.white,
                elevation: isMatch ? 2 : 0,
              ),
              onPressed: isMatch ? () => Navigator.pop(ctx, true) : null,
              child: const Text('Delete Permanently'),
            ),
          ],
        ),
      ),
    );

    if (confirm == true) {
      try {
        await supabase.from('batches').delete().eq('id', batch['id']);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Batch "${batch['name']}" was permanently deleted.'),
              backgroundColor: Colors.red.shade700,
            ),
          );
          _fetchDashboardData();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to delete batch: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  // Delete level with security word challenge confirmation
  Future<void> _deleteLevel(Map<String, dynamic> level) async {
    final challengeWord = getRandomVerificationWord();
    final wordController = TextEditingController();
    bool isMatch = false;

    final confirm = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.warning_amber_rounded, color: Colors.red.shade700, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Delete "${level['name']}"?',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Are you sure you want to remove this progression rank? Students currently at this rank will need to be reassigned.',
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'To confirm permanent deletion, please enter this security word:',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Center(
                      child: SelectableText(
                        challengeWord,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2.0,
                          color: Colors.red.shade900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: wordController,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Type "$challengeWord" to confirm',
                      hintText: 'Enter "$challengeWord"',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                    ),
                    onChanged: (val) {
                      final match = val.trim().toLowerCase() == challengeWord.toLowerCase();
                      if (match != isMatch) {
                        setDialogState(() => isMatch = match);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isMatch ? Colors.red.shade700 : Colors.grey.shade300,
                foregroundColor: Colors.white,
                elevation: isMatch ? 2 : 0,
              ),
              onPressed: isMatch ? () => Navigator.pop(ctx, true) : null,
              child: const Text('Delete Permanently'),
            ),
          ],
        ),
      ),
    );

    if (confirm == true) {
      try {
        await supabase.from('organization_levels').delete().eq('id', level['id']);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Rank "${level['name']}" was permanently deleted.'),
              backgroundColor: Colors.red.shade700,
            ),
          );
          _fetchDashboardData();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to delete rank: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final org = _organization;
    final name = org['name'] ?? 'Academy';
    final slug = org['slug'] ?? '';
    final hasLevels = org['has_levels'] ?? true;
    final category = org['category'] ?? 'sports';

    final terminology = _getTerminology();
    final customIcon = terminology['icon']?.toString();
    String iconText = customIcon ?? '🥋';
    if (customIcon == null || customIcon.isEmpty) {
      if (name.toLowerCase().contains('martial') || name.toLowerCase().contains('karate')) {
        iconText = '🥋';
      } else if (category == 'sports') {
        iconText = '🏃';
      } else if (category == 'hobby') {
        iconText = '🎨';
      } else if (category == 'academics') {
        iconText = '📚';
      }
    }

    String batchLabel = terminology['batch_label']?.toString() ?? 'Batch';
    if (batchLabel.toLowerCase().contains('dojo') || batchLabel.toLowerCase().contains('slot')) {
      batchLabel = 'Batch';
    }
    String levelLabel = terminology['level_label']?.toString() ?? 'Rank';
    if (levelLabel.toLowerCase().contains('belt')) {
      levelLabel = 'Rank';
    }

    final batchPlural = batchLabel == 'Batch' ? 'Batches' : '${batchLabel}s';

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Row(
          children: [
            Text(iconText, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 8),
            Text(name),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit Organization Name & URL',
            onPressed: _showEditOrganizationDialog,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _fetchDashboardData,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Shareable Link Banner
                Card(
                  elevation: 0,
                  color: Colors.blue.shade50,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: Colors.blue.shade200),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.share_rounded, color: Color(0xFF1E40AF)),
                            SizedBox(width: 8),
                            Text(
                              'Shareable Student / Teacher Portal Link',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF1E40AF)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Share this link with your students and teachers to access your academy portal:',
                          style: TextStyle(fontSize: 13, color: Colors.blueGrey),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.blue.shade300),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: SelectableText(
                                  'yourapp.com/$slug',
                                  style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xFF1E40AF)),
                                tooltip: 'Edit Organization Name & URL',
                                onPressed: _showEditOrganizationDialog,
                              ),
                              const SizedBox(width: 4),
                              ElevatedButton.icon(
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: 'yourapp.com/$slug'));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Copied portal link to clipboard.')),
                                  );
                                },
                                icon: const Icon(Icons.copy, size: 16),
                                label: const Text('Copy Link'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF1E40AF),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // 2. Navigation Tab Bar with Universal Terminology
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment<int>(
                      value: 0,
                      label: Text('$batchPlural (${_batches.length})'),
                      icon: const Icon(Icons.groups_rounded),
                    ),
                    if (hasLevels)
                      ButtonSegment<int>(
                        value: 1,
                        label: Text('Progression ${levelLabel}s (${_levels.length})'),
                        icon: const Icon(Icons.military_tech_rounded),
                      ),
                  ],
                  selected: {_selectedTab},
                  onSelectionChanged: (val) => setState(() => _selectedTab = val.first),
                ),
                const SizedBox(height: 20),

                // 3. Tab Contents
                if (_isLoading)
                  const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
                else if (_selectedTab == 0)
                  _buildBatchesTab(batchLabel)
                else if (_selectedTab == 1 && hasLevels)
                  _buildLevelsTab(levelLabel),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Batches Tab Content (Universal slot container)
  Widget _buildBatchesTab(String batchLabel) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('$batchLabel Management', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ElevatedButton.icon(
              onPressed: () => _showBatchDialog(batchLabel),
              icon: const Icon(Icons.add, size: 18),
              label: Text('Add $batchLabel'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E40AF),
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_batches.isEmpty)
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
            child: Padding(
              padding: const EdgeInsets.all(28.0),
              child: Center(
                child: Text(
                  'No batches created yet.\nClick "+ Add $batchLabel" to set up your class schedules!',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.blueGrey, height: 1.4),
                ),
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _batches.length,
            separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
            itemBuilder: (ctx, idx) {
              final b = _batches[idx];
              final mode = (b['class_mode'] ?? 'physical').toString();
              final capacity = b['max_capacity'];
              final startStr = b['start_date']?.toString();
              final endStr = b['end_date']?.toString();
              DateTime? endDt = endStr != null ? DateTime.tryParse(endStr) : null;
              final remainingText = endDt != null ? _calculateRemainingTime(DateTime.now(), endDt) : null;

              return MouseRegion(
                onEnter: (_) {
                  final bId = b['id']?.toString() ?? '';
                  final oId = (_organization['id'] ?? widget.organization['id'])?.toString() ?? '';
                  BatchControlCenterScreen.prefetchBatch(bId, oId);
                },
                child: Card(
                  elevation: 0,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
                  child: ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  hoverColor: const Color(0xFFF8FAFC),
                  splashColor: Colors.transparent,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  leading: CircleAvatar(
                    backgroundColor: Colors.blue.shade50,
                    child: Icon(
                      mode == 'online'
                          ? Icons.videocam_rounded
                          : (mode == 'hybrid' ? Icons.hub_rounded : Icons.location_on_rounded),
                      color: const Color(0xFF1E40AF),
                    ),
                  ),
                  title: Text(b['name'] ?? 'Unnamed Batch', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${b['schedule_description'] ?? 'No schedule'} • Mode: ${mode.toUpperCase()} • Cap: ${capacity ?? 'Unlimited'}',
                        style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                      ),
                      if (startStr != null && endStr != null) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: Colors.blue.shade200),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.calendar_today_rounded, size: 12, color: Color(0xFF1E40AF)),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${_formatDateString(startStr)} → ${_formatDateString(endStr)}',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                  ),
                                ],
                              ),
                            ),
                            if (remainingText != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade50,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.green.shade200),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.hourglass_top_rounded, size: 12, color: Colors.green.shade800),
                                    const SizedBox(width: 4),
                                    Text(
                                      remainingText,
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green.shade800),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 20, color: Color(0xFF1E40AF)),
                        tooltip: 'Edit $batchLabel',
                        onPressed: () => _showBatchDialog(batchLabel, batch: b),
                      ),
                      IconButton(
                        icon: Icon(Icons.delete_outline_rounded, color: Colors.grey.shade400, size: 20),
                        tooltip: 'Delete $batchLabel',
                        onPressed: () => _deleteBatch(b),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.grey),
                    ],
                  ),
                  onTap: () {
                    Navigator.push(
                      context,
                      PageRouteBuilder(
                        transitionDuration: const Duration(milliseconds: 150),
                        reverseTransitionDuration: const Duration(milliseconds: 120),
                        pageBuilder: (_, _, _) => BatchControlCenterScreen(
                          organization: widget.organization,
                          batch: b,
                        ),
                        transitionsBuilder: (_, animation, _, child) {
                          return FadeTransition(opacity: animation, child: child);
                        },
                      ),
                      ).then((_) => _fetchDashboardData());
                    },
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  // Levels Tab Content (Universal progression ranks)
  Widget _buildLevelsTab(String levelLabel) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Progression Ranks ($levelLabel)', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ElevatedButton.icon(
              onPressed: () => _showAddLevelDialog(levelLabel),
              icon: const Icon(Icons.add, size: 18),
              label: Text('Add $levelLabel'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E40AF),
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_levels.isEmpty)
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
            child: Padding(
              padding: const EdgeInsets.all(28.0),
              child: Center(
                child: Text(
                  'No ${levelLabel.toLowerCase()}s created yet.\nClick "+ Add $levelLabel" to define your progression ranks (e.g. Rank 1, Level 1, Junior).',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.blueGrey, height: 1.4),
                ),
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _levels.length,
            separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
            itemBuilder: (ctx, idx) {
              final lvl = _levels[idx];
              return Card(
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  leading: CircleAvatar(
                    backgroundColor: Colors.amber.shade100,
                    child: Text(
                      '#${lvl['level_order']}',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                    ),
                  ),
                  title: Text(lvl['name'] ?? 'Unnamed Level', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('Rank #${lvl['level_order']} in progression ladder'),
                  trailing: IconButton(
                    icon: Icon(Icons.delete_outline_rounded, color: Colors.grey.shade400, size: 20),
                    tooltip: 'Delete $levelLabel',
                    onPressed: () => _deleteLevel(lvl),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
