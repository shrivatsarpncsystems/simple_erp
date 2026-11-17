import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart'; // Access global 'supabase' client

class BatchControlCenterScreen extends StatefulWidget {
  final Map<String, dynamic> organization;
  final Map<String, dynamic> batch;

  const BatchControlCenterScreen({
    super.key,
    required this.organization,
    required this.batch,
  });

  @override
  State<BatchControlCenterScreen> createState() => _BatchControlCenterScreenState();
}

class _BatchControlCenterScreenState extends State<BatchControlCenterScreen> {
  // Navigation / Active View: 0 = Take Attendance / Active Session, 1 = Add Student / Teacher, 2 = Configure Attendance, 3 = Config Register
  int _activeCard = 0;
  bool _isLoading = true;

  // Batch Configuration Cache
  late Map<String, dynamic> _attendanceConfig;
  late Map<String, dynamic> _registrationConfig;

  // Data Lists
  List<Map<String, dynamic>> _sessions = [];
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _teachers = [];
  List<Map<String, dynamic>> _levels = [];

  // Active Session & Attendance State
  Map<String, dynamic>? _selectedSession;
  final Map<String, String> _tempAttendanceStatus = {}; // student_id -> 'present' / 'absent'
  bool _isAttendanceSaving = false;
  String _studentSearchQuery = '';

  // Explorer Tree Expansion State: "year" -> bool, "year-month" -> bool
  final Map<String, bool> _expandedFolders = {};

  static const List<String> _months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  static const List<String> _monthsShort = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  // Random Password Generator for Student / Teacher credential provisioning
  String _generateRandomPassword([String prefix = 'Pass']) {
    final randNum = Random().nextInt(9000) + 1000;
    const symbols = ['@', '#', '!', '%'];
    final sym = symbols[Random().nextInt(symbols.length)];
    return '$prefix$sym$randNum';
  }

  @override
  void initState() {
    super.initState();
    _initConfigs();
    _fetchBatchData();
  }

  // Get effective attendance configuration for a session (falls back to batch config)
  Map<String, dynamic> _getSessionAttendanceConfig(Map<String, dynamic>? session) {
    if (session != null) {
      final raw = session['attendance_config'];
      if (raw is Map && raw.isNotEmpty) {
        return Map<String, dynamic>.from(raw);
      }
    }
    return Map<String, dynamic>.from(_attendanceConfig);
  }

  // Get inherited configuration for a new session (copies previous class session if available, else batch template)
  Map<String, dynamic> _getInheritedConfigForNewSession() {
    if (_sessions.isNotEmpty) {
      // _sessions is ordered by session_date descending
      final lastSession = _sessions.first;
      final lastRaw = lastSession['attendance_config'];
      if (lastRaw is Map && lastRaw.isNotEmpty) {
        return Map<String, dynamic>.from(lastRaw);
      }
    }
    return Map<String, dynamic>.from(_attendanceConfig);
  }

