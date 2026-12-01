import 'dart:math';
import 'package:flutter/material.dart';
import '../main.dart'; // Access global 'supabase' client

const List<String> _kMonthsShort = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

class BatchAssessmentScreen extends StatefulWidget {
  final Map<String, dynamic> organization;
  final Map<String, dynamic> batch;
  final List<Map<String, dynamic>>? initialStudents;
  final List<Map<String, dynamic>>? dailySessionTemplates;
  final VoidCallback? onAssessmentsChanged;
  final bool isEmbedded;

  const BatchAssessmentScreen({
    super.key,
    required this.organization,
    required this.batch,
    this.initialStudents,
    this.dailySessionTemplates,
    this.onAssessmentsChanged,
    this.isEmbedded = false,
  });

  @override
  State<BatchAssessmentScreen> createState() => _BatchAssessmentScreenState();
}

class _BatchAssessmentScreenState extends State<BatchAssessmentScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _assessments = [];
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _levels = [];

  String _searchQuery = '';
  String _selectedStatusFilter = 'all'; // 'all', 'finalised', 'draft'

  @override
  void initState() {
    super.initState();
    if (widget.initialStudents != null && widget.initialStudents!.isNotEmpty) {
      _students = List<Map<String, dynamic>>.from(widget.initialStudents!);
    }
    _fetchData();
  }

  DateTime? _getBatchStartDate() {
    final s = widget.batch['start_date']?.toString();
    if (s == null) return null;
    return DateTime.tryParse(s);
  }

  DateTime? _getBatchEndDate() {
    final s = widget.batch['end_date']?.toString();
    if (s == null) return null;
    return DateTime.tryParse(s);
  }

  String _formatDate(DateTime d) {
    return '${d.day} ${_kMonthsShort[d.month - 1]} ${d.year}';
  }

  int get _maxDailySessions {
    final count = (widget.batch['daily_sessions_count'] as num?)?.toInt();
    if (count != null && count > 0) return count;
    final tmpls = widget.dailySessionTemplates?.length;
    if (tmpls != null && tmpls > 0) return tmpls;
    return 6; // default standard is 6 slots
  }

  String _getDefaultSessionName(int slotIndex) {
    if (widget.dailySessionTemplates != null &&
        slotIndex - 1 < widget.dailySessionTemplates!.length) {
      final raw = (widget.dailySessionTemplates![slotIndex - 1]['name'] ?? '').toString().trim();
      final clean = _cleanSubjectName(raw);
      if (clean.isNotEmpty && !clean.toLowerCase().startsWith('session #')) {
        return 'S$slotIndex: $clean';
      }
    }
    return 'S$slotIndex';
  }

  String _cleanSubjectName(String raw) {
    return raw
        .replaceAll(RegExp(r'#?\(auto\)|#?\{auto\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'#?\(subject_auto\)|#?\{subject_auto\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'#?\(subject_count\)|#?\{subject_count\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'#?\(sub_auto\)|#?\{sub_auto\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'\(day[^)]*\)|\{day[^}]*\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'\(slot[^)]*\)|\{slot[^}]*\}', caseSensitive: false), '')
        .replaceAll('#', '')
        .trim();
  }

  List<Map<String, dynamic>> _getDefaultGradeTiers() {
    return [
      {'letter': 'O', 'modifier': '', 'min_pct': 90.0, 'max_pct': 100.0},
      {'letter': 'A', 'modifier': '+', 'min_pct': 80.0, 'max_pct': 89.99},
      {'letter': 'A', 'modifier': '', 'min_pct': 70.0, 'max_pct': 79.99},
      {'letter': 'B', 'modifier': '+', 'min_pct': 60.0, 'max_pct': 69.99},
      {'letter': 'B', 'modifier': '', 'min_pct': 50.0, 'max_pct': 59.99},
      {'letter': 'C', 'modifier': '', 'min_pct': 40.0, 'max_pct': 49.99, 'min_is_pass': true},
      {'letter': 'F', 'modifier': '', 'min_pct': 0.0, 'max_pct': 39.99, 'max_is_pass': true},
    ];
  }

  Map<String, dynamic> _computeGradeForPercentage(
    double pct,
    List<Map<String, dynamic>> tiers,
    double failBelowPct,
  ) {
    for (var i = 0; i < tiers.length; i++) {
      final tier = tiers[i];
      final bool isSecondToLast = tiers.length >= 2 && i == tiers.length - 2;
      final bool isLast = tiers.length >= 2 && i == tiers.length - 1;
      final double min = (isSecondToLast && tier['min_is_pass'] == true)
          ? failBelowPct
          : ((tier['min_pct'] as num?)?.toDouble() ?? 0.0);
      final double max = (isLast && tier['max_is_pass'] == true)
          ? failBelowPct
          : ((tier['max_pct'] as num?)?.toDouble() ?? 100.0);

      if (pct >= (min - 0.001) && pct <= (max + 0.001)) {
        final l = (tier['letter'] ?? 'C').toString().trim();
        final m = (tier['modifier'] ?? '').toString().trim();
        final isPassed = pct >= (failBelowPct - 0.001);
        return {
          'grade': '$l$m',
          'is_passed': isPassed,
        };
      }
    }
    final isPassed = pct >= (failBelowPct - 0.001);
    return {
      'grade': isPassed ? 'Pass' : 'Fail',
      'is_passed': isPassed,
    };
  }

  Map<String, dynamic> _evaluateSessionGrade(
    Map<String, dynamic> sess,
    double marks,
    List<Map<String, dynamic>> commonTiers, {
    double? intMarks,
    double? extMarks,
  }) {
    final double sMax = (sess['max_marks'] as num?)?.toDouble() ?? 25.0;
    final double sPass = (sess['passing_marks'] as num?)?.toDouble() ?? 10.0;
    final double sFailPct = sMax > 0 ? (sPass / sMax) * 100.0 : 0.0;
    final double pct = sMax > 0 ? (marks / sMax) * 100.0 : 0.0;

    List<Map<String, dynamic>> tiers = commonTiers;
    if (sess['use_custom_grades'] == true &&
        sess['grade_tiers'] is List &&
        (sess['grade_tiers'] as List).isNotEmpty) {
      tiers = List<Map<String, dynamic>>.from(
        (sess['grade_tiers'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
    }

    final res = _computeGradeForPercentage(pct, tiers, sFailPct);
    bool passed = (res['is_passed'] == true) && (marks >= sPass);
    if (sess['has_internal_external'] == true) {
      final double intPass = (sess['int_pass'] as num?)?.toDouble() ?? 0.0;
      final double extPass = (sess['ext_pass'] as num?)?.toDouble() ?? 0.0;
      if ((intMarks ?? 0.0) < intPass || (extMarks ?? 0.0) < extPass) {
        passed = false;
      }
    }
    return {
      'grade': res['grade'],
      'is_passed': passed,
    };
  }

  Widget _buildBoundaryField({
    required double value,
    required bool canBindPass,
    required bool isBoundToPass,
    required double failBelowPct,
    required String failDisplay,
    required ValueChanged<double> onManualChanged,
    required ValueChanged<bool> onModeChanged,
  }) {
    if (canBindPass && isBoundToPass) {
      return SizedBox(
        height: 32,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: Colors.amber.shade50,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: Colors.amber.shade400),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: 'pass',
              isDense: true,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
              items: [
                DropdownMenuItem(value: 'pass', child: Text('Pass ($failDisplay%)')),
                const DropdownMenuItem(value: 'custom', child: Text('Custom %', style: TextStyle(color: Color(0xFF1E293B), fontWeight: FontWeight.normal))),
              ],
              onChanged: (v) {
                if (v == 'custom') {
                  onModeChanged(false);
                }
              },
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 52,
          height: 32,
          child: TextFormField(
            key: ValueKey('manual_${value.toStringAsFixed(1)}_$isBoundToPass'),
            initialValue: value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(1),
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 12),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              border: OutlineInputBorder(),
            ),
            onChanged: (v) {
              final parsed = double.tryParse(v.trim());
              if (parsed != null) onManualChanged(parsed);
            },
          ),
        ),
        if (canBindPass)
          PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            tooltip: 'Switch to Pass ($failDisplay%)',
            icon: const Icon(Icons.arrow_drop_down_rounded, size: 18, color: Color(0xFF92400E)),
            onSelected: (v) {
              if (v == 'pass') onModeChanged(true);
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'pass',
                child: Text('Use Pass ($failDisplay%)', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF92400E))),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildGradeTiersList({
    required List<Map<String, dynamic>> gradeTiers,
    required double failBelowPct,
    required void Function(VoidCallback fn) setModalState,
  }) {
    const gradeLetters = ['O', 'S', 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'P', 'U'];
    final String failDisplay = failBelowPct == failBelowPct.roundToDouble()
        ? failBelowPct.toStringAsFixed(0)
        : failBelowPct.toStringAsFixed(1);

    return Column(
      children: gradeTiers.asMap().entries.map((entry) {
        final idx = entry.key;
        final tier = entry.value;
        final letter = (tier['letter'] ?? 'A').toString();
        final modifier = (tier['modifier'] ?? '').toString();
        final bool isSecondToLast = gradeTiers.length >= 2 && idx == gradeTiers.length - 2;
        final bool isLast = gradeTiers.length >= 2 && idx == gradeTiers.length - 1;
        final bool minIsPass = isSecondToLast && tier['min_is_pass'] == true;
        final bool maxIsPass = isLast && tier['max_is_pass'] == true;
        final double min = minIsPass ? failBelowPct : ((tier['min_pct'] as num?)?.toDouble() ?? 0.0);
        final double max = maxIsPass ? failBelowPct : ((tier['max_pct'] as num?)?.toDouble() ?? 100.0);

        final bool isPurePass = min >= (failBelowPct - 0.001);
        final bool isPureFail = max <= (failBelowPct + 0.001);
        final String statusLabel = isPurePass ? 'PASS' : (isPureFail ? 'FAIL' : 'PASS ≥$failDisplay%');
        final MaterialColor statusColor = isPurePass ? Colors.green : (isPureFail ? Colors.red : Colors.amber);

        final effectiveLetters = gradeLetters.contains(letter)
            ? gradeLetters
            : [letter, ...gradeLetters];

        return Container(
          key: ObjectKey(tier),
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 72,
                child: DropdownButtonFormField<String>(
                  initialValue: letter,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Grade',
                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    border: OutlineInputBorder(),
                  ),
                  items: effectiveLetters.map((l) {
                    return DropdownMenuItem(
                      value: l,
                      child: Text(l, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) setModalState(() => tier['letter'] = val);
                  },
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 105,
                child: DropdownButtonFormField<String>(
                  initialValue: modifier,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Modifier',
                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: '', child: Text('None', style: TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: '+', child: Text('+ (Plus)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.green), overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: '-', child: Text('- (Minus)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.orange), overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (val) {
                    if (val != null) setModalState(() => tier['modifier'] = val);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 42,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3E8FF),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFDDD6FE)),
                ),
                child: Text(
                  '$letter$modifier',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF7C3AED)),
                ),
              ),
              const SizedBox(width: 10),
              const Text('From ', style: TextStyle(fontSize: 11, color: Colors.blueGrey)),
              _buildBoundaryField(
                value: min,
                canBindPass: isSecondToLast,
                isBoundToPass: minIsPass,
                failBelowPct: failBelowPct,
                failDisplay: failDisplay,
                onManualChanged: (val) => setModalState(() => tier['min_pct'] = val),
                onModeChanged: (bindPass) {
                  setModalState(() {
                    tier['min_is_pass'] = bindPass;
                    if (!bindPass) tier['min_pct'] = failBelowPct;
                  });
                },
              ),
              Text(minIsPass ? '  To ' : ' %  To ', style: const TextStyle(fontSize: 11, color: Colors.blueGrey)),
              _buildBoundaryField(
                value: max,
                canBindPass: isLast,
                isBoundToPass: maxIsPass,
                failBelowPct: failBelowPct,
                failDisplay: failDisplay,
                onManualChanged: (val) => setModalState(() => tier['max_pct'] = val),
                onModeChanged: (bindPass) {
                  setModalState(() {
                    tier['max_is_pass'] = bindPass;
                    if (!bindPass) tier['max_pct'] = failBelowPct;
                  });
                },
              ),
              if (!maxIsPass)
                const Text(' %', style: TextStyle(fontSize: 11, color: Colors.blueGrey)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.shade50,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: statusColor.shade200),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: statusColor.shade800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Colors.red),
                onPressed: gradeTiers.length > 1
                    ? () => setModalState(() => gradeTiers.removeAt(idx))
                    : null,
                tooltip: 'Delete Tier',
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  void _showSessionGradeScaleDialog(
    _SessionSlotDraft slot,
    List<Map<String, dynamic>> commonTiers,
    bool hasInternalExternal,
    VoidCallback onParentUpdate,
  ) {
    final double sMax = hasInternalExternal
        ? ((double.tryParse(slot.intMaxCtrl.text.trim()) ?? 0.0) +
            (double.tryParse(slot.extMaxCtrl.text.trim()) ?? 0.0))
        : (double.tryParse(slot.maxMarksCtrl.text.trim()) ?? 25.0);
    final double sPass = hasInternalExternal
        ? ((double.tryParse(slot.intPassCtrl.text.trim()) ?? 0.0) +
            (double.tryParse(slot.extPassCtrl.text.trim()) ?? 0.0))
        : (double.tryParse(slot.passMarksCtrl.text.trim()) ?? 10.0);
    final double sFailPct = sMax > 0 ? double.parse(((sPass / sMax) * 100.0).toStringAsFixed(2)) : 0.0;
    final String sFailDisplay = sFailPct == sFailPct.roundToDouble()
        ? sFailPct.toStringAsFixed(0)
        : sFailPct.toStringAsFixed(1);

    bool useCustom = slot.useCustomScale;
    List<Map<String, dynamic>> localTiers = (slot.customGradeTiers.isNotEmpty
            ? slot.customGradeTiers
            : commonTiers)
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSubState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3E8FF),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    slot.code,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF7C3AED)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Grading Scale — ${slot.nameCtrl.text.trim().isNotEmpty ? slot.nameCtrl.text.trim() : slot.code}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680, maxHeight: 540),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Paper Pass/Fail Threshold (Auto from this paper's max & pass marks)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.shade200),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.rule_rounded, size: 16, color: Color(0xFF92400E)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  const TextSpan(
                                    text: 'Paper Pass / Fail (Auto): ',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                                  ),
                                  const TextSpan(
                                    text: 'Fail this paper if below ',
                                    style: TextStyle(fontSize: 11, color: Color(0xFF1E293B)),
                                  ),
                                  TextSpan(
                                    text: '$sFailDisplay%',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                                  ),
                                  TextSpan(
                                    text: '  (${sPass.toStringAsFixed(0)} / ${sMax.toStringAsFixed(0)} marks)',
                                    style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade700),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Use Custom Grading Scale for this Paper', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      subtitle: Text(
                        useCustom
                            ? 'This paper uses its own grade percentage ranges below.'
                            : 'Currently inheriting the Common Grading Scale.',
                        style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600),
                      ),
                      activeThumbColor: const Color(0xFF7C3AED),
                      value: useCustom,
                      onChanged: (val) => setSubState(() => useCustom = val),
                    ),

                    if (useCustom) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Text('Custom Grade Tiers', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                          const Spacer(),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.add, size: 14),
                            label: const Text('Add Tier', style: TextStyle(fontSize: 11)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF7C3AED),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                            ),
                            onPressed: () {
                              setSubState(() {
                                localTiers.add({
                                  'letter': 'B',
                                  'modifier': '',
                                  'min_pct': 50.0,
                                  'max_pct': 59.99,
                                  'is_passed': true,
                                });
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _buildGradeTiersList(
                        gradeTiers: localTiers,
                        failBelowPct: sFailPct,
                        setModalState: setSubState,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7C3AED),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () {
                  slot.useCustomScale = useCustom;
                  if (useCustom) {
                    slot.customGradeTiers = localTiers;
                  }
                  onParentUpdate();
                  Navigator.pop(ctx);
                },
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    final batchId = widget.batch['id']?.toString() ?? '';
    final orgId = widget.organization['id']?.toString() ?? '';

    try {
      final results = await Future.wait([
        supabase
            .from('assessments')
            .select('*, assessment_results(*)')
            .eq('batch_id', batchId)
            .order('assessment_date', ascending: false),
        if (_students.isEmpty)
          supabase
              .from('students')
              .select()
              .eq('batch_id', batchId)
              .order('roll_number', ascending: true)
        else
          Future.value(_students),
        supabase
            .from('organization_levels')
            .select()
            .eq('organization_id', orgId)
            .order('level_order', ascending: true),
      ]);

      if (mounted) {
        setState(() {
          _assessments = List<Map<String, dynamic>>.from(results[0] as List);
          _students = List<Map<String, dynamic>>.from(results[1] as List);
          _levels = List<Map<String, dynamic>>.from(results[2] as List);
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching assessment data: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load assessments: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  // ==========================================
  // CREATE / EDIT ASSESSMENT DIALOG
  // ==========================================
  void _showCreateOrEditAssessmentDialog([Map<String, dynamic>? existing]) {
    final isEditing = existing != null;
    final titleController = TextEditingController(text: existing?['title'] ?? '');
    final descController = TextEditingController(text: existing?['description'] ?? '');

    final batchStart = _getBatchStartDate();
    final batchEnd = _getBatchEndDate();

    DateTime selectedDate = existing != null
        ? (DateTime.tryParse(existing['assessment_date']?.toString() ?? '') ?? DateTime.now())
        : (batchStart != null && DateTime.now().isBefore(batchStart)
            ? batchStart
            : (batchEnd != null && DateTime.now().isAfter(batchEnd) ? batchEnd : DateTime.now()));

    String? selectedLevelId = existing?['promotes_to_level_id']?.toString();

    // Parse existing grade tiers & per-paper pass requirement
    List<Map<String, dynamic>> gradeTiers = [];
    bool requirePassEachPaper = true;
    if (existing?['grade_tiers'] != null) {
      final raw = existing!['grade_tiers'];
      if (raw is Map && raw['tiers'] is List) {
        gradeTiers = List<Map<String, dynamic>>.from(
          (raw['tiers'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
        );
        if (raw['require_pass_each_paper'] is bool) {
          requirePassEachPaper = raw['require_pass_each_paper'] as bool;
        }
      } else if (raw is List) {
        gradeTiers = List<Map<String, dynamic>>.from(
          raw.map((e) => Map<String, dynamic>.from(e as Map)),
        );
      }
    }
    if (gradeTiers.isEmpty) {
      gradeTiers = _getDefaultGradeTiers();
    }

    // Prepare session slots drafts (S1 to S_maxDailySessions)
    final int maxSlots = _maxDailySessions;
    final List<_SessionSlotDraft> slotDrafts = [];

    // Parse existing sessions_config
    final List<Map<String, dynamic>> existingSessions = [];
    if (existing?['sessions_config'] != null && existing!['sessions_config'] is List) {
      existingSessions.addAll(
        List<Map<String, dynamic>>.from(
          (existing['sessions_config'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
        ),
      );
    }

    bool hasInternalExternal = existingSessions.any((s) => s['has_internal_external'] == true);

    for (int i = 1; i <= maxSlots; i++) {
      final code = 'S$i';
      Map<String, dynamic>? matchExisting;
      if (existingSessions.isNotEmpty) {
        matchExisting = existingSessions.firstWhere(
          (s) => s['slot'] == i || s['code'] == code,
          orElse: () => {},
        );
      }

      final bool isSelected = isEditing
          ? (matchExisting != null && matchExisting.isNotEmpty)
          : true; // Default all selected for comprehensive multi-paper exams, or user can click 1-session preset

      final hasExistingName = matchExisting != null &&
          matchExisting.containsKey('name') &&
          matchExisting['name'] != null &&
          matchExisting['name'].toString().isNotEmpty;

      final defaultName = hasExistingName
          ? matchExisting['name'].toString()
          : (isEditing && existing['subject'] != null && i == 1 && existingSessions.isEmpty
              ? existing['subject'].toString()
              : _getDefaultSessionName(i));

      final defaultDesc = matchExisting != null ? (matchExisting['description']?.toString() ?? '') : '';
      final defaultMax = (matchExisting != null ? (matchExisting['max_marks'] as num?)?.toDouble() : null) ??
          (isEditing ? ((existing['max_marks'] as num?)?.toDouble() ?? 25.0) : 25.0);
      final defaultPass = (matchExisting != null ? (matchExisting['passing_marks'] as num?)?.toDouble() : null) ??
          (isEditing ? ((existing['passing_marks'] as num?)?.toDouble() ?? 10.0) : 10.0);
      final defaultIntMax = (matchExisting != null ? (matchExisting['int_max'] as num?)?.toDouble() : null) ?? 20.0;
      final defaultIntPass = (matchExisting != null ? (matchExisting['int_pass'] as num?)?.toDouble() : null) ?? 8.0;
      final defaultExtMax = (matchExisting != null ? (matchExisting['ext_max'] as num?)?.toDouble() : null) ?? 80.0;
      final defaultExtPass = (matchExisting != null ? (matchExisting['ext_pass'] as num?)?.toDouble() : null) ?? 28.0;
      final bool useCustom = matchExisting != null && matchExisting['use_custom_grades'] == true;
      final List<Map<String, dynamic>> slotTiers = (matchExisting != null && matchExisting['grade_tiers'] is List)
          ? List<Map<String, dynamic>>.from(
              (matchExisting['grade_tiers'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
            )
          : [];

      slotDrafts.add(
        _SessionSlotDraft(
          slot: i,
          code: code,
          isSelected: isSelected,
          nameCtrl: TextEditingController(text: defaultName),
          descCtrl: TextEditingController(text: defaultDesc),
          maxMarksCtrl: TextEditingController(text: defaultMax.toString().replaceAll('.0', '')),
          passMarksCtrl: TextEditingController(text: defaultPass.toString().replaceAll('.0', '')),
          intMaxCtrl: TextEditingController(text: defaultIntMax.toString().replaceAll('.0', '')),
          intPassCtrl: TextEditingController(text: defaultIntPass.toString().replaceAll('.0', '')),
          extMaxCtrl: TextEditingController(text: defaultExtMax.toString().replaceAll('.0', '')),
          extPassCtrl: TextEditingController(text: defaultExtPass.toString().replaceAll('.0', '')),
          useCustomScale: useCustom,
          customGradeTiers: slotTiers,
        ),
      );
    }

    final firstSelected = slotDrafts.firstWhere(
      (s) => s.isSelected,
      orElse: () => slotDrafts.first,
    );
    final universalMaxCtrl = TextEditingController(text: firstSelected.maxMarksCtrl.text);
    final universalPassCtrl = TextEditingController(text: firstSelected.passMarksCtrl.text);
    final universalIntMaxCtrl = TextEditingController(text: firstSelected.intMaxCtrl.text);
    final universalIntPassCtrl = TextEditingController(text: firstSelected.intPassCtrl.text);
    final universalExtMaxCtrl = TextEditingController(text: firstSelected.extMaxCtrl.text);
    final universalExtPassCtrl = TextEditingController(text: firstSelected.extPassCtrl.text);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final selectedSlots = slotDrafts.where((s) => s.isSelected).toList();
          final int selectedCount = selectedSlots.length;

          // Compute live total max marks, passing marks, and auto pass/fail %
          double liveTotalMax = 0;
          double liveTotalPass = 0;
          for (final s in selectedSlots) {
            if (hasInternalExternal) {
              liveTotalMax += (double.tryParse(s.intMaxCtrl.text.trim()) ?? 0.0) +
                  (double.tryParse(s.extMaxCtrl.text.trim()) ?? 0.0);
              liveTotalPass += (double.tryParse(s.intPassCtrl.text.trim()) ?? 0.0) +
                  (double.tryParse(s.extPassCtrl.text.trim()) ?? 0.0);
            } else {
              liveTotalMax += double.tryParse(s.maxMarksCtrl.text.trim()) ?? 0.0;
              liveTotalPass += double.tryParse(s.passMarksCtrl.text.trim()) ?? 0.0;
            }
          }
          final double failBelowPct = liveTotalMax > 0
              ? double.parse(((liveTotalPass / liveTotalMax) * 100.0).toStringAsFixed(2))
              : 0.0;
          final String failBelowDisplay = failBelowPct == failBelowPct.roundToDouble()
              ? failBelowPct.toStringAsFixed(0)
              : failBelowPct.toStringAsFixed(1);

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            actionsPadding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.assignment_add, color: Color(0xFF1E40AF), size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isEditing ? 'Edit Assessment' : 'Create New Assessment',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20, color: Colors.blueGrey),
                  onPressed: () => Navigator.pop(ctx),
                  tooltip: 'Close',
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780, maxHeight: 680),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ==========================================
                    // 1. BASIC DETAILS: Title, Date, Description
                    // ==========================================
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Assessment Title
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Assessment Title *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                              const SizedBox(height: 6),
                              TextField(
                                controller: titleController,
                                decoration: InputDecoration(
                                  hintText: 'e.g. FA-1 Exam, Unit Test 1, Term 1 Final Exam',
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        // Assessment Date
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Assessment Date *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                              const SizedBox(height: 6),
                              InkWell(
                                onTap: () async {
                                  final now = DateTime.now();
                                  final firstDate = batchStart ?? DateTime(now.year - 1);
                                  final lastDate = batchEnd ?? DateTime(now.year + 2);
                                  final picked = await showDatePicker(
                                    context: ctx,
                                    initialDate: selectedDate.isBefore(firstDate)
                                        ? firstDate
                                        : (selectedDate.isAfter(lastDate) ? lastDate : selectedDate),
                                    firstDate: firstDate,
                                    lastDate: lastDate,
                                  );
                                  if (picked != null) {
                                    setDlgState(() => selectedDate = picked);
                                  }
                                },
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: Colors.grey.shade400),
                                    borderRadius: BorderRadius.circular(8),
                                    color: Colors.white,
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.calendar_today_rounded, size: 15, color: Color(0xFF1E40AF)),
                                      const SizedBox(width: 8),
                                      Text(
                                        _formatDate(selectedDate),
                                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                      ),
                                      const Spacer(),
                                      const Icon(Icons.arrow_drop_down_rounded, color: Colors.grey),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Overall Description / Instructions
                    const Text('Description / Instructions (Optional)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                    const SizedBox(height: 6),
                    TextField(
                      controller: descController,
                      decoration: InputDecoration(
                        hintText: 'e.g. Conducted during regular sessions. Comprehensive exam covering syllabus.',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // ==========================================
                    // 2. SESSION SELECTION (Min 1, Max Daily Sessions)
                    // ==========================================
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.view_agenda_rounded, size: 16, color: Color(0xFF1E40AF)),
                              const SizedBox(width: 6),
                              const Text(
                                'Sessions / Papers for this Test',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                              ),
                              const Spacer(),
                              // Quick Presets
                              TextButton.icon(
                                icon: const Icon(Icons.check_box_outline_blank_rounded, size: 14),
                                label: const Text('Single (S1)', style: TextStyle(fontSize: 11)),
                                onPressed: () {
                                  setDlgState(() {
                                    for (int i = 0; i < slotDrafts.length; i++) {
                                      slotDrafts[i].isSelected = (i == 0);
                                    }
                                  });
                                },
                              ),
                              const SizedBox(width: 4),
                              TextButton.icon(
                                icon: const Icon(Icons.select_all_rounded, size: 14),
                                label: Text('All ($maxSlots Sessions)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                onPressed: () {
                                  setDlgState(() {
                                    for (final s in slotDrafts) {
                                      s.isSelected = true;
                                    }
                                  });
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Choose how many session papers to conduct (Min 1, Max $maxSlots). You can customize the name, syllabus description, and maximum marks for each paper below.',
                            style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600),
                          ),
                          const SizedBox(height: 10),

                          // Slot Selection Toggle Chips
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: slotDrafts.map((slot) {
                              final isSel = slot.isSelected;
                              return FilterChip(
                                label: Text(slot.code, style: const TextStyle(fontSize: 12)),
                                selected: isSel,
                                selectedColor: const Color(0xFF1E40AF),
                                backgroundColor: Colors.white,
                                side: BorderSide(color: isSel ? const Color(0xFF1E40AF) : Colors.grey.shade300),
                                labelStyle: TextStyle(
                                  color: isSel ? Colors.white : const Color(0xFF1E293B),
                                  fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                                ),
                                onSelected: (val) {
                                  if (!val && selectedSlots.length <= 1) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('At least 1 session slot must be selected for the test.')),
                                    );
                                    return;
                                  }
                                  setDlgState(() => slot.isSelected = val);
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 12),

                          // Universal Max & Passing Marks + Internal/External Split Toggle
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFBFDBFE)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.sync_alt_rounded, size: 16, color: Color(0xFF1E40AF)),
                                    const SizedBox(width: 8),
                                    const Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Universal Marks (Apply to All Papers)',
                                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                          ),
                                          Text(
                                            'Changing these updates every paper below automatically',
                                            style: TextStyle(fontSize: 10, color: Color(0xFF3B82F6)),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Text(
                                      'Internal & External',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                                    ),
                                    const SizedBox(width: 4),
                                    Switch(
                                      value: hasInternalExternal,
                                      activeThumbColor: const Color(0xFF1E40AF),
                                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      onChanged: (val) => setDlgState(() => hasInternalExternal = val),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                if (!hasInternalExternal)
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: universalMaxCtrl,
                                          keyboardType: TextInputType.number,
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            filled: true,
                                            fillColor: Colors.white,
                                            labelText: 'Max Marks (All)',
                                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                            border: OutlineInputBorder(),
                                          ),
                                          onChanged: (val) {
                                            setDlgState(() {
                                              for (final s in slotDrafts) {
                                                s.maxMarksCtrl.text = val;
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: universalPassCtrl,
                                          keyboardType: TextInputType.number,
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            filled: true,
                                            fillColor: Colors.white,
                                            labelText: 'Pass Marks (All)',
                                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                            border: OutlineInputBorder(),
                                          ),
                                          onChanged: (val) {
                                            setDlgState(() {
                                              for (final s in slotDrafts) {
                                                s.passMarksCtrl.text = val;
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                    ],
                                  )
                                else
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: universalIntMaxCtrl,
                                          keyboardType: TextInputType.number,
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            filled: true,
                                            fillColor: Colors.white,
                                            labelText: 'Int Max (All)',
                                            contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                            border: OutlineInputBorder(),
                                          ),
                                          onChanged: (val) {
                                            setDlgState(() {
                                              for (final s in slotDrafts) {
                                                s.intMaxCtrl.text = val;
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: universalIntPassCtrl,
                                          keyboardType: TextInputType.number,
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            filled: true,
                                            fillColor: Colors.white,
                                            labelText: 'Int Pass (All)',
                                            contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                            border: OutlineInputBorder(),
                                          ),
                                          onChanged: (val) {
                                            setDlgState(() {
                                              for (final s in slotDrafts) {
                                                s.intPassCtrl.text = val;
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: universalExtMaxCtrl,
                                          keyboardType: TextInputType.number,
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            filled: true,
                                            fillColor: Colors.white,
                                            labelText: 'Ext Max (All)',
                                            contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                            border: OutlineInputBorder(),
                                          ),
                                          onChanged: (val) {
                                            setDlgState(() {
                                              for (final s in slotDrafts) {
                                                s.extMaxCtrl.text = val;
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: universalExtPassCtrl,
                                          keyboardType: TextInputType.number,
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            filled: true,
                                            fillColor: Colors.white,
                                            labelText: 'Ext Pass (All)',
                                            contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                            border: OutlineInputBorder(),
                                          ),
                                          onChanged: (val) {
                                            setDlgState(() {
                                              for (final s in slotDrafts) {
                                                s.extPassCtrl.text = val;
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Selected Slots Configurations List
                          Column(
                            children: slotDrafts.where((s) => s.isSelected).map((slot) {
                              final double pIntMax = double.tryParse(slot.intMaxCtrl.text.trim()) ?? 0.0;
                              final double pIntPass = double.tryParse(slot.intPassCtrl.text.trim()) ?? 0.0;
                              final double pExtMax = double.tryParse(slot.extMaxCtrl.text.trim()) ?? 0.0;
                              final double pExtPass = double.tryParse(slot.extPassCtrl.text.trim()) ?? 0.0;
                              final double pTotMax = pIntMax + pExtMax;
                              final double pTotPass = pIntPass + pExtPass;

                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.grey.shade200),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        // Slot Pill
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEFF6FF),
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(color: const Color(0xFFBFDBFE)),
                                          ),
                                          child: Text(
                                            slot.code,
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF1E40AF)),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        // Paper / Subject Name (Editable)
                                        Expanded(
                                          flex: 3,
                                          child: TextField(
                                            controller: slot.nameCtrl,
                                            decoration: const InputDecoration(
                                              isDense: true,
                                              labelText: 'Paper / Subject Name',
                                              hintText: 'e.g. English, Maths, S1 Theory',
                                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                              border: OutlineInputBorder(),
                                            ),
                                            onChanged: (_) => setDlgState(() {}),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        // Description / Syllabus
                                        Expanded(
                                          flex: 3,
                                          child: TextField(
                                            controller: slot.descCtrl,
                                            decoration: const InputDecoration(
                                              isDense: true,
                                              labelText: 'Syllabus / Notes',
                                              hintText: 'e.g. Chapters 1-4, Grammar',
                                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                              border: OutlineInputBorder(),
                                            ),
                                          ),
                                        ),
                                        if (!hasInternalExternal) ...[
                                          const SizedBox(width: 8),
                                          SizedBox(
                                            width: 95,
                                            child: TextField(
                                              controller: slot.maxMarksCtrl,
                                              keyboardType: TextInputType.number,
                                              decoration: const InputDecoration(
                                                isDense: true,
                                                labelText: 'Max Marks',
                                                hintText: '25',
                                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                                border: OutlineInputBorder(),
                                              ),
                                              onChanged: (_) => setDlgState(() {}),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          SizedBox(
                                            width: 95,
                                            child: TextField(
                                              controller: slot.passMarksCtrl,
                                              keyboardType: TextInputType.number,
                                              decoration: const InputDecoration(
                                                isDense: true,
                                                labelText: 'Pass Marks',
                                                hintText: '10',
                                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                                border: OutlineInputBorder(),
                                              ),
                                              onChanged: (_) => setDlgState(() {}),
                                            ),
                                          ),
                                        ],
                                        const SizedBox(width: 8),
                                        // Per-Paper Grade Scale Button
                                        Tooltip(
                                          message: slot.useCustomScale
                                              ? 'Custom grading scale active for ${slot.code}. Click to edit or reset.'
                                              : 'Using Common Grading Scale. Click to customize for ${slot.code}.',
                                          child: InkWell(
                                            onTap: () => _showSessionGradeScaleDialog(
                                              slot,
                                              gradeTiers,
                                              hasInternalExternal,
                                              () => setDlgState(() {}),
                                            ),
                                            borderRadius: BorderRadius.circular(6),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                                              decoration: BoxDecoration(
                                                color: slot.useCustomScale ? const Color(0xFFF3E8FF) : const Color(0xFFF8FAFC),
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: slot.useCustomScale ? const Color(0xFF7C3AED) : Colors.blueGrey.shade200,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.grade_rounded,
                                                    size: 13,
                                                    color: slot.useCustomScale ? const Color(0xFF7C3AED) : Colors.blueGrey.shade600,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    slot.useCustomScale ? 'Custom' : 'Common',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.bold,
                                                      color: slot.useCustomScale ? const Color(0xFF7C3AED) : Colors.blueGrey.shade700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (hasInternalExternal) ...[
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          const SizedBox(width: 42),
                                          Expanded(
                                            child: TextField(
                                              controller: slot.intMaxCtrl,
                                              keyboardType: TextInputType.number,
                                              decoration: const InputDecoration(
                                                isDense: true,
                                                labelText: 'Int Max',
                                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                                                border: OutlineInputBorder(),
                                              ),
                                              onChanged: (_) => setDlgState(() {}),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: TextField(
                                              controller: slot.intPassCtrl,
                                              keyboardType: TextInputType.number,
                                              decoration: const InputDecoration(
                                                isDense: true,
                                                labelText: 'Int Pass',
                                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                                                border: OutlineInputBorder(),
                                              ),
                                              onChanged: (_) => setDlgState(() {}),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: TextField(
                                              controller: slot.extMaxCtrl,
                                              keyboardType: TextInputType.number,
                                              decoration: const InputDecoration(
                                                isDense: true,
                                                labelText: 'Ext Max',
                                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                                                border: OutlineInputBorder(),
                                              ),
                                              onChanged: (_) => setDlgState(() {}),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: TextField(
                                              controller: slot.extPassCtrl,
                                              keyboardType: TextInputType.number,
                                              decoration: const InputDecoration(
                                                isDense: true,
                                                labelText: 'Ext Pass',
                                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                                                border: OutlineInputBorder(),
                                              ),
                                              onChanged: (_) => setDlgState(() {}),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFEFF6FF),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              'Total: ${pTotMax.toStringAsFixed(0)} (Pass ${pTotPass.toStringAsFixed(0)})',
                                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            }).toList(),
                          ),

                          // Live Summary Indicator
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.info_outline_rounded, size: 15, color: Color(0xFF1E40AF)),
                                const SizedBox(width: 6),
                                Text(
                                  'Test Summary: $selectedCount Paper${selectedCount > 1 ? "s" : ""} Selected  •  Total Maximum Marks: ${liveTotalMax.toStringAsFixed(0)}  •  Total Passing Marks: ${liveTotalPass.toStringAsFixed(0)}',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // ==========================================
                    // 3. CUSTOM GRADING SCALE & PASS/FAIL CRITERIA
                    // ==========================================
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.grade_rounded, size: 16, color: Color(0xFF7C3AED)),
                              const SizedBox(width: 6),
                              const Text(
                                'Grading Scale & Pass/Fail Criteria',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                              ),
                              const Spacer(),
                              // Reset Scale Button
                              TextButton.icon(
                                icon: const Icon(Icons.refresh_rounded, size: 14),
                                label: const Text('Reset to Standard', style: TextStyle(fontSize: 11)),
                                onPressed: () {
                                  setDlgState(() {
                                    gradeTiers = _getDefaultGradeTiers();
                                  });
                                },
                              ),
                              const SizedBox(width: 4),
                              // Add Tier Button
                              ElevatedButton.icon(
                                icon: const Icon(Icons.add, size: 14),
                                label: const Text('Add Tier', style: TextStyle(fontSize: 11)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF7C3AED),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                ),
                                onPressed: () {
                                  setDlgState(() {
                                    gradeTiers.add({
                                      'letter': 'B',
                                      'modifier': '',
                                      'min_pct': 50.0,
                                      'max_pct': 59.99,
                                      'is_passed': true,
                                    });
                                  });
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Define percentage ranges for letter grades (O, A, B, etc.) with +, -, or none. Define the overall pass/fail percentage threshold.',
                            style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600),
                          ),
                          const SizedBox(height: 10),

                          // Pass/Fail Condition Banner (Auto-calculated from Max & Pass Marks)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                              color: Colors.amber.shade50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.amber.shade200),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.rule_rounded, size: 16, color: Color(0xFF92400E)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      children: [
                                        const TextSpan(
                                          text: 'Pass / Fail Threshold (Auto): ',
                                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                                        ),
                                        const TextSpan(
                                          text: 'Fail student if overall score is below ',
                                          style: TextStyle(fontSize: 11, color: Color(0xFF1E293B)),
                                        ),
                                        TextSpan(
                                          text: '$failBelowDisplay%',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                                        ),
                                        TextSpan(
                                          text: '  (${liveTotalPass.toStringAsFixed(0)} / ${liveTotalMax.toStringAsFixed(0)} marks)',
                                          style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade700),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (selectedCount > 1) ...[
                            const SizedBox(height: 6),
                            CheckboxListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                              controlAffinity: ListTileControlAffinity.leading,
                              title: const Text(
                                'Require student to pass every selected paper individually',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                              ),
                              subtitle: Text(
                                'If checked, failing any single paper marks the overall result as FAIL even if total marks are above $failBelowDisplay%.',
                                style: TextStyle(fontSize: 10, color: Colors.blueGrey.shade600),
                              ),
                              value: requirePassEachPaper,
                              onChanged: (val) => setDlgState(() => requirePassEachPaper = val ?? true),
                            ),
                          ],
                          const SizedBox(height: 10),

                          // Grade Tiers Rows (Common Scale)
                          _buildGradeTiersList(
                            gradeTiers: gradeTiers,
                            failBelowPct: failBelowPct,
                            setModalState: setDlgState,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ==========================================
                    // 4. LEVEL / BELT PROMOTION (Optional)
                    // ==========================================
                    if (_levels.isNotEmpty) ...[
                      const Text('Promote to Next Level / Belt (Optional)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String?>(
                        initialValue: selectedLevelId,
                        decoration: InputDecoration(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('None (No level promotion)', style: TextStyle(fontSize: 12))),
                          ..._levels.map((lvl) {
                            return DropdownMenuItem(
                              value: lvl['id']?.toString(),
                              child: Row(
                                children: [
                                  const Icon(Icons.military_tech_rounded, size: 16, color: Color(0xFFD97706)),
                                  const SizedBox(width: 6),
                                  Text(lvl['name'] ?? 'Level', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                ],
                              ),
                            );
                          }),
                        ],
                        onChanged: (val) => setDlgState(() => selectedLevelId = val),
                      ),
                    ],
                  ],
                ),
              ),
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
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () async {
                  final title = titleController.text.trim();
                  if (title.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Please enter an assessment title')),
                    );
                    return;
                  }

                  if (selectedSlots.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Please select at least 1 session slot')),
                    );
                    return;
                  }

                  // Build sessions_config JSON
                  final List<Map<String, dynamic>> sessionsConfigPayload = [];
                  for (final s in selectedSlots) {
                    final name = s.nameCtrl.text.trim().isNotEmpty ? s.nameCtrl.text.trim() : s.code;
                    final double intMax = double.tryParse(s.intMaxCtrl.text.trim()) ?? 20.0;
                    final double intPass = double.tryParse(s.intPassCtrl.text.trim()) ?? 8.0;
                    final double extMax = double.tryParse(s.extMaxCtrl.text.trim()) ?? 80.0;
                    final double extPass = double.tryParse(s.extPassCtrl.text.trim()) ?? 28.0;
                    final double maxM = hasInternalExternal
                        ? (intMax + extMax)
                        : (double.tryParse(s.maxMarksCtrl.text.trim()) ?? 25.0);
                    final double passM = hasInternalExternal
                        ? (intPass + extPass)
                        : (double.tryParse(s.passMarksCtrl.text.trim()) ?? 10.0);
                    sessionsConfigPayload.add({
                      'slot': s.slot,
                      'code': s.code,
                      'name': name,
                      'description': s.descCtrl.text.trim(),
                      'has_internal_external': hasInternalExternal,
                      if (hasInternalExternal) ...{
                        'int_max': intMax,
                        'int_pass': intPass,
                        'ext_max': extMax,
                        'ext_pass': extPass,
                      },
                      'max_marks': maxM,
                      'passing_marks': passM,
                      'use_custom_grades': s.useCustomScale,
                      if (s.useCustomScale) 'grade_tiers': s.customGradeTiers,
                    });
                  }

                  final gradeTiersPayload = {
                    'fail_below': failBelowPct,
                    'require_pass_each_paper': requirePassEachPaper,
                    'tiers': gradeTiers,
                  };

                  // Fallback subject text for backwards compatibility
                  final String subjectSummary = selectedSlots.length == 1
                      ? sessionsConfigPayload.first['name']
                      : 'All Sessions (${selectedSlots.length} Papers)';

                  final payload = {
                    'organization_id': widget.organization['id'],
                    'batch_id': widget.batch['id'],
                    'title': title,
                    'subject': subjectSummary,
                    'description': descController.text.trim().isNotEmpty ? descController.text.trim() : null,
                    'assessment_date': selectedDate.toIso8601String().split('T')[0],
                    'scoring_type': 'numerical_marks',
                    'max_marks': liveTotalMax > 0 ? liveTotalMax : 100.0,
                    'passing_marks': liveTotalPass > 0 ? liveTotalPass : 40.0,
                    'sessions_config': sessionsConfigPayload,
                    'grade_tiers': gradeTiersPayload,
                    'promotes_to_level_id': selectedLevelId,
                  };

                  Navigator.pop(ctx);
                  setState(() => _isLoading = true);

                  try {
                    if (isEditing) {
                      await supabase.from('assessments').update(payload).eq('id', existing['id']);
                    } else {
                      payload['status'] = 'draft';
                      payload['is_finalised'] = false;
                      await supabase.from('assessments').insert(payload);
                    }
                    await _fetchData();
                    widget.onAssessmentsChanged?.call();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(isEditing ? 'Assessment updated successfully!' : 'Assessment created successfully!'),
                          backgroundColor: Colors.green,
                        ),
                      );
                    }
                  } catch (e) {
                    debugPrint('Error saving assessment: $e');
                    if (mounted) {
                      setState(() => _isLoading = false);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Failed to save assessment: $e'), backgroundColor: Colors.red),
                      );
                    }
                  }
                },
                child: Text(isEditing ? 'Update Assessment' : 'Create Assessment', style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  // ==========================================
  // DELETE ASSESSMENT
  // ==========================================
  void _deleteAssessment(Map<String, dynamic> assessment) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Assessment'),
        content: Text('Are you sure you want to delete "${assessment['title']}"? All student scores for this test will also be deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isLoading = true);
              try {
                final id = assessment['id'];
                await supabase.from('assessment_results').delete().eq('assessment_id', id);
                await supabase.from('assessments').delete().eq('id', id);
                await _fetchData();
                widget.onAssessmentsChanged?.call();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Assessment deleted'), backgroundColor: Colors.green),
                  );
                }
              } catch (e) {
                if (mounted) {
                  setState(() => _isLoading = false);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Delete failed: $e'), backgroundColor: Colors.red),
                  );
                }
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TOGGLE FINALISED / CONDUCTED
  // ==========================================
  Future<void> _toggleFinalised(Map<String, dynamic> assessment, bool isFinalised) async {
    try {
      await supabase.from('assessments').update({
        'is_finalised': isFinalised,
        'status': isFinalised ? 'finalised' : 'draft',
      }).eq('id', assessment['id']);

      await _fetchData();
      widget.onAssessmentsChanged?.call();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isFinalised
                ? 'Assessment finalised! Now visible in Attendance & Reports.'
                : 'Assessment reverted to draft mode.'),
            backgroundColor: isFinalised ? Colors.green : Colors.orange,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error toggling assessment status: $e');
    }
  }

  // ==========================================
  // MARKSHEET & GRADING SHEET (FULL MODAL)
  // ==========================================
  void _openGradingSheet(Map<String, dynamic> assessment) {
    final rawResults = List<Map<String, dynamic>>.from(assessment['assessment_results'] ?? []);
    final double overallMaxMarks = (assessment['max_marks'] as num?)?.toDouble() ?? 100.0;
    final double overallPassMarks = (assessment['passing_marks'] as num?)?.toDouble() ?? 40.0;

    // Parse sessions_config
    List<Map<String, dynamic>> sessions = [];
    if (assessment['sessions_config'] != null && assessment['sessions_config'] is List) {
      sessions = List<Map<String, dynamic>>.from(
        (assessment['sessions_config'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
    }
    // Fallback if legacy single session
    if (sessions.isEmpty) {
      sessions = [
        {
          'slot': 1,
          'code': 'S1',
          'name': assessment['subject'] ?? 'Paper',
          'description': '',
          'max_marks': overallMaxMarks,
          'passing_marks': overallPassMarks,
        }
      ];
    }

    // Parse grade tiers
    List<Map<String, dynamic>> gradeTiers = [];
    double failBelowPct = 40.0;
    bool requirePassEachPaper = true;
    if (assessment['grade_tiers'] != null) {
      final raw = assessment['grade_tiers'];
      if (raw is Map && raw['tiers'] is List) {
        gradeTiers = List<Map<String, dynamic>>.from(
          (raw['tiers'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
        );
        if (raw['fail_below'] != null) {
          failBelowPct = (raw['fail_below'] as num).toDouble();
        }
        if (raw['require_pass_each_paper'] is bool) {
          requirePassEachPaper = raw['require_pass_each_paper'] as bool;
        }
      } else if (raw is List) {
        gradeTiers = List<Map<String, dynamic>>.from(
          raw.map((e) => Map<String, dynamic>.from(e as Map)),
        );
      }
    }
    if (gradeTiers.isEmpty) {
      gradeTiers = _getDefaultGradeTiers();
    }

    // Map studentId -> existing result
    final resultMap = <String, Map<String, dynamic>>{};
    for (final r in rawResults) {
      final sId = r['student_id']?.toString();
      if (sId != null) resultMap[sId] = Map<String, dynamic>.from(r);
    }

    // Controllers map: studentId -> sessionCode -> TextEditingController
    final Map<String, Map<String, TextEditingController>> sessionMarksControllers = {};
    final Map<String, Map<String, TextEditingController>> sessionIntControllers = {};
    final Map<String, Map<String, TextEditingController>> sessionExtControllers = {};
    final Map<String, TextEditingController> remarksControllers = {};

    for (final st in _students) {
      final sId = st['id']?.toString() ?? '';
      final existingResult = resultMap[sId];
      final sessionScores = existingResult?['session_scores'] is Map
          ? Map<String, dynamic>.from(existingResult!['session_scores'] as Map)
          : <String, dynamic>{};

      sessionMarksControllers[sId] = {};
      sessionIntControllers[sId] = {};
      sessionExtControllers[sId] = {};
      for (final sess in sessions) {
        final code = sess['code']?.toString() ?? 'S1';
        dynamic existingMark;
        dynamic existingInt;
        dynamic existingExt;
        if (sessionScores.containsKey(code)) {
          existingMark = sessionScores[code]?['marks'];
          existingInt = sessionScores[code]?['int_marks'];
          existingExt = sessionScores[code]?['ext_marks'];
        } else if (sessions.length == 1 && existingResult?['marks_obtained'] != null) {
          existingMark = existingResult!['marks_obtained'];
        }

        sessionMarksControllers[sId]![code] = TextEditingController(
          text: existingMark != null
              ? existingMark.toString().replaceAll('.00', '').replaceAll('.0', '')
              : '',
        );
        sessionIntControllers[sId]![code] = TextEditingController(
          text: existingInt != null
              ? existingInt.toString().replaceAll('.00', '').replaceAll('.0', '')
              : '',
        );
        sessionExtControllers[sId]![code] = TextEditingController(
          text: existingExt != null
              ? existingExt.toString().replaceAll('.00', '').replaceAll('.0', '')
              : '',
        );
      }

      remarksControllers[sId] = TextEditingController(
        text: existingResult?['teacher_remarks']?.toString() ?? '',
      );
    }

    final ScrollController sheetHScrollCtrl = ScrollController();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          // Re-calculate totals, ranks, percentages, and summary metrics
          final studentTotalMarks = <String, double>{};
          final studentPassedMap = <String, bool>{};
          final studentGradeMap = <String, String>{};
          final studentPaperGrades = <String, Map<String, String>>{};
          final studentPaperPassed = <String, Map<String, bool>>{};

          for (final st in _students) {
            final sId = st['id']?.toString() ?? '';
            final controllers = sessionMarksControllers[sId];
            final intCtrls = sessionIntControllers[sId];
            final extCtrls = sessionExtControllers[sId];
            if (controllers == null) continue;

            double sum = 0;
            bool hasAnyMark = false;
            bool allPapersPassed = true;
            studentPaperGrades[sId] = {};
            studentPaperPassed[sId] = {};

            for (final sess in sessions) {
              final code = sess['code']?.toString() ?? 'S1';
              final bool isIntExt = sess['has_internal_external'] == true;
              if (isIntExt) {
                final iVal = double.tryParse(intCtrls?[code]?.text.trim() ?? '');
                final eVal = double.tryParse(extCtrls?[code]?.text.trim() ?? '');
                if (iVal != null || eVal != null) {
                  final double paperTotal = (iVal ?? 0.0) + (eVal ?? 0.0);
                  sum += paperTotal;
                  hasAnyMark = true;
                  final paperEval = _evaluateSessionGrade(
                    sess,
                    paperTotal,
                    gradeTiers,
                    intMarks: iVal ?? 0.0,
                    extMarks: eVal ?? 0.0,
                  );
                  final bool pPass = paperEval['is_passed'] == true;
                  studentPaperGrades[sId]![code] = paperEval['grade'] as String;
                  studentPaperPassed[sId]![code] = pPass;
                  if (!pPass) allPapersPassed = false;
                }
              } else {
                final txt = controllers[code]?.text.trim() ?? '';
                final val = double.tryParse(txt);
                if (val != null) {
                  sum += val;
                  hasAnyMark = true;
                  final paperEval = _evaluateSessionGrade(sess, val, gradeTiers);
                  final bool pPass = paperEval['is_passed'] == true;
                  studentPaperGrades[sId]![code] = paperEval['grade'] as String;
                  studentPaperPassed[sId]![code] = pPass;
                  if (!pPass) allPapersPassed = false;
                }
              }
            }

            if (hasAnyMark) {
              studentTotalMarks[sId] = sum;
              final pct = overallMaxMarks > 0 ? (sum / overallMaxMarks * 100) : 0.0;
              final gradeRes = _computeGradeForPercentage(pct, gradeTiers, failBelowPct);
              studentGradeMap[sId] = gradeRes['grade'] as String;
              final bool overallPass = (gradeRes['is_passed'] == true) &&
                  (!requirePassEachPaper || allPapersPassed);
              studentPassedMap[sId] = overallPass;
            }
          }

          // Sort for ranking by total marks descending
          final sortedStudentIds = studentTotalMarks.keys.toList()
            ..sort((a, b) => (studentTotalMarks[b] ?? 0).compareTo(studentTotalMarks[a] ?? 0));

          final Map<String, int> rankMap = {};
          int curRank = 1;
          for (var i = 0; i < sortedStudentIds.length; i++) {
            if (i > 0 && (studentTotalMarks[sortedStudentIds[i]] ?? 0) < (studentTotalMarks[sortedStudentIds[i - 1]] ?? 0)) {
              curRank = i + 1;
            }
            rankMap[sortedStudentIds[i]] = curRank;
          }

          final gradedCount = studentTotalMarks.length;
          final totalStudents = _students.length;
          final passCount = studentPassedMap.values.where((p) => p == true).length;
          final failCount = gradedCount - passCount;
          final avgScore = gradedCount > 0
              ? (studentTotalMarks.values.reduce((a, b) => a + b) / gradedCount)
              : 0.0;
          final highMark = gradedCount > 0 ? studentTotalMarks.values.reduce((a, b) => a > b ? a : b) : 0.0;
          final lowMark = gradedCount > 0 ? studentTotalMarks.values.reduce((a, b) => a < b ? a : b) : 0.0;
          final isFinalised = assessment['is_finalised'] == true;

          return Dialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Container(
              width: 1200,
              height: 780,
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Marksheet Header
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.fact_check_rounded, color: Color(0xFF1E40AF), size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  '${assessment['title']} — Marksheet',
                                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF6FF),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: const Color(0xFFBFDBFE)),
                                  ),
                                  child: Text(
                                    '${sessions.length} Paper${sessions.length > 1 ? "s" : ""}',
                                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Date: ${assessment['assessment_date']}  •  Total Max Marks: $overallMaxMarks  •  Pass Mark: $overallPassMarks (${failBelowPct.toStringAsFixed(0)}%)',
                              style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade700),
                            ),
                          ],
                        ),
                      ),
                      // Finalised status badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: isFinalised ? Colors.green.shade50 : Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: isFinalised ? Colors.green.shade300 : Colors.amber.shade300),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(isFinalised ? Icons.check_circle_rounded : Icons.pending_rounded,
                                size: 14, color: isFinalised ? Colors.green.shade800 : Colors.amber.shade900),
                            const SizedBox(width: 6),
                            Text(
                              isFinalised ? 'Finalised & Published' : 'Draft / In Progress',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isFinalised ? Colors.green.shade900 : Colors.amber.shade900,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close_rounded),
                        tooltip: 'Close without saving',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 2. Real-time Summary KPI Bar
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.blueGrey.shade100),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildSheetKpi('Graded Progress', '$gradedCount / $totalStudents', Icons.people_alt_rounded, const Color(0xFF1E40AF)),
                        _buildSheetKpi('Class Average', gradedCount > 0 ? '${avgScore.toStringAsFixed(1)} / $overallMaxMarks (${(avgScore / overallMaxMarks * 100).toStringAsFixed(0)}%)' : '-', Icons.analytics_rounded, const Color(0xFF0F766E)),
                        _buildSheetKpi('Passed / Failed', gradedCount > 0 ? '$passCount Pass • $failCount Fail' : '-', Icons.verified_rounded, Colors.green.shade700),
                        _buildSheetKpi('Highest Score', gradedCount > 0 ? '${highMark.toStringAsFixed(1)} / $overallMaxMarks' : '-', Icons.trending_up_rounded, const Color(0xFF7C3AED)),
                        _buildSheetKpi('Lowest Score', gradedCount > 0 ? '${lowMark.toStringAsFixed(1)} / $overallMaxMarks' : '-', Icons.trending_down_rounded, Colors.blueGrey.shade700),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 3. Marksheet Table (Horizontally Scrollable Matrix)
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: ScrollbarTheme(
                          data: ScrollbarThemeData(
                            thumbColor: WidgetStateProperty.all(const Color(0xFF64748B)),
                            trackColor: WidgetStateProperty.all(const Color(0xFFE2E8F0)),
                            trackVisibility: WidgetStateProperty.all(true),
                            thickness: WidgetStateProperty.all(8.0),
                            radius: const Radius.circular(6),
                          ),
                          child: Scrollbar(
                            controller: sheetHScrollCtrl,
                            thumbVisibility: true,
                            child: SingleChildScrollView(
                            controller: sheetHScrollCtrl,
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.only(bottom: 10),
                            child: SizedBox(
                              width: 240.0 +
                                  sessions.fold<double>(
                                    0.0,
                                    (acc, s) => acc + (s['has_internal_external'] == true ? 215.0 : 145.0),
                                  ) +
                                  555.0 +
                                  32.0,
                            child: Column(
                              children: [
                                // Table Header Row
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                  color: const Color(0xFFF1F5F9),
                                  child: Row(
                                    children: [
                                      const SizedBox(width: 60, child: Text('Roll #', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF1E293B)))),
                                      const SizedBox(width: 180, child: Text('Student Name', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF1E293B)))),
                                      // Dynamic Session Paper Columns
                                      ...sessions.map((sess) {
                                        final code = sess['code'] ?? 'S1';
                                        final name = sess['name'] ?? code;
                                        final max = sess['max_marks'] ?? 25;
                                        final pass = sess['passing_marks'] ?? 10;
                                        final isCustom = sess['use_custom_grades'] == true;
                                        final isIntExt = sess['has_internal_external'] == true;
                                        return SizedBox(
                                          width: isIntExt ? 215.0 : 145.0,
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF1E40AF)), overflow: TextOverflow.ellipsis),
                                              Text(
                                                isIntExt
                                                    ? 'Int ${sess['int_max'] ?? 20} + Ext ${sess['ext_max'] ?? 80} (Tot $max)${isCustom ? ' ★' : ''}'
                                                    : 'Max: $max • Pass: $pass${isCustom ? ' ★' : ''}',
                                                style: TextStyle(fontSize: 10, color: isCustom ? const Color(0xFF7C3AED) : Colors.blueGrey.shade600),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ),
                                        );
                                      }),
                                      const SizedBox(width: 105, child: Text('Total Marks', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF1E293B)))),
                                      const SizedBox(width: 75, child: Text('Percentage', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF1E293B)))),
                                      const SizedBox(width: 65, child: Text('Grade', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF1E293B)))),
                                      const SizedBox(width: 75, child: Text('Result', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF1E293B)))),
                                      const SizedBox(width: 55, child: Text('Rank', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF1E293B)))),
                                      const SizedBox(width: 180, child: Text('Teacher Remarks', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF1E293B)))),
                                    ],
                                  ),
                                ),
                                const Divider(height: 1),
                                // Students Rows
                                Expanded(
                                  child: ListView.separated(
                                    itemCount: _students.length,
                                    separatorBuilder: (c, i) => const Divider(height: 1),
                                    itemBuilder: (context, idx) {
                                      final st = _students[idx];
                                      final sId = st['id']?.toString() ?? '';
                                      final roll = st['roll_number']?.toString() ?? '-';
                                      final name = st['full_name']?.toString() ?? 'Student';
                                      final rank = rankMap[sId];

                                      final tot = studentTotalMarks[sId];
                                      final bool isGraded = tot != null;
                                      final bool isPassed = studentPassedMap[sId] == true;
                                      final String grade = studentGradeMap[sId] ?? '-';
                                      final double pct = isGraded && overallMaxMarks > 0 ? (tot / overallMaxMarks * 100) : 0.0;

                                      return Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                                        color: idx.isEven ? Colors.white : const Color(0xFFF9FAFB),
                                        child: Row(
                                          children: [
                                            // Roll #
                                            SizedBox(
                                              width: 60,
                                              child: Text(
                                                roll,
                                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF1E40AF)),
                                              ),
                                            ),
                                            // Student Avatar & Name
                                            SizedBox(
                                              width: 180,
                                              child: Row(
                                                children: [
                                                  CircleAvatar(
                                                    radius: 13,
                                                    backgroundColor: Colors.blueGrey.shade100,
                                                    child: Text(
                                                      name.isNotEmpty ? name[0].toUpperCase() : 'S',
                                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      name,
                                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            // Dynamic Session Inputs
                                            ...sessions.map((sess) {
                                              final code = sess['code'] ?? 'S1';
                                              final maxM = sess['max_marks'] ?? 25;
                                              final isIntExt = sess['has_internal_external'] == true;
                                              final ctrl = sessionMarksControllers[sId]?[code];
                                              final intCtrl = sessionIntControllers[sId]?[code];
                                              final extCtrl = sessionExtControllers[sId]?[code];
                                              final pGrade = studentPaperGrades[sId]?[code];
                                              final pPassed = studentPaperPassed[sId]?[code] ?? true;

                                              if (isIntExt) {
                                                final intMax = sess['int_max'] ?? 20;
                                                final extMax = sess['ext_max'] ?? 80;
                                                return SizedBox(
                                                  width: 215,
                                                  child: Padding(
                                                    padding: const EdgeInsets.only(right: 12),
                                                    child: Row(
                                                      children: [
                                                        Expanded(
                                                          child: TextField(
                                                            controller: intCtrl,
                                                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                                            decoration: InputDecoration(
                                                              isDense: true,
                                                              hintText: 'Int',
                                                              suffixText: '/$intMax',
                                                              suffixStyle: TextStyle(fontSize: 9, color: Colors.blueGrey.shade400),
                                                              contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                                                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                                                            ),
                                                            onChanged: (_) => setSheetState(() {}),
                                                          ),
                                                        ),
                                                        const SizedBox(width: 4),
                                                        Expanded(
                                                          child: TextField(
                                                            controller: extCtrl,
                                                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                                            decoration: InputDecoration(
                                                              isDense: true,
                                                              hintText: 'Ext',
                                                              suffixText: '/$extMax',
                                                              suffixStyle: TextStyle(fontSize: 9, color: Colors.blueGrey.shade400),
                                                              contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                                                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                                                            ),
                                                            onChanged: (_) => setSheetState(() {}),
                                                          ),
                                                        ),
                                                        if (pGrade != null) ...[
                                                          const SizedBox(width: 4),
                                                          Container(
                                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                                                            decoration: BoxDecoration(
                                                              color: pPassed ? Colors.green.shade50 : Colors.red.shade50,
                                                              borderRadius: BorderRadius.circular(4),
                                                              border: Border.all(color: pPassed ? Colors.green.shade300 : Colors.red.shade300),
                                                            ),
                                                            child: Text(
                                                              pGrade,
                                                              style: TextStyle(
                                                                fontSize: 10,
                                                                fontWeight: FontWeight.bold,
                                                                color: pPassed ? Colors.green.shade800 : Colors.red.shade800,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                  ),
                                                );
                                              }

                                              return SizedBox(
                                                width: 145,
                                                child: Padding(
                                                  padding: const EdgeInsets.only(right: 12),
                                                  child: Row(
                                                    children: [
                                                      Expanded(
                                                        child: TextField(
                                                          controller: ctrl,
                                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                                          decoration: InputDecoration(
                                                            isDense: true,
                                                            hintText: '0',
                                                            suffixText: '/$maxM',
                                                            suffixStyle: TextStyle(fontSize: 10, color: Colors.blueGrey.shade400),
                                                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                                                          ),
                                                          onChanged: (_) => setSheetState(() {}),
                                                        ),
                                                      ),
                                                      if (pGrade != null) ...[
                                                        const SizedBox(width: 4),
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                                                          decoration: BoxDecoration(
                                                            color: pPassed ? Colors.green.shade50 : Colors.red.shade50,
                                                            borderRadius: BorderRadius.circular(4),
                                                            border: Border.all(color: pPassed ? Colors.green.shade300 : Colors.red.shade300),
                                                          ),
                                                          child: Text(
                                                            pGrade,
                                                            style: TextStyle(
                                                              fontSize: 10,
                                                              fontWeight: FontWeight.bold,
                                                              color: pPassed ? Colors.green.shade800 : Colors.red.shade800,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                ),
                                              );
                                            }),
                                            // Total Marks
                                            SizedBox(
                                              width: 105,
                                              child: Text(
                                                isGraded ? '${tot.toStringAsFixed(1)} / $overallMaxMarks' : '-',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                  color: isGraded ? const Color(0xFF0F172A) : Colors.blueGrey,
                                                ),
                                              ),
                                            ),
                                            // Percentage
                                            SizedBox(
                                              width: 75,
                                              child: Text(
                                                isGraded ? '${pct.toStringAsFixed(1)}%' : '-',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                  color: isGraded
                                                      ? (isPassed ? const Color(0xFF0F766E) : Colors.red.shade700)
                                                      : Colors.blueGrey,
                                                ),
                                              ),
                                            ),
                                            // Grade Badge
                                            SizedBox(
                                              width: 65,
                                              child: isGraded
                                                  ? Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: const Color(0xFFF3E8FF),
                                                        borderRadius: BorderRadius.circular(4),
                                                        border: Border.all(color: const Color(0xFFDDD6FE)),
                                                      ),
                                                      child: Text(
                                                        grade,
                                                        textAlign: TextAlign.center,
                                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF7C3AED)),
                                                      ),
                                                    )
                                                  : const Text('-', style: TextStyle(color: Colors.blueGrey)),
                                            ),
                                            // Result (PASS / FAIL)
                                            SizedBox(
                                              width: 75,
                                              child: isGraded
                                                  ? Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: isPassed ? Colors.green.shade50 : Colors.red.shade50,
                                                        borderRadius: BorderRadius.circular(4),
                                                        border: Border.all(color: isPassed ? Colors.green.shade300 : Colors.red.shade300),
                                                      ),
                                                      child: Text(
                                                        isPassed ? 'PASS' : 'FAIL',
                                                        textAlign: TextAlign.center,
                                                        style: TextStyle(
                                                          fontSize: 10,
                                                          fontWeight: FontWeight.bold,
                                                          color: isPassed ? Colors.green.shade800 : Colors.red.shade800,
                                                        ),
                                                      ),
                                                    )
                                                  : const Text('-', style: TextStyle(color: Colors.blueGrey)),
                                            ),
                                            // Rank
                                            SizedBox(
                                              width: 55,
                                              child: rank != null
                                                  ? Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: rank == 1
                                                            ? const Color(0xFFFEF3C7)
                                                            : (rank <= 3 ? const Color(0xFFEFF6FF) : Colors.grey.shade100),
                                                        borderRadius: BorderRadius.circular(4),
                                                      ),
                                                      child: Text(
                                                        '#$rank',
                                                        textAlign: TextAlign.center,
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          fontWeight: FontWeight.bold,
                                                          color: rank == 1
                                                              ? const Color(0xFFB45309)
                                                              : (rank <= 3 ? const Color(0xFF1E40AF) : Colors.blueGrey.shade800),
                                                        ),
                                                      ),
                                                    )
                                                  : const Text('-', style: TextStyle(color: Colors.blueGrey)),
                                            ),
                                            // Remarks
                                            SizedBox(
                                              width: 180,
                                              child: TextField(
                                                controller: remarksControllers[sId],
                                                decoration: const InputDecoration(
                                                  isDense: true,
                                                  hintText: 'e.g. Excellent, Needs work',
                                                  contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                                  border: OutlineInputBorder(),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
                  const SizedBox(height: 16),

                  // 4. Action Buttons Footer
                  Row(
                    children: [
                      // Quick fill full marks helper
                      OutlinedButton.icon(
                        icon: const Icon(Icons.flash_on_rounded, size: 14),
                        label: const Text('Auto-fill Demo Marks', style: TextStyle(fontSize: 11)),
                        onPressed: () {
                          final rng = Random();
                          setSheetState(() {
                            for (var idx = 0; idx < _students.length; idx++) {
                              final st = _students[idx];
                              final sId = st['id']?.toString() ?? '';
                              // Give each student a realistic baseline band (topper, average, struggling)
                              final double baseFactor = (idx % 7 == 0)
                                  ? 0.86
                                  : ((idx % 6 == 5) ? 0.30 : (0.50 + rng.nextDouble() * 0.35));
                              for (final sess in sessions) {
                                final code = sess['code'] ?? 'S1';
                                final double jitter = (rng.nextDouble() - 0.5) * 0.22;
                                final double ratio = (baseFactor + jitter).clamp(0.10, 0.99);
                                if (sess['has_internal_external'] == true) {
                                  final iMax = (sess['int_max'] as num?)?.toDouble() ?? 20.0;
                                  final eMax = (sess['ext_max'] as num?)?.toDouble() ?? 80.0;
                                  final iScore = (iMax * (ratio + (rng.nextDouble() - 0.5) * 0.1).clamp(0.1, 1.0)).roundToDouble();
                                  final eScore = (eMax * ratio).roundToDouble();
                                  sessionIntControllers[sId]?[code]?.text = iScore.clamp(0.0, iMax).toStringAsFixed(0);
                                  sessionExtControllers[sId]?[code]?.text = eScore.clamp(0.0, eMax).toStringAsFixed(0);
                                } else {
                                  final max = (sess['max_marks'] as num?)?.toDouble() ?? 25.0;
                                  final score = (max * ratio).roundToDouble();
                                  sessionMarksControllers[sId]?[code]?.text = score.clamp(0.0, max).toStringAsFixed(0);
                                }
                              }
                            }
                          });
                        },
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 8),
                      // Save Draft Button
                      ElevatedButton.icon(
                        icon: const Icon(Icons.save_rounded, size: 16),
                        label: const Text('Save Draft'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1E40AF),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () async {
                          await _saveAssessmentResults(
                            assessmentId: assessment['id'],
                            overallMaxMarks: overallMaxMarks,
                            overallPassMarks: overallPassMarks,
                            sessions: sessions,
                            gradeTiers: gradeTiers,
                            failBelowPct: failBelowPct,
                            sessionMarksControllers: sessionMarksControllers,
                            sessionIntControllers: sessionIntControllers,
                            sessionExtControllers: sessionExtControllers,
                            remarksControllers: remarksControllers,
                            rankMap: rankMap,
                            studentPassedMap: studentPassedMap,
                            studentGradeMap: studentGradeMap,
                            studentTotalMarks: studentTotalMarks,
                            markFinalised: isFinalised,
                          );
                          if (mounted && sheetContext.mounted) {
                            Navigator.pop(sheetContext);
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      // Finalise Assessment Button
                      ElevatedButton.icon(
                        icon: Icon(isFinalised ? Icons.lock_open_rounded : Icons.verified_rounded, size: 16),
                        label: Text(isFinalised ? 'Reopen as Draft' : 'Save & Finalise Assessment'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isFinalised ? Colors.orange.shade800 : Colors.green.shade700,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () async {
                          await _saveAssessmentResults(
                            assessmentId: assessment['id'],
                            overallMaxMarks: overallMaxMarks,
                            overallPassMarks: overallPassMarks,
                            sessions: sessions,
                            gradeTiers: gradeTiers,
                            failBelowPct: failBelowPct,
                            sessionMarksControllers: sessionMarksControllers,
                            sessionIntControllers: sessionIntControllers,
                            sessionExtControllers: sessionExtControllers,
                            remarksControllers: remarksControllers,
                            rankMap: rankMap,
                            studentPassedMap: studentPassedMap,
                            studentGradeMap: studentGradeMap,
                            studentTotalMarks: studentTotalMarks,
                            markFinalised: !isFinalised,
                          );
                          if (mounted && sheetContext.mounted) {
                            Navigator.pop(sheetContext);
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
      ),
    );
  }

  Widget _buildSheetKpi(String label, String value, IconData icon, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 10, color: Colors.blueGrey, fontWeight: FontWeight.bold)),
            Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ],
    );
  }

  Future<void> _saveAssessmentResults({
    required String assessmentId,
    required double overallMaxMarks,
    required double overallPassMarks,
    required List<Map<String, dynamic>> sessions,
    required List<Map<String, dynamic>> gradeTiers,
    required double failBelowPct,
    required Map<String, Map<String, TextEditingController>> sessionMarksControllers,
    required Map<String, Map<String, TextEditingController>> sessionIntControllers,
    required Map<String, Map<String, TextEditingController>> sessionExtControllers,
    required Map<String, TextEditingController> remarksControllers,
    required Map<String, int> rankMap,
    required Map<String, bool> studentPassedMap,
    required Map<String, String> studentGradeMap,
    required Map<String, double> studentTotalMarks,
    required bool markFinalised,
  }) async {
    setState(() => _isLoading = true);

    try {
      final orgId = widget.organization['id'];
      final List<Map<String, dynamic>> upsertList = [];

      for (final st in _students) {
        final sId = st['id']?.toString() ?? '';
        final remarks = remarksControllers[sId]?.text.trim() ?? '';
        final double? tot = studentTotalMarks[sId];

        // Prepare session_scores map
        final Map<String, dynamic> sessionScoresPayload = {};
        final controllers = sessionMarksControllers[sId];
        final intCtrls = sessionIntControllers[sId];
        final extCtrls = sessionExtControllers[sId];
        bool hasAnyMark = false;

        if (controllers != null) {
          for (final sess in sessions) {
            final code = sess['code'] ?? 'S1';
            final max = (sess['max_marks'] as num?)?.toDouble() ?? 25.0;
            if (sess['has_internal_external'] == true) {
              final iVal = double.tryParse(intCtrls?[code]?.text.trim() ?? '');
              final eVal = double.tryParse(extCtrls?[code]?.text.trim() ?? '');
              if (iVal != null || eVal != null) {
                hasAnyMark = true;
                final double paperTotal = (iVal ?? 0.0) + (eVal ?? 0.0);
                final paperEval = _evaluateSessionGrade(
                  sess,
                  paperTotal,
                  gradeTiers,
                  intMarks: iVal ?? 0.0,
                  extMarks: eVal ?? 0.0,
                );
                sessionScoresPayload[code] = {
                  'name': sess['name'] ?? code,
                  'marks': paperTotal,
                  'max': max,
                  'int_marks': iVal ?? 0.0,
                  'int_max': (sess['int_max'] as num?)?.toDouble() ?? 20.0,
                  'ext_marks': eVal ?? 0.0,
                  'ext_max': (sess['ext_max'] as num?)?.toDouble() ?? 80.0,
                  'grade': paperEval['grade'],
                  'is_passed': paperEval['is_passed'],
                };
              }
            } else {
              final txt = controllers[code]?.text.trim() ?? '';
              final val = double.tryParse(txt);
              if (val != null) {
                hasAnyMark = true;
                final paperEval = _evaluateSessionGrade(sess, val, gradeTiers);
                sessionScoresPayload[code] = {
                  'name': sess['name'] ?? code,
                  'marks': val,
                  'max': max,
                  'grade': paperEval['grade'],
                  'is_passed': paperEval['is_passed'],
                };
              }
            }
          }
        }

        if (hasAnyMark || remarks.isNotEmpty) {
          final isPassed = studentPassedMap[sId] ?? false;
          final rank = rankMap[sId];
          final grade = studentGradeMap[sId];

          upsertList.add({
            'organization_id': orgId,
            'assessment_id': assessmentId,
            'student_id': sId,
            'marks_obtained': tot,
            'letter_grade': grade,
            'is_passed': isPassed,
            'student_rank': rank,
            'teacher_remarks': remarks.isNotEmpty ? remarks : null,
            'session_scores': sessionScoresPayload,
          });
        }
      }

      // Upsert student results
      if (upsertList.isNotEmpty) {
        await supabase.from('assessment_results').upsert(
          upsertList,
          onConflict: 'assessment_id,student_id',
        );
      }

      // Update assessment status
      await supabase.from('assessments').update({
        'is_finalised': markFinalised,
        'status': markFinalised ? 'finalised' : 'conducted',
      }).eq('id', assessmentId);

      await _fetchData();
      widget.onAssessmentsChanged?.call();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(markFinalised
                ? 'Grades saved & assessment finalised!'
                : 'Grades saved successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error saving assessment results: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save grades: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  // ==========================================
  // BUILD MAIN SCREEN
  // ==========================================
  @override
  Widget build(BuildContext context) {
    final batchName = widget.batch['name'] ?? 'Batch';
    final batchStart = _getBatchStartDate();
    final batchEnd = _getBatchEndDate();

    // Filter assessments by title and status ONLY (subject chips deleted as requested)
    final filteredAssessments = _assessments.where((a) {
      // 1. Search filter: matches title, description, or session names
      final q = _searchQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        final title = (a['title'] ?? '').toString().toLowerCase();
        final desc = (a['description'] ?? '').toString().toLowerCase();
        final subject = (a['subject'] ?? '').toString().toLowerCase();
        bool matchesSession = false;
        if (a['sessions_config'] is List) {
          for (final s in (a['sessions_config'] as List)) {
            final sName = (s['name'] ?? '').toString().toLowerCase();
            final sCode = (s['code'] ?? '').toString().toLowerCase();
            if (sName.contains(q) || sCode.contains(q)) {
              matchesSession = true;
              break;
            }
          }
        }
        if (!title.contains(q) && !desc.contains(q) && !subject.contains(q) && !matchesSession) {
          return false;
        }
      }
      // 2. Status filter
      if (_selectedStatusFilter == 'finalised' && a['is_finalised'] != true) return false;
      if (_selectedStatusFilter == 'draft' && a['is_finalised'] == true) return false;

      return true;
    }).toList();

    // Summary KPI calculations
    final totalTests = _assessments.length;
    final finalisedCount = _assessments.where((a) => a['is_finalised'] == true).length;
    double overallMarksSum = 0;
    int overallMarksCount = 0;
    int overallPassCount = 0;

    for (final a in _assessments) {
      final results = List<Map<String, dynamic>>.from(a['assessment_results'] ?? []);
      final max = (a['max_marks'] as num?)?.toDouble() ?? 100.0;
      for (final r in results) {
        final m = (r['marks_obtained'] as num?)?.toDouble();
        if (m != null && max > 0) {
          overallMarksSum += (m / max) * 100;
          overallMarksCount++;
          if (r['is_passed'] == true) overallPassCount++;
        }
      }
    }

    final double overallAvg = overallMarksCount > 0 ? (overallMarksSum / overallMarksCount) : 0.0;
    final double overallPassRate = overallMarksCount > 0 ? (overallPassCount / overallMarksCount * 100) : 0.0;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: widget.isEmbedded
          ? null
          : AppBar(
              backgroundColor: Colors.white,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF1E293B)),
                onPressed: () => Navigator.pop(context),
                tooltip: 'Back to Batch Control Center',
              ),
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '$batchName — Assessments & Grading',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Color(0xFF0F172A)),
                      ),
                      const SizedBox(width: 8),
                      if (batchStart != null && batchEnd != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: Text(
                            '${_formatDate(batchStart)} – ${_formatDate(batchEnd)}',
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                          ),
                        ),
                    ],
                  ),
                  Text(
                    widget.organization['name'] ?? 'Organization',
                    style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600),
                  ),
                ],
              ),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 16.0),
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('New Assessment', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1E40AF),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _showCreateOrEditAssessmentDialog(),
                  ),
                ),
              ],
            ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.isEmbedded) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    '$batchName — Assessments & Grading',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Color(0xFF0F172A)),
                                  ),
                                  const SizedBox(width: 8),
                                  if (batchStart != null && batchEnd != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEFF6FF),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: const Color(0xFFBFDBFE)),
                                      ),
                                      child: Text(
                                        '${_formatDate(batchStart)} – ${_formatDate(batchEnd)}',
                                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                      ),
                                    ),
                                ],
                              ),
                              Text(
                                'Create and finalise tests to record student marks, rank performance, and export combined sheets.',
                                style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade600),
                              ),
                            ],
                          ),
                        ),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('New Assessment', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1E40AF),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: () => _showCreateOrEditAssessmentDialog(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],

                  // 1. KPI Summary Metrics Banner (Never overflows)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildSummaryPill(
                          icon: Icons.assignment_rounded,
                          label: 'Total Tests',
                          value: '$totalTests Tests',
                          color: const Color(0xFF1E40AF),
                          bgColor: const Color(0xFFEFF6FF),
                        ),
                        _buildSummaryPill(
                          icon: Icons.verified_rounded,
                          label: 'Finalised & Conducted',
                          value: '$finalisedCount Tests',
                          color: Colors.green.shade800,
                          bgColor: Colors.green.shade50,
                        ),
                        _buildSummaryPill(
                          icon: Icons.analytics_rounded,
                          label: 'Batch Average',
                          value: overallMarksCount > 0 ? '${overallAvg.toStringAsFixed(1)}%' : 'No scores yet',
                          color: const Color(0xFF0F766E),
                          bgColor: const Color(0xFFCCFBF1),
                        ),
                        _buildSummaryPill(
                          icon: Icons.school_rounded,
                          label: 'Overall Pass Rate',
                          value: overallMarksCount > 0 ? '${overallPassRate.toStringAsFixed(0)}%' : 'No scores yet',
                          color: const Color(0xFF7C3AED),
                          bgColor: const Color(0xFFF3E8FF),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2. Filter & Search Controls Card (Clean, NO static subjects)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        // Left: Search test title
                        SizedBox(
                          width: 320,
                          height: 38,
                          child: TextField(
                            decoration: InputDecoration(
                              hintText: 'Search test title or session...',
                              hintStyle: TextStyle(fontSize: 12, color: Colors.blueGrey.shade400),
                              prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Colors.blueGrey),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear_rounded, size: 16),
                                      onPressed: () => setState(() => _searchQuery = ''),
                                    )
                                  : null,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            onChanged: (val) => setState(() => _searchQuery = val),
                          ),
                        ),
                        // Right: Status Filters
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ChoiceChip(
                              label: const Text('All Status', style: TextStyle(fontSize: 11)),
                              selected: _selectedStatusFilter == 'all',
                              selectedColor: const Color(0xFF1E40AF),
                              labelStyle: TextStyle(color: _selectedStatusFilter == 'all' ? Colors.white : Colors.blueGrey.shade800),
                              onSelected: (val) {
                                if (val) setState(() => _selectedStatusFilter = 'all');
                              },
                            ),
                            const SizedBox(width: 6),
                            ChoiceChip(
                              avatar: Icon(Icons.check_circle_rounded, size: 14, color: _selectedStatusFilter == 'finalised' ? Colors.white : Colors.green.shade700),
                              label: const Text('Finalised', style: TextStyle(fontSize: 11)),
                              selected: _selectedStatusFilter == 'finalised',
                              selectedColor: Colors.green.shade700,
                              labelStyle: TextStyle(color: _selectedStatusFilter == 'finalised' ? Colors.white : Colors.blueGrey.shade800),
                              onSelected: (val) {
                                if (val) setState(() => _selectedStatusFilter = 'finalised');
                              },
                            ),
                            const SizedBox(width: 6),
                            ChoiceChip(
                              avatar: Icon(Icons.pending_actions_rounded, size: 14, color: _selectedStatusFilter == 'draft' ? Colors.white : Colors.orange.shade800),
                              label: const Text('Draft', style: TextStyle(fontSize: 11)),
                              selected: _selectedStatusFilter == 'draft',
                              selectedColor: Colors.orange.shade800,
                              labelStyle: TextStyle(color: _selectedStatusFilter == 'draft' ? Colors.white : Colors.blueGrey.shade800),
                              onSelected: (val) {
                                if (val) setState(() => _selectedStatusFilter = 'draft');
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 3. Assessment Cards List or Empty State
                  if (filteredAssessments.isEmpty)
                    _buildEmptyState()
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: filteredAssessments.length,
                      separatorBuilder: (c, i) => const SizedBox(height: 14),
                      itemBuilder: (ctx, idx) => _buildAssessmentCard(filteredAssessments[idx]),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _buildSummaryPill({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    Color? bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor ?? const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$label: ',
                  style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade700),
                ),
                TextSpan(
                  text: value,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // ASSESSMENT CARD
  // ==========================================
  Widget _buildAssessmentCard(Map<String, dynamic> assessment) {
    final title = assessment['title'] ?? 'Untitled Assessment';
    final desc = assessment['description']?.toString() ?? '';
    final sDateStr = assessment['assessment_date']?.toString() ?? '';
    final sDate = DateTime.tryParse(sDateStr);
    final isFinalised = assessment['is_finalised'] == true;
    final maxMarks = (assessment['max_marks'] as num?)?.toDouble() ?? 100.0;
    final passMarks = (assessment['passing_marks'] as num?)?.toDouble() ?? 40.0;

    // Parse sessions_config
    List<Map<String, dynamic>> sessions = [];
    if (assessment['sessions_config'] != null && assessment['sessions_config'] is List) {
      sessions = List<Map<String, dynamic>>.from(
        (assessment['sessions_config'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
    }

    final results = List<Map<String, dynamic>>.from(assessment['assessment_results'] ?? []);
    final gradedCount = results.where((r) => r['marks_obtained'] != null).length;
    final totalStudents = _students.length;
    final passCount = results.where((r) => r['is_passed'] == true).length;

    double avgMarks = 0;
    if (gradedCount > 0) {
      final sum = results
          .where((r) => r['marks_obtained'] != null)
          .map((r) => (r['marks_obtained'] as num).toDouble())
          .reduce((a, b) => a + b);
      avgMarks = sum / gradedCount;
    }

    final passPct = gradedCount > 0 ? (passCount / gradedCount * 100) : 0.0;

    // Promotion level
    Map<String, dynamic>? promoLevel;
    final promoId = assessment['promotes_to_level_id']?.toString();
    if (promoId != null) {
      promoLevel = _levels.firstWhere(
        (lvl) => lvl['id']?.toString() == promoId,
        orElse: () => {},
      );
    }

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: isFinalised ? Colors.green.shade200 : Colors.grey.shade200, width: isFinalised ? 1.5 : 1.0),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Title, Date, Status Badge, Menu
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.assignment_rounded, size: 20, color: Color(0xFF1E40AF)),
                ),
                const SizedBox(width: 12),
                // Title and Conducted Date
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.calendar_month_rounded, size: 13, color: Colors.blueGrey.shade500),
                          const SizedBox(width: 4),
                          Text(
                            sDate != null ? 'Conducted on ${_formatDate(sDate)}' : sDateStr,
                            style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600),
                          ),
                          if (desc.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Text('• $desc', style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade500)),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                // Finalised Status Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isFinalised ? Colors.green.shade50 : Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: isFinalised ? Colors.green.shade300 : Colors.amber.shade300),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isFinalised ? Icons.check_circle_rounded : Icons.edit_note_rounded,
                        size: 14,
                        color: isFinalised ? Colors.green.shade800 : Colors.amber.shade900,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isFinalised ? 'Finalised & Published' : 'Draft / Ungraded',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isFinalised ? Colors.green.shade900 : Colors.amber.shade900,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Overflow Menu
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded, size: 20, color: Colors.blueGrey),
                  onSelected: (val) {
                    if (val == 'edit') {
                      _showCreateOrEditAssessmentDialog(assessment);
                    } else if (val == 'toggle_final') {
                      _toggleFinalised(assessment, !isFinalised);
                    } else if (val == 'delete') {
                      _deleteAssessment(assessment);
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit_rounded, size: 16),
                          SizedBox(width: 8),
                          Text('Edit Details'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'toggle_final',
                      child: Row(
                        children: [
                          Icon(isFinalised ? Icons.lock_open_rounded : Icons.check_circle_rounded, size: 16),
                          SizedBox(width: 8),
                          Text(isFinalised ? 'Revert to Draft' : 'Mark as Finalised'),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline_rounded, size: 16, color: Colors.red),
                          SizedBox(width: 8),
                          Text('Delete Assessment', style: TextStyle(color: Colors.red)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Sessions / Papers Covered Chips
            if (sessions.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: sessions.map((sess) {
                  final code = sess['code'] ?? 'S1';
                  final name = sess['name'] ?? code;
                  final max = sess['max_marks'] ?? 25;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.blueGrey.shade200),
                    ),
                    child: Text(
                      '$name ($max m)',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
            ],

            // Middle Row: Metrics & Progress Bar
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.blueGrey.shade100),
              ),
              child: Row(
                children: [
                  // Scoring type & Passing criteria
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('CRITERIA', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blueGrey, letterSpacing: 0.5)),
                        const SizedBox(height: 2),
                        Text(
                          'Max: $maxMarks  •  Pass: $passMarks (${(passMarks / maxMarks * 100).toStringAsFixed(0)}%)',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                        ),
                      ],
                    ),
                  ),
                  // Graded progress
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('GRADING PROGRESS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blueGrey, letterSpacing: 0.5)),
                            Text('$gradedCount of $totalStudents graded', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: totalStudents > 0 ? (gradedCount / totalStudents) : 0.0,
                            minHeight: 6,
                            backgroundColor: Colors.blueGrey.shade100,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              gradedCount == totalStudents ? Colors.green : const Color(0xFF1E40AF),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  // Class Average
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('CLASS AVERAGE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blueGrey, letterSpacing: 0.5)),
                        const SizedBox(height: 2),
                        Text(
                          gradedCount > 0 ? '${avgMarks.toStringAsFixed(1)} / $maxMarks (${(avgMarks / maxMarks * 100).toStringAsFixed(0)}%)' : '-',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: gradedCount > 0 ? const Color(0xFF0F766E) : Colors.blueGrey),
                        ),
                      ],
                    ),
                  ),
                  // Pass Rate
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('PASS RATE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blueGrey, letterSpacing: 0.5)),
                        const SizedBox(height: 2),
                        Text(
                          gradedCount > 0 ? '${passPct.toStringAsFixed(0)}% ($passCount Pass)' : '-',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: passPct >= 75 ? Colors.green.shade800 : (passPct >= 50 ? Colors.orange.shade800 : Colors.red.shade800)),
                        ),
                      ],
                    ),
                  ),
                  // Promotes to level badge
                  if (promoLevel != null && promoLevel.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.military_tech_rounded, size: 16, color: Color(0xFFD97706)),
                          const SizedBox(width: 4),
                          Text(
                            'Promotes: ${promoLevel['name'] ?? ''}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Bottom Action Row
            Row(
              children: [
                ElevatedButton.icon(
                  icon: const Icon(Icons.edit_document, size: 16),
                  label: Text(
                    gradedCount == 0 ? 'Enter Grades' : 'Edit Marksheet ($gradedCount Graded)',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1E40AF),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => _openGradingSheet(assessment),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  icon: Icon(isFinalised ? Icons.lock_open_rounded : Icons.check_circle_rounded, size: 16),
                  label: Text(
                    isFinalised ? 'Reopen as Draft' : 'Finalise Assessment',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isFinalised ? Colors.orange.shade800 : Colors.green.shade800,
                    side: BorderSide(color: isFinalised ? Colors.orange.shade400 : Colors.green.shade400),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => _toggleFinalised(assessment, !isFinalised),
                ),
                const Spacer(),
                Text(
                  isFinalised
                      ? '✓ Ready to include in Attendance & Reports'
                      : 'Draft — Finalise to show in Attendance & Reports',
                  style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: isFinalised ? Colors.green.shade800 : Colors.blueGrey.shade600),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // EMPTY STATE
  // ==========================================
  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: const Icon(Icons.assignment_add, size: 48, color: Color(0xFF1E40AF)),
          ),
          const SizedBox(height: 18),
          const Text(
            'No Assessments Created Yet',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Text(
              'Create tests and exams for ${widget.batch['name'] ?? 'this batch'} to record student marks, calculate ranks, and export combined attendance & fee reports.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade600, height: 1.5),
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Create First Assessment', style: TextStyle(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1E40AF),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => _showCreateOrEditAssessmentDialog(),
          ),
        ],
      ),
    );
  }
}

class _SessionSlotDraft {
  final int slot;
  final String code;
  bool isSelected;
  final TextEditingController nameCtrl;
  final TextEditingController descCtrl;
  final TextEditingController maxMarksCtrl;
  final TextEditingController passMarksCtrl;
  final TextEditingController intMaxCtrl;
  final TextEditingController intPassCtrl;
  final TextEditingController extMaxCtrl;
  final TextEditingController extPassCtrl;
  bool useCustomScale;
  List<Map<String, dynamic>> customGradeTiers;

  _SessionSlotDraft({
    required this.slot,
    required this.code,
    required this.isSelected,
    required this.nameCtrl,
    required this.descCtrl,
    required this.maxMarksCtrl,
    required this.passMarksCtrl,
    required this.intMaxCtrl,
    required this.intPassCtrl,
    required this.extMaxCtrl,
    required this.extPassCtrl,
    this.useCustomScale = false,
    List<Map<String, dynamic>>? customGradeTiers,
  }) : customGradeTiers = customGradeTiers ?? [];
}
