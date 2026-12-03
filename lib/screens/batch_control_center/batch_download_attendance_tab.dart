import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:excel/excel.dart' as xl;
import 'package:pdf/pdf.dart' as p;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../utils/batch_date_utils.dart';
import '../../utils/file_download_helper.dart';
import '../batch_assessment_screen.dart';

class BatchDownloadAttendanceTab extends StatefulWidget {
  final Map<String, dynamic> organization;
  final Map<String, dynamic> batch;
  final List<Map<String, dynamic>> sessions;
  final List<Map<String, dynamic>> students;
  final List<Map<String, dynamic>> levels;
  final List<Map<String, dynamic>> allBatchAttendance;
  final List<Map<String, dynamic>> feeRecords;
  final List<Map<String, dynamic>> assessments;
  final Map<String, dynamic> registrationConfig;
  final Map<String, dynamic> feeConfig;
  final int attendanceHealthThreshold;
  final int dailySessionsCount;
  final String batchCurrencySymbol;
  final String batchCurrencyCode;
  final List<Map<String, dynamic>> dailySessionTemplates;
  final VoidCallback onFetchBatchData;
  final DateTime Function(Map<String, dynamic> student) getStudentJoiningDate;
  final DateTime? Function() getBatchStartDate;
  final DateTime? Function() getBatchEndDate;

  const BatchDownloadAttendanceTab({
    super.key,
    required this.organization,
    required this.batch,
    required this.sessions,
    required this.students,
    required this.levels,
    required this.allBatchAttendance,
    required this.feeRecords,
    required this.assessments,
    required this.registrationConfig,
    required this.feeConfig,
    required this.attendanceHealthThreshold,
    required this.dailySessionsCount,
    required this.batchCurrencySymbol,
    required this.batchCurrencyCode,
    required this.dailySessionTemplates,
    required this.onFetchBatchData,
    required this.getStudentJoiningDate,
    required this.getBatchStartDate,
    required this.getBatchEndDate,
  });

  @override
  State<BatchDownloadAttendanceTab> createState() => _BatchDownloadAttendanceTabState();
}

