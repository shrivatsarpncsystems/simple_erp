import 'package:flutter/material.dart';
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

  @override
  void initState() {
    super.initState();
    _initConfigs();
    _fetchBatchData();
  }

  void _initConfigs() {
    final rawAtt = widget.batch['attendance_config'];
    if (rawAtt is Map) {
      _attendanceConfig = Map<String, dynamic>.from(rawAtt);
    } else {
      _attendanceConfig = {
        'attendance_mode': widget.batch['class_mode'] ?? 'physical',
        'displayed_attributes': ['name', 'roll_number', 'phone'],
        'online_student_ids': <String>[],
      };
    }

    final rawReg = widget.batch['registration_config'];
    if (rawReg is Map) {
      _registrationConfig = Map<String, dynamic>.from(rawReg);
    } else {
      _registrationConfig = {
        'collect_phone': true,
        'collect_dob': true,
        'collect_address': false,
        'collect_roll_number': true,
        'roll_number_as_id': false,
        'custom_attributes': <Map<String, dynamic>>[],
      };
    }
  }

  Future<void> _fetchBatchData() async {
    setState(() => _isLoading = true);
    final batchId = widget.batch['id'];
    final orgId = widget.organization['id'];

    try {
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

  // Create a new Class Session
  Future<void> _createNewSession() async {
    final titleController = TextEditingController(text: 'Untitled');
    final descController = TextEditingController();
    int duration = 60;
    DateTime selectedDate = DateTime.now();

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
                    'class_mode': _attendanceConfig['attendance_mode'] ?? 'physical',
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
        const SnackBar(content: Text('New class session created! 📋')),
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

    try {
      final rows = _tempAttendanceStatus.entries.map((entry) {
        return {
          'session_id': sessionId,
          'batch_id': batchId,
          'organization_id': orgId,
          'student_id': entry.key,
          'session_date': dateStr,
          'status': entry.value,
          'verification_mode': _attendanceConfig['attendance_mode'] ?? 'physical',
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
    final displayedAttrs = List<String>.from(_attendanceConfig['displayed_attributes'] ?? ['name', 'roll_number', 'phone']);

    // Filter students by search (name, email, roll number, or progression rank!)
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

      return name.contains(q) || email.contains(q) || roll.contains(q) || rankName.contains(q);
    }).toList();

    int presentCount = _tempAttendanceStatus.values.where((v) => v == 'present').length;
    int absentCount = _tempAttendanceStatus.length - presentCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Session Banner & Title Editing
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
                final isOnline = student['is_online'] == true;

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
                      if (isOnline) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: Colors.purple.shade50, borderRadius: BorderRadius.circular(4)),
                          child: const Text('ONLINE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.purple)),
                        ),
                      ],
                    ],
                  ),
                  subtitle: Text(
                    [
                      if (displayedAttrs.contains('phone') && student['phone'] != null) student['phone'],
                      student['email'] ?? '',
                    ].where((e) => e.toString().isNotEmpty).join(' • '),
                    style: const TextStyle(fontSize: 12),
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
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.grey),
                    onPressed: () async {
                      await supabase.from('batch_teachers').delete().eq('id', t['id']);
                      _fetchBatchData();
                    },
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
                return ListTile(
                  leading: CircleAvatar(child: Text((s['full_name'] ?? 'S')[0].toUpperCase())),
                  title: Text(s['full_name'] ?? 'Student', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('Email: ${s['email']} • Roll: ${s['roll_number'] ?? 'N/A'} • Phone: ${s['phone'] ?? 'N/A'}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.grey),
                    onPressed: () async {
                      await supabase.from('students').delete().eq('id', s['id']);
                      _fetchBatchData();
                    },
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  // Add Student Dialog (respecting config)
  void _showAddStudentDialog() {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final rollCtrl = TextEditingController();
    final customData = <String, dynamic>{};

    final customAttrs = List<Map<String, dynamic>>.from(_registrationConfig['custom_attributes'] ?? []);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Student to Batch'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                if (_registrationConfig['collect_roll_number'] == true) ...[
                  const SizedBox(height: 12),
                  TextField(controller: rollCtrl, decoration: const InputDecoration(labelText: 'Roll Number')),
                ],
                if (_registrationConfig['collect_phone'] == true) ...[
                  const SizedBox(height: 12),
                  TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone Number')),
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
            onPressed: () async {
              final name = nameCtrl.text.trim();
              final email = emailCtrl.text.trim();
              if (name.isEmpty || email.isEmpty) return;

              Navigator.pop(ctx);
              await supabase.from('students').insert({
                'organization_id': widget.organization['id'],
                'batch_id': widget.batch['id'],
                'full_name': name,
                'email': email,
                'phone': phoneCtrl.text.trim(),
                'roll_number': rollCtrl.text.trim(),
                'custom_data': customData,
                'enrollment_status': 'active',
              });
              _fetchBatchData();
            },
            child: const Text('Enroll Student'),
          ),
        ],
      ),
    );
  }

  // Add Teacher Dialog (with roles & privileges)
  void _showAddTeacherDialog() {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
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
  // CARD 2: CONFIGURE ATTENDANCE
  // ==========================================
  Widget _buildConfigureAttendanceCard() {
    String currentMode = _attendanceConfig['attendance_mode'] ?? 'physical';
    List<String> displayed = List<String>.from(_attendanceConfig['displayed_attributes'] ?? ['name', 'roll_number', 'phone']);

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Configure Attendance Mode', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text('Choose how attendance is recorded for this batch:'),
            const SizedBox(height: 16),

            // Mode Selector
            DropdownButtonFormField<String>(
              initialValue: currentMode,
              decoration: const InputDecoration(labelText: 'Attendance Mode', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'physical', child: Text('Physical (Manual entry by Teacher/Admin)')),
                DropdownMenuItem(value: 'online', child: Text('Online (Auto-marked when clicking Google Meet link)')),
                DropdownMenuItem(value: 'hybrid', child: Text('Hybrid (Choose specific online students)')),
              ],
              onChanged: (val) {
                if (val != null) {
                  setState(() => _attendanceConfig['attendance_mode'] = val);
                }
              },
            ),
            const SizedBox(height: 24),

            // If Hybrid: Select which students are Online
            if (_attendanceConfig['attendance_mode'] == 'hybrid') ...[
              const Text('Hybrid Designation: Choose Online Students', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              const Text('Students marked Online will auto-record attendance via Meet link; physical students will be marked manually:'),
              const SizedBox(height: 10),
              ..._students.map((st) {
                final isOnline = st['is_online'] == true;
                return CheckboxListTile(
                  title: Text(st['full_name'] ?? 'Student'),
                  subtitle: Text(st['email'] ?? ''),
                  value: isOnline,
                  onChanged: (checked) async {
                    await supabase.from('students').update({'is_online': checked}).eq('id', st['id']);
                    _fetchBatchData();
                  },
                );
              }),
              const SizedBox(height: 24),
            ],

            // Display Attributes in Attendance
            const Text('Attributes Displayed While Marking Attendance:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            const SizedBox(height: 6),
            const Text('Toggle the columns to display next to the student name in the attendance sheet:'),
            const SizedBox(height: 10),
            CheckboxListTile(
              title: const Text('Show Roll Number'),
              value: displayed.contains('roll_number'),
              onChanged: (val) {
                setState(() {
                  val == true ? displayed.add('roll_number') : displayed.remove('roll_number');
                  _attendanceConfig['displayed_attributes'] = displayed;
                });
              },
            ),
            CheckboxListTile(
              title: const Text('Show Phone Number'),
              value: displayed.contains('phone'),
              onChanged: (val) {
                setState(() {
                  val == true ? displayed.add('phone') : displayed.remove('phone');
                  _attendanceConfig['displayed_attributes'] = displayed;
                });
              },
            ),
            CheckboxListTile(
              title: const Text('Show Progression Rank / Level'),
              value: displayed.contains('rank'),
              onChanged: (val) {
                setState(() {
                  val == true ? displayed.add('rank') : displayed.remove('rank');
                  _attendanceConfig['displayed_attributes'] = displayed;
                });
              },
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () async {
                await supabase.from('batches').update({
                  'attendance_config': _attendanceConfig,
                }).eq('id', widget.batch['id']);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Attendance configuration saved! ✅')),
                  );
                }
              },
              child: const Text('Save Attendance Configuration'),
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

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Configure Student Registration Form', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text('Specify what details to collect when students register for this batch:'),
            const SizedBox(height: 18),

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

            const SizedBox(height: 24),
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
              onPressed: () async {
                await supabase.from('batches').update({
                  'registration_config': _registrationConfig,
                }).eq('id', widget.batch['id']);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Registration configuration saved! ✅')),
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