  // Save session-specific attendance configuration & optionally propagate as future default
  Future<void> _saveSessionAttendanceConfig({
    required Map<String, dynamic> session,
    required Map<String, dynamic> updatedConfig,
    required bool updateBatchDefault,
  }) async {
    final mode = updatedConfig['attendance_mode'] ?? 'physical';
    final meetingUrl = mode == 'physical' ? '' : (updatedConfig['meeting_url'] ?? '');
    if (mode == 'physical') {
      updatedConfig.remove('meeting_url');
      updatedConfig.remove('online_student_ids');
    }

    try {
      // 1. Update session row in Supabase
      await supabase.from('class_sessions').update({
        'attendance_config': updatedConfig,
        'class_mode': mode,
        'meeting_url': meetingUrl,
      }).eq('id', session['id']);

      // 2. If requested, also update batch default so future classes inherit it
      if (updateBatchDefault) {
        await supabase.from('batches').update({
          'attendance_config': updatedConfig,
          'class_mode': mode,
          'online_meeting_url': mode == 'physical' ? null : meetingUrl,
        }).eq('id', widget.batch['id']);
        _attendanceConfig = Map<String, dynamic>.from(updatedConfig);
      }

      if (mounted) {
        setState(() {
          session['attendance_config'] = updatedConfig;
          session['class_mode'] = mode;
          session['meeting_url'] = meetingUrl;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              updateBatchDefault
                  ? 'Format updated for today\'s class & set as default for future sessions! ✅'
                  : 'Format updated for this session! ✅',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update session format: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _initConfigs() {
    final rawAtt = widget.batch['attendance_config'];
    if (rawAtt is Map) {
      _attendanceConfig = Map<String, dynamic>.from(rawAtt);
    } else {
      _attendanceConfig = {
        'attendance_mode': widget.batch['class_mode'] ?? 'physical',
        'displayed_attributes': ['name', 'phone', 'rank'],
        'online_student_ids': <String>[],
      };
    }

    final rawReg = widget.batch['registration_config'];
    if (rawReg is Map) {
      _registrationConfig = Map<String, dynamic>.from(rawReg);
      _registrationConfig.putIfAbsent('collect_rank', () => true);
    } else {
      _registrationConfig = {
        'collect_phone': true,
        'collect_dob': true,
        'collect_address': false,
        'collect_roll_number': false,
        'roll_number_as_id': false,
        'collect_rank': true,
        'custom_attributes': <Map<String, dynamic>>[],
      };
    }
  }

  Future<void> _fetchBatchData() async {
    setState(() => _isLoading = true);
    final batchId = widget.batch['id'];
    final orgId = widget.organization['id'];

    try {
      // 0. Fetch latest Batch info & configs
      final batchData = await supabase.from('batches').select().eq('id', batchId).maybeSingle();
      if (batchData != null) {
        if (batchData['attendance_config'] is Map) {
          _attendanceConfig = Map<String, dynamic>.from(batchData['attendance_config']);
        }
        if (batchData['registration_config'] is Map) {
          _registrationConfig = Map<String, dynamic>.from(batchData['registration_config']);
        }
      }

      // 1. Fetch Sessions
      final sessionsData = await supabase
          .from('class_sessions')
          .select()
          .eq('batch_id', batchId)
          .order('session_date', ascending: false);

      // 2. Fetch Students
      final studentsData = await supabase
          .from('students')
          .select()
          .eq('batch_id', batchId)
          .order('full_name', ascending: true);

      // 3. Fetch Teachers
      final teachersData = await supabase
          .from('batch_teachers')
          .select()
          .eq('batch_id', batchId)
          .order('full_name', ascending: true);

      // 4. Fetch Levels
      final levelsData = await supabase
          .from('organization_levels')
          .select()
          .eq('organization_id', orgId)
          .order('level_order', ascending: true);

      if (mounted) {
        setState(() {
          _sessions = (sessionsData as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _students = (studentsData as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _teachers = (teachersData as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _levels = (levelsData as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _isLoading = false;

          // Select today's session or the latest session if available
          if (_sessions.isNotEmpty && _selectedSession == null) {
            _selectSession(_sessions.first);
          } else if (_selectedSession != null) {
            // Keep selected session updated with latest data
            final match = _sessions.where((s) => s['id'] == _selectedSession!['id']);
            if (match.isNotEmpty) {
              _selectedSession = match.first;
            }
            // Ensure all loaded students have an attendance entry in temp map
            for (final s in _students) {
              final sId = s['id'].toString();
              _tempAttendanceStatus.putIfAbsent(sId, () => 'absent');
            }
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load batch data: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  // Load attendance records for the selected session
  Future<void> _selectSession(Map<String, dynamic> session) async {
    setState(() {
      _selectedSession = session;
      _tempAttendanceStatus.clear();
    });

    try {
      final records = await supabase
          .from('attendance_records')
          .select()
          .eq('batch_id', widget.batch['id'])
          .eq('session_id', session['id']);

      final map = <String, String>{};
      for (final r in records as List) {
        final stId = r['student_id']?.toString();
        final status = r['status']?.toString() ?? 'absent';
        if (stId != null) map[stId] = status;
      }

      if (mounted) {
        setState(() {
          // Initialize any student not in records as absent
          for (final s in _students) {
            final sId = s['id'].toString();
            _tempAttendanceStatus[sId] = map[sId] ?? 'absent';
          }
        });
      }
    } catch (_) {
      // Default all to absent if no records exist yet
      if (mounted) {
        setState(() {
          for (final s in _students) {
            _tempAttendanceStatus[s['id'].toString()] = 'absent';
          }
        });
      }
    }
  }

  // Create a new Class Session (inheriting configuration from previous session or batch defaults)
  Future<void> _createNewSession() async {
    final titleController = TextEditingController(text: 'Untitled');
    final descController = TextEditingController();
    int duration = 60;
    DateTime selectedDate = DateTime.now();

    // 1. Inherit format from previous class session if available, else batch default template
    final inheritedConfig = _getInheritedConfigForNewSession();
    final inheritedMode = (inheritedConfig['attendance_mode'] ?? 'physical').toString();
    final inheritedAttrs = List<String>.from(inheritedConfig['displayed_attributes'] ?? ['name', 'roll_number', 'phone']);

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.add_task_rounded, color: Color(0xFF1E40AF)),
              SizedBox(width: 8),
              Text('Start New Class Session'),
            ],
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(
                      labelText: 'Session Title',
                      hintText: 'e.g. Kata Drills, Physics Kinematics, or Untitled',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: descController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Session Description / Notes (Optional)',
                      hintText: 'e.g. Covered Chapter 3 problem sets...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: selectedDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) {
                              setDialogState(() => selectedDate = picked);
                            }
                          },
                          icon: const Icon(Icons.calendar_today_rounded, size: 16),
                          label: Text('${selectedDate.day} ${_monthsShort[selectedDate.month - 1]} ${selectedDate.year}'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      DropdownButton<int>(
                        value: duration,
                        items: const [
                          DropdownMenuItem(value: 30, child: Text('30 mins')),
                          DropdownMenuItem(value: 45, child: Text('45 mins')),
                          DropdownMenuItem(value: 60, child: Text('60 mins')),
                          DropdownMenuItem(value: 90, child: Text('90 mins')),
                          DropdownMenuItem(value: 120, child: Text('120 mins')),
                        ],
                        onChanged: (val) => setDialogState(() => duration = val!),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Informational preview of inherited session format
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.history_edu_rounded, size: 16, color: Color(0xFF1E40AF)),
                            SizedBox(width: 6),
                            Text(
                              'Format Inherited from Previous Class',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF1E40AF)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Mode: ${inheritedMode.toUpperCase()} • Displaying: ${inheritedAttrs.map((a) => a == 'roll_number' ? 'Roll No' : a == 'phone' ? 'Phone' : a == 'rank' ? 'Belt/Rank' : a).join(', ')}',
                          style: TextStyle(fontSize: 11, color: Colors.blue.shade900),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          '(Teacher or admin can also adjust this format anytime during today\'s class)',
                          style: TextStyle(fontSize: 10, color: Colors.blueGrey),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E40AF), foregroundColor: Colors.white),
              onPressed: () async {
                final title = titleController.text.trim().isEmpty ? 'Untitled' : titleController.text.trim();
                final formattedDate =
                    '${selectedDate.year.toString().padLeft(4, '0')}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';

                try {
                  final res = await supabase.from('class_sessions').insert({
                    'organization_id': widget.organization['id'],
                    'batch_id': widget.batch['id'],
                    'title': title,
                    'description': descController.text.trim(),
                    'session_date': formattedDate,
                    'duration_minutes': duration,
                    'class_mode': inheritedMode,
                    'meeting_url': inheritedConfig['meeting_url'] ?? '',
                    'attendance_config': inheritedConfig,
                  }).select().single();

                  if (ctx.mounted) Navigator.pop(ctx, true);
                  if (mounted) {
                    await _fetchBatchData();
                    _selectSession(res);
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed to create session: $e'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              child: const Text('Create Session'),
            ),
          ],
        ),
      ),
    );

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('New class session created with inherited format! 📋')),
      );
    }
  }

  // Save current attendance state
  Future<void> _saveAttendance() async {
    if (_selectedSession == null) return;
    setState(() => _isAttendanceSaving = true);

    final sessionId = _selectedSession!['id'];
    final batchId = widget.batch['id'];
    final orgId = widget.organization['id'];
    final dateStr = _selectedSession!['session_date'].toString();
    final sessionConfig = _getSessionAttendanceConfig(_selectedSession);

    try {
      final rows = _tempAttendanceStatus.entries.map((entry) {
        return {
          'session_id': sessionId,
          'batch_id': batchId,
          'organization_id': orgId,
          'student_id': entry.key,
          'session_date': dateStr,
          'status': entry.value,
          'verification_mode': sessionConfig['attendance_mode'] ?? 'physical',
          'marked_at': DateTime.now().toIso8601String(),
        };
      }).toList();

      // Upsert attendance records
      await supabase.from('attendance_records').upsert(
            rows,
            onConflict: 'student_id, session_date, batch_id',
          );

      // Lock session
      await supabase.from('class_sessions').update({
        'is_attendance_locked': true,
      }).eq('id', sessionId);

      if (mounted) {
        setState(() {
          _isAttendanceSaving = false;
          _selectedSession!['is_attendance_locked'] = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Attendance saved and locked! 🔒')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isAttendanceSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save attendance: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final batchName = widget.batch['name'] ?? 'Batch';
    final schedule = widget.batch['schedule_description'] ?? 'No schedule';
    final mode = (_attendanceConfig['attendance_mode'] ?? widget.batch['class_mode'] ?? 'physical').toString();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(batchName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            Text('$schedule • Mode: ${mode.toUpperCase()}', style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade700)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: _fetchBatchData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Row(
              children: [
                // 1. Left Sidebar: Explorer (Year -> Month -> Sessions Tree)
                _buildExplorerSidebar(),

                // Vertical Divider
                VerticalDivider(width: 1, thickness: 1, color: Colors.grey.shade200),

                // 2. Right Main Content Area
                Expanded(
                  child: Column(
                    children: [
                      // Top Action Cards Selector Bar
                      _buildTopCardsSelector(),

                      // Active View Body
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(20.0),
                          child: _buildActiveCardContent(),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  // 📁 LEFT SIDEBAR: Year -> Month -> Class Sessions Explorer
  Widget _buildExplorerSidebar() {
    // Group sessions by Year -> Month
    final Map<int, Map<int, List<Map<String, dynamic>>>> tree = {};
    for (final s in _sessions) {
      final dateStr = s['session_date']?.toString() ?? '';
      final dt = DateTime.tryParse(dateStr) ?? DateTime.now();
      tree.putIfAbsent(dt.year, () => {});
      tree[dt.year]!.putIfAbsent(dt.month, () => []);
      tree[dt.year]![dt.month]!.add(s);
    }

    return Container(
      width: 280,
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sidebar Header
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.folder_copy_rounded, size: 18, color: Color(0xFF1E40AF)),
                    SizedBox(width: 8),
                    Text('Session Explorer', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _createNewSession,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Start Class Session'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1E40AF),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Explorer Tree View
          Expanded(
            child: _sessions.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Text(
                        'No class sessions recorded yet.\nClick "+ Start Class Session" to begin!',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade400, height: 1.4),
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    children: tree.keys.map((year) {
                      final yearKey = '$year';
                      final isYearExpanded = _expandedFolders[yearKey] ?? true;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Year Folder
                          InkWell(
                            onTap: () => setState(() => _expandedFolders[yearKey] = !isYearExpanded),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              child: Row(
                                children: [
                                  Icon(isYearExpanded ? Icons.folder_open_rounded : Icons.folder_rounded,
                                      size: 18, color: Colors.amber.shade700),
                                  const SizedBox(width: 8),
                                  Text('$year', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                  const Spacer(),
                                  Icon(isYearExpanded ? Icons.expand_more_rounded : Icons.chevron_right_rounded,
                                      size: 16, color: Colors.grey),
                                ],
                              ),
                            ),
                          ),

                          // Month Folders
                          if (isYearExpanded)
                            ...tree[year]!.keys.map((month) {
                              final monthKey = '$year-$month';
                              final isMonthExpanded = _expandedFolders[monthKey] ?? true;
                              final monthSessions = tree[year]![month]!;

                              return Padding(
                                padding: const EdgeInsets.only(left: 16.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    InkWell(
                                      onTap: () => setState(() => _expandedFolders[monthKey] = !isMonthExpanded),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                        child: Row(
                                          children: [
                                            Icon(isMonthExpanded ? Icons.folder_open_rounded : Icons.folder_rounded,
                                                size: 16, color: Colors.blue.shade400),
                                            const SizedBox(width: 6),
                                            Text(_months[month - 1],
                                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                                            const SizedBox(width: 6),
                                            Text('(${monthSessions.length})',
                                                style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                                            const Spacer(),
                                            Icon(isMonthExpanded ? Icons.expand_more_rounded : Icons.chevron_right_rounded,
                                                size: 14, color: Colors.grey),
                                          ],
                                        ),
                                      ),
                                    ),

                                    // Sessions inside month
                                    if (isMonthExpanded)
                                      ...monthSessions.map((session) {
                                        final isSelected = _selectedSession?['id'] == session['id'];
                                        final title = session['title'] ?? 'Untitled';
                                        final dt = DateTime.tryParse(session['session_date'].toString()) ?? DateTime.now();
                                        final dateFormatted = '${dt.day} ${_monthsShort[dt.month - 1]}';
                                        final isLocked = session['is_attendance_locked'] == true;

                                        return InkWell(
                                          onTap: () => _selectSession(session),
                                          child: Container(
                                            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: isSelected ? const Color(0xFFEFF6FF) : Colors.transparent,
                                              borderRadius: BorderRadius.circular(6),
                                              border: Border.all(
                                                color: isSelected ? const Color(0xFF1E40AF) : Colors.transparent,
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  isLocked ? Icons.lock_clock_rounded : Icons.description_outlined,
                                                  size: 14,
                                                  color: isSelected ? const Color(0xFF1E40AF) : Colors.grey.shade600,
                                                ),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    '$title ($dateFormatted)',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                                      color: isSelected ? const Color(0xFF1E40AF) : Colors.black87,
                                                    ),
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      }),
                                  ],
                                ),
                              );
                            }),
                        ],
                      );
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }

  // 🎛️ TOP CARDS SELECTOR: [Take Attendance] [Add Student / Teacher] [Configure Attendance] [Config Register]
  Widget _buildTopCardsSelector() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          _buildNavPill(0, 'Take Attendance', Icons.checklist_rounded),
          const SizedBox(width: 10),
          _buildNavPill(1, 'Students & Teachers', Icons.group_add_rounded),
          const SizedBox(width: 10),
          _buildNavPill(2, 'Configure Attendance', Icons.settings_rounded),
          const SizedBox(width: 10),
          _buildNavPill(3, 'Config Register', Icons.app_registration_rounded),
        ],
      ),
    );
  }

  Widget _buildNavPill(int index, String label, IconData icon) {
    final isSelected = _activeCard == index;
    return InkWell(
      onTap: () => setState(() => _activeCard = index),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF1E40AF) : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: isSelected ? Colors.white : Colors.blueGrey),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : Colors.blueGrey.shade800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Content switcher
  Widget _buildActiveCardContent() {
    switch (_activeCard) {
      case 0:
        return _buildAttendanceCard();
      case 1:
        return _buildStudentsAndTeachersCard();
      case 2:
        return _buildConfigureAttendanceCard();
      case 3:
        return _buildConfigureRegistrationCard();
      default:
        return const SizedBox.shrink();
    }
  }

  // ==========================================
  // CARD 0: TAKE ATTENDANCE OF THAT DAY
  // ==========================================
  Widget _buildAttendanceCard() {
    if (_selectedSession == null) {
      return Card(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.event_busy_rounded, size: 48, color: Colors.blueGrey),
                const SizedBox(height: 12),
                const Text('No Session Selected', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 6),
                const Text('Select a session from the left sidebar or click below to start today\'s class:'),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _createNewSession,
                  icon: const Icon(Icons.add),
                  label: const Text('Start Today\'s Session'),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E40AF), foregroundColor: Colors.white),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final session = _selectedSession!;
    final title = session['title'] ?? 'Untitled';
    final desc = session['description'] ?? '';
    final isLocked = session['is_attendance_locked'] == true;

    // Per-session configuration (defaults from previous session or batch defaults)
    final sessionConfig = _getSessionAttendanceConfig(session);
    final sessionMode = (sessionConfig['attendance_mode'] ?? session['class_mode'] ?? 'physical').toString();
    final displayedAttrs = List<String>.from(sessionConfig['displayed_attributes'] ?? ['name', 'roll_number', 'phone']);
    final onlineStudentIds = List<String>.from(sessionConfig['online_student_ids'] ?? []);

    // Filter students by search (name, email, roll number, progression rank, or custom attributes)
    final filtered = _students.where((s) {
      final q = _studentSearchQuery.toLowerCase();
      if (q.isEmpty) return true;

      final name = (s['full_name'] ?? '').toString().toLowerCase();
      final email = (s['email'] ?? '').toString().toLowerCase();
      final roll = (s['roll_number'] ?? '').toString().toLowerCase();

      // Find progression rank name for this student
      String rankName = '';
      final lvlId = s['current_level_id'];
      if (lvlId != null) {
        for (final l in _levels) {
          if (l['id'] == lvlId) {
            rankName = (l['name'] ?? '').toString().toLowerCase();
            break;
          }
        }
      }

      // Check custom attributes as well
      bool matchCustom = false;
      if (s['custom_data'] is Map) {
        for (final val in (s['custom_data'] as Map).values) {
          if (val != null && val.toString().toLowerCase().contains(q)) {
            matchCustom = true;
            break;
          }
        }
      }

      return name.contains(q) || email.contains(q) || roll.contains(q) || rankName.contains(q) || matchCustom;
    }).toList();

    int presentCount = _tempAttendanceStatus.values.where((v) => v == 'present').length;
    int absentCount = _tempAttendanceStatus.length - presentCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Session Banner & Title Editing & Dynamic Format Chips
        Card(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
          child: Padding(
            padding: const EdgeInsets.all(18.0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFF1E40AF)),
                            tooltip: 'Edit Session Title / Notes',
                            onPressed: () => _editSessionDetails(session),
                          ),
                          if (isLocked)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(color: Colors.amber.shade100, borderRadius: BorderRadius.circular(6)),
                              child: const Text('LOCKED (Saved)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                        ],
                      ),
                      if (desc.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(desc, style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        'Date: ${session['session_date']} • Duration: ${session['duration_minutes']} mins',
                        style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade600),
                      ),
                      const SizedBox(height: 10),

                      // Format badges & direct configuration trigger
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: sessionMode == 'online'
                                  ? Colors.purple.shade50
                                  : sessionMode == 'hybrid'
                                      ? Colors.indigo.shade50
                                      : Colors.teal.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: sessionMode == 'online'
                                    ? Colors.purple.shade200
                                    : sessionMode == 'hybrid'
                                        ? Colors.indigo.shade200
                                        : Colors.teal.shade200,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  sessionMode == 'online'
                                      ? Icons.videocam_rounded
                                      : sessionMode == 'hybrid'
                                          ? Icons.devices_other_rounded
                                          : Icons.location_on_rounded,
                                  size: 13,
                                  color: sessionMode == 'online'
                                      ? Colors.purple.shade700
                                      : sessionMode == 'hybrid'
                                          ? Colors.indigo.shade700
                                          : Colors.teal.shade700,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Mode: ${sessionMode.toUpperCase()}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: sessionMode == 'online'
                                        ? Colors.purple.shade800
                                        : sessionMode == 'hybrid'
                                            ? Colors.indigo.shade800
                                            : Colors.teal.shade800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.blue.shade200),
                            ),
                            child: Text(
                              'Columns: ${displayedAttrs.map((a) => a == "roll_number" ? "Roll No" : a == "phone" ? "Phone" : a == "rank" ? "Belt/Rank" : a).join(", ")}',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.blue.shade900),
                            ),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              side: const BorderSide(color: Color(0xFF1E40AF)),
                            ),
                            onPressed: () => _showSessionAttributesDialog(session),
                            icon: const Icon(Icons.view_column_rounded, size: 14, color: Color(0xFF1E40AF)),
                            label: const Text('Configure Attendance Columns', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Attendance Stats & Save Button
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(8)),
                          child: Text('Present: $presentCount',
                              style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(8)),
                          child: Text('Absent: $absentCount',
                              style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      onPressed: _isAttendanceSaving ? null : _saveAttendance,
                      icon: _isAttendanceSaving
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.check_circle_rounded, size: 16),
                      label: Text(_isAttendanceSaving ? 'Saving...' : 'Save Attendance'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1E40AF),
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Search Bar for Students
        TextField(
          decoration: InputDecoration(
            hintText: 'Search by name, email, roll number, or rank (e.g. "Yellow")...',
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
          ),
          onChanged: (val) => setState(() => _studentSearchQuery = val.trim()),
        ),
        const SizedBox(height: 16),

        // Students Attendance Table
        if (_students.isEmpty)
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: Center(
                child: Column(
                  children: [
                    const Icon(Icons.people_outline_rounded, size: 40, color: Colors.blueGrey),
                    const SizedBox(height: 8),
                    const Text('No students enrolled in this batch yet.'),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: () => setState(() => _activeCard = 1),
                      icon: const Icon(Icons.person_add_rounded),
                      label: const Text('Add Student'),
                    ),
                  ],
                ),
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
              itemCount: filtered.length,
              separatorBuilder: (ctx, idx) => const Divider(height: 1),
              itemBuilder: (ctx, idx) {
                final student = filtered[idx];
                final sId = student['id'].toString();
                final isPresent = _tempAttendanceStatus[sId] == 'present';
                final isOnline = onlineStudentIds.contains(sId) || (sessionMode == 'online') || (student['is_online'] == true);

                Map<String, dynamic>? studentLevel;
                final lvlId = student['current_level_id'];
                if (lvlId != null) {
                  for (final l in _levels) {
                    if (l['id'] == lvlId) {
                      studentLevel = l;
                      break;
                    }
                  }
                }

                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  leading: CircleAvatar(
                    backgroundColor: isPresent ? Colors.green.shade100 : Colors.red.shade100,
                    child: Icon(
                      isPresent ? Icons.check_rounded : Icons.close_rounded,
                      color: isPresent ? Colors.green.shade900 : Colors.red.shade900,
                    ),
                  ),
                  title: Row(
                    children: [
                      Text(student['full_name'] ?? 'Unnamed Student', style: const TextStyle(fontWeight: FontWeight.bold)),
                      if (displayedAttrs.contains('roll_number') && student['roll_number'] != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(4)),
                          child: Text('Roll #${student['roll_number']}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                        ),
                      ],
                      if (displayedAttrs.contains('rank') && studentLevel != null && studentLevel['name'] != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(4)),
                          child: Text(studentLevel['name'].toString(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.amber.shade900)),
                        ),
                      ],
                      if (sessionMode == 'hybrid') ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isOnline ? Colors.purple.shade50 : Colors.teal.shade50,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            isOnline ? 'ONLINE' : 'PHYSICAL',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: isOnline ? Colors.purple.shade800 : Colors.teal.shade800,
                            ),
                          ),
                        ),
                      ] else if (isOnline) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: Colors.purple.shade50, borderRadius: BorderRadius.circular(4)),
                          child: const Text('ONLINE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.purple)),
                        ),
                      ],
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          if (displayedAttrs.contains('phone') && student['phone'] != null) student['phone'],
                          student['email'] ?? '',
                        ].where((e) => e.toString().isNotEmpty).join(' • '),
                        style: const TextStyle(fontSize: 12),
                      ),
                      if (student['custom_data'] is Map) ...[
                        Builder(builder: (ctx) {
                          final cd = Map<String, dynamic>.from(student['custom_data'] as Map);
                          final extraAttrs = <String>[];
                          for (final k in displayedAttrs) {
                            if (cd.containsKey(k) && cd[k] != null && cd[k].toString().isNotEmpty) {
                              extraAttrs.add('$k: ${cd[k]}');
                            }
                          }
                          if (extraAttrs.isEmpty) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              extraAttrs.join(' • '),
                              style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade700, fontStyle: FontStyle.italic),
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 1. Progression Rank Dropdown (Teachers & Admin can assign/change rank on the fly)
                      if (_levels.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.amber.shade300),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String?>(
                              value: student['current_level_id']?.toString(),
                              hint: const Text('Assign Rank', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.amber)),
                              icon: const Icon(Icons.arrow_drop_down, size: 18, color: Colors.amber),
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('No Rank', style: TextStyle(color: Colors.grey, fontSize: 12)),
                                ),
                                ..._levels.map((lvl) {
                                  return DropdownMenuItem<String?>(
                                    value: lvl['id'].toString(),
                                    child: Text('#${lvl['level_order']} ${lvl['name']}', style: const TextStyle(fontSize: 12)),
                                  );
                                }),
                              ],
                              onChanged: (newLevelId) async {
                                setState(() {
                                  student['current_level_id'] = newLevelId;
                                });
                                try {
                                  await supabase.from('students').update({
                                    'current_level_id': newLevelId,
                                  }).eq('id', student['id']);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Updated rank for ${student['full_name']}! 🎖️'),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Failed to update rank: $e'), backgroundColor: Colors.red),
                                    );
                                  }
                                }
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],

                      // 2. Tap to toggle Present / Absent
                      InkWell(
                        onTap: () {
                          setState(() {
                            _tempAttendanceStatus[sId] = isPresent ? 'absent' : 'present';
                          });
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: isPresent ? Colors.green.shade600 : Colors.red.shade600,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isPresent ? 'PRESENT' : 'ABSENT',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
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
    );
  }

  // Edit Session Title & Description Dialog
  Future<void> _editSessionDetails(Map<String, dynamic> session) async {
    final titleCtrl = TextEditingController(text: session['title'] ?? 'Untitled');
    final descCtrl = TextEditingController(text: session['description'] ?? '');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Class Session'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Session Title')),
            const SizedBox(height: 12),
            TextField(controller: descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Description / Lesson Notes')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await supabase.from('class_sessions').update({
                'title': titleCtrl.text.trim().isEmpty ? 'Untitled' : titleCtrl.text.trim(),
                'description': descCtrl.text.trim(),
              }).eq('id', session['id']);
              _fetchBatchData();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  // Configure which attributes to display in today's attendance table
  void _showSessionAttributesDialog(Map<String, dynamic> session) {
    final currentConfig = _getSessionAttendanceConfig(session);
    final displayed = List<String>.from(currentConfig['displayed_attributes'] ?? ['name', 'roll_number', 'phone']);
    bool setAsFutureDefault = true;

    final customAttrs = List<Map<String, dynamic>>.from(_registrationConfig['custom_attributes'] ?? []);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.view_column_rounded, color: Color(0xFF1E40AF)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Attendance Display Columns', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    Text('For session: ${session['title'] ?? 'Session'} (${session['session_date']})',
                        style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600)),
                  ],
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
                  const Text(
                    'Choose which student attributes and details appear in the attendance table for this session:',
                    style: TextStyle(fontSize: 12, color: Colors.black87),
                  ),
                  const SizedBox(height: 14),

                  CheckboxListTile(
                    dense: true,
                    title: const Text('Show Roll Number', style: TextStyle(fontSize: 13)),
                    subtitle: const Text('Display roll number tag next to student name', style: TextStyle(fontSize: 11)),
                    value: displayed.contains('roll_number'),
                    onChanged: (val) {
                      setDialogState(() {
                        val == true ? displayed.add('roll_number') : displayed.remove('roll_number');
                      });
                    },
                  ),
                  CheckboxListTile(
                    dense: true,
                    title: const Text('Show Phone Number', style: TextStyle(fontSize: 13)),
                    subtitle: const Text('Display contact number in student subtitle', style: TextStyle(fontSize: 11)),
                    value: displayed.contains('phone'),
                    onChanged: (val) {
                      setDialogState(() {
                        val == true ? displayed.add('phone') : displayed.remove('phone');
                      });
                    },
                  ),
                  CheckboxListTile(
                    dense: true,
                    title: const Text('Show Progression Rank / Level', style: TextStyle(fontSize: 13)),
                    subtitle: const Text('Display belt/rank badge and promotion dropdown', style: TextStyle(fontSize: 11)),
                    value: displayed.contains('rank'),
                    onChanged: (val) {
                      setDialogState(() {
                        val == true ? displayed.add('rank') : displayed.remove('rank');
                      });
                    },
                  ),
                  ...customAttrs.map((attr) {
                    final attrName = attr['name']?.toString() ?? '';
                    return CheckboxListTile(
                      dense: true,
                      title: Text('Show $attrName (Custom)', style: const TextStyle(fontSize: 13)),
                      value: displayed.contains(attrName),
                      onChanged: (val) {
                        setDialogState(() {
                          val == true ? displayed.add(attrName) : displayed.remove(attrName);
                        });
                      },
                    );
                  }),

                  const SizedBox(height: 14),
                  const Divider(),
                  const SizedBox(height: 6),

                  CheckboxListTile(
                    dense: true,
                    activeColor: const Color(0xFF1E40AF),
                    title: const Text('Set as default template for upcoming classes', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    subtitle: const Text('Future sessions will inherit these displayed columns automatically.', style: TextStyle(fontSize: 11)),
                    value: setAsFutureDefault,
                    onChanged: (val) => setDialogState(() => setAsFutureDefault = val ?? true),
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
                Navigator.pop(ctx);
                final updatedConfig = Map<String, dynamic>.from(currentConfig);
                updatedConfig['displayed_attributes'] = displayed;

                await _saveSessionAttendanceConfig(
                  session: session,
                  updatedConfig: updatedConfig,
                  updateBatchDefault: setAsFutureDefault,
                );
              },
              child: const Text('Save Columns'),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // CARD 1: ADD STUDENT / TEACHER
  // ==========================================
  Widget _buildStudentsAndTeachersCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Batch Members', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Row(
              children: [
                ElevatedButton.icon(
                  onPressed: _showAddStudentDialog,
                  icon: const Icon(Icons.person_add_rounded, size: 16),
                  label: const Text('Add Student'),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E40AF), foregroundColor: Colors.white),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: _showAddTeacherDialog,
                  icon: const Icon(Icons.badge_rounded, size: 16),
                  label: const Text('Add Teacher / Role'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Section: Teachers
        Text('Assigned Teachers (${_teachers.length}):', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        const SizedBox(height: 8),
        if (_teachers.isEmpty)
          const Card(color: Colors.white, child: Padding(padding: EdgeInsets.all(16), child: Text('No teachers assigned to this batch yet.')))
        else
          Card(
            color: Colors.white,
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _teachers.length,
              separatorBuilder: (ctx, idx) => const Divider(height: 1),
              itemBuilder: (ctx, idx) {
                final t = _teachers[idx];
                return ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.person)),
                  title: Text(t['full_name'] ?? 'Teacher', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${t['email']} • Privileges: '
                      '${t['can_add_teachers'] ? 'Add Teachers, ' : ''}'
                      '${t['can_add_students'] ? 'Add Students, ' : ''}'
                      '${t['can_edit_saved_attendance'] ? 'Edit Attendance' : 'View Attendance'}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.key_rounded, size: 20, color: Color(0xFF1E40AF)),
                        tooltip: 'Copy Login Credentials (Email & Password)',
                        onPressed: () {
                          final email = t['email'] ?? '';
                          final pass = t['password'] ?? 'N/A';
                          final text = 'Teacher Login Credentials:\nEmail: $email\nPassword: $pass\nBatch: ${widget.batch['name']}';
                          Clipboard.setData(ClipboardData(text: text));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Credentials for ${t['full_name']} copied to clipboard! 📋')),
                          );
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.grey),
                        onPressed: () async {
                          await supabase.from('batch_teachers').delete().eq('id', t['id']);
                          _fetchBatchData();
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

        const SizedBox(height: 24),

        // Section: Enrolled Students
        Text('Enrolled Students (${_students.length}):', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        const SizedBox(height: 8),
        if (_students.isEmpty)
          const Card(color: Colors.white, child: Padding(padding: EdgeInsets.all(16), child: Text('No students registered in this batch yet.')))
        else
          Card(
            color: Colors.white,
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _students.length,
              separatorBuilder: (ctx, idx) => const Divider(height: 1),
              itemBuilder: (ctx, idx) {
                final s = _students[idx];
                Map<String, dynamic>? studentLevel;
                final lvlId = s['current_level_id'];
                if (lvlId != null) {
                  for (final l in _levels) {
                    if (l['id'] == lvlId) {
                      studentLevel = l;
                      break;
                    }
                  }
                }

                return ListTile(
                  leading: CircleAvatar(child: Text((s['full_name'] ?? 'S')[0].toUpperCase())),
                  title: Row(
                    children: [
                      Text(s['full_name'] ?? 'Student', style: const TextStyle(fontWeight: FontWeight.bold)),
                      if (studentLevel != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade100,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.amber.shade300),
                          ),
                          child: Text(
                            '🎖️ #${studentLevel['level_order']} ${studentLevel['name']}',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                          ),
                        ),
                      ],
                    ],
                  ),
                  subtitle: Text('Email: ${s['email']} • Roll: ${s['roll_number'] ?? 'N/A'} • Phone: ${s['phone'] ?? 'N/A'}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_levels.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.amber.shade300),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String?>(
                              value: s['current_level_id']?.toString(),
                              hint: const Text('Assign Rank', style: TextStyle(fontSize: 12, color: Colors.amber)),
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('No Rank', style: TextStyle(color: Colors.grey, fontSize: 12)),
                                ),
                                ..._levels.map((lvl) {
                                  return DropdownMenuItem<String?>(
                                    value: lvl['id'].toString(),
                                    child: Text('#${lvl['level_order']} ${lvl['name']}', style: const TextStyle(fontSize: 12)),
                                  );
                                }),
                              ],
                              onChanged: (newLevelId) async {
                                setState(() {
                                  s['current_level_id'] = newLevelId;
                                });
                                try {
                                  await supabase.from('students').update({
                                    'current_level_id': newLevelId,
                                  }).eq('id', s['id']);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Updated rank for ${s['full_name']}! 🎖️ (Default carried forward)'),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Failed to update rank: $e'), backgroundColor: Colors.red),
                                    );
                                  }
                                }
                              },
                            ),
                          ),
                        ),
                      IconButton(
                        icon: const Icon(Icons.key_rounded, size: 20, color: Color(0xFF1E40AF)),
                        tooltip: 'Copy Login Credentials (Email & Password)',
                        onPressed: () {
                          final email = s['email'] ?? '';
                          final pass = s['password'] ?? 'N/A';
                          final text = 'Student Login Credentials:\nEmail: $email\nPassword: $pass\nBatch: ${widget.batch['name']}';
                          Clipboard.setData(ClipboardData(text: text));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Credentials for ${s['full_name']} copied! Send to student via WhatsApp/Email 📋')),
                          );
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.grey),
                        onPressed: () async {
                          await supabase.from('students').delete().eq('id', s['id']);
                          _fetchBatchData();
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  // Add Student Dialog (Config Register controls fields & Hybrid student mode)
  void _showAddStudentDialog() {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passwordCtrl = TextEditingController(text: _generateRandomPassword('Student'));
    bool showPassword = false;
    final phoneCtrl = TextEditingController();
    final rollCtrl = TextEditingController();
    final dobCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final customData = <String, dynamic>{};

    final batchMode = (_registrationConfig['attendance_mode'] ?? widget.batch['class_mode'] ?? 'physical').toString();
    final isHybrid = batchMode == 'hybrid';
    bool studentIsOnline = batchMode == 'online'; // in hybrid, default to physical (false)

    final collectRank = _registrationConfig['collect_rank'] == true;
    String? selectedRankId = (_levels.isNotEmpty && collectRank) ? _levels.first['id']?.toString() : null;

    final customAttrs = List<Map<String, dynamic>>.from(_registrationConfig['custom_attributes'] ?? []);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Add Student to Batch'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name *')),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Email Address (Permanent Primary Key 🔑) *',
                      helperText: 'Default unique identifier for the student',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: passwordCtrl,
                          obscureText: !showPassword,
                          decoration: InputDecoration(
                            labelText: 'Initial Password (for Student Login) *',
                            helperText: 'Admin can set or auto-generate a password',
                            suffixIcon: IconButton(
                              icon: Icon(showPassword ? Icons.visibility_off : Icons.visibility, size: 20),
                              tooltip: showPassword ? 'Hide Password' : 'Show Password',
                              onPressed: () => setDialogState(() => showPassword = !showPassword),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 8.0),
                        child: Row(
                          children: [
                            IconButton.filledTonal(
                              tooltip: 'Generate Random Password 🎲',
                              icon: const Icon(Icons.casino_rounded, size: 20),
                              onPressed: () {
                                setDialogState(() {
                                  passwordCtrl.text = _generateRandomPassword('Student');
                                });
                              },
                            ),
                            const SizedBox(width: 4),
                            IconButton.filledTonal(
                              tooltip: 'Copy Password to Clipboard 📋',
                              icon: const Icon(Icons.copy_rounded, size: 20),
                              onPressed: () {
                                final pass = passwordCtrl.text.trim();
                                if (pass.isNotEmpty) {
                                  Clipboard.setData(ClipboardData(text: pass));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Student password copied to clipboard! 📋'), duration: Duration(seconds: 2)),
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // 🔀 Hybrid Mode: Dropdown to choose whether this student attends Physically or Online!
                  if (isHybrid) ...[
                    const SizedBox(height: 14),
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Attendance Mode for This Student *',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.cast_for_education_rounded),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<bool>(
                          value: studentIsOnline,
                          isDense: true,
                          isExpanded: true,
                          items: const [
                            DropdownMenuItem(value: false, child: Text('🏢 Physical (Attends In-Person)')),
                            DropdownMenuItem(value: true, child: Text('💻 Online (Attends via Google Meet)')),
                          ],
                          onChanged: (val) {
                            if (val != null) setDialogState(() => studentIsOnline = val);
                          },
                        ),
                      ),
                    ),
                  ],

                  // 🎖️ Progression Rank Dropdown (if enabled in Config Register)
                  if (collectRank && _levels.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Starting Progression / Rank *',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.military_tech_rounded, color: Colors.amber),
                        helperText: 'Default rank for this student (carried forward to each session)',
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String?>(
                          value: selectedRankId,
                          isDense: true,
                          isExpanded: true,
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('No Rank / Unranked', style: TextStyle(color: Colors.grey)),
                            ),
                            ..._levels.map((lvl) {
                              return DropdownMenuItem<String?>(
                                value: lvl['id'].toString(),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.amber.shade100,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        '#${lvl['level_order']}',
                                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(lvl['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                  ],
                                ),
                              );
                            }),
                          ],
                          onChanged: (val) {
                            setDialogState(() {
                              selectedRankId = val;
                            });
                          },
                        ),
                      ),
                    ),
                  ],

                  if (_registrationConfig['collect_roll_number'] == true) ...[
                    const SizedBox(height: 12),
                    TextField(controller: rollCtrl, decoration: const InputDecoration(labelText: 'Roll Number')),
                  ],
                  if (_registrationConfig['collect_phone'] == true) ...[
                    const SizedBox(height: 12),
                    TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone Number')),
                  ],
                  if (_registrationConfig['collect_dob'] == true) ...[
                    const SizedBox(height: 12),
                    TextField(controller: dobCtrl, decoration: const InputDecoration(labelText: 'Date of Birth (YYYY-MM-DD)')),
                  ],
                  if (_registrationConfig['collect_address'] == true) ...[
                    const SizedBox(height: 12),
                    TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'Physical Address')),
                  ],
                  ...customAttrs.map((attr) {
                    final key = attr['name']?.toString() ?? '';
                    return Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextField(
                        decoration: InputDecoration(labelText: key),
                        onChanged: (val) => customData[key] = val.trim(),
                      ),
                    );
                  }),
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
                final email = emailCtrl.text.trim();
                if (name.isEmpty || email.isEmpty) return;

                Navigator.pop(ctx);
                final inserted = await supabase.from('students').insert({
                  'organization_id': widget.organization['id'],
                  'batch_id': widget.batch['id'],
                  'full_name': name,
                  'email': email,
                  'password': passwordCtrl.text.trim().isNotEmpty ? passwordCtrl.text.trim() : _generateRandomPassword('Student'),
                  'phone': phoneCtrl.text.trim(),
                  'roll_number': rollCtrl.text.trim(),
                  'current_level_id': selectedRankId,
                  'is_online': isHybrid ? studentIsOnline : (batchMode == 'online'),
                  'custom_data': {
                    ...customData,
                    if (dobCtrl.text.trim().isNotEmpty) 'dob': dobCtrl.text.trim(),
                    if (addrCtrl.text.trim().isNotEmpty) 'address': addrCtrl.text.trim(),
                  },
                  'enrollment_status': 'active',
                }).select().maybeSingle();

                // If a session is currently active/selected, immediately add student into that session
                if (_selectedSession != null && inserted != null) {
                  final newStudentId = inserted['id'].toString();
                  _tempAttendanceStatus[newStudentId] = 'absent';
                  try {
                    final sessionConfig = _getSessionAttendanceConfig(_selectedSession);
                    await supabase.from('attendance_records').upsert({
                      'session_id': _selectedSession!['id'],
                      'batch_id': widget.batch['id'],
                      'organization_id': widget.organization['id'],
                      'student_id': newStudentId,
                      'session_date': _selectedSession!['session_date'].toString(),
                      'status': 'absent',
                      'verification_mode': sessionConfig['attendance_mode'] ?? 'physical',
                      'marked_at': DateTime.now().toIso8601String(),
                    }, onConflict: 'student_id, session_date, batch_id');
                  } catch (_) {}
                }

                _fetchBatchData();
              },
              child: const Text('Enroll Student'),
            ),
          ],
        ),
      ),
    );
  }

  // Add Teacher Dialog (with roles & privileges)
  void _showAddTeacherDialog() {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passwordCtrl = TextEditingController(text: _generateRandomPassword('Teacher'));
    bool showPassword = false;
    final phoneCtrl = TextEditingController();
    bool canAddTeachers = false;
    bool canAddStudents = true;
    bool canDeleteStudents = false;
    bool canEditAttendance = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Assign Teacher to Batch'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Teacher Name *')),
                  const SizedBox(height: 12),
                  TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email Address *')),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: passwordCtrl,
                          obscureText: !showPassword,
                          decoration: InputDecoration(
                            labelText: 'Initial Password (for Teacher Login) *',
                            helperText: 'Admin can set or auto-generate a password',
                            suffixIcon: IconButton(
                              icon: Icon(showPassword ? Icons.visibility_off : Icons.visibility, size: 20),
                              tooltip: showPassword ? 'Hide Password' : 'Show Password',
                              onPressed: () => setDialogState(() => showPassword = !showPassword),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 8.0),
                        child: Row(
                          children: [
                            IconButton.filledTonal(
                              tooltip: 'Generate Random Password 🎲',
                              icon: const Icon(Icons.casino_rounded, size: 20),
                              onPressed: () {
                                setDialogState(() {
                                  passwordCtrl.text = _generateRandomPassword('Teacher');
                                });
                              },
                            ),
                            const SizedBox(width: 4),
                            IconButton.filledTonal(
                              tooltip: 'Copy Password to Clipboard 📋',
                              icon: const Icon(Icons.copy_rounded, size: 20),
                              onPressed: () {
                                final pass = passwordCtrl.text.trim();
                                if (pass.isNotEmpty) {
                                  Clipboard.setData(ClipboardData(text: pass));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Teacher password copied to clipboard! 📋'), duration: Duration(seconds: 2)),
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone Number')),
                  const SizedBox(height: 18),
                  const Text('Teacher Privileges / Permissions:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  SwitchListTile(
                    title: const Text('Can Add Other Teachers', style: TextStyle(fontSize: 13)),
                    value: canAddTeachers,
                    onChanged: (val) => setDialogState(() => canAddTeachers = val),
                  ),
                  SwitchListTile(
                    title: const Text('Can Add Students', style: TextStyle(fontSize: 13)),
                    value: canAddStudents,
                    onChanged: (val) => setDialogState(() => canAddStudents = val),
                  ),
                  SwitchListTile(
                    title: const Text('Can Delete Students', style: TextStyle(fontSize: 13)),
                    value: canDeleteStudents,
                    onChanged: (val) => setDialogState(() => canDeleteStudents = val),
                  ),
                  SwitchListTile(
                    title: const Text('Can Edit Saved Attendance', style: TextStyle(fontSize: 13)),
                    value: canEditAttendance,
                    onChanged: (val) => setDialogState(() => canEditAttendance = val),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final email = emailCtrl.text.trim();
                if (name.isEmpty || email.isEmpty) return;

                Navigator.pop(ctx);
                await supabase.from('batch_teachers').insert({
                  'organization_id': widget.organization['id'],
                  'batch_id': widget.batch['id'],
                  'full_name': name,
                  'email': email,
                  'password': passwordCtrl.text.trim().isNotEmpty ? passwordCtrl.text.trim() : _generateRandomPassword('Teacher'),
                  'phone': phoneCtrl.text.trim(),
                  'can_add_teachers': canAddTeachers,
                  'can_add_students': canAddStudents,
                  'can_delete_students': canDeleteStudents,
                  'can_edit_saved_attendance': canEditAttendance,
                });
                _fetchBatchData();
              },
              child: const Text('Assign Teacher'),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // CARD 2: CONFIGURE ATTENDANCE (ONLY DECIDES ATTRIBUTES TO SHOW)
  // ==========================================
  Widget _buildConfigureAttendanceCard() {
    final hasSession = _selectedSession != null;
    final activeConfig = _getSessionAttendanceConfig(_selectedSession);
    List<String> displayed = List<String>.from(activeConfig['displayed_attributes'] ?? ['name', 'roll_number', 'phone']);
    final customAttrs = List<Map<String, dynamic>>.from(_registrationConfig['custom_attributes'] ?? []);

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Context Banner
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: hasSession ? const Color(0xFFEFF6FF) : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: hasSession ? const Color(0xFFBFDBFE) : Colors.grey.shade300),
              ),
              child: Row(
                children: [
                  Icon(
                    hasSession ? Icons.event_note_rounded : Icons.tune_rounded,
                    color: hasSession ? const Color(0xFF1E40AF) : Colors.blueGrey,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasSession
                              ? 'Active Session: "${_selectedSession!['title']}" (${_selectedSession!['session_date']})'
                              : 'Batch Attendance Columns Template',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: hasSession ? const Color(0xFF1E40AF) : Colors.blueGrey.shade900,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hasSession
                              ? 'Select which attributes to display while marking attendance for this class. It will also default forward to tomorrow.'
                              : 'No session selected. Changes saved here become the default displayed attributes for future classes.',
                          style: const TextStyle(fontSize: 12, color: Colors.black87),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            const Text('Attendance Display Attributes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text('Toggle the columns and details to display next to student names in the attendance sheet:'),
            const SizedBox(height: 16),

            CheckboxListTile(
              title: const Text('Show Roll Number'),
              subtitle: const Text('Display student roll number tag in attendance row'),
              value: displayed.contains('roll_number'),
              onChanged: (val) {
                setState(() {
                  val == true ? displayed.add('roll_number') : displayed.remove('roll_number');
                  activeConfig['displayed_attributes'] = displayed;
                });
              },
            ),
            CheckboxListTile(
              title: const Text('Show Phone Number'),
              subtitle: const Text('Display contact number in student subtitle'),
              value: displayed.contains('phone'),
              onChanged: (val) {
                setState(() {
                  val == true ? displayed.add('phone') : displayed.remove('phone');
                  activeConfig['displayed_attributes'] = displayed;
                });
              },
            ),
            CheckboxListTile(
              title: const Text('Show Progression Rank / Level'),
              subtitle: const Text('Display belt/rank badge and interactive rank selector'),
              value: displayed.contains('rank'),
              onChanged: (val) {
                setState(() {
                  val == true ? displayed.add('rank') : displayed.remove('rank');
                  activeConfig['displayed_attributes'] = displayed;
                });
              },
            ),
            ...customAttrs.map((attr) {
              final attrName = attr['name']?.toString() ?? '';
              return CheckboxListTile(
                title: Text('Show $attrName (Custom)'),
                value: displayed.contains(attrName),
                onChanged: (val) {
                  setState(() {
                    val == true ? displayed.add(attrName) : displayed.remove(attrName);
                    activeConfig['displayed_attributes'] = displayed;
                  });
                },
              );
            }),
            const SizedBox(height: 24),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E40AF), foregroundColor: Colors.white),
              onPressed: () async {
                activeConfig['displayed_attributes'] = displayed;

                if (hasSession) {
                  await _saveSessionAttendanceConfig(
                    session: _selectedSession!,
                    updatedConfig: activeConfig,
                    updateBatchDefault: true,
                  );
                } else {
                  await supabase.from('batches').update({
                    'attendance_config': activeConfig,
                  }).eq('id', widget.batch['id']);
                  setState(() {
                    _attendanceConfig = Map<String, dynamic>.from(activeConfig);
                  });
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Attendance display attributes saved! ✅')),
                    );
                  }
                }
              },
              child: Text(hasSession ? 'Save & Apply to Session (and Future Default)' : 'Save Batch Attendance Attributes'),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // CARD 3: CONFIGURE REGISTRATION (CONFIG REGISTER)
  // ==========================================
  Widget _buildConfigureRegistrationCard() {
    final customAttrs = List<Map<String, dynamic>>.from(_registrationConfig['custom_attributes'] ?? []);
    String currentMode = (_registrationConfig['attendance_mode'] ?? widget.batch['class_mode'] ?? 'physical').toString();
    String meetingUrl = (_registrationConfig['meeting_url'] ?? widget.batch['online_meeting_url'] ?? '').toString();
    final meetCtrl = TextEditingController(text: meetingUrl);

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Class Delivery & Registration Configuration', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text('Configure the attendance delivery mode for this batch and the student registration form:'),
            const SizedBox(height: 20),

            // 1. CLASS DELIVERY MODE SECTION
            const Text('1. Class Delivery Mode', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text('Select how this batch is conducted:'),
            const SizedBox(height: 12),
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Delivery Mode',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.class_outlined),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: currentMode,
                  isDense: true,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 'physical', child: Text('🏢 Physical (In-Person Class Only)')),
                    DropdownMenuItem(value: 'online', child: Text('💻 Online (Google Meet Link Only)')),
                    DropdownMenuItem(value: 'hybrid', child: Text('🔀 Hybrid (Students can attend physically or online)')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        currentMode = val;
                        _registrationConfig['attendance_mode'] = val;
                        widget.batch['class_mode'] = val;
                        if (val == 'physical') {
                          meetCtrl.clear();
                          _registrationConfig.remove('meeting_url');
                        }
                      });
                    }
                  },
                ),
              ),
            ),

            if (currentMode == 'physical') ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.check_circle_outline_rounded, color: Colors.green, size: 16),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Physical Mode: 100% in-person. No Google Meet link required.',
                        style: TextStyle(fontSize: 12, color: Colors.green, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (currentMode == 'online' || currentMode == 'hybrid') ...[
              const SizedBox(height: 14),
              TextField(
                controller: meetCtrl,
                decoration: const InputDecoration(
                  labelText: 'Google Meet / Meeting Link',
                  hintText: 'https://meet.google.com/xyz-abc-def',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.videocam_outlined),
                ),
                onChanged: (val) => _registrationConfig['meeting_url'] = val.trim(),
              ),
            ],

            if (currentMode == 'hybrid') ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.indigo.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.indigo.shade200),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline_rounded, color: Colors.indigo, size: 18),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Hybrid Mode: When adding students, you will choose whether each student is Physical or Online via Google Meet.',
                        style: TextStyle(fontSize: 12, color: Colors.indigo, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 16),

            // 2. STUDENT REGISTRATION DETAILS SECTION
            const Text('2. Student Registration Form Fields', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text('Specify what details to collect when enrolling students into this batch:'),
            const SizedBox(height: 14),

            // Email: Permanent Primary Key
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(8)),
              child: const Row(
                children: [
                  Icon(Icons.vpn_key_rounded, color: Color(0xFF1E40AF), size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Student Email (Permanent Default Primary Key)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        Text('Always enabled and permanent. Used as the main unique identifier.', style: TextStyle(fontSize: 11)),
                      ],
                    ),
                  ),
                  Chip(label: Text('REQUIRED', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Standard Field Toggles
            SwitchListTile(
              title: const Text('Collect / Provide Roll Number'),
              value: _registrationConfig['collect_roll_number'] == true,
              onChanged: (val) => setState(() => _registrationConfig['collect_roll_number'] = val),
            ),
            if (_registrationConfig['collect_roll_number'] == true)
              Padding(
                padding: const EdgeInsets.only(left: 16.0),
                child: CheckboxListTile(
                  title: const Text('Also use Roll Number as a Primary Key identifier', style: TextStyle(fontSize: 13)),
                  value: _registrationConfig['roll_number_as_id'] == true,
                  onChanged: (val) => setState(() => _registrationConfig['roll_number_as_id'] = val),
                ),
              ),
            SwitchListTile(
              title: const Text('Collect Phone Number'),
              value: _registrationConfig['collect_phone'] == true,
              onChanged: (val) => setState(() => _registrationConfig['collect_phone'] = val),
            ),
            SwitchListTile(
              title: const Text('Collect Date of Birth'),
              value: _registrationConfig['collect_dob'] == true,
              onChanged: (val) => setState(() => _registrationConfig['collect_dob'] = val),
            ),
            SwitchListTile(
              title: const Text('Collect Physical Address'),
              value: _registrationConfig['collect_address'] == true,
              onChanged: (val) => setState(() => _registrationConfig['collect_address'] = val),
            ),
            SwitchListTile(
              title: const Text('Assign Progression / Rank on Enrollment'),
              subtitle: const Text('When enabled, allows choosing the student\'s starting Rank / Belt from a dropdown in Add Student.'),
              secondary: const Icon(Icons.military_tech_rounded, color: Colors.amber),
              value: _registrationConfig['collect_rank'] == true,
              onChanged: (val) => setState(() => _registrationConfig['collect_rank'] = val),
            ),
            if (_registrationConfig['collect_rank'] == true)
              Padding(
                padding: const EdgeInsets.only(left: 16.0, right: 16.0, bottom: 8.0),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.amber.shade200),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, color: Colors.amber, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _levels.isNotEmpty
                              ? 'Configured Ranks (${_levels.length}): ${_levels.map((l) => "#${l['level_order']} ${l['name']}").join("  →  ")}\nThis selected rank becomes the student\'s default rank and automatically carries forward each session.'
                              : 'No progression levels found for this studio. You can configure ranks in Studio Levels.',
                          style: TextStyle(fontSize: 12, color: Colors.amber.shade900, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Custom Attributes:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                ElevatedButton.icon(
                  onPressed: _showAddCustomAttributeDialog,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add Attribute'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (customAttrs.isEmpty)
              const Text('No custom attributes added yet. Add attributes like "Guardian Name", "Blood Group", etc.')
            else
              ...customAttrs.map((attr) {
                return ListTile(
                  leading: const Icon(Icons.label_outline_rounded),
                  title: Text(attr['name'] ?? ''),
                  subtitle: Text('Type: ${attr['type'] ?? 'text'}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.grey),
                    onPressed: () {
                      setState(() {
                        customAttrs.remove(attr);
                        _registrationConfig['custom_attributes'] = customAttrs;
                      });
                    },
                  ),
                );
              }),

            const SizedBox(height: 24),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E40AF), foregroundColor: Colors.white),
              onPressed: () async {
                _registrationConfig['attendance_mode'] = currentMode;
                _registrationConfig['meeting_url'] = currentMode == 'physical' ? '' : meetCtrl.text.trim();

                await supabase.from('batches').update({
                  'class_mode': currentMode,
                  'online_meeting_url': currentMode == 'physical' ? null : meetCtrl.text.trim(),
                  'registration_config': _registrationConfig,
                }).eq('id', widget.batch['id']);

                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Registration & Delivery Mode configuration saved! ✅')),
                  );
                }
              },
              child: const Text('Save Registration Configuration'),
            ),
          ],
        ),
      ),
    );
  }

  // Add Custom Attribute Dialog
  void _showAddCustomAttributeDialog() {
    final nameCtrl = TextEditingController();
    String type = 'text';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Custom Attribute'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Attribute Name (e.g. Guardian Name)')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Field Type'),
                items: const [
                  DropdownMenuItem(value: 'text', child: Text('Text')),
                  DropdownMenuItem(value: 'number', child: Text('Number')),
                  DropdownMenuItem(value: 'date', child: Text('Date')),
                ],
                onChanged: (val) => setDialogState(() => type = val!),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;

                Navigator.pop(ctx);
                final list = List<Map<String, dynamic>>.from(_registrationConfig['custom_attributes'] ?? []);
                list.add({'name': name, 'type': type});
                setState(() => _registrationConfig['custom_attributes'] = list);
              },
              child: const Text('Add Attribute'),
            ),
          ],
        ),
      ),
    );
  }
}