class _BatchDownloadAttendanceTabState extends State<BatchDownloadAttendanceTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  List<Map<String, dynamic>> get _sessions => widget.sessions;
  List<Map<String, dynamic>> get _students => widget.students;
  List<Map<String, dynamic>> get _levels => widget.levels;
  List<Map<String, dynamic>> get _allBatchAttendance => widget.allBatchAttendance;
  List<Map<String, dynamic>> get _feeRecords => widget.feeRecords;
  List<Map<String, dynamic>> get _assessments => widget.assessments;
  Map<String, dynamic> get _registrationConfig => widget.registrationConfig;
  Map<String, dynamic> get _feeConfig => widget.feeConfig;
  int get _attendanceHealthThreshold => widget.attendanceHealthThreshold;
  int get _dailySessionsCount => widget.dailySessionsCount;
  String get _batchCurrencySymbol => widget.batchCurrencySymbol;
  String get _batchCurrencyCode => widget.batchCurrencyCode;
  List<Map<String, dynamic>> _getEffectiveDailySessionTemplates() => widget.dailySessionTemplates;
  void _fetchBatchData() => widget.onFetchBatchData();
  DateTime _getStudentJoiningDate(Map<String, dynamic> s) => widget.getStudentJoiningDate(s);
  DateTime? _getBatchStartDate() => widget.getBatchStartDate();
  DateTime? _getBatchEndDate() => widget.getBatchEndDate();
  String _formatDate(DateTime? dt) => formatBatchDate(dt);
  String _formatDateWithDay(DateTime? dt) => formatBatchDateWithDay(dt);
  List<String> get kMonths => kBatchMonths;
  List<String> get kMonthsShort => kBatchMonthsShort;
  void updateState(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  bool _downloadIncludeAttendance = true;
  bool _downloadIncludeFees = false;
  bool _downloadIncludeAssessments = false;
  final Set<String> _downloadSelectedAssessmentIds = {};

  String get _downloadReportMode {
    if (_downloadIncludeAttendance && _downloadIncludeFees) return 'combined';
    if (_downloadIncludeFees && !_downloadIncludeAttendance) return 'payments';
    return 'attendance';
  }

  DateTime? _downloadStartDate;
  DateTime? _downloadEndDate;
  Set<String> _downloadExcludedDates = {};
  Set<String> _downloadExcludedSessionIds = {};
  int? _downloadSelectedSlotFilter;
  final Set<int> _downloadSelectedSlots = {};
  String _downloadSessionSortMode = 'date';
  String _downloadSearchQuery = '';
  Set<String> _downloadSelectedColumns = {
    'name',
    'roll_number',
    'phone',
    'rank',
    'joining_date',
    'sessions',
    'present',
    'absent',
    'attendance_pct',
  };
  int _downloadSessionColumnsLimit = 30;
  final Map<int, ScrollController> _downloadChunkHorizontalControllers = {};

  DateTime get _effectiveDownloadStartDate {
    final batchStart = _getBatchStartDate();
    if (_downloadStartDate != null) {
      if (batchStart != null && _downloadStartDate!.isBefore(batchStart)) {
        return batchStart;
      }
      return _downloadStartDate!;
    }
    if (_sessions.isNotEmpty) {
      final firstDateStr = _sessions.first['session_date']?.toString();
      final parsed = firstDateStr != null ? DateTime.tryParse(firstDateStr) : null;
      if (parsed != null) {
        final d = DateTime(parsed.year, parsed.month, parsed.day);
        if (batchStart != null && d.isBefore(batchStart)) return batchStart;
        return d;
      }
    }
    if (batchStart != null) return batchStart;
    final now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  DateTime get _effectiveDownloadEndDate {
    final batchEnd = _getBatchEndDate();
    if (_downloadEndDate != null) {
      if (batchEnd != null && _downloadEndDate!.isAfter(batchEnd)) {
        return batchEnd;
      }
      return _downloadEndDate!;
    }
    if (_sessions.isNotEmpty) {
      final lastDateStr = _sessions.last['session_date']?.toString();
      final parsed = lastDateStr != null ? DateTime.tryParse(lastDateStr) : null;
      if (parsed != null) {
        final d = DateTime(parsed.year, parsed.month, parsed.day);
        if (batchEnd != null && d.isAfter(batchEnd)) return batchEnd;
        return d;
      }
    }
    if (batchEnd != null) return batchEnd;
    return DateTime.now();
  }

  @override
  void dispose() {
    for (final c in _downloadChunkHorizontalControllers.values) {
      c.dispose();
    }
    _downloadChunkHorizontalControllers.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return _buildDownloadAttendanceCard();
  }

  // ==========================================
  // CARD 5: DOWNLOAD & REPORTS (ATTENDANCE & MONTH-WISE FEES)
  // ==========================================
  Widget _buildDownloadAttendanceCard() {
    final startRange = _effectiveDownloadStartDate;
    final endRange = _effectiveDownloadEndDate;
    final currentMode = _downloadReportMode; // 'attendance', 'payments', 'combined'

    // 1. Filter sessions that fall strictly within [startRange, endRange] and NOT excluded
    final allInRangeSessions = _sessions.where((s) {
      final sDateStr = s['session_date']?.toString();
      if (sDateStr == null) return false;
      final d = DateTime.tryParse(sDateStr);
      if (d == null) return false;
      final sDay = DateTime(d.year, d.month, d.day);
      final startDay = DateTime(startRange.year, startRange.month, startRange.day);
      final endDay = DateTime(endRange.year, endRange.month, endRange.day);
      return !sDay.isBefore(startDay) && !sDay.isAfter(endDay);
    }).toList();

    final filteredSessions = allInRangeSessions.where((s) {
      final sDateStr = s['session_date']?.toString();
      if (sDateStr == null) return false;
      final d = DateTime.tryParse(sDateStr);
      if (d == null) return false;
      final sDay = DateTime(d.year, d.month, d.day);
      final dateKey = '${sDay.year}-${sDay.month.toString().padLeft(2, '0')}-${sDay.day.toString().padLeft(2, '0')}';
      if (_downloadExcludedDates.contains(dateKey)) return false;
      final sId = s['id']?.toString() ?? '';
      if (_downloadExcludedSessionIds.contains(sId)) return false;
      if (_downloadSelectedSlots.isNotEmpty) {
        final slotIdx = _resolveSessionSlotIndex(s);
        if (!_downloadSelectedSlots.contains(slotIdx)) return false;
      } else if (_downloadSelectedSlotFilter != null) {
        final slotIdx = _resolveSessionSlotIndex(s);
        final templates = _getEffectiveDailySessionTemplates();
        final filterSlot = _downloadSelectedSlotFilter!;
        final filterTmpl = (filterSlot <= templates.length) ? (templates[filterSlot - 1]['name'] ?? '').toString() : '';
        final cleanTmpl = filterTmpl
            .replaceAll(RegExp(r'#?\(auto\)|#?\{auto\}', caseSensitive: false), '')
            .replaceAll(RegExp(r'#?\(subject_auto\)|#?\{subject_auto\}', caseSensitive: false), '')
            .replaceAll(RegExp(r'#?\(subject_count\)|#?\{subject_count\}', caseSensitive: false), '')
            .replaceAll(RegExp(r'#?\(sub_auto\)|#?\{sub_auto\}', caseSensitive: false), '')
            .replaceAll(RegExp(r'\(day[^)]*\)|\{day[^}]*\}', caseSensitive: false), '')
            .replaceAll(RegExp(r'\(slot[^)]*\)|\{slot[^}]*\}', caseSensitive: false), '')
            .replaceAll('#', '')
            .trim()
            .toLowerCase();

        final sName = (s['slot_name'] ?? s['title'] ?? '').toString().toLowerCase();
        final matchesIdx = slotIdx == filterSlot;
        final matchesSubject = cleanTmpl.isNotEmpty && sName.contains(cleanTmpl);

        if (!matchesIdx && !matchesSubject) return false;
      }
      return true;
    }).toList();

    filteredSessions.sort((a, b) {
      final sa = _resolveSessionSlotIndex(a);
      final sb = _resolveSessionSlotIndex(b);
      final da = DateTime.tryParse(a['session_date']?.toString() ?? '') ?? DateTime(2000);
      final db = DateTime.tryParse(b['session_date']?.toString() ?? '') ?? DateTime(2000);

      if (_downloadSessionSortMode == 'slot') {
        // 1. Group by Session / Slot first (All Slot 1 across all dates, then Slot 2...)
        if (sa != sb) return sa.compareTo(sb);
        // 2. Then chronological by Date
        final dCmp = da.compareTo(db);
        if (dCmp != 0) return dCmp;
      } else {
        // 1. Chronological by Date first (Day 1: Slot 1..6, Day 2: Slot 1..6)
        final dCmp = da.compareTo(db);
        if (dCmp != 0) return dCmp;
        // 2. Then by Slot index within the day
        if (sa != sb) return sa.compareTo(sb);
      }
      final ca = DateTime.tryParse(a['created_at']?.toString() ?? '') ?? DateTime(2000);
      final cb = DateTime.tryParse(b['created_at']?.toString() ?? '') ?? DateTime(2000);
      return ca.compareTo(cb);
    });

    // 2. Generate list of calendar months in range (for Payment Matrix)
    final filteredMonths = _getMonthsInRange(startRange, endRange);

    // 2b. Filter finalised assessments for reports
    final finalisedAssessments = _assessments.where((a) => a['is_finalised'] == true).toList();
    final displayAssessments = _downloadIncludeAssessments
        ? (_downloadSelectedAssessmentIds.isEmpty
            ? finalisedAssessments
            : finalisedAssessments.where((a) => _downloadSelectedAssessmentIds.contains(a['id']?.toString())).toList())
        : <Map<String, dynamic>>[];

    // 3. Search query filter for students
    final q = _downloadSearchQuery.trim().toLowerCase();
    final displayStudents = _students.where((st) {
      if (q.isEmpty) return true;
      final name = (st['full_name'] ?? '').toString().toLowerCase();
      final roll = (st['roll_number'] ?? '').toString().toLowerCase();
      final phone = (st['phone'] ?? '').toString().toLowerCase();
      final addr = (st['custom_data'] is Map ? (st['custom_data']['address'] ?? '') : '').toString().toLowerCase();
      return name.contains(q) || roll.contains(q) || phone.contains(q) || addr.contains(q);
    }).toList();

    final customAttrs = List<Map<String, dynamic>>.from(_registrationConfig['custom_attributes'] ?? []);

    // 4. Session chunking for wide tables (breaks large date ranges like 3 months / 1 year into separate tables)
    final List<List<Map<String, dynamic>>> sessionChunks = [];
    final bool hasSessionsCol = _downloadSelectedColumns.contains('sessions');
    final int sessionLimit = _downloadSessionColumnsLimit;

    if (hasSessionsCol && sessionLimit > 0 && filteredSessions.length > sessionLimit) {
      for (var i = 0; i < filteredSessions.length; i += sessionLimit) {
        final end = (i + sessionLimit < filteredSessions.length) ? i + sessionLimit : filteredSessions.length;
        sessionChunks.add(filteredSessions.sublist(i, end));
      }
    } else {
      sessionChunks.add(filteredSessions);
    }

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Unified Report Content & Filter Bar (Replaces separate top tabs)
            () {
              final templates = _getEffectiveDailySessionTemplates();
              int maxSlots = _dailySessionsCount > templates.length ? _dailySessionsCount : templates.length;
              for (final s in allInRangeSessions) {
                final slot = (s['slot_index'] as num?)?.toInt() ?? 1;
                if (slot > maxSlots) maxSlots = slot;
              }
              for (final s in _sessions) {
                final slot = (s['slot_index'] as num?)?.toInt() ?? 1;
                if (slot > maxSlots) maxSlots = slot;
              }

              final bool isAllSlotsActive = _downloadIncludeAttendance && _downloadSelectedSlots.isEmpty;

              return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.blueGrey.shade100),
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.tune_rounded, size: 16, color: Color(0xFF1E40AF)),
                            SizedBox(width: 6),
                            Text(
                              'Report Content & Filter:',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                            ),
                          ],
                        ),
                        FilterChip(
                          avatar: const Icon(Icons.apps_rounded, size: 14),
                          label: Text(
                            _downloadSelectedSlots.isEmpty ? 'All Sessions ($maxSlots Slots)' : 'All Sessions',
                            style: const TextStyle(fontSize: 11),
                          ),
                          selected: isAllSlotsActive,
                          selectedColor: const Color(0xFF1E40AF),
                          backgroundColor: Colors.white,
                          side: BorderSide(
                            color: isAllSlotsActive ? const Color(0xFF1E40AF) : Colors.grey.shade300,
                          ),
                          labelStyle: TextStyle(
                            color: isAllSlotsActive ? Colors.white : const Color(0xFF1E40AF),
                            fontWeight: isAllSlotsActive ? FontWeight.bold : FontWeight.normal,
                          ),
                          onSelected: (val) {
                            updateState(() {
                              if (val) {
                                _downloadIncludeAttendance = true;
                                _downloadSelectedSlots.clear();
                              } else {
                                if (_downloadIncludeFees || _downloadIncludeAssessments) {
                                  _downloadIncludeAttendance = false;
                                  _downloadSelectedSlots.clear();
                                }
                              }
                            });
                          },
                        ),
                        ...List.generate(maxSlots, (i) {
                          final slotNum = i + 1;
                          final tmpl = i < templates.length ? templates[i] : null;
                          String rawName = (tmpl?['name'] ?? '').toString().trim();
                          if (rawName.isEmpty) {
                            for (final s in allInRangeSessions) {
                              if (((s['slot_index'] as num?)?.toInt() ?? 1) == slotNum) {
                                final sName = (s['slot_name'] ?? s['title'] ?? '').toString().trim();
                                if (sName.isNotEmpty) {
                                  rawName = sName;
                                  break;
                                }
                              }
                            }
                          }
                          final cleanName = rawName
                              .replaceAll(RegExp(r'#?\(auto\)|#?\{auto\}', caseSensitive: false), '')
                              .replaceAll(RegExp(r'#?\(subject_auto\)|#?\{subject_auto\}', caseSensitive: false), '')
                              .replaceAll(RegExp(r'#?\(subject_count\)|#?\{subject_count\}', caseSensitive: false), '')
                              .replaceAll(RegExp(r'#?\(sub_auto\)|#?\{sub_auto\}', caseSensitive: false), '')
                              .replaceAll(RegExp(r'\(day[^)]*\)|\{day[^}]*\}', caseSensitive: false), '')
                              .replaceAll(RegExp(r'\(slot[^)]*\)|\{slot[^}]*\}', caseSensitive: false), '')
                              .replaceAll('#', '')
                              .trim();
                          final chipLabel = cleanName.isNotEmpty ? 'Slot $slotNum: $cleanName' : 'Slot #$slotNum';
                          final isSel = _downloadIncludeAttendance && _downloadSelectedSlots.contains(slotNum);

                          return FilterChip(
                            label: Text(chipLabel, style: const TextStyle(fontSize: 11)),
                            selected: isSel,
                            selectedColor: const Color(0xFF1E40AF),
                            backgroundColor: Colors.white,
                            side: BorderSide(color: isSel ? const Color(0xFF1E40AF) : Colors.grey.shade300),
                            labelStyle: TextStyle(
                              color: isSel ? Colors.white : const Color(0xFF1E40AF),
                              fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                            ),
                            onSelected: (val) {
                              updateState(() {
                                if (val) {
                                  _downloadIncludeAttendance = true;
                                  _downloadSelectedSlots.add(slotNum);
                                } else {
                                  _downloadSelectedSlots.remove(slotNum);
                                  if (_downloadSelectedSlots.isEmpty) {
                                    if (_downloadIncludeFees || _downloadIncludeAssessments) {
                                      _downloadIncludeAttendance = false;
                                    } else {
                                      _downloadIncludeAttendance = true;
                                    }
                                  }
                                }
                              });
                            },
                          );
                        }),
                        Container(
                          height: 22,
                          width: 1.5,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          color: Colors.blueGrey.shade200,
                        ),
                        FilterChip(
                          avatar: Icon(
                            Icons.payments_rounded,
                            size: 14,
                            color: _downloadIncludeFees ? Colors.white : const Color(0xFF0F766E),
                          ),
                          label: const Text('Payment & Fee Sheet', style: TextStyle(fontSize: 11)),
                          selected: _downloadIncludeFees,
                          selectedColor: const Color(0xFF0F766E),
                          backgroundColor: Colors.white,
                          side: BorderSide(
                            color: _downloadIncludeFees ? const Color(0xFF0F766E) : Colors.teal.shade200,
                            width: _downloadIncludeFees ? 1.5 : 1.0,
                          ),
                          labelStyle: TextStyle(
                            color: _downloadIncludeFees ? Colors.white : const Color(0xFF0F766E),
                            fontWeight: _downloadIncludeFees ? FontWeight.bold : FontWeight.w600,
                          ),
                          tooltip: 'Include month-wise fee payment matrix. Can be viewed standalone or combined with slots.',
                          onSelected: (val) {
                            updateState(() {
                              if (val) {
                                _downloadIncludeFees = true;
                              } else {
                                if (_downloadIncludeAttendance || _downloadIncludeAssessments) {
                                  _downloadIncludeFees = false;
                                } else {
                                  _downloadIncludeAttendance = true;
                                  _downloadSelectedSlots.clear();
                                  _downloadIncludeFees = false;
                                }
                              }
                            });
                          },
                        ),
                        Container(
                          height: 22,
                          width: 1.5,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          color: Colors.blueGrey.shade200,
                        ),
                        FilterChip(
                          avatar: Icon(
                            Icons.assessment_rounded,
                            size: 14,
                            color: _downloadIncludeAssessments ? Colors.white : const Color(0xFF7C3AED),
                          ),
                          label: Text(
                            finalisedAssessments.isEmpty
                                ? 'Assessments (0)'
                                : (_downloadSelectedAssessmentIds.isEmpty
                                    ? 'Assessments (${finalisedAssessments.length})'
                                    : 'Assessments (${_downloadSelectedAssessmentIds.length}/${finalisedAssessments.length})'),
                            style: const TextStyle(fontSize: 11),
                          ),
                          selected: _downloadIncludeAssessments,
                          selectedColor: const Color(0xFF7C3AED),
                          backgroundColor: Colors.white,
                          side: BorderSide(
                            color: _downloadIncludeAssessments ? const Color(0xFF7C3AED) : Colors.purple.shade200,
                            width: _downloadIncludeAssessments ? 1.5 : 1.0,
                          ),
                          labelStyle: TextStyle(
                            color: _downloadIncludeAssessments ? Colors.white : const Color(0xFF7C3AED),
                            fontWeight: _downloadIncludeAssessments ? FontWeight.bold : FontWeight.w600,
                          ),
                          tooltip: 'Include conducted & finalised assessment scores in report.',
                          onSelected: (val) {
                            if (finalisedAssessments.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: const Text('No finalised assessments found yet. Create & finalise tests in "Assessments & Tests" to include scores in this report.'),
                                  backgroundColor: const Color(0xFF7C3AED),
                                  duration: const Duration(seconds: 4),
                                  action: SnackBarAction(
                                    label: 'Go to Assessments',
                                    textColor: Colors.white,
                                    onPressed: () async {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) => BatchAssessmentScreen(
                                            organization: widget.organization,
                                            batch: widget.batch,
                                            initialStudents: _students,
                                            dailySessionTemplates: _getEffectiveDailySessionTemplates(),
                                          ),
                                        ),
                                      );
                                      _fetchBatchData();
                                    },
                                  ),
                                ),
                              );
                              return;
                            }
                            updateState(() {
                              if (val) {
                                _downloadIncludeAssessments = true;
                              } else {
                                if (_downloadIncludeAttendance || _downloadIncludeFees) {
                                  _downloadIncludeAssessments = false;
                                } else {
                                  _downloadIncludeAttendance = true;
                                  _downloadSelectedSlots.clear();
                                  _downloadIncludeAssessments = false;
                                }
                              }
                            });
                          },
                        ),
                        if (_downloadIncludeAssessments && finalisedAssessments.length > 1) ...[
                          ...finalisedAssessments.map((a) {
                            final aId = a['id']?.toString() ?? '';
                            final aTitle = a['title']?.toString() ?? 'Test';
                            final isSel = _downloadSelectedAssessmentIds.isEmpty || _downloadSelectedAssessmentIds.contains(aId);
                            return FilterChip(
                              label: Text(aTitle, style: const TextStyle(fontSize: 10)),
                              selected: isSel,
                              selectedColor: const Color(0xFF7C3AED),
                              backgroundColor: Colors.white,
                              side: BorderSide(color: isSel ? const Color(0xFF7C3AED) : Colors.grey.shade300),
                              labelStyle: TextStyle(
                                color: isSel ? Colors.white : const Color(0xFF7C3AED),
                                fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                              ),
                              onSelected: (val) {
                                updateState(() {
                                  if (val) {
                                    _downloadSelectedAssessmentIds.add(aId);
                                  } else {
                                    if (_downloadSelectedAssessmentIds.isEmpty) {
                                      _downloadSelectedAssessmentIds.addAll(finalisedAssessments.map((e) => e['id']?.toString() ?? ''));
                                    }
                                    _downloadSelectedAssessmentIds.remove(aId);
                                    if (_downloadSelectedAssessmentIds.isEmpty) {
                                      if (_downloadIncludeAttendance || _downloadIncludeFees) {
                                        _downloadIncludeAssessments = false;
                                      } else {
                                        _downloadIncludeAttendance = true;
                                        _downloadIncludeAssessments = false;
                                      }
                                    }
                                  }
                                });
                              },
                            );
                          }),
                        ],
                        if (_downloadIncludeAttendance) ...[
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.blueGrey.shade200),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                InkWell(
                                  onTap: () {
                                    if (_downloadSessionSortMode != 'date') {
                                      updateState(() => _downloadSessionSortMode = 'date');
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: _downloadSessionSortMode == 'date'
                                          ? const Color(0xFF1E40AF)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.calendar_month_rounded,
                                          size: 14,
                                          color: _downloadSessionSortMode == 'date'
                                              ? Colors.white
                                              : Colors.blueGrey.shade700,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          'By Date (S1, S2 → S1, S2)',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: _downloadSessionSortMode == 'date'
                                                ? Colors.white
                                                : Colors.blueGrey.shade800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                InkWell(
                                  onTap: () {
                                    if (_downloadSessionSortMode != 'slot') {
                                      updateState(() => _downloadSessionSortMode = 'slot');
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: _downloadSessionSortMode == 'slot'
                                          ? const Color(0xFF0F766E)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.view_agenda_rounded,
                                          size: 14,
                                          color: _downloadSessionSortMode == 'slot'
                                              ? Colors.white
                                              : Colors.blueGrey.shade700,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          'Group by Session (S1, S1 → S2, S2)',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: _downloadSessionSortMode == 'slot'
                                                ? Colors.white
                                                : Colors.blueGrey.shade800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }(),
            const SizedBox(height: 18),

            // 2. Title & Action Row (Fully Responsive)
            LayoutBuilder(
              builder: (context, headerConstraints) {
                final isCompact = headerConstraints.maxWidth < 1180;

                String computedTitle;
                IconData computedIcon;
                String computedSubtitle;

                final bool hasAtt = _downloadIncludeAttendance;
                final bool hasFee = _downloadIncludeFees;
                final bool hasAss = _downloadIncludeAssessments && displayAssessments.isNotEmpty;

                if (hasAtt && hasFee && hasAss) {
                  computedTitle = 'Master Attendance, Fee & Assessment Combined Report';
                  computedIcon = Icons.table_chart_rounded;
                  computedSubtitle = 'Complete master export combining attendance analytics, fee payments, and exam marks.';
                } else if (hasAtt && hasAss) {
                  computedTitle = 'Attendance & Assessment Performance Report';
                  computedIcon = Icons.fact_check_rounded;
                  computedSubtitle = 'Combined view of date-wise attendance records alongside student exam marks.';
                } else if (hasFee && hasAss) {
                  computedTitle = 'Fee & Assessment Status Report';
                  computedIcon = Icons.pie_chart_rounded;
                  computedSubtitle = 'Student fee payment subscription matrices paired with assessment marks.';
                } else if (hasAss) {
                  computedTitle = 'Conducted Assessments & Marksheet Report';
                  computedIcon = Icons.assignment_turned_in_rounded;
                  computedSubtitle = 'Academic test scores, pass/fail status, and student rankings across finalised exams.';
                } else if (currentMode == 'payments') {
                  computedTitle = 'Month-Wise Fee & Payment Status Report';
                  computedIcon = Icons.payments_rounded;
                  computedSubtitle = 'Track month-by-month subscription status (PAID, PARTIAL, UNPAID, NILL) across multi-month student fee plans.';
                } else {
                  computedTitle = 'Download & Export Attendance Report';
                  computedIcon = Icons.checklist_rounded;
                  computedSubtitle = 'Date-wise attendance matrix with student joining date handling (dates before joining are marked NILL, not absent).';
                }

                final titleColumn = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            computedIcon,
                            color: const Color(0xFF1E40AF),
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            computedTitle,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            softWrap: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      computedSubtitle,
                      style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade700),
                    ),
                  ],
                );

                if (isCompact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      titleColumn,
                      const SizedBox(height: 14),
                      _buildExportActionButtons(
                        sessions: filteredSessions,
                        months: filteredMonths,
                        students: displayStudents,
                        startRange: startRange,
                        endRange: endRange,
                        customAttrs: customAttrs,
                        assessments: displayAssessments,
                        isCompact: true,
                      ),
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: titleColumn),
                    const SizedBox(width: 16),
                    Flexible(
                      child: _buildExportActionButtons(
                        sessions: filteredSessions,
                        months: filteredMonths,
                        students: displayStudents,
                        startRange: startRange,
                        endRange: endRange,
                        customAttrs: customAttrs,
                        assessments: displayAssessments,
                        isCompact: false,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),

            // 3. Date / Month Range Filter & Quick Presets
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.blueGrey.shade100),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 3. Travel-Style Date Range & Excluded Sessions Card
                  InkWell(
                    onTap: () => _showFlightStyleDateRangeAndSessionPicker(context, updateState),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFF93C5FD),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF1E40AF).withValues(alpha: 0.05),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: LayoutBuilder(
                        builder: (context, boxConstraints) {
                          final isNarrow = boxConstraints.maxWidth < 640;

                          final startBox = Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.calendar_today_rounded, size: 18, color: Color(0xFF1E40AF)),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    currentMode == 'payments' ? 'START MONTH' : 'START DATE',
                                    style: const TextStyle(fontSize: 10, color: Colors.blueGrey, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                                  ),
                                  Text(
                                    currentMode == 'payments'
                                        ? '${kMonths[startRange.month - 1]} ${startRange.year}'
                                        : _formatDateWithDay(startRange),
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                  ),
                                ],
                              ),
                            ],
                          );

                          final endBox = Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.event_available_rounded, size: 18, color: Color(0xFF1E40AF)),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    currentMode == 'payments' ? 'END MONTH' : 'END DATE',
                                    style: const TextStyle(fontSize: 10, color: Colors.blueGrey, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                                  ),
                                  Text(
                                    currentMode == 'payments'
                                        ? '${kMonths[endRange.month - 1]} ${endRange.year}'
                                        : _formatDateWithDay(endRange),
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                  ),
                                ],
                              ),
                            ],
                          );

                          final statusBadge = Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFFBFDBFE),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.calendar_month_rounded,
                                  size: 15,
                                  color: Color(0xFF1E40AF),
                                ),
                                const SizedBox(width: 6),
                                () {
                                  final parts = <String>[];
                                  if (_downloadIncludeAttendance) parts.add('${filteredSessions.length} Sessions');
                                  if (_downloadIncludeFees) parts.add('${filteredMonths.length} Months');
                                  if (_downloadIncludeAssessments && displayAssessments.isNotEmpty) {
                                    parts.add('${displayAssessments.length} Tests');
                                  }
                                  return Text(
                                    parts.isEmpty ? 'Report Ready' : '${parts.join(" • ")} Included',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1E40AF),
                                    ),
                                  );
                                }(),
                              ],
                            ),
                          );

                          if (isNarrow) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(child: startBox),
                                    const Padding(
                                      padding: EdgeInsets.symmetric(horizontal: 6),
                                      child: Icon(Icons.arrow_forward_rounded, size: 16, color: Colors.blueGrey),
                                    ),
                                    Expanded(child: endBox),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Align(alignment: Alignment.centerRight, child: statusBadge),
                              ],
                            );
                          }

                          return Row(
                            children: [
                              startBox,
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 14),
                                child: Icon(Icons.arrow_forward_rounded, size: 18, color: Colors.blueGrey),
                              ),
                              endBox,
                              const Spacer(),
                              statusBadge,
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  const SizedBox(height: 10),

                  // Included Columns Indicator Bar
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Included Columns:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
                      ..._buildActiveColumnPills(customAttrs),
                      ActionChip(
                        avatar: const Icon(Icons.add_rounded, size: 14, color: Color(0xFF1E40AF)),
                        label: const Text('Add / Remove Columns', style: TextStyle(fontSize: 11, color: Color(0xFF1E40AF), fontWeight: FontWeight.bold)),
                        backgroundColor: Colors.blue.shade50,
                        side: const BorderSide(color: Color(0xFFBFDBFE)),
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                        onPressed: () => _showDownloadColumnsDialog(customAttrs, filteredSessions.length),
                      ),
                      if (currentMode == 'attendance' || currentMode == 'combined') ...[
                        const SizedBox(width: 4),
                        ActionChip(
                          avatar: const Icon(Icons.splitscreen_rounded, size: 14, color: Color(0xFF1E40AF)),
                          label: Text(
                            _downloadSessionColumnsLimit > 0
                                ? 'Table Split: $_downloadSessionColumnsLimit cols/table'
                                    '${sessionChunks.length > 1 ? " (${sessionChunks.length} Tables)" : ""}'
                                : 'Table Split: All in 1 Table (No Split)',
                            style: const TextStyle(fontSize: 11, color: Color(0xFF1E40AF), fontWeight: FontWeight.bold),
                          ),
                          backgroundColor: const Color(0xFFEFF6FF),
                          side: const BorderSide(color: Color(0xFF93C5FD)),
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                          onPressed: () => _showSessionColumnsLimitDialog(filteredSessions.length),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // 5. Legend & Search Bar (Responsive Layout)
            LayoutBuilder(
              builder: (context, legendConstraints) {
                final isNarrow = legendConstraints.maxWidth < 1250;
                final legendWidget = Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('Legend:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
                    if (currentMode == 'payments' || currentMode == 'combined') ...[
                      _buildLegendPill('PAID', 'Plan Covers Month', Colors.green.shade50, Colors.green.shade300, Colors.green.shade800),
                      _buildLegendPill('PARTIAL', 'Balance Due', Colors.amber.shade50, Colors.amber.shade400, Colors.amber.shade900),
                      _buildLegendPill('PENDING', 'Payment Due', Colors.orange.shade50, Colors.orange.shade300, Colors.orange.shade900),
                      _buildLegendPill('UNPAID', 'No Plan / Expired', Colors.red.shade50, Colors.red.shade300, Colors.red.shade800),
                    ],
                    if (currentMode == 'attendance' || currentMode == 'combined') ...[
                      _buildLegendPill('P', 'Present', Colors.green.shade50, Colors.green.shade300, Colors.green.shade800),
                      _buildLegendPill('A', 'Absent', Colors.red.shade50, Colors.red.shade300, Colors.red.shade800),
                    ],
                    _buildLegendPill('Nill', 'Not Enrolled (Joined After)', Colors.grey.shade100, Colors.grey.shade300, Colors.grey.shade700),
                  ],
                );

                final searchBox = SizedBox(
                  width: isNarrow ? double.infinity : 240,
                  height: 36,
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Search student...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 16),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    onChanged: (val) => updateState(() => _downloadSearchQuery = val),
                  ),
                );

                if (isNarrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      searchBox,
                      const SizedBox(height: 12),
                      legendWidget,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: legendWidget),
                    const SizedBox(width: 16),
                    searchBox,
                  ],
                );
              },
            ),
            const SizedBox(height: 12),

            // 6. Dynamic Matrix Table
            if (displayStudents.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(40),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: const Center(
                  child: Text('No students match the search filter.'),
                ),
              )
            else
              Builder(
                builder: (context) {
                  // Pre-indexes for instant O(1) table row construction
                  final attendanceLookup = <String, Map<String, dynamic>>{};
                  for (final r in _allBatchAttendance) {
                    final sId = r['student_id']?.toString();
                    if (sId == null) continue;
                    final sessId = r['session_id'];
                    if (sessId != null) attendanceLookup['$sId|$sessId'] = r;
                    final sDate = r['session_date']?.toString();
                    if (sDate != null) attendanceLookup['$sId|$sDate'] = r;
                  }

                  final feesByStudent = <String, List<Map<String, dynamic>>>{};
                  for (final f in _feeRecords) {
                    final sId = f['student_id']?.toString();
                    if (sId != null) {
                      (feesByStudent[sId] ??= []).add(f);
                    }
                  }
                  for (final list in feesByStudent.values) {
                    list.sort((a, b) {
                      final aEnd = a['end_date']?.toString() ?? '';
                      final bEnd = b['end_date']?.toString() ?? '';
                      return bEnd.compareTo(aEnd);
                    });
                  }

                  final levelNames = <dynamic, String>{
                    for (final l in _levels) l['id']: (l['name'] ?? '-').toString(),
                  };

                  final joiningDates = <String, DateTime>{};
                  for (final st in displayStudents) {
                    final sId = st['id'].toString();
                    joiningDates[sId] = _getStudentJoiningDate(st);
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (int chunkIdx = 0; chunkIdx < sessionChunks.length; chunkIdx++) ...[
                        _buildChunkedTable(
                          chunkIndex: chunkIdx,
                          totalChunks: sessionChunks.length,
                          chunkSessions: sessionChunks[chunkIdx],
                          allSessions: filteredSessions,
                          displayStudents: displayStudents,
                          filteredMonths: filteredMonths,
                          customAttrs: customAttrs,
                          currentMode: currentMode,
                          attendanceLookup: attendanceLookup,
                          feesByStudent: feesByStudent,
                          levelNames: levelNames,
                          joiningDates: joiningDates,
                          assessments: displayAssessments,
                        ),
                        if (chunkIdx < sessionChunks.length - 1) const SizedBox(height: 24),
                      ],
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // HELPER: BUILD EXPORT ACTION BUTTONS (TOP & BOTTOM)
  // ==========================================
  Widget _buildExportActionButtons({
    required List<Map<String, dynamic>> sessions,
    required List<DateTime> months,
    required DateTime startRange,
    required DateTime endRange,
    required List<Map<String, dynamic>> customAttrs,
    List<Map<String, dynamic>>? students,
    List<Map<String, dynamic>>? assessments,
    bool isCompact = false,
  }) {
    final exportStudents = students ?? _students;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: isCompact ? WrapAlignment.start : WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            side: const BorderSide(color: Color(0xFF1E40AF)),
            foregroundColor: const Color(0xFF1E40AF),
          ),
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: const Text('Copy CSV'),
          onPressed: () => _exportReportCsv(
            sessions: sessions,
            months: months,
            students: exportStudents,
            startRange: startRange,
            endRange: endRange,
            customAttrs: customAttrs,
            assessments: assessments,
            copyOnly: true,
          ),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF15803D),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          icon: const Icon(Icons.table_chart_rounded, size: 18),
          label: const Text('Download Excel (.xlsx)', style: TextStyle(fontWeight: FontWeight.bold)),
          onPressed: () => _exportReportExcel(
            sessions: sessions,
            months: months,
            students: exportStudents,
            startRange: startRange,
            endRange: endRange,
            customAttrs: customAttrs,
            assessments: assessments,
          ),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFDC2626),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
          label: const Text('Download PDF', style: TextStyle(fontWeight: FontWeight.bold)),
          onPressed: () => _exportReportPdf(
            sessions: sessions,
            months: months,
            students: exportStudents,
            startRange: startRange,
            endRange: endRange,
            customAttrs: customAttrs,
            assessments: assessments,
          ),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF1E40AF),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          icon: const Icon(Icons.download_rounded, size: 18),
          label: const Text('Download CSV', style: TextStyle(fontWeight: FontWeight.bold)),
          onPressed: () => _exportReportCsv(
            sessions: sessions,
            months: months,
            students: exportStudents,
            startRange: startRange,
            endRange: endRange,
            customAttrs: customAttrs,
            assessments: assessments,
            copyOnly: false,
          ),
        ),
      ],
    );
  }

  // ==========================================
  // HELPER: RENDER CHUNKED ATTENDANCE TABLE
  // ==========================================
  Widget _buildChunkedTable({
    required int chunkIndex,
    required int totalChunks,
    required List<Map<String, dynamic>> chunkSessions,
    required List<Map<String, dynamic>> allSessions,
    required List<Map<String, dynamic>> displayStudents,
    required List<DateTime> filteredMonths,
    required List<Map<String, dynamic>> customAttrs,
    required String currentMode,
    required Map<String, Map<String, dynamic>> attendanceLookup,
    required Map<String, List<Map<String, dynamic>>> feesByStudent,
    required Map<dynamic, String> levelNames,
    required Map<String, DateTime> joiningDates,
    List<Map<String, dynamic>> assessments = const [],
  }) {
    final startNum = totalChunks > 1 ? (chunkIndex * _downloadSessionColumnsLimit + 1) : 1;
    final endNum = totalChunks > 1 ? (chunkIndex * _downloadSessionColumnsLimit + chunkSessions.length) : chunkSessions.length;

    String dateSpanText = '';
    if (chunkSessions.isNotEmpty) {
      if (_downloadSessionSortMode == 'slot') {
        final fSlot = _getSessionDisplayLabel(chunkSessions.first);
        final lSlot = _getSessionDisplayLabel(chunkSessions.last);
        dateSpanText = fSlot == lSlot ? fSlot : '$fSlot ➔ $lSlot';
      } else {
        final fStr = chunkSessions.first['session_date']?.toString();
        final lStr = chunkSessions.last['session_date']?.toString();
        final fDate = fStr != null ? DateTime.tryParse(fStr) : null;
        final lDate = lStr != null ? DateTime.tryParse(lStr) : null;
        final fLabel = fDate != null ? '${fDate.day} ${kMonthsShort[fDate.month - 1]} ${fDate.year}' : (fStr ?? '');
        final lLabel = lDate != null ? '${lDate.day} ${kMonthsShort[lDate.month - 1]} ${lDate.year}' : (lStr ?? '');
        dateSpanText = fLabel == lLabel ? fLabel : '$fLabel ➔ $lLabel';
      }
    }

    final chunkScrollController = _downloadChunkHorizontalControllers.putIfAbsent(
      chunkIndex,
      () => ScrollController(),
    );

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(10),
        color: Colors.white,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (totalChunks > 1)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E40AF),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Table ${chunkIndex + 1} of $totalChunks',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        chunkSessions.isNotEmpty
                            ? 'Sessions $startNum to $endNum ($dateSpanText)'
                            : 'Table Part ${chunkIndex + 1}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E293B)),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.date_range_rounded, size: 13, color: Color(0xFF1E40AF)),
                        const SizedBox(width: 4),
                        Text(
                          '${chunkSessions.length} ${_downloadSessionSortMode == "slot" ? "Session" : "Date"} Columns',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blue.shade900),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: Scrollbar(
                controller: chunkScrollController,
                thumbVisibility: true,
                trackVisibility: true,
                child: SingleChildScrollView(
                  controller: chunkScrollController,
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 800),
                    child: DataTable(
                      key: ValueKey('attendance_table_${_downloadSessionSortMode}_${chunkIndex}_${chunkSessions.map((s) => s["id"]).join("-")}'),
                      headingRowColor: WidgetStateProperty.all(const Color(0xFFF1F5F9)),
                      dataRowMinHeight: 48,
                      dataRowMaxHeight: 58,
                      columnSpacing: 18,
                      columns: _buildDataTableColumns(chunkSessions, filteredMonths, customAttrs, currentMode, assessments),
                      rows: displayStudents.map((st) {
                        return _buildDataTableRow(
                          st,
                          chunkSessions,
                          filteredMonths,
                          customAttrs,
                          currentMode,
                          attendanceLookup: attendanceLookup,
                          feesByStudent: feesByStudent,
                          levelNames: levelNames,
                          joiningDates: joiningDates,
                          allSessionsForSummary: allSessions,
                          assessments: assessments,
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ==========================================
  // HELPER: QUICK SESSION COLUMN LIMIT DIALOG
  // ==========================================
  void _showSessionColumnsLimitDialog(int totalSessionsCount) {
    int tempLimit = _downloadSessionColumnsLimit;
    final textController = TextEditingController(text: tempLimit > 0 ? tempLimit.toString() : '');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final int tableCount = (tempLimit > 0 && totalSessionsCount > 0)
              ? (totalSessionsCount / tempLimit).ceil()
              : 1;

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(8)),
                  child: const Icon(Icons.splitscreen_rounded, color: Color(0xFF1E40AF), size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('Split Attendance Table Columns', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            content: SizedBox(
              width: 480,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Configure how many session date columns appear per table. When reporting over large periods (e.g. 3 months or a full year), this divides attendance into clean, manageable tables.',
                    style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade700),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFF1E40AF)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            totalSessionsCount > 0
                                ? 'Current filter has $totalSessionsCount sessions.'
                                    '\nWith ${tempLimit > 0 ? "$tempLimit cols/table" : "all columns"}:'
                                    ' Will generate $tableCount ${tableCount == 1 ? "table" : "tables"}.'
                                : 'No sessions currently in the selected date range.',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF1E40AF)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('Quick Presets:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildLimitPresetChoiceChip('15 cols', 15, tempLimit, (v) {
                        setDlgState(() {
                          tempLimit = v;
                          textController.text = v.toString();
                        });
                      }),
                      _buildLimitPresetChoiceChip('20 cols', 20, tempLimit, (v) {
                        setDlgState(() {
                          tempLimit = v;
                          textController.text = v.toString();
                        });
                      }),
                      _buildLimitPresetChoiceChip('25 cols', 25, tempLimit, (v) {
                        setDlgState(() {
                          tempLimit = v;
                          textController.text = v.toString();
                        });
                      }),
                      _buildLimitPresetChoiceChip('30 cols (Default)', 30, tempLimit, (v) {
                        setDlgState(() {
                          tempLimit = v;
                          textController.text = v.toString();
                        });
                      }),
                      _buildLimitPresetChoiceChip('45 cols', 45, tempLimit, (v) {
                        setDlgState(() {
                          tempLimit = v;
                          textController.text = v.toString();
                        });
                      }),
                      _buildLimitPresetChoiceChip('60 cols', 60, tempLimit, (v) {
                        setDlgState(() {
                          tempLimit = v;
                          textController.text = v.toString();
                        });
                      }),
                      _buildLimitPresetChoiceChip('All (1 Table)', 0, tempLimit, (v) {
                        setDlgState(() {
                          tempLimit = v;
                          textController.text = '0';
                        });
                      }),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Text('Custom columns per table:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 80,
                        height: 36,
                        child: TextField(
                          controller: textController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            hintText: '30',
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          onChanged: (val) {
                            final parsed = int.tryParse(val.trim());
                            if (parsed != null && parsed >= 0) {
                              setDlgState(() => tempLimit = parsed);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E40AF), foregroundColor: Colors.white),
                onPressed: () {
                  Navigator.pop(ctx);
                  updateState(() {
                    _downloadSessionColumnsLimit = tempLimit;
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(tempLimit > 0
                          ? 'Attendance table split set to $tempLimit columns per table.'
                          : 'Attendance table set to show all sessions in 1 table.'),
                    ),
                  );
                },
                child: const Text('Apply Split'),
              ),
            ],
          );
        },
      ),
    );
  }

  // ==========================================
  // HELPER: LIMIT PRESET CHOICE CHIP
  // ==========================================
  Widget _buildLimitPresetChoiceChip(
    String label,
    int value,
    int currentValue,
    ValueChanged<int> onSelected,
  ) {
    final isSelected = currentValue == value;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          color: isSelected ? Colors.white : const Color(0xFF1E40AF),
        ),
      ),
      selected: isSelected,
      selectedColor: const Color(0xFF1E40AF),
      backgroundColor: Colors.white,
      side: BorderSide(color: isSelected ? const Color(0xFF1E40AF) : const Color(0xFFBFDBFE)),
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
      onSelected: (_) => onSelected(value),
    );
  }



  // ==========================================
  // HELPER: GET MONTHS IN RANGE
  // ==========================================
  List<DateTime> _getMonthsInRange(DateTime start, DateTime end) {
    final list = <DateTime>[];
    var curr = DateTime(start.year, start.month, 1);
    final last = DateTime(end.year, end.month, 1);
    while (!curr.isAfter(last)) {
      list.add(curr);
      curr = DateTime(curr.year, curr.month + 1, 1);
    }
    return list;
  }

  // ==========================================
  // HELPER: CALCULATE MONTH-WISE FEE STATUS FOR STUDENT
  // ==========================================
  Map<String, dynamic> _getStudentMonthlyFeeStatus({
    required Map<String, dynamic> student,
    required DateTime monthDate,
    DateTime? precomputedJoiningDate,
    List<Map<String, dynamic>>? precomputedStudentFees,
  }) {
    final jDate = precomputedJoiningDate ?? _getStudentJoiningDate(student);
    final monthStart = DateTime(monthDate.year, monthDate.month, 1);
    final monthEnd = DateTime(monthDate.year, monthDate.month + 1, 0);

    // 1. Did student join after this month? -> NILL
    if (jDate.isAfter(monthEnd)) {
      return {
        'code': 'NILL',
        'label': 'Nill',
        'status': 'nill',
        'description': 'Student joined after this month on ${_formatDate(jDate)}',
        'plan_name': '-',
        'balance_due': 0.0,
      };
    }

    // 2. Check if student has an active fee plan covering this month
    final sId = student['id'].toString();
    final studentFees = precomputedStudentFees ?? _feeRecords.where((f) => f['student_id']?.toString() == sId).toList();

    Map<String, dynamic>? activeCoveringRecord;
    for (final rec in studentFees) {
      final startStr = rec['start_date']?.toString();
      final endStr = rec['end_date']?.toString();
      if (startStr != null && endStr != null) {
        final pStart = DateTime.tryParse(startStr);
        final pEnd = DateTime.tryParse(endStr);
        if (pStart != null && pEnd != null) {
          final planStartDay = DateTime(pStart.year, pStart.month, pStart.day);
          final planEndDay = DateTime(pEnd.year, pEnd.month, pEnd.day);

          // Covers if plan starts on or before monthEnd, and ends on or after monthStart
          if (!planStartDay.isAfter(monthEnd) && !planEndDay.isBefore(monthStart)) {
            activeCoveringRecord = rec;
            break;
          }
        }
      }
    }

    if (activeCoveringRecord == null) {
      return {
        'code': 'UNPAID',
        'label': 'UNPAID',
        'status': 'unpaid',
        'description': 'No fee plan covering this month (Expired or Unpaid)',
        'plan_name': 'No Plan',
        'balance_due': 0.0,
      };
    }

    final status = (activeCoveringRecord['status'] ?? 'unpaid').toString().toLowerCase();
    final total = (activeCoveringRecord['total_fee'] ??
            activeCoveringRecord['amount_total'] ??
            activeCoveringRecord['total_amount'] ??
            activeCoveringRecord['amount'] ??
            activeCoveringRecord['fee_amount'] as num?)
        ?.toDouble() ?? 0.0;
    final paid = (activeCoveringRecord['amount_paid'] as num?)?.toDouble() ?? 0.0;
    var balance = (activeCoveringRecord['balance_due'] as num?)?.toDouble();
    if (balance == null || (balance <= 0.0 && status != 'paid')) {
      if (total > paid) {
        balance = total - paid;
      } else if (total > 0) {
        balance = total;
      } else {
        final defaultFee = (_feeConfig['amount'] as num?)?.toDouble() ?? 0.0;
        if (defaultFee > 0) balance = defaultFee;
      }
    }
    balance ??= 0.0;
    final planName = activeCoveringRecord['plan_name'] ?? 'Plan';

    if (status == 'paid' || (status != 'pending' && status != 'partial' && balance <= 0)) {
      return {
        'code': 'PAID',
        'label': 'PAID',
        'status': 'paid',
        'description': '$planName (Fully Paid)',
        'plan_name': planName,
        'balance_due': 0.0,
      };
    } else if (status == 'partial') {
      return {
        'code': 'PARTIAL',
        'label': 'PARTIAL',
        'status': 'partial',
        'description': '$planName (Partial - Due $_batchCurrencySymbol${balance.toInt()})',
        'plan_name': planName,
        'balance_due': balance,
      };
    } else {
      return {
        'code': 'PENDING',
        'label': 'PENDING',
        'status': 'pending',
        'description': '$planName (Payment Due $_batchCurrencySymbol${balance.toInt()})',
        'plan_name': planName,
        'balance_due': balance,
      };
    }
  }

  // ==========================================
  // HELPER: RESOLVE SESSION SLOT INDEX & DISPLAY LABEL
  // ==========================================
  int _resolveSessionSlotIndex(Map<String, dynamic> s) {
    final raw = (s['slot_index'] as num?)?.toInt();
    if (raw != null && raw > 0) return raw;
    final templates = _getEffectiveDailySessionTemplates();
    final sName = (s['slot_name'] ?? s['title'] ?? '').toString().toLowerCase();
    for (int i = 0; i < templates.length; i++) {
      final tmpl = templates[i];
      final tName = (tmpl['name'] ?? '').toString().toLowerCase();
      final cleanT = tName
          .replaceAll(RegExp(r'#?\(auto\)|#?\{auto\}', caseSensitive: false), '')
          .replaceAll(RegExp(r'#?\(subject_auto\)|#?\{subject_auto\}', caseSensitive: false), '')
          .replaceAll(RegExp(r'#?\(subject_count\)|#?\{subject_count\}', caseSensitive: false), '')
          .replaceAll(RegExp(r'#?\(sub_auto\)|#?\{sub_auto\}', caseSensitive: false), '')
          .replaceAll(RegExp(r'\(day[^)]*\)|\{day[^}]*\}', caseSensitive: false), '')
          .replaceAll(RegExp(r'\(slot[^)]*\)|\{slot[^}]*\}', caseSensitive: false), '')
          .replaceAll('#', '')
          .trim();
      if (cleanT.isNotEmpty && sName.contains(cleanT)) {
        return i + 1;
      }
    }
    return 1;
  }

  String _getSessionDisplayLabel(Map<String, dynamic> sess) {
    final slotIdx = _resolveSessionSlotIndex(sess);
    final slotName = (sess['slot_name'] ?? sess['title'] ?? '').toString().trim();
    final cleanName = slotName
        .replaceAll(RegExp(r'#?\(auto\)|#?\{auto\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'#?\(subject_auto\)|#?\{subject_auto\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'#?\(subject_count\)|#?\{subject_count\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'#?\(sub_auto\)|#?\{sub_auto\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'\(day[^)]*\)|\{day[^}]*\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'\(slot[^)]*\)|\{slot[^}]*\}', caseSensitive: false), '')
        .trim();
    if (cleanName.isNotEmpty && !cleanName.toLowerCase().startsWith('session #') && cleanName.toLowerCase() != 'session') {
      return cleanName;
    }
    return 'Slot $slotIdx';
  }

  // ==========================================
  // DYNAMIC DATA TABLE COLUMNS & ROWS
  // ==========================================
  List<DataColumn> _buildDataTableColumns(
    List<Map<String, dynamic>> filteredSessions,
    List<DateTime> filteredMonths,
    List<Map<String, dynamic>> customAttrs,
    String reportMode, [
    List<Map<String, dynamic>> assessments = const [],
  ]) {
    final cols = <DataColumn>[];

    // 1. Student Name (Always present)
    if (_downloadSelectedColumns.contains('name')) {
      cols.add(const DataColumn(label: Text('Student', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))));
    }

    // 2. Profile attributes
    if (_downloadSelectedColumns.contains('roll_number')) {
      cols.add(const DataColumn(label: Text('Roll #', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))));
    }
    if (_downloadSelectedColumns.contains('phone')) {
      cols.add(const DataColumn(label: Text('Phone', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))));
    }
    if (_downloadSelectedColumns.contains('email')) {
      cols.add(const DataColumn(label: Text('Email', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))));
    }
    if (_downloadSelectedColumns.contains('address')) {
      cols.add(const DataColumn(label: Text('Address', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))));
    }
    if (_downloadSelectedColumns.contains('dob')) {
      cols.add(const DataColumn(label: Text('DOB', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))));
    }
    if (_downloadSelectedColumns.contains('rank')) {
      cols.add(const DataColumn(label: Text('Progression', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))));
    }
    if (_downloadSelectedColumns.contains('joining_date')) {
      cols.add(const DataColumn(label: Text('Joining Date', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))));
    }

    // Custom registration fields
    for (final attr in customAttrs) {
      final key = attr['name']?.toString() ?? '';
      if (key.isNotEmpty && _downloadSelectedColumns.contains('custom_$key')) {
        cols.add(DataColumn(label: Text(key, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))));
      }
    }

    // Active Plan Name (for payment / combined mode)
    if (reportMode == 'payments' || reportMode == 'combined') {
      if (_downloadSelectedColumns.contains('plan_name')) {
        cols.add(const DataColumn(label: Text('Active Plan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))));
      }
    }

    // 3. Date-wise Attendance Sessions (Attendance or Combined mode)
    if (reportMode == 'attendance' || reportMode == 'combined') {
      if (_downloadSelectedColumns.contains('sessions')) {
        final isSlotMode = _downloadSessionSortMode == 'slot';

        for (final sess in filteredSessions) {
          final sDateStr = sess['session_date']?.toString();
          final sDate = sDateStr != null ? DateTime.tryParse(sDateStr) : null;
          final dateLabel = sDate != null ? '${sDate.day} ${kMonthsShort[sDate.month - 1]}' : (sDateStr ?? '-');
          final sessLabel = _getSessionDisplayLabel(sess);
          final slotIdx = _resolveSessionSlotIndex(sess);
          final sessTitle = (sess['title'] ?? 'Session').toString();

          final primaryTitle = isSlotMode ? sessLabel : dateLabel;
          final secondaryTitle = isSlotMode ? dateLabel : sessLabel;
          final primaryColor = isSlotMode ? const Color(0xFF0F766E) : const Color(0xFF1E40AF);
          final secondaryColor = isSlotMode ? const Color(0xFF1E40AF) : const Color(0xFF0F766E);

          cols.add(
            DataColumn(
              label: Tooltip(
                message: '$sessTitle\nSlot #$slotIdx\nDate: $sDateStr\nOrder: ${isSlotMode ? "Grouped by Session" : "By Date"}',
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      primaryTitle,
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: primaryColor),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      secondaryTitle,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: secondaryColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          );
        }
      }

      // Summary attendance columns
      if (_downloadSelectedColumns.contains('present')) {
        cols.add(const DataColumn(label: Text('Present', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.green))));
      }
      if (_downloadSelectedColumns.contains('absent')) {
        cols.add(const DataColumn(label: Text('Absent', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.red))));
      }
      if (_downloadSelectedColumns.contains('attendance_pct')) {
        cols.add(const DataColumn(label: Text('Attendance %', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))));
      }
    }

    // 4. Month-wise Payment Matrix Columns (Payments or Combined mode)
    if (reportMode == 'payments' || reportMode == 'combined') {
      for (final m in filteredMonths) {
        final mLabel = '${kMonthsShort[m.month - 1]} ${m.year}';
        cols.add(
          DataColumn(
            label: Text(
              mLabel,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF0F766E)),
            ),
          ),
        );
      }

      if (_downloadSelectedColumns.contains('paid_months')) {
        cols.add(const DataColumn(label: Text('Paid Months', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.green))));
      }
      if (_downloadSelectedColumns.contains('unpaid_months')) {
        cols.add(const DataColumn(label: Text('Unpaid Months', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.red))));
      }
      if (_downloadSelectedColumns.contains('balance_due')) {
        cols.add(DataColumn(label: Text('Balance Due ($_batchCurrencySymbol)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.deepOrange))));
      }
    }

    // 5. Finalised Assessment Columns
    if (_downloadIncludeAssessments && assessments.isNotEmpty) {
      for (final a in assessments) {
        final aTitle = a['title'] ?? 'Assessment';
        final aSub = a['subject'] ?? 'General';
        final aMax = (a['max_marks'] as num?)?.toDouble() ?? 100.0;
        final aPass = (a['passing_marks'] as num?)?.toDouble() ?? 40.0;
        cols.add(
          DataColumn(
            label: Tooltip(
              message: '$aTitle\nSubject: $aSub\nMax Marks: $aMax\nPassing Marks: $aPass',
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    aTitle,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF7C3AED)),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '$aSub (/$aMax)',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.purple.shade700),
                  ),
                ],
              ),
            ),
          ),
        );
      }
    }

    return cols;
  }

  DataRow _buildDataTableRow(
    Map<String, dynamic> st,
    List<Map<String, dynamic>> filteredSessions,
    List<DateTime> filteredMonths,
    List<Map<String, dynamic>> customAttrs,
    String reportMode, {
    Map<String, Map<String, dynamic>>? attendanceLookup,
    Map<String, List<Map<String, dynamic>>>? feesByStudent,
    Map<dynamic, String>? levelNames,
    Map<String, DateTime>? joiningDates,
    List<Map<String, dynamic>>? allSessionsForSummary,
    List<Map<String, dynamic>> assessments = const [],
  }) {
    final sId = st['id'].toString();
    final name = st['full_name'] ?? 'Student';
    final roll = st['roll_number'] ?? '-';
    final phone = st['phone'] ?? '-';
    final email = st['email'] ?? '-';
    final customData = st['custom_data'] is Map ? Map<String, dynamic>.from(st['custom_data']) : <String, dynamic>{};
    final address = (customData['address'] ?? '-').toString();
    final dob = (st['date_of_birth'] ?? customData['dob'] ?? '-').toString();
    final jDate = joiningDates?[sId] ?? _getStudentJoiningDate(st);

    String rankName = '-';
    final lvlId = st['current_level_id'];
    if (lvlId != null) {
      if (levelNames != null) {
        rankName = levelNames[lvlId] ?? '-';
      } else {
        final l = _levels.firstWhere((x) => x['id'] == lvlId, orElse: () => {});
        if (l.isNotEmpty) rankName = l['name'] ?? '-';
      }
    }

    // Active fee record for student
    final studentFees = feesByStudent?[sId] ??
        (_feeRecords.where((f) => f['student_id']?.toString() == sId).toList()
          ..sort((a, b) {
            final aEnd = a['end_date']?.toString() ?? '';
            final bEnd = b['end_date']?.toString() ?? '';
            return bEnd.compareTo(aEnd);
          }));
    final activePlan = studentFees.isNotEmpty ? studentFees.first : null;
    final planName = activePlan?['plan_name'] ?? 'No Active Plan';
    final double totalStudentBalance = studentFees.fold(0.0, (acc, cur) => acc + ((cur['balance_due'] as num?)?.toDouble() ?? 0.0));

    // Attendance computation (overall summary metrics across all filtered sessions)
    int eligibleCount = 0;
    int presentCount = 0;
    final summaryList = allSessionsForSummary ?? filteredSessions;
    for (final sess in summaryList) {
      final sDateStr = sess['session_date']?.toString();
      final sDate = sDateStr != null ? DateTime.tryParse(sDateStr) : null;
      final sDay = sDate != null ? DateTime(sDate.year, sDate.month, sDate.day) : DateTime(2000);
      if (!sDay.isBefore(jDate)) {
        eligibleCount++;
        final rec = attendanceLookup != null
            ? (attendanceLookup['$sId|${sess['id']}'] ?? attendanceLookup['$sId|$sDateStr'] ?? const {})
            : _allBatchAttendance.firstWhere(
                (r) =>
                    r['student_id']?.toString() == sId &&
                    (r['session_id'] == sess['id'] || r['session_date']?.toString() == sDateStr),
                orElse: () => {},
              );
        final isP = rec['status'] == 'present';
        if (isP) presentCount++;
      }
    }

    // Chunk attendance date cells
    final List<DataCell> sessionCells = [];
    for (final sess in filteredSessions) {
      final sDateStr = sess['session_date']?.toString();
      final sDate = sDateStr != null ? DateTime.tryParse(sDateStr) : null;
      final sDay = sDate != null ? DateTime(sDate.year, sDate.month, sDate.day) : DateTime(2000);

      if (sDay.isBefore(jDate)) {
        sessionCells.add(
          DataCell(
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Tooltip(
                message: 'Student joined on ${_formatDate(jDate)}.\nNot enrolled for this class.',
                child: Text('Nill', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey.shade600)),
              ),
            ),
          ),
        );
      } else {
        final rec = attendanceLookup != null
            ? (attendanceLookup['$sId|${sess['id']}'] ?? attendanceLookup['$sId|$sDateStr'] ?? const {})
            : _allBatchAttendance.firstWhere(
                (r) =>
                    r['student_id']?.toString() == sId &&
                    (r['session_id'] == sess['id'] || r['session_date']?.toString() == sDateStr),
                orElse: () => {},
              );
        final isP = rec['status'] == 'present';

        sessionCells.add(
          DataCell(
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isP ? Colors.green.shade50 : Colors.red.shade50,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: isP ? Colors.green.shade300 : Colors.red.shade300),
              ),
              child: Text(
                isP ? 'P' : 'A',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isP ? Colors.green.shade800 : Colors.red.shade800,
                ),
              ),
            ),
          ),
        );
      }
    }

    final absentCount = eligibleCount - presentCount;
    final double pct = eligibleCount > 0 ? ((presentCount / eligibleCount) * 100) : 0.0;

    // Monthly Fee computation
    int studentPaidMonths = 0;
    int studentUnpaidMonths = 0;
    final List<DataCell> monthCells = [];

    for (final m in filteredMonths) {
      final feeStatus = _getStudentMonthlyFeeStatus(
        student: st,
        monthDate: m,
        precomputedJoiningDate: jDate,
        precomputedStudentFees: studentFees,
      );
      final code = feeStatus['code'];
      if (code == 'PAID') studentPaidMonths++;
      if (code == 'UNPAID') studentUnpaidMonths++;

      Color bg = Colors.grey.shade100;
      Color border = Colors.grey.shade300;
      Color text = Colors.grey.shade700;

      if (code == 'PAID') {
        bg = Colors.green.shade50;
        border = Colors.green.shade300;
        text = Colors.green.shade800;
      } else if (code == 'PARTIAL') {
        bg = Colors.amber.shade50;
        border = Colors.amber.shade400;
        text = Colors.amber.shade900;
      } else if (code == 'PENDING') {
        bg = Colors.orange.shade50;
        border = Colors.orange.shade300;
        text = Colors.orange.shade900;
      } else if (code == 'UNPAID') {
        bg = Colors.red.shade50;
        border = Colors.red.shade300;
        text = Colors.red.shade800;
      }

      var due = (feeStatus['balance_due'] as num?)?.toDouble() ?? 0.0;
      if (due <= 0 && (code == 'PENDING' || code == 'PARTIAL')) {
        due = (_feeConfig['amount'] as num?)?.toDouble() ?? 0.0;
      }
      final bool showAmount = (code == 'PENDING' || code == 'PARTIAL') && due > 0;
      final String dueText = due == due.toInt() ? '$_batchCurrencySymbol${due.toInt()}' : '$_batchCurrencySymbol${due.toStringAsFixed(2)}';

      monthCells.add(
        DataCell(
          Tooltip(
            message: '${feeStatus['description']}',
            child: showAmount
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: border),
                        ),
                        child: Text(
                          code,
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: text),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        dueText,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: code == 'PENDING' ? Colors.orange.shade900 : Colors.amber.shade900,
                        ),
                      ),
                    ],
                  )
                : Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: border),
                    ),
                    child: Text(
                      code == 'PARTIAL' ? 'PARTIAL' : (code == 'NILL' ? 'Nill' : code),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: text),
                    ),
                  ),
          ),
        ),
      );
    }

    final cells = <DataCell>[];

    // Profile columns
    if (_downloadSelectedColumns.contains('name')) {
      cells.add(
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: const Color(0xFFEFF6FF),
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : 'S',
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                ),
              ),
              const SizedBox(width: 8),
              Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            ],
          ),
        ),
      );
    }
    if (_downloadSelectedColumns.contains('roll_number')) cells.add(DataCell(Text(roll, style: const TextStyle(fontSize: 12))));
    if (_downloadSelectedColumns.contains('phone')) cells.add(DataCell(Text(phone, style: const TextStyle(fontSize: 12))));
    if (_downloadSelectedColumns.contains('email')) cells.add(DataCell(Text(email, style: const TextStyle(fontSize: 12))));
    if (_downloadSelectedColumns.contains('address')) cells.add(DataCell(Text(address, style: const TextStyle(fontSize: 12))));
    if (_downloadSelectedColumns.contains('dob')) cells.add(DataCell(Text(dob, style: const TextStyle(fontSize: 12))));
    if (_downloadSelectedColumns.contains('rank')) cells.add(DataCell(Text(rankName, style: const TextStyle(fontSize: 12))));
    if (_downloadSelectedColumns.contains('joining_date')) {
      cells.add(
        DataCell(
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Text(
              _formatDate(jDate),
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blue.shade900),
            ),
          ),
        ),
      );
    }

    for (final attr in customAttrs) {
      final key = attr['name']?.toString() ?? '';
      if (key.isNotEmpty && _downloadSelectedColumns.contains('custom_$key')) {
        final val = (customData[key] ?? '-').toString();
        cells.add(DataCell(Text(val, style: const TextStyle(fontSize: 12))));
      }
    }

    // Active Plan Name
    if (reportMode == 'payments' || reportMode == 'combined') {
      if (_downloadSelectedColumns.contains('plan_name')) {
        cells.add(
          DataCell(
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: Colors.purple.shade50, borderRadius: BorderRadius.circular(6)),
              child: Text(planName, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.purple.shade900)),
            ),
          ),
        );
      }
    }

    // Attendance columns
    if (reportMode == 'attendance' || reportMode == 'combined') {
      if (_downloadSelectedColumns.contains('sessions')) cells.addAll(sessionCells);
      if (_downloadSelectedColumns.contains('present')) cells.add(DataCell(Text('$presentCount', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.green))));
      if (_downloadSelectedColumns.contains('absent')) cells.add(DataCell(Text('$absentCount', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.red))));
      if (_downloadSelectedColumns.contains('attendance_pct')) {
        cells.add(
          DataCell(
            eligibleCount > 0
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: pct >= _attendanceHealthThreshold ? Colors.green.shade50 : Colors.red.shade50,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '${pct.toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: pct >= _attendanceHealthThreshold ? Colors.green.shade900 : Colors.red.shade900,
                      ),
                    ),
                  )
                : const Text('N/A (Joined Later)', style: TextStyle(fontSize: 10, color: Colors.grey)),
          ),
        );
      }
    }

    // Monthly Fee Matrix columns
    if (reportMode == 'payments' || reportMode == 'combined') {
      cells.addAll(monthCells);
      if (_downloadSelectedColumns.contains('paid_months')) {
        cells.add(DataCell(Text('$studentPaidMonths', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.green))));
      }
      if (_downloadSelectedColumns.contains('unpaid_months')) {
        cells.add(DataCell(Text('$studentUnpaidMonths', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.red))));
      }
      if (_downloadSelectedColumns.contains('balance_due')) {
        cells.add(
          DataCell(
            Text(
              '$_batchCurrencySymbol${totalStudentBalance.toInt()}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: totalStudentBalance > 0 ? Colors.deepOrange.shade800 : Colors.green.shade800,
              ),
            ),
          ),
        );
      }
    }

    // Assessment Score Columns
    if (_downloadIncludeAssessments && assessments.isNotEmpty) {
      for (final a in assessments) {
        final aResults = List<Map<String, dynamic>>.from(a['assessment_results'] ?? []);
        final rMatch = aResults.where((r) => r['student_id']?.toString() == sId);
        final r = rMatch.isNotEmpty ? rMatch.first : null;
        final m = (r?['marks_obtained'] as num?)?.toDouble();
        final maxM = (a['max_marks'] as num?)?.toDouble() ?? 100.0;
        final passM = (a['passing_marks'] as num?)?.toDouble() ?? 40.0;
        final isPassed = (m != null) ? m >= passM : false;

        if (m != null) {
          cells.add(
            DataCell(
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isPassed ? Colors.green.shade50 : Colors.red.shade50,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: isPassed ? Colors.green.shade300 : Colors.red.shade300),
                ),
                child: Text(
                  '${m.toString().replaceAll('.0', '')} / ${maxM.toString().replaceAll('.0', '')}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isPassed ? Colors.green.shade900 : Colors.red.shade900,
                  ),
                ),
              ),
            ),
          );
        } else {
          cells.add(
            const DataCell(
              Text('-', style: TextStyle(color: Colors.grey, fontSize: 12)),
            ),
          );
        }
      }
    }

    return DataRow(cells: cells);
  }

  // ==========================================
  // CUSTOMIZE COLUMNS DIALOG
  // ==========================================
  void _showDownloadColumnsDialog(List<Map<String, dynamic>> customAttrs, [int totalSessionsCount = 0]) {
    final tempCols = Set<String>.from(_downloadSelectedColumns);
    final reportMode = _downloadReportMode;
    int tempSessionLimit = _downloadSessionColumnsLimit;
    final customLimitController = TextEditingController(text: tempSessionLimit > 0 ? tempSessionLimit.toString() : '');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          void toggle(String id) {
            setDlgState(() {
              if (tempCols.contains(id)) {
                tempCols.remove(id);
              } else {
                tempCols.add(id);
              }
            });
          }

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.view_column_rounded, color: Color(0xFF1E40AF)),
                SizedBox(width: 8),
                Text('Customize Export Columns', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            content: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 520,
                maxHeight: MediaQuery.of(ctx).size.height * 0.75,
              ),
              child: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Choose which profile attributes, date sessions, and month-wise payment metrics appear in the table and CSV export:',
                      style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                    ),
                    const SizedBox(height: 16),

                    // SECTION 1: Student Profile
                    _buildColumnSectionHeader('1. Student Profile Fields'),
                    CheckboxListTile(
                      dense: true,
                      title: const Text('Student Full Name (Required)', style: TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: const Text('Primary row identifier', style: TextStyle(fontSize: 11)),
                      value: true,
                      onChanged: null,
                    ),
                    CheckboxListTile(dense: true, title: const Text('Roll Number'), value: tempCols.contains('roll_number'), onChanged: (_) => toggle('roll_number')),
                    CheckboxListTile(dense: true, title: const Text('Phone Number'), value: tempCols.contains('phone'), onChanged: (_) => toggle('phone')),
                    CheckboxListTile(dense: true, title: const Text('Email Address'), value: tempCols.contains('email'), onChanged: (_) => toggle('email')),
                    CheckboxListTile(
                      dense: true,
                      title: const Text('Physical Address'),
                      subtitle: const Text('Student address from profile', style: TextStyle(fontSize: 11)),
                      value: tempCols.contains('address'),
                      onChanged: (_) => toggle('address'),
                    ),
                    CheckboxListTile(dense: true, title: const Text('Date of Birth (DOB)'), value: tempCols.contains('dob'), onChanged: (_) => toggle('dob')),
                    CheckboxListTile(dense: true, title: const Text('Progression / Level / Rank'), value: tempCols.contains('rank'), onChanged: (_) => toggle('rank')),
                    CheckboxListTile(
                      dense: true,
                      title: const Text('Student Joining Date'),
                      subtitle: const Text('Identifies when the student joined the batch', style: TextStyle(fontSize: 11)),
                      value: tempCols.contains('joining_date'),
                      onChanged: (_) => toggle('joining_date'),
                    ),

                    for (final attr in customAttrs) ...[
                      CheckboxListTile(
                        dense: true,
                        title: Text('Custom Field: ${attr['name']}'),
                        value: tempCols.contains('custom_${attr['name']}'),
                        onChanged: (_) => toggle('custom_${attr['name']}'),
                      ),
                    ],

                    const SizedBox(height: 14),

                    // SECTION 2: Attendance Sessions History
                    if (reportMode == 'attendance' || reportMode == 'combined') ...[
                      _buildColumnSectionHeader('2. Class Sessions History'),
                      CheckboxListTile(
                        dense: true,
                        title: const Text('Date-wise Attendance Sessions', style: TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: const Text('Class date columns with P = Present, A = Absent, Nill = Joined Later', style: TextStyle(fontSize: 11)),
                        value: tempCols.contains('sessions'),
                        onChanged: (_) => toggle('sessions'),
                      ),
                      if (tempCols.contains('sessions')) ...[
                        Container(
                          margin: const EdgeInsets.only(left: 12, right: 12, top: 2, bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.splitscreen_rounded, size: 16, color: Color(0xFF1E40AF)),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Split Sessions into Multiple Tables',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF1E40AF)),
                                    ),
                                  ),
                                  if (tempSessionLimit > 0 && totalSessionsCount > tempSessionLimit)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.amber.shade100,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(color: Colors.amber.shade400),
                                      ),
                                      child: Text(
                                        '${(totalSessionsCount / tempSessionLimit).ceil()} Tables',
                                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Set max date columns per table to split wide date ranges (e.g. 3 months / 1 year) into clean separate tables.',
                                style: TextStyle(fontSize: 11, color: Colors.blueGrey),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  _buildLimitPresetChoiceChip('15 cols', 15, tempSessionLimit, (v) {
                                    setDlgState(() {
                                      tempSessionLimit = v;
                                      customLimitController.text = v.toString();
                                    });
                                  }),
                                  _buildLimitPresetChoiceChip('20 cols', 20, tempSessionLimit, (v) {
                                    setDlgState(() {
                                      tempSessionLimit = v;
                                      customLimitController.text = v.toString();
                                    });
                                  }),
                                  _buildLimitPresetChoiceChip('25 cols', 25, tempSessionLimit, (v) {
                                    setDlgState(() {
                                      tempSessionLimit = v;
                                      customLimitController.text = v.toString();
                                    });
                                  }),
                                  _buildLimitPresetChoiceChip('30 cols (Default)', 30, tempSessionLimit, (v) {
                                    setDlgState(() {
                                      tempSessionLimit = v;
                                      customLimitController.text = v.toString();
                                    });
                                  }),
                                  _buildLimitPresetChoiceChip('45 cols', 45, tempSessionLimit, (v) {
                                    setDlgState(() {
                                      tempSessionLimit = v;
                                      customLimitController.text = v.toString();
                                    });
                                  }),
                                  _buildLimitPresetChoiceChip('60 cols', 60, tempSessionLimit, (v) {
                                    setDlgState(() {
                                      tempSessionLimit = v;
                                      customLimitController.text = v.toString();
                                    });
                                  }),
                                  _buildLimitPresetChoiceChip('All (No Split)', 0, tempSessionLimit, (v) {
                                    setDlgState(() {
                                      tempSessionLimit = v;
                                      customLimitController.text = '0';
                                    });
                                  }),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  const Text('Custom columns: ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                  SizedBox(
                                    width: 70,
                                    height: 30,
                                    child: TextField(
                                      controller: customLimitController,
                                      keyboardType: TextInputType.number,
                                      decoration: InputDecoration(
                                        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                                        hintText: '30',
                                      ),
                                      onChanged: (val) {
                                        final parsed = int.tryParse(val.trim());
                                        if (parsed != null && parsed >= 0) {
                                          setDlgState(() => tempSessionLimit = parsed);
                                        }
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    tempSessionLimit == 0
                                        ? 'All dates in 1 table'
                                        : 'Every $tempSessionLimit dates in separate table',
                                    style: TextStyle(fontSize: 10, color: Colors.blueGrey.shade700, fontStyle: FontStyle.italic),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                      CheckboxListTile(dense: true, title: const Text('Total Present Count'), value: tempCols.contains('present'), onChanged: (_) => toggle('present')),
                      CheckboxListTile(dense: true, title: const Text('Total Absent Count'), value: tempCols.contains('absent'), onChanged: (_) => toggle('absent')),
                      CheckboxListTile(dense: true, title: const Text('Attendance Percentage (%)'), value: tempCols.contains('attendance_pct'), onChanged: (_) => toggle('attendance_pct')),
                      const SizedBox(height: 14),
                    ],

                    // SECTION 3: Payment & Fee Statuses
                    if (reportMode == 'payments' || reportMode == 'combined') ...[
                      _buildColumnSectionHeader('3. Month-Wise Fee & Payment Metrics'),
                      CheckboxListTile(
                        dense: true,
                        title: const Text('Active Fee Plan Name'),
                        subtitle: const Text('e.g. 2 Months Plan, Monthly, Quarterly', style: TextStyle(fontSize: 11)),
                        value: tempCols.contains('plan_name'),
                        onChanged: (_) => toggle('plan_name'),
                      ),
                      CheckboxListTile(
                        dense: true,
                        title: const Text('Total Paid Months Count'),
                        subtitle: const Text('Total months where plan covers and fee is cleared', style: TextStyle(fontSize: 11)),
                        value: tempCols.contains('paid_months'),
                        onChanged: (_) => toggle('paid_months'),
                      ),
                      CheckboxListTile(
                        dense: true,
                        title: const Text('Total Unpaid Months Count'),
                        subtitle: const Text('Months where student had no active plan or expired', style: TextStyle(fontSize: 11)),
                        value: tempCols.contains('unpaid_months'),
                        onChanged: (_) => toggle('unpaid_months'),
                      ),
                      CheckboxListTile(
                        dense: true,
                        title: Text('Total Balance Due ($_batchCurrencySymbol)'),
                        subtitle: const Text('Outstanding fee balance across student plans', style: TextStyle(fontSize: 11)),
                        value: tempCols.contains('balance_due'),
                        onChanged: (_) => toggle('balance_due'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
            actions: [
              TextButton(
                onPressed: () {
                  setDlgState(() {
                    tempCols.addAll([
                      'name',
                      'roll_number',
                      'phone',
                      'email',
                      'address',
                      'dob',
                      'rank',
                      'joining_date',
                      'sessions',
                      'present',
                      'absent',
                      'attendance_pct',
                      'plan_name',
                      'paid_months',
                      'unpaid_months',
                      'balance_due',
                    ]);
                    for (final a in customAttrs) {
                      tempCols.add('custom_${a['name']}');
                    }
                  });
                },
                child: const Text('Select All'),
              ),
              TextButton(
                onPressed: () {
                  setDlgState(() {
                    tempCols.clear();
                    tempCols.addAll([
                      'name',
                      'roll_number',
                      'phone',
                      'address',
                      'rank',
                      'joining_date',
                      'plan_name',
                      'sessions',
                      'present',
                      'absent',
                      'attendance_pct',
                      'paid_months',
                      'unpaid_months',
                      'balance_due',
                    ]);
                  });
                },
                child: const Text('Reset Defaults'),
              ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E40AF), foregroundColor: Colors.white),
                onPressed: () {
                  Navigator.pop(ctx);
                  updateState(() {
                    _downloadSelectedColumns = tempCols;
                    _downloadSessionColumnsLimit = tempSessionLimit;
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        tempSessionLimit > 0
                            ? 'Columns updated! Showing ${tempCols.length} columns (Split every $tempSessionLimit dates).'
                            : 'Columns updated! Showing ${tempCols.length} columns (Single table).',
                      ),
                    ),
                  );
                },
                child: const Text('Apply Columns'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildColumnSectionHeader(String title) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(6)),
      child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF1E40AF))),
    );
  }

  // ==========================================
  // CSV EXPORT LOGIC WITH DYNAMIC COLUMNS & PAYMENT MATRIX
  // ==========================================
  Future<void> _exportReportCsv({
    required List<Map<String, dynamic>> sessions,
    required List<DateTime> months,
    required List<Map<String, dynamic>> students,
    required DateTime startRange,
    required DateTime endRange,
    required List<Map<String, dynamic>> customAttrs,
    List<Map<String, dynamic>>? assessments,
    required bool copyOnly,
  }) async {
    final buffer = StringBuffer();
    final reportMode = _downloadReportMode;

    // Session chunking for CSV export
    final List<List<Map<String, dynamic>>> sessionChunks = [];
    final bool hasSessionsCol = _downloadSelectedColumns.contains('sessions');
    final int limit = _downloadSessionColumnsLimit;

    if (hasSessionsCol && limit > 0 && sessions.length > limit) {
      for (var i = 0; i < sessions.length; i += limit) {
        final end = (i + limit < sessions.length) ? i + limit : sessions.length;
        sessionChunks.add(sessions.sublist(i, end));
      }
    } else {
      sessionChunks.add(sessions);
    }

    // Pre-indexes for instant O(1) CSV generation
    final attendanceLookup = <String, Map<String, dynamic>>{};
    for (final r in _allBatchAttendance) {
      final sId = r['student_id']?.toString();
      if (sId == null) continue;
      final sessId = r['session_id'];
      if (sessId != null) attendanceLookup['$sId|$sessId'] = r;
      final sDate = r['session_date']?.toString();
      if (sDate != null) attendanceLookup['$sId|$sDate'] = r;
    }

    final feesByStudent = <String, List<Map<String, dynamic>>>{};
    for (final f in _feeRecords) {
      final sId = f['student_id']?.toString();
      if (sId != null) {
        (feesByStudent[sId] ??= []).add(f);
      }
    }
    for (final list in feesByStudent.values) {
      list.sort((a, b) {
        final aEnd = a['end_date']?.toString() ?? '';
        final bEnd = b['end_date']?.toString() ?? '';
        return bEnd.compareTo(aEnd);
      });
    }

    final levelNames = <dynamic, String>{
      for (final l in _levels) l['id']: (l['name'] ?? '-').toString(),
    };

    // Iterate through table chunks (e.g. 30 session columns per table)
    for (int chunkIdx = 0; chunkIdx < sessionChunks.length; chunkIdx++) {
      final chunkSessions = sessionChunks[chunkIdx];
      final startIdx = chunkIdx * limit + 1;
      final endIdx = chunkIdx * limit + chunkSessions.length;

      if (sessionChunks.length > 1) {
        final fStr = chunkSessions.isNotEmpty ? chunkSessions.first['session_date']?.toString() : '';
        final lStr = chunkSessions.isNotEmpty ? chunkSessions.last['session_date']?.toString() : '';
        final fDate = fStr != null ? DateTime.tryParse(fStr) : null;
        final lDate = lStr != null ? DateTime.tryParse(lStr) : null;
        final fLabel = fDate != null ? '${fDate.day} ${kMonthsShort[fDate.month - 1]} ${fDate.year}' : (fStr ?? '');
        final lLabel = lDate != null ? '${lDate.day} ${kMonthsShort[lDate.month - 1]} ${lDate.year}' : (lStr ?? '');
        buffer.writeln('"=== TABLE ${chunkIdx + 1} OF ${sessionChunks.length} : Sessions $startIdx to $endIdx ($fLabel to $lLabel) ==="');
      }

      // 1. Build Dynamic Headers for this chunk
      final headers = <String>[];
      if (_downloadSelectedColumns.contains('name')) headers.add('"Student Name"');
      if (_downloadSelectedColumns.contains('roll_number')) headers.add('"Roll Number"');
      if (_downloadSelectedColumns.contains('phone')) headers.add('"Phone"');
      if (_downloadSelectedColumns.contains('email')) headers.add('"Email"');
      if (_downloadSelectedColumns.contains('address')) headers.add('"Address"');
      if (_downloadSelectedColumns.contains('dob')) headers.add('"Date of Birth"');
      if (_downloadSelectedColumns.contains('rank')) headers.add('"Progression / Level"');
      if (_downloadSelectedColumns.contains('joining_date')) headers.add('"Joining Date"');

      for (final attr in customAttrs) {
        final key = attr['name']?.toString() ?? '';
        if (key.isNotEmpty && _downloadSelectedColumns.contains('custom_$key')) {
          headers.add('"$key"');
        }
      }

      if (reportMode == 'payments' || reportMode == 'combined') {
        if (_downloadSelectedColumns.contains('plan_name')) headers.add('"Active Plan"');
      }

      if (reportMode == 'attendance' || reportMode == 'combined') {
        if (_downloadSelectedColumns.contains('sessions')) {
          final isSlotMode = _downloadSessionSortMode == 'slot';
          for (final s in chunkSessions) {
            final sDateStr = s['session_date']?.toString();
            final sDate = sDateStr != null ? DateTime.tryParse(sDateStr) : null;
            final dateLabel = sDate != null ? '${sDate.day} ${kMonthsShort[sDate.month - 1]}' : (sDateStr ?? '-');
            final sessLabel = _getSessionDisplayLabel(s);
            final tag = isSlotMode ? '$sessLabel ($dateLabel)' : '$dateLabel ($sessLabel)';
            headers.add('"$tag"');
          }
        }
        if (_downloadSelectedColumns.contains('present')) headers.add('"Present"');
        if (_downloadSelectedColumns.contains('absent')) headers.add('"Absent"');
        if (_downloadSelectedColumns.contains('attendance_pct')) headers.add('"Attendance %"');
      }

      if (reportMode == 'payments' || reportMode == 'combined') {
        for (final m in months) {
          headers.add('"${kMonthsShort[m.month - 1]} ${m.year}"');
        }
        if (_downloadSelectedColumns.contains('paid_months')) headers.add('"Paid Months"');
        if (_downloadSelectedColumns.contains('unpaid_months')) headers.add('"Unpaid Months"');
        if (_downloadSelectedColumns.contains('balance_due')) headers.add('"Balance Due ($_batchCurrencyCode)"');
      }

      if (_downloadIncludeAssessments && (assessments?.isNotEmpty ?? false)) {
        for (final a in assessments!) {
          final aTitle = (a['title'] ?? 'Assessment').toString().replaceAll('"', "'");
          final aSub = (a['subject'] ?? '').toString().replaceAll('"', "'");
          final aMax = (a['max_marks'] as num?)?.toDouble() ?? 100.0;
          final maxStr = aMax.toString().replaceAll('.0', '');
          headers.add('"$aTitle ($aSub - Max: $maxStr)"');
        }
      }

      buffer.writeln(headers.join(','));

      // 2. Data rows for this chunk
      for (final st in students) {
        final sId = st['id'].toString();
        final name = st['full_name'] ?? 'Unnamed';
        final roll = st['roll_number'] ?? '-';
        final phone = st['phone'] ?? '-';
        final email = st['email'] ?? '-';
        final customData = st['custom_data'] is Map ? Map<String, dynamic>.from(st['custom_data']) : <String, dynamic>{};
        final address = (customData['address'] ?? '-').toString();
        final dob = (st['date_of_birth'] ?? customData['dob'] ?? '-').toString();
        final jDate = _getStudentJoiningDate(st);
        final jDateStr = '${jDate.day} ${kMonthsShort[jDate.month - 1]} ${jDate.year}';

        final rankName = (st['current_level_id'] != null) ? (levelNames[st['current_level_id']] ?? '-') : '-';

        // Fee data
        final studentFees = feesByStudent[sId] ?? const [];
        final activePlan = studentFees.isNotEmpty ? studentFees.first : null;
        final planName = activePlan?['plan_name'] ?? 'No Plan';
        final double totalBalance = studentFees.fold(0.0, (acc, cur) => acc + ((cur['balance_due'] as num?)?.toDouble() ?? 0.0));

        // Attendance summary across ALL sessions in range
        int eligibleCount = 0;
        int presentCount = 0;
        for (final sess in sessions) {
          final sDateStr = sess['session_date']?.toString();
          final sDate = sDateStr != null ? DateTime.tryParse(sDateStr) : null;
          final sDay = sDate != null ? DateTime(sDate.year, sDate.month, sDate.day) : DateTime(2000);
          if (!sDay.isBefore(jDate)) {
            eligibleCount++;
            final rec = attendanceLookup['$sId|${sess['id']}'] ?? attendanceLookup['$sId|$sDateStr'] ?? const {};
            if (rec['status'] == 'present') presentCount++;
          }
        }
        final absentCount = eligibleCount - presentCount;
        final pctStr = eligibleCount > 0 ? '${((presentCount / eligibleCount) * 100).toStringAsFixed(1)}%' : 'N/A';

        // Chunk date cells
        final List<String> sessionCells = [];
        for (final sess in chunkSessions) {
          final sDateStr = sess['session_date']?.toString();
          final sDate = sDateStr != null ? DateTime.tryParse(sDateStr) : null;
          final sDay = sDate != null ? DateTime(sDate.year, sDate.month, sDate.day) : DateTime(2000);

          if (sDay.isBefore(jDate)) {
            sessionCells.add('"NILL"');
          } else {
            final rec = attendanceLookup['$sId|${sess['id']}'] ?? attendanceLookup['$sId|$sDateStr'] ?? const {};
            final isP = rec['status'] == 'present';
            sessionCells.add(isP ? '"P"' : '"A"');
          }
        }

        // Monthly Fee computation
        int paidMonthsCount = 0;
        int unpaidMonthsCount = 0;
        final List<String> monthCells = [];

        for (final m in months) {
          final feeStatus = _getStudentMonthlyFeeStatus(
            student: st,
            monthDate: m,
            precomputedJoiningDate: jDate,
            precomputedStudentFees: studentFees,
          );
          final code = feeStatus['code'];
          if (code == 'PAID') paidMonthsCount++;
          if (code == 'UNPAID') unpaidMonthsCount++;
          final double due = (feeStatus['balance_due'] as num?)?.toDouble() ?? 0.0;
          if ((code == 'PENDING' || code == 'PARTIAL') && due > 0) {
            final amtStr = due == due.toInt() ? '$_batchCurrencySymbol${due.toInt()}' : '$_batchCurrencySymbol${due.toStringAsFixed(2)}';
            monthCells.add('"$code ($amtStr)"');
          } else {
            monthCells.add('"$code"');
          }
        }

        final row = <dynamic>[];
        if (_downloadSelectedColumns.contains('name')) row.add('"$name"');
        if (_downloadSelectedColumns.contains('roll_number')) row.add('"$roll"');
        if (_downloadSelectedColumns.contains('phone')) row.add('"$phone"');
        if (_downloadSelectedColumns.contains('email')) row.add('"$email"');
        if (_downloadSelectedColumns.contains('address')) row.add('"$address"');
        if (_downloadSelectedColumns.contains('dob')) row.add('"$dob"');
        if (_downloadSelectedColumns.contains('rank')) row.add('"$rankName"');
        if (_downloadSelectedColumns.contains('joining_date')) row.add('"$jDateStr"');

        for (final attr in customAttrs) {
          final key = attr['name']?.toString() ?? '';
          if (key.isNotEmpty && _downloadSelectedColumns.contains('custom_$key')) {
            final val = (customData[key] ?? '-').toString();
            row.add('"$val"');
          }
        }

        if (reportMode == 'payments' || reportMode == 'combined') {
          if (_downloadSelectedColumns.contains('plan_name')) row.add('"$planName"');
        }

        if (reportMode == 'attendance' || reportMode == 'combined') {
          if (_downloadSelectedColumns.contains('sessions')) row.addAll(sessionCells);
          if (_downloadSelectedColumns.contains('present')) row.add(presentCount);
          if (_downloadSelectedColumns.contains('absent')) row.add(absentCount);
          if (_downloadSelectedColumns.contains('attendance_pct')) row.add('"$pctStr"');
        }

        if (reportMode == 'payments' || reportMode == 'combined') {
          row.addAll(monthCells);
          if (_downloadSelectedColumns.contains('paid_months')) row.add(paidMonthsCount);
          if (_downloadSelectedColumns.contains('unpaid_months')) row.add(unpaidMonthsCount);
          if (_downloadSelectedColumns.contains('balance_due')) row.add(totalBalance.toInt());
        }

        if (_downloadIncludeAssessments && (assessments?.isNotEmpty ?? false)) {
          for (final a in assessments!) {
            final aResults = List<Map<String, dynamic>>.from(a['assessment_results'] ?? []);
            final rMatch = aResults.where((r) => r['student_id']?.toString() == sId);
            final r = rMatch.isNotEmpty ? rMatch.first : null;
            final m = (r?['marks_obtained'] as num?)?.toDouble();
            if (m != null) {
              row.add('"${m.toString().replaceAll('.0', '')}"');
            } else {
              row.add('"-"');
            }
          }
        }

        buffer.writeln(row.join(','));
      }

      if (sessionChunks.length > 1) {
        buffer.writeln();
      }
    }

    final csvContent = buffer.toString();
    final sDateFormatted = '${startRange.year}-${startRange.month.toString().padLeft(2, '0')}-${startRange.day.toString().padLeft(2, '0')}';
    final eDateFormatted = '${endRange.year}-${endRange.month.toString().padLeft(2, '0')}-${endRange.day.toString().padLeft(2, '0')}';
    final batchName = (widget.batch['name'] ?? 'batch').toString().replaceAll(RegExp(r'\s+'), '_');
    final modePrefix = (_downloadIncludeAssessments && (assessments?.isNotEmpty ?? false) && reportMode == 'attendance')
        ? 'attendance_assessments'
        : (reportMode == 'payments' ? 'fees' : (reportMode == 'combined' ? 'master_report' : 'attendance'));
    final fileName = '${modePrefix}_${batchName}_${sDateFormatted}_to_$eDateFormatted.csv';

    await Clipboard.setData(ClipboardData(text: csvContent));

    if (copyOnly) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Report CSV copied to clipboard. Paste it directly into Excel or Google Sheets.'),
            backgroundColor: Color(0xFF1E40AF),
          ),
        );
      }
      return;
    }

    final savedPath = await downloadFile(fileName, csvContent);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Downloaded "$fileName"! ${savedPath != null ? "($savedPath)" : ""}'),
          backgroundColor: Colors.green.shade800,
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'View CSV',
            textColor: Colors.amber,
            onPressed: () => _showCsvPreviewDialog(fileName, csvContent),
          ),
        ),
      );
    }
  }

  // ==========================================
  // EXCEL EXPORT (.XLSX) WITH MULTI-SHEET SUPPORT
  // ==========================================
  Future<void> _exportReportExcel({
    required List<Map<String, dynamic>> sessions,
    required List<DateTime> months,
    required List<Map<String, dynamic>> students,
    required DateTime startRange,
    required DateTime endRange,
    required List<Map<String, dynamic>> customAttrs,
    List<Map<String, dynamic>>? assessments,
  }) async {
    final reportMode = _downloadReportMode;
    final excel = xl.Excel.createExcel();

    // Session chunking for tables
    final List<List<Map<String, dynamic>>> sessionChunks = [];
    final bool hasSessionsCol = _downloadSelectedColumns.contains('sessions');
    final int limit = _downloadSessionColumnsLimit;

    if (hasSessionsCol && limit > 0 && sessions.length > limit) {
      for (var i = 0; i < sessions.length; i += limit) {
        final end = (i + limit < sessions.length) ? i + limit : sessions.length;
        sessionChunks.add(sessions.sublist(i, end));
      }
    } else {
      sessionChunks.add(sessions);
    }

    // Pre-indexes for instant lookups
    final attendanceLookup = <String, Map<String, dynamic>>{};
    for (final r in _allBatchAttendance) {
      final sId = r['student_id']?.toString();
      if (sId == null) continue;
      final sessId = r['session_id'];
      if (sessId != null) attendanceLookup['$sId|$sessId'] = r;
      final sDate = r['session_date']?.toString();
      if (sDate != null) attendanceLookup['$sId|$sDate'] = r;
    }

    final feesByStudent = <String, List<Map<String, dynamic>>>{};
    for (final f in _feeRecords) {
      final sId = f['student_id']?.toString();
      if (sId != null) {
        (feesByStudent[sId] ??= []).add(f);
      }
    }
    for (final list in feesByStudent.values) {
      list.sort((a, b) {
        final aEnd = a['end_date']?.toString() ?? '';
        final bEnd = b['end_date']?.toString() ?? '';
        return bEnd.compareTo(aEnd);
      });
    }

    final levelNames = <dynamic, String>{
      for (final l in _levels) l['id']: (l['name'] ?? '-').toString(),
    };

    final defaultSheetName = excel.getDefaultSheet() ?? 'Sheet1';

    for (int chunkIdx = 0; chunkIdx < sessionChunks.length; chunkIdx++) {
      final chunkSessions = sessionChunks[chunkIdx];
      final startIdx = chunkIdx * limit + 1;
      final endIdx = chunkIdx * limit + chunkSessions.length;

      String sheetTitle = 'Attendance Report';
      if (sessionChunks.length > 1) {
        sheetTitle = 'Table ${chunkIdx + 1} (Sess $startIdx-$endIdx)';
      }
      // Excel sheet names cannot exceed 31 chars and no special chars
      final safeSheetName = sheetTitle.replaceAll(RegExp(r'[\\/?*\[\]:]'), ' ').trim();
      final finalSheetName = safeSheetName.length > 31 ? safeSheetName.substring(0, 31) : safeSheetName;

      if (chunkIdx == 0) {
        excel.rename(defaultSheetName, finalSheetName);
      }
      final sheet = excel[finalSheetName];

      // 1. Build Headers
      final headers = <xl.CellValue>[];
      if (_downloadSelectedColumns.contains('name')) headers.add(xl.TextCellValue('Student Name'));
      if (_downloadSelectedColumns.contains('roll_number')) headers.add(xl.TextCellValue('Roll Number'));
      if (_downloadSelectedColumns.contains('phone')) headers.add(xl.TextCellValue('Phone'));
      if (_downloadSelectedColumns.contains('email')) headers.add(xl.TextCellValue('Email'));
      if (_downloadSelectedColumns.contains('address')) headers.add(xl.TextCellValue('Address'));
      if (_downloadSelectedColumns.contains('dob')) headers.add(xl.TextCellValue('Date of Birth'));
      if (_downloadSelectedColumns.contains('rank')) headers.add(xl.TextCellValue('Progression / Level'));
      if (_downloadSelectedColumns.contains('joining_date')) headers.add(xl.TextCellValue('Joining Date'));

      for (final attr in customAttrs) {
        final key = attr['name']?.toString() ?? '';
        if (key.isNotEmpty && _downloadSelectedColumns.contains('custom_$key')) {
          headers.add(xl.TextCellValue(key));
        }
      }

      if (reportMode == 'payments' || reportMode == 'combined') {
        if (_downloadSelectedColumns.contains('plan_name')) headers.add(xl.TextCellValue('Active Plan'));
      }

      if (reportMode == 'attendance' || reportMode == 'combined') {
        if (_downloadSelectedColumns.contains('sessions')) {
          final isSlotMode = _downloadSessionSortMode == 'slot';
          for (final s in chunkSessions) {
            final sDateStr = s['session_date']?.toString();
            final sDate = sDateStr != null ? DateTime.tryParse(sDateStr) : null;
            final dateLabel = sDate != null ? '${sDate.day} ${kMonthsShort[sDate.month - 1]}' : (sDateStr ?? '-');
            final sessLabel = _getSessionDisplayLabel(s);
            final tag = isSlotMode ? '$sessLabel ($dateLabel)' : '$dateLabel ($sessLabel)';
            headers.add(xl.TextCellValue(tag));
          }
        }
        if (_downloadSelectedColumns.contains('present')) headers.add(xl.TextCellValue('Present'));
        if (_downloadSelectedColumns.contains('absent')) headers.add(xl.TextCellValue('Absent'));
        if (_downloadSelectedColumns.contains('attendance_pct')) headers.add(xl.TextCellValue('Attendance %'));
      }

      if (reportMode == 'payments' || reportMode == 'combined') {
        for (final m in months) {
          headers.add(xl.TextCellValue('${kMonthsShort[m.month - 1]} ${m.year}'));
        }
        if (_downloadSelectedColumns.contains('paid_months')) headers.add(xl.TextCellValue('Paid Months'));
        if (_downloadSelectedColumns.contains('unpaid_months')) headers.add(xl.TextCellValue('Unpaid Months'));
        if (_downloadSelectedColumns.contains('balance_due')) headers.add(xl.TextCellValue('Balance Due ($_batchCurrencyCode)'));
      }

      if (_downloadIncludeAssessments && (assessments?.isNotEmpty ?? false)) {
        for (final a in assessments!) {
          final aTitle = (a['title'] ?? 'Assessment').toString();
          final aSub = (a['subject'] ?? '').toString();
          final aMax = (a['max_marks'] as num?)?.toDouble() ?? 100.0;
          final maxStr = aMax.toString().replaceAll('.0', '');
          headers.add(xl.TextCellValue('$aTitle ($aSub - Max: $maxStr)'));
        }
      }

      sheet.appendRow(headers);

      // 2. Data Rows
      for (final st in students) {
        final sId = st['id'].toString();
        final name = st['full_name'] ?? 'Unnamed';
        final roll = st['roll_number'] ?? '-';
        final phone = st['phone'] ?? '-';
        final email = st['email'] ?? '-';
        final customData = st['custom_data'] is Map ? Map<String, dynamic>.from(st['custom_data']) : <String, dynamic>{};
        final address = (customData['address'] ?? '-').toString();
        final dob = (st['date_of_birth'] ?? customData['dob'] ?? '-').toString();
        final jDate = _getStudentJoiningDate(st);
        final jDateStr = '${jDate.day} ${kMonthsShort[jDate.month - 1]} ${jDate.year}';
        final rankName = (st['current_level_id'] != null) ? (levelNames[st['current_level_id']] ?? '-') : '-';

        // Fee data
        final studentFees = feesByStudent[sId] ?? const [];
        final activePlan = studentFees.isNotEmpty ? studentFees.first : null;
        final planName = activePlan?['plan_name'] ?? 'No Plan';
        final double totalBalance = studentFees.fold(0.0, (acc, cur) => acc + ((cur['balance_due'] as num?)?.toDouble() ?? 0.0));

        // Overall attendance summary across all sessions in range
        int eligibleCount = 0;
        int presentCount = 0;
        for (final sess in sessions) {
          final sDateStr = sess['session_date']?.toString();
          final sDate = sDateStr != null ? DateTime.tryParse(sDateStr) : null;
          final sDay = sDate != null ? DateTime(sDate.year, sDate.month, sDate.day) : DateTime(2000);
          if (!sDay.isBefore(jDate)) {
            eligibleCount++;
            final rec = attendanceLookup['$sId|${sess['id']}'] ?? attendanceLookup['$sId|$sDateStr'] ?? const {};
            if (rec['status'] == 'present') presentCount++;
          }
        }
        final absentCount = eligibleCount - presentCount;
        final pctStr = eligibleCount > 0 ? '${((presentCount / eligibleCount) * 100).toStringAsFixed(1)}%' : 'N/A';

        // Chunk date cells
        final List<xl.CellValue> sessionCells = [];
        for (final sess in chunkSessions) {
          final sDateStr = sess['session_date']?.toString();
          final sDate = sDateStr != null ? DateTime.tryParse(sDateStr) : null;
          final sDay = sDate != null ? DateTime(sDate.year, sDate.month, sDate.day) : DateTime(2000);

          if (sDay.isBefore(jDate)) {
            sessionCells.add(xl.TextCellValue('Nill'));
          } else {
            final rec = attendanceLookup['$sId|${sess['id']}'] ?? attendanceLookup['$sId|$sDateStr'] ?? const {};
            final isP = rec['status'] == 'present';
            sessionCells.add(xl.TextCellValue(isP ? 'P' : 'A'));
          }
        }

        // Monthly fees
        int paidMonthsCount = 0;
        int unpaidMonthsCount = 0;
        final List<xl.CellValue> monthCells = [];

        for (final m in months) {
          final feeStatus = _getStudentMonthlyFeeStatus(
            student: st,
            monthDate: m,
            precomputedJoiningDate: jDate,
            precomputedStudentFees: studentFees,
          );
          final code = feeStatus['code'];
          if (code == 'PAID') paidMonthsCount++;
          if (code == 'UNPAID') unpaidMonthsCount++;
          final double due = (feeStatus['balance_due'] as num?)?.toDouble() ?? 0.0;
          if ((code == 'PENDING' || code == 'PARTIAL') && due > 0) {
            final amtStr = due == due.toInt() ? '$_batchCurrencySymbol${due.toInt()}' : '$_batchCurrencySymbol${due.toStringAsFixed(2)}';
            monthCells.add(xl.TextCellValue('$code ($amtStr)'));
          } else {
            monthCells.add(xl.TextCellValue('$code'));
          }
        }

        final row = <xl.CellValue>[];
        if (_downloadSelectedColumns.contains('name')) row.add(xl.TextCellValue(name));
        if (_downloadSelectedColumns.contains('roll_number')) row.add(xl.TextCellValue(roll));
        if (_downloadSelectedColumns.contains('phone')) row.add(xl.TextCellValue(phone));
        if (_downloadSelectedColumns.contains('email')) row.add(xl.TextCellValue(email));
        if (_downloadSelectedColumns.contains('address')) row.add(xl.TextCellValue(address));
        if (_downloadSelectedColumns.contains('dob')) row.add(xl.TextCellValue(dob));
        if (_downloadSelectedColumns.contains('rank')) row.add(xl.TextCellValue(rankName));
        if (_downloadSelectedColumns.contains('joining_date')) row.add(xl.TextCellValue(jDateStr));

        for (final attr in customAttrs) {
          final key = attr['name']?.toString() ?? '';
          if (key.isNotEmpty && _downloadSelectedColumns.contains('custom_$key')) {
            row.add(xl.TextCellValue((customData[key] ?? '-').toString()));
          }
        }

        if (reportMode == 'payments' || reportMode == 'combined') {
          if (_downloadSelectedColumns.contains('plan_name')) row.add(xl.TextCellValue(planName));
        }

        if (reportMode == 'attendance' || reportMode == 'combined') {
          if (_downloadSelectedColumns.contains('sessions')) row.addAll(sessionCells);
          if (_downloadSelectedColumns.contains('present')) row.add(xl.IntCellValue(presentCount));
          if (_downloadSelectedColumns.contains('absent')) row.add(xl.IntCellValue(absentCount));
          if (_downloadSelectedColumns.contains('attendance_pct')) row.add(xl.TextCellValue(pctStr));
        }

        if (reportMode == 'payments' || reportMode == 'combined') {
          row.addAll(monthCells);
          if (_downloadSelectedColumns.contains('paid_months')) row.add(xl.IntCellValue(paidMonthsCount));
          if (_downloadSelectedColumns.contains('unpaid_months')) row.add(xl.IntCellValue(unpaidMonthsCount));
          if (_downloadSelectedColumns.contains('balance_due')) row.add(xl.IntCellValue(totalBalance.toInt()));
        }

        if (_downloadIncludeAssessments && (assessments?.isNotEmpty ?? false)) {
          for (final a in assessments!) {
            final aResults = List<Map<String, dynamic>>.from(a['assessment_results'] ?? []);
            final rMatch = aResults.where((r) => r['student_id']?.toString() == sId);
            final r = rMatch.isNotEmpty ? rMatch.first : null;
            final m = (r?['marks_obtained'] as num?)?.toDouble();
            if (m != null) {
              row.add(xl.DoubleCellValue(m));
            } else {
              row.add(xl.TextCellValue('-'));
            }
          }
        }

        sheet.appendRow(row);
      }
    }

    final bytes = excel.encode();
    if (bytes == null) return;

    final sDateFormatted = '${startRange.year}-${startRange.month.toString().padLeft(2, '0')}-${startRange.day.toString().padLeft(2, '0')}';
    final eDateFormatted = '${endRange.year}-${endRange.month.toString().padLeft(2, '0')}-${endRange.day.toString().padLeft(2, '0')}';
    final batchName = (widget.batch['name'] ?? 'batch').toString().replaceAll(RegExp(r'\s+'), '_');
    final modePrefix = (_downloadIncludeAssessments && (assessments?.isNotEmpty ?? false) && reportMode == 'attendance')
        ? 'attendance_assessments'
        : (reportMode == 'payments' ? 'fees' : (reportMode == 'combined' ? 'master_report' : 'attendance'));
    final fileName = '${modePrefix}_${batchName}_${sDateFormatted}_to_$eDateFormatted.xlsx';

    final savedPath = await downloadRawBytes(fileName, bytes, 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Excel downloaded: "$fileName" ${savedPath != null ? "($savedPath)" : ""}'),
          backgroundColor: const Color(0xFF15803D),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  // ==========================================
  // PDF REPORT EXPORT (.PDF) WITH LANDSCAPE MULTI-PAGE
  // ==========================================
  Future<void> _exportReportPdf({
    required List<Map<String, dynamic>> sessions,
    required List<DateTime> months,
    required List<Map<String, dynamic>> students,
    required DateTime startRange,
    required DateTime endRange,
    required List<Map<String, dynamic>> customAttrs,
    List<Map<String, dynamic>>? assessments,
  }) async {
    final reportMode = _downloadReportMode;

    pw.ThemeData? pdfTheme;
    try {
      final fontRegular = await PdfGoogleFonts.notoSansRegular();
      final fontBold = await PdfGoogleFonts.notoSansBold();
      pdfTheme = pw.ThemeData.withFont(
        base: fontRegular,
        bold: fontBold,
      );
    } catch (e) {
      debugPrint('PdfGoogleFonts fallback to default theme: $e');
    }
    final pdf = pw.Document(theme: pdfTheme);

    final batchName = (widget.batch['name'] ?? 'Batch').toString();
    final sDateFormatted = '${startRange.day} ${kMonthsShort[startRange.month - 1]} ${startRange.year}';
    final eDateFormatted = '${endRange.day} ${kMonthsShort[endRange.month - 1]} ${endRange.year}';

    // Session chunking for PDF (optimal landscape view is max 25 columns)
    final List<List<Map<String, dynamic>>> sessionChunks = [];
    final bool hasSessionsCol = _downloadSelectedColumns.contains('sessions');
    final int pdfLimit = _downloadSessionColumnsLimit > 0 ? _downloadSessionColumnsLimit : 25;

    if (hasSessionsCol && sessions.length > pdfLimit) {
      for (var i = 0; i < sessions.length; i += pdfLimit) {
        final end = (i + pdfLimit < sessions.length) ? i + pdfLimit : sessions.length;
        sessionChunks.add(sessions.sublist(i, end));
      }
    } else {
      sessionChunks.add(sessions);
    }

    // Pre-indexes
    final attendanceLookup = <String, Map<String, dynamic>>{};
    for (final r in _allBatchAttendance) {
      final sId = r['student_id']?.toString();
      if (sId == null) continue;
      final sessId = r['session_id'];
      if (sessId != null) attendanceLookup['$sId|$sessId'] = r;
      final sDate = r['session_date']?.toString();
      if (sDate != null) attendanceLookup['$sId|$sDate'] = r;
    }

    final feesByStudent = <String, List<Map<String, dynamic>>>{};
    for (final f in _feeRecords) {
      final sId = f['student_id']?.toString();
      if (sId != null) {
        (feesByStudent[sId] ??= []).add(f);
      }
    }
    for (final list in feesByStudent.values) {
      list.sort((a, b) {
        final aEnd = a['end_date']?.toString() ?? '';
        final bEnd = b['end_date']?.toString() ?? '';
        return bEnd.compareTo(aEnd);
      });
    }

    final levelNames = <dynamic, String>{
      for (final l in _levels) l['id']: (l['name'] ?? '-').toString(),
    };

    for (int chunkIdx = 0; chunkIdx < sessionChunks.length; chunkIdx++) {
      final chunkSessions = sessionChunks[chunkIdx];
      final startIdx = chunkIdx * pdfLimit + 1;
      final endIdx = chunkIdx * pdfLimit + chunkSessions.length;

      // 1. Build Headers
      final headers = <String>[];
      if (_downloadSelectedColumns.contains('name')) headers.add('Student Name');
      if (_downloadSelectedColumns.contains('roll_number')) headers.add('Roll #');
      if (_downloadSelectedColumns.contains('phone')) headers.add('Phone');
      if (_downloadSelectedColumns.contains('rank')) headers.add('Level');

      for (final attr in customAttrs) {
        final key = attr['name']?.toString() ?? '';
        if (key.isNotEmpty && _downloadSelectedColumns.contains('custom_$key')) {
          headers.add(key);
        }
      }

      if (reportMode == 'payments' || reportMode == 'combined') {
        if (_downloadSelectedColumns.contains('plan_name')) headers.add('Plan');
      }

      if (reportMode == 'attendance' || reportMode == 'combined') {
        if (_downloadSelectedColumns.contains('sessions')) {
          final isSlotMode = _downloadSessionSortMode == 'slot';
          for (final s in chunkSessions) {
            final sDateStr = s['session_date']?.toString();
            final sDate = sDateStr != null ? DateTime.tryParse(sDateStr) : null;
            final dLabel = sDate != null ? '${sDate.day}/${sDate.month}' : (sDateStr ?? '-');
            final sessLabel = _getSessionDisplayLabel(s);
            final tag = isSlotMode ? '$sessLabel ($dLabel)' : '$dLabel ($sessLabel)';
            headers.add(tag);
          }
        }
        if (_downloadSelectedColumns.contains('present')) headers.add('Present');
        if (_downloadSelectedColumns.contains('absent')) headers.add('Absent');
        if (_downloadSelectedColumns.contains('attendance_pct')) headers.add('Att. %');
      }

      if (reportMode == 'payments' || reportMode == 'combined') {
        for (final m in months) {
          headers.add(kMonthsShort[m.month - 1]);
        }
        if (_downloadSelectedColumns.contains('paid_months')) headers.add('Paid');
        if (_downloadSelectedColumns.contains('unpaid_months')) headers.add('Unpaid');
        if (_downloadSelectedColumns.contains('balance_due')) headers.add('Due ($_batchCurrencyCode)');
      }

      if (_downloadIncludeAssessments && (assessments?.isNotEmpty ?? false)) {
        for (final a in assessments!) {
          final aTitle = (a['title'] ?? 'Test').toString();
          headers.add(aTitle);
        }
      }

      // 2. Build Rows
      final tableData = <List<String>>[];
      for (final st in students) {
        final sId = st['id'].toString();
        final name = st['full_name'] ?? 'Unnamed';
        final roll = st['roll_number'] ?? '-';
        final phone = st['phone'] ?? '-';
        final customData = st['custom_data'] is Map ? Map<String, dynamic>.from(st['custom_data']) : <String, dynamic>{};
        final jDate = _getStudentJoiningDate(st);
        final rankName = (st['current_level_id'] != null) ? (levelNames[st['current_level_id']] ?? '-') : '-';

        // Fee data
        final studentFees = feesByStudent[sId] ?? const [];
        final activePlan = studentFees.isNotEmpty ? studentFees.first : null;
        final planName = activePlan?['plan_name'] ?? '-';
        final double totalBalance = studentFees.fold(0.0, (acc, cur) => acc + ((cur['balance_due'] as num?)?.toDouble() ?? 0.0));

        // Overall attendance summary
        int eligibleCount = 0;
        int presentCount = 0;
        for (final sess in sessions) {
          final sDateStr = sess['session_date']?.toString();
          final sDate = sDateStr != null ? DateTime.tryParse(sDateStr) : null;
          final sDay = sDate != null ? DateTime(sDate.year, sDate.month, sDate.day) : DateTime(2000);
          if (!sDay.isBefore(jDate)) {
            eligibleCount++;
            final rec = attendanceLookup['$sId|${sess['id']}'] ?? attendanceLookup['$sId|$sDateStr'] ?? const {};
            if (rec['status'] == 'present') presentCount++;
          }
        }
        final absentCount = eligibleCount - presentCount;
        final pctStr = eligibleCount > 0 ? '${((presentCount / eligibleCount) * 100).toStringAsFixed(0)}%' : 'N/A';

        // Chunk date cells
        final List<String> sessionCells = [];
        for (final sess in chunkSessions) {
          final sDateStr = sess['session_date']?.toString();
          final sDate = sDateStr != null ? DateTime.tryParse(sDateStr) : null;
          final sDay = sDate != null ? DateTime(sDate.year, sDate.month, sDate.day) : DateTime(2000);

          if (sDay.isBefore(jDate)) {
            sessionCells.add('Nill');
          } else {
            final rec = attendanceLookup['$sId|${sess['id']}'] ?? attendanceLookup['$sId|$sDateStr'] ?? const {};
            sessionCells.add(rec['status'] == 'present' ? 'P' : 'A');
          }
        }

        // Monthly fees
        int paidMonthsCount = 0;
        int unpaidMonthsCount = 0;
        final List<String> monthCells = [];

        for (final m in months) {
          final feeStatus = _getStudentMonthlyFeeStatus(
            student: st,
            monthDate: m,
            precomputedJoiningDate: jDate,
            precomputedStudentFees: studentFees,
          );
          final code = feeStatus['code'];
          if (code == 'PAID') paidMonthsCount++;
          if (code == 'UNPAID') unpaidMonthsCount++;
          final double due = (feeStatus['balance_due'] as num?)?.toDouble() ?? 0.0;
          if ((code == 'PENDING' || code == 'PARTIAL') && due > 0) {
            monthCells.add('$code($_batchCurrencySymbol${due.toInt()})');
          } else {
            monthCells.add('$code');
          }
        }

        final row = <String>[];
        if (_downloadSelectedColumns.contains('name')) row.add(name);
        if (_downloadSelectedColumns.contains('roll_number')) row.add(roll);
        if (_downloadSelectedColumns.contains('phone')) row.add(phone);
        if (_downloadSelectedColumns.contains('rank')) row.add(rankName);

        for (final attr in customAttrs) {
          final key = attr['name']?.toString() ?? '';
          if (key.isNotEmpty && _downloadSelectedColumns.contains('custom_$key')) {
            row.add((customData[key] ?? '-').toString());
          }
        }

        if (reportMode == 'payments' || reportMode == 'combined') {
          if (_downloadSelectedColumns.contains('plan_name')) row.add(planName);
        }

        if (reportMode == 'attendance' || reportMode == 'combined') {
          if (_downloadSelectedColumns.contains('sessions')) row.addAll(sessionCells);
          if (_downloadSelectedColumns.contains('present')) row.add('$presentCount');
          if (_downloadSelectedColumns.contains('absent')) row.add('$absentCount');
          if (_downloadSelectedColumns.contains('attendance_pct')) row.add(pctStr);
        }

        if (reportMode == 'payments' || reportMode == 'combined') {
          row.addAll(monthCells);
          if (_downloadSelectedColumns.contains('paid_months')) row.add('$paidMonthsCount');
          if (_downloadSelectedColumns.contains('unpaid_months')) row.add('$unpaidMonthsCount');
          if (_downloadSelectedColumns.contains('balance_due')) row.add('$_batchCurrencySymbol${totalBalance.toInt()}');
        }

        if (_downloadIncludeAssessments && (assessments?.isNotEmpty ?? false)) {
          for (final a in assessments!) {
            final aResults = List<Map<String, dynamic>>.from(a['assessment_results'] ?? []);
            final rMatch = aResults.where((r) => r['student_id']?.toString() == sId);
            final r = rMatch.isNotEmpty ? rMatch.first : null;
            final m = (r?['marks_obtained'] as num?)?.toDouble();
            final maxM = (a['max_marks'] as num?)?.toDouble() ?? 100.0;
            if (m != null) {
              row.add('${m.toString().replaceAll('.0', '')}/${maxM.toString().replaceAll('.0', '')}');
            } else {
              row.add('-');
            }
          }
        }

        tableData.add(row);
      }

      final reportTitle = (_downloadIncludeAssessments && (assessments?.isNotEmpty ?? false))
          ? '$batchName - ${reportMode.toUpperCase()} & ASSESSMENTS REPORT'
          : '$batchName - ${reportMode.toUpperCase()} REPORT';

      pdf.addPage(
        pw.MultiPage(
          pageFormat: p.PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.all(16),
          header: (context) => pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 10),
            padding: const pw.EdgeInsets.only(bottom: 6),
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: p.PdfColors.grey300))),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(reportTitle, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13, color: p.PdfColors.blue900)),
                    pw.Text('Date Range: $sDateFormatted to $eDateFormatted ${sessionChunks.length > 1 ? "| Table ${chunkIdx + 1} of ${sessionChunks.length} (Sessions $startIdx-$endIdx)" : ""}', style: const pw.TextStyle(fontSize: 9, color: p.PdfColors.grey700)),
                  ],
                ),
                pw.Text('Generated: ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}', style: const pw.TextStyle(fontSize: 8, color: p.PdfColors.grey600)),
              ],
            ),
          ),
          footer: (context) => pw.Container(
            margin: const pw.EdgeInsets.only(top: 8),
            alignment: pw.Alignment.centerRight,
            child: pw.Text('Page ${context.pageNumber} of ${context.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: p.PdfColors.grey600)),
          ),
          build: (context) => [
            pw.TableHelper.fromTextArray(
              headers: headers,
              data: tableData,
              headerStyle: pw.TextStyle(color: p.PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 7),
              headerDecoration: const pw.BoxDecoration(color: p.PdfColors.blue800),
              cellStyle: const pw.TextStyle(fontSize: 6.5),
              cellAlignment: pw.Alignment.center,
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
              rowDecoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: p.PdfColors.grey200, width: 0.5))),
            ),
          ],
        ),
      );
    }

    final bytes = await pdf.save();
    final filePrefix = (_downloadIncludeAssessments && (assessments?.isNotEmpty ?? false) && reportMode == 'attendance')
        ? 'attendance_assessments'
        : (reportMode == 'payments' ? 'fees' : (reportMode == 'combined' ? 'master_report' : 'attendance'));
    final sStr = '${startRange.year}-${startRange.month.toString().padLeft(2, '0')}-${startRange.day.toString().padLeft(2, '0')}';
    final eStr = '${endRange.year}-${endRange.month.toString().padLeft(2, '0')}-${endRange.day.toString().padLeft(2, '0')}';
    final fileName = '${filePrefix}_${batchName.replaceAll(RegExp(r'\s+'), '_')}_${sStr}_to_$eStr.pdf';

    final savedPath = await downloadRawBytes(fileName, bytes, 'application/pdf');

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('PDF downloaded: "$fileName" ${savedPath != null ? "($savedPath)" : ""}'),
          backgroundColor: const Color(0xFFDC2626),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  // Active column chips bar
  List<Widget> _buildActiveColumnPills(List<Map<String, dynamic>> customAttrs) {
    final pills = <Widget>[];

    final labels = {
      'name': 'Name',
      'roll_number': 'Roll #',
      'phone': 'Phone',
      'email': 'Email',
      'address': 'Address',
      'dob': 'DOB',
      'rank': 'Level',
      'joining_date': 'Joining Date',
      'plan_name': 'Plan Name',
      'sessions': 'Sessions',
      'present': 'Present',
      'absent': 'Absent',
      'attendance_pct': 'Attendance %',
      'paid_months': 'Paid Months',
      'unpaid_months': 'Unpaid Months',
      'balance_due': 'Balance Due',
    };

    for (final key in _downloadSelectedColumns) {
      String displayLabel = labels[key] ?? key;
      if (key.startsWith('custom_')) {
        displayLabel = key.replaceFirst('custom_', '');
      }

      final isName = key == 'name';
      pills.add(
        Chip(
          label: Text(displayLabel, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
          backgroundColor: isName ? Colors.grey.shade100 : Colors.white,
          side: BorderSide(color: isName ? Colors.grey.shade300 : const Color(0xFFBFDBFE)),
          deleteIcon: isName ? null : const Icon(Icons.close_rounded, size: 14),
          onDeleted: isName
              ? null
              : () {
                  updateState(() {
                    _downloadSelectedColumns.remove(key);
                  });
                },
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
          visualDensity: VisualDensity.compact,
        ),
      );
    }

    return pills;
  }

  // Raw CSV Preview Dialog
  void _showCsvPreviewDialog(String fileName, String content) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.table_view_rounded, color: Color(0xFF1E40AF)),
            const SizedBox(width: 8),
            Expanded(child: Text(fileName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold))),
          ],
        ),
        content: SizedBox(
          width: 600,
          height: 350,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Scrollbar(
              thumbVisibility: true,
              child: SingleChildScrollView(
                scrollDirection: Axis.vertical,
                child: Scrollbar(
                  thumbVisibility: true,
                  notificationPredicate: (notif) => notif.depth == 0,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SelectableText(
                      content,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E40AF), foregroundColor: Colors.white),
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Copy to Clipboard'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: content));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('CSV copied to clipboard.')),
              );
            },
          ),
        ],
      ),
    );
  }

  // ==========================================
  // WIDGET HELPERS
  // ==========================================
  Widget _buildPresetChip(String label, VoidCallback onTap) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
      backgroundColor: Colors.white,
      side: const BorderSide(color: Color(0xFFBFDBFE)),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      onPressed: onTap,
    );
  }

  Widget _buildLegendPill(String code, String label, Color bg, Color border, Color text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4), border: Border.all(color: border)),
          child: Text(code, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: text)),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.blueGrey)),
      ],
    );
  }

  // ==========================================
  // DATE RANGE & DAY EXCLUSION SELECTOR
  // ==========================================
  void _showFlightStyleDateRangeAndSessionPicker(
    BuildContext context,
    void Function(void Function()) updateParentState,
  ) {
    final batchStart = _getBatchStartDate();
    final batchEnd = _getBatchEndDate();

    DateTime? tempStart = _downloadStartDate ?? _effectiveDownloadStartDate;
    DateTime? tempEnd = _downloadEndDate ?? _effectiveDownloadEndDate;
    if (batchStart != null && tempStart.isBefore(batchStart)) {
      tempStart = batchStart;
    }
    if (batchEnd != null && tempEnd.isAfter(batchEnd)) {
      tempEnd = batchEnd;
    }
    if (tempStart.isAfter(tempEnd)) {
      final swap = tempStart;
      tempStart = tempEnd;
      tempEnd = swap;
    }
    tempStart = DateTime(tempStart.year, tempStart.month, tempStart.day);
    tempEnd = DateTime(tempEnd.year, tempEnd.month, tempEnd.day);

    final Set<String> tempExcludedDates = Set<String>.from(_downloadExcludedDates);
    final Set<String> tempExcludedSessionIds = Set<String>.from(_downloadExcludedSessionIds);

    // Active picker target: 'start', 'end', or 'toggle_days'
    String activeTarget = 'start';
    DateTime displayedMonth = DateTime(tempStart.year, tempStart.month, 1);
    if (batchStart != null && displayedMonth.isBefore(DateTime(batchStart.year, batchStart.month, 1))) {
      displayedMonth = DateTime(batchStart.year, batchStart.month, 1);
    }

    // Index all sessions by date 'YYYY-MM-DD'
    final Map<String, List<Map<String, dynamic>>> sessionsByDateKey = {};
    for (final s in _sessions) {
      final sDateStr = s['session_date']?.toString();
      if (sDateStr == null) continue;
      final parsed = DateTime.tryParse(sDateStr);
      if (parsed == null) continue;
      final key = '${parsed.year}-${parsed.month.toString().padLeft(2, '0')}-${parsed.day.toString().padLeft(2, '0')}';
      sessionsByDateKey.putIfAbsent(key, () => []).add(s);
    }

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final curStart = tempStart;
          final curEnd = tempEnd;
          final startDay = curStart != null ? DateTime(curStart.year, curStart.month, curStart.day) : null;
          final endDay = curEnd != null ? DateTime(curEnd.year, curEnd.month, curEnd.day) : null;
          final bool hasRange = startDay != null && endDay != null;

          // Compute included & excluded sessions in current temp range
          int totalSessionsInRange = 0;
          int includedSessionsCount = 0;
          int excludedSessionsCount = 0;

          if (hasRange) {
            for (final s in _sessions) {
              final sDateStr = s['session_date']?.toString();
              if (sDateStr == null) continue;
              final parsed = DateTime.tryParse(sDateStr);
              if (parsed == null) continue;
              final sDay = DateTime(parsed.year, parsed.month, parsed.day);
              if (sDay.isBefore(startDay) || sDay.isAfter(endDay)) continue;

              totalSessionsInRange++;
              final key = '${sDay.year}-${sDay.month.toString().padLeft(2, '0')}-${sDay.day.toString().padLeft(2, '0')}';
              final sId = s['id']?.toString() ?? '';
              if (tempExcludedDates.contains(key) || tempExcludedSessionIds.contains(sId)) {
                excludedSessionsCount++;
              } else {
                includedSessionsCount++;
              }
            }
          }

          // Calendar days for displayedMonth
          final daysInMonth = DateTime(displayedMonth.year, displayedMonth.month + 1, 0).day;
          final firstWeekday = DateTime(displayedMonth.year, displayedMonth.month, 1).weekday % 7; // 0=Sun, 1=Mon...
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
              constraints: const BoxConstraints(maxWidth: 580),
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
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Select Date Range & Custom Days',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                ),
                                Text(
                                  'Pick boundaries, then tap any date inside the range to include or exclude it',
                                  style: TextStyle(fontSize: 11, color: Colors.blueGrey),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 20, color: Colors.blueGrey),
                            onPressed: () => Navigator.pop(ctx),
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
                                          fontStyle: tempStart == null ? FontStyle.italic : FontStyle.normal,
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
                                          fontStyle: tempEnd == null ? FontStyle.italic : FontStyle.normal,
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

                      // Mode Indicator & Hint Banner
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: activeTarget == 'toggle_days' ? Colors.amber.shade50 : const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: activeTarget == 'toggle_days' ? Colors.amber.shade300 : const Color(0xFFBFDBFE),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              activeTarget == 'toggle_days' ? Icons.content_cut_rounded : Icons.info_outline_rounded,
                              size: 15,
                              color: activeTarget == 'toggle_days' ? Colors.amber.shade900 : const Color(0xFF1E40AF),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                tempStart == null
                                    ? 'Tap any calendar date to select your START date.'
                                    : (tempEnd == null
                                        ? 'Tap any calendar date to select your END date.'
                                        : (activeTarget == 'toggle_days'
                                            ? 'Day Toggle Mode: Click any date in the blue range to OMIT or RESTORE it.'
                                            : (activeTarget == 'start'
                                                ? 'Tap any calendar date to change your START date.'
                                                : 'Tap any calendar date to change your END date.'))),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: activeTarget == 'toggle_days' ? Colors.amber.shade900 : const Color(0xFF1E40AF),
                                ),
                              ),
                            ),
                            if (hasRange && activeTarget != 'toggle_days')
                              InkWell(
                                onTap: () => setDlgState(() => activeTarget = 'toggle_days'),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: const Color(0xFF93C5FD)),
                                  ),
                                  child: const Text('Omit Days', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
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

                      // Weekday Headers (S M T W T F S)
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

                      // Month Days Grid (Rows of 7)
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

                                final dateKey = '${currentDay.year}-${currentDay.month.toString().padLeft(2, '0')}-${currentDay.day.toString().padLeft(2, '0')}';
                                final daySessions = sessionsByDateKey[dateKey] ?? [];
                                final bool hasSessions = daySessions.isNotEmpty;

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

                                final bool isExcluded = inRange &&
                                    (tempExcludedDates.contains(dateKey) ||
                                        daySessions.any((s) => tempExcludedSessionIds.contains(s['id']?.toString() ?? '')));

                                // Continuous Range Strip Background
                                BoxDecoration? stripDecor;
                                if (inRange) {
                                  final bg = isExcluded ? const Color(0xFFFEE2E2) : const Color(0xFFDBEAFE);
                                  if (isStart && isEnd) {
                                    stripDecor = BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22));
                                  } else if (isStart || colIdx == 0) {
                                    stripDecor = BoxDecoration(
                                      color: bg,
                                      borderRadius: const BorderRadius.horizontal(left: Radius.circular(22)),
                                    );
                                  } else if (isEnd || colIdx == 6) {
                                    stripDecor = BoxDecoration(
                                      color: bg,
                                      borderRadius: const BorderRadius.horizontal(right: Radius.circular(22)),
                                    );
                                  } else {
                                    stripDecor = BoxDecoration(color: bg);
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
                                                    activeTarget = 'toggle_days';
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
                                                    activeTarget = 'toggle_days';
                                                  }
                                                } else {
                                                  // 'toggle_days' mode or tapping in-range date
                                                  if (inRange) {
                                                    if (isExcluded) {
                                                      tempExcludedDates.remove(dateKey);
                                                      for (final s in daySessions) {
                                                        final sId = s['id']?.toString() ?? '';
                                                        tempExcludedSessionIds.remove(sId);
                                                      }
                                                    } else {
                                                      tempExcludedDates.add(dateKey);
                                                      for (final s in daySessions) {
                                                        final sId = s['id']?.toString() ?? '';
                                                        tempExcludedSessionIds.add(sId);
                                                      }
                                                    }
                                                  } else {
                                                    // Outside range clicked
                                                    if (currentDay.isBefore(tempStart!)) {
                                                      tempStart = currentDay;
                                                    } else if (currentDay.isAfter(tempEnd!)) {
                                                      tempEnd = currentDay;
                                                    }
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
                                                child: Column(
                                                  mainAxisAlignment: MainAxisAlignment.center,
                                                  children: [
                                                    Text(
                                                      '$dayNum',
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        fontWeight: FontWeight.bold,
                                                        color: Colors.white,
                                                      ),
                                                    ),
                                                    if (hasSessions)
                                                      Container(
                                                        width: 4,
                                                        height: 4,
                                                        decoration: const BoxDecoration(
                                                          color: Colors.amberAccent,
                                                          shape: BoxShape.circle,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              )
                                            : Column(
                                                mainAxisAlignment: MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    '$dayNum',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: inRange ? FontWeight.bold : FontWeight.normal,
                                                      color: isDayDisabled
                                                          ? Colors.grey.shade300
                                                          : (isExcluded
                                                              ? Colors.red.shade900
                                                              : (inRange
                                                                  ? const Color(0xFF1E3A8A)
                                                                  : Colors.blueGrey.shade800)),
                                                      decoration: isExcluded ? TextDecoration.lineThrough : null,
                                                      decorationColor: Colors.red.shade900,
                                                      decorationThickness: 2,
                                                    ),
                                                  ),
                                                  if (isExcluded)
                                                    const Text('✕', style: TextStyle(fontSize: 8, color: Colors.red, fontWeight: FontWeight.bold))
                                                  else if (hasSessions)
                                                    Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Container(
                                                          width: 4,
                                                          height: 4,
                                                          decoration: BoxDecoration(
                                                            color: inRange ? const Color(0xFF1E40AF) : Colors.blueGrey,
                                                            shape: BoxShape.circle,
                                                          ),
                                                        ),
                                                        if (daySessions.length > 1) ...[
                                                          const SizedBox(width: 2),
                                                          Text(
                                                            '${daySessions.length}',
                                                            style: TextStyle(
                                                              fontSize: 8,
                                                              fontWeight: FontWeight.bold,
                                                              color: inRange ? const Color(0xFF1E40AF) : Colors.blueGrey,
                                                            ),
                                                          ),
                                                        ],
                                                      ],
                                                    )
                                                  else
                                                    const SizedBox(height: 4),
                                                ],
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
                      const SizedBox(height: 12),

                      // Quick Exclusion Filter Presets inside Dialog
                      if (hasRange)
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text('Filters:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
                            _buildPresetChip('Include All In Range', () {
                              setDlgState(() {
                                tempExcludedDates.clear();
                                tempExcludedSessionIds.clear();
                              });
                            }),
                            _buildPresetChip('Only Days with Sessions', () {
                              setDlgState(() {
                                tempExcludedDates.clear();
                                tempExcludedSessionIds.clear();
                                // Exclude any day in range that has 0 sessions
                                var curr = startDay;
                                while (!curr.isAfter(endDay)) {
                                  final k = '${curr.year}-${curr.month.toString().padLeft(2, '0')}-${curr.day.toString().padLeft(2, '0')}';
                                  if (!sessionsByDateKey.containsKey(k) || sessionsByDateKey[k]!.isEmpty) {
                                    tempExcludedDates.add(k);
                                  }
                                  curr = curr.add(const Duration(days: 1));
                                }
                              });
                            }),
                            _buildPresetChip('Exclude Weekends', () {
                              setDlgState(() {
                                var curr = startDay;
                                while (!curr.isAfter(endDay)) {
                                  if (curr.weekday == DateTime.saturday || curr.weekday == DateTime.sunday) {
                                    final k = '${curr.year}-${curr.month.toString().padLeft(2, '0')}-${curr.day.toString().padLeft(2, '0')}';
                                    tempExcludedDates.add(k);
                                    for (final s in sessionsByDateKey[k] ?? []) {
                                      final sId = s['id']?.toString() ?? '';
                                      if (sId.isNotEmpty) tempExcludedSessionIds.add(sId);
                                    }
                                  }
                                  curr = curr.add(const Duration(days: 1));
                                }
                              });
                            }),
                          ],
                        ),
                      const SizedBox(height: 14),
                      const Divider(height: 1),
                      const SizedBox(height: 12),

                      // Footer Actions
                      Row(
                        children: [
                          TextButton(
                            onPressed: () {
                              setDlgState(() {
                                tempStart = batchStart ?? DateTime.now();
                                tempEnd = batchEnd ?? tempStart;
                                tempExcludedDates.clear();
                                tempExcludedSessionIds.clear();
                                activeTarget = 'start';
                              });
                            },
                            child: const Text('Reset', style: TextStyle(color: Colors.blueGrey, fontWeight: FontWeight.bold)),
                          ),
                          const Spacer(),
                          // Live Counter Badge
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: !hasRange
                                  ? Colors.grey.shade100
                                  : (excludedSessionsCount > 0 ? Colors.amber.shade50 : const Color(0xFFEFF6FF)),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              !hasRange
                                  ? 'Nothing selected'
                                  : (excludedSessionsCount > 0
                                      ? '$includedSessionsCount / $totalSessionsInRange sessions ($excludedSessionsCount omitted)'
                                      : '$includedSessionsCount sessions active'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: !hasRange
                                    ? Colors.blueGrey
                                    : (excludedSessionsCount > 0 ? Colors.amber.shade900 : const Color(0xFF1E40AF)),
                              ),
                            ),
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
                            label: const Text('Done', style: TextStyle(fontWeight: FontWeight.bold)),
                            onPressed: () {
                              if (tempStart == null || tempEnd == null) {
                                updateParentState(() {
                                  _downloadStartDate = null;
                                  _downloadEndDate = null;
                                  _downloadExcludedDates.clear();
                                  _downloadExcludedSessionIds.clear();
                                });
                                Navigator.pop(ctx);
                                return;
                              }
                              if (batchStart != null && tempStart!.isBefore(batchStart)) tempStart = batchStart;
                              if (batchEnd != null && tempEnd!.isAfter(batchEnd)) tempEnd = batchEnd;
                              updateParentState(() {
                                _downloadStartDate = tempStart;
                                _downloadEndDate = tempEnd;
                                _downloadExcludedDates = tempExcludedDates;
                                _downloadExcludedSessionIds = tempExcludedSessionIds;
                              });
                              Navigator.pop(ctx);
                            },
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
}
