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

  // Batch Configuration Cache (backed by safe getters to be 100% resilient across Hot Reloads & state updates)
  Map<String, dynamic>? _attendanceConfigInternal;
  Map<String, dynamic> get _attendanceConfig {
    if (_attendanceConfigInternal != null) return _attendanceConfigInternal!;
    final rawAtt = widget.batch['attendance_config'];
    if (rawAtt is Map) {
      return _attendanceConfigInternal = Map<String, dynamic>.from(rawAtt);
    }
    return _attendanceConfigInternal = {
      'attendance_mode': widget.batch['class_mode'] ?? 'physical',
      'displayed_attributes': ['name', 'phone', 'rank'],
      'online_student_ids': <String>[],
    };
  }
  set _attendanceConfig(Map<String, dynamic> val) {
    _attendanceConfigInternal = val;
  }

  Map<String, dynamic>? _registrationConfigInternal;
  Map<String, dynamic> get _registrationConfig {
    if (_registrationConfigInternal != null) return _registrationConfigInternal!;
    final rawReg = widget.batch['registration_config'];
    if (rawReg is Map) {
      final m = Map<String, dynamic>.from(rawReg);
      m.putIfAbsent('collect_rank', () => true);
      return _registrationConfigInternal = m;
    }
    return _registrationConfigInternal = {
      'collect_phone': true,
      'collect_dob': true,
      'collect_address': false,
      'collect_roll_number': false,
      'roll_number_as_id': false,
      'collect_rank': true,
      'custom_attributes': <Map<String, dynamic>>[],
    };
  }
  set _registrationConfig(Map<String, dynamic> val) {
    _registrationConfigInternal = val;
  }

  int? _batchCapacityInternal;
  int get _batchCapacity {
    final cap = _batchCapacityInternal ?? (widget.batch['max_capacity'] as num?)?.toInt() ?? 30;
    return cap > 0 ? cap : 30;
  }
  set _batchCapacity(int val) {
    _batchCapacityInternal = val;
  }

  // Data Lists
  List<Map<String, dynamic>> _sessions = [];
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _teachers = [];
  List<Map<String, dynamic>> _levels = [];
  List<Map<String, dynamic>> _allBatchAttendance = []; // Attendance records across the entire batch term

  // Active Session & Attendance State
  Map<String, dynamic>? _selectedSession;
  final Map<String, String> _tempAttendanceStatus = {}; // student_id -> 'present' / 'absent'
  bool _isAttendanceSaving = false;
  String _studentSearchQuery = '';
  final TextEditingController _studentSearchController = TextEditingController();

  @override
  void dispose() {
    _studentSearchController.dispose();
    super.dispose();
  }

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

  // Standard Country Dial Codes for Student / Teacher Registration (Defaults to India +91)
  static const List<Map<String, String>> _countryDialCodes = [
    {'country': 'India', 'code': '+91', 'flag': '🇮🇳'},
    {'country': 'United States', 'code': '+1', 'flag': '🇺🇸'},
    {'country': 'United Kingdom', 'code': '+44', 'flag': '🇬🇧'},
    {'country': 'United Arab Emirates', 'code': '+971', 'flag': '🇦🇪'},
    {'country': 'Singapore', 'code': '+65', 'flag': '🇸🇬'},
    {'country': 'Australia', 'code': '+61', 'flag': '🇦🇺'},
    {'country': 'Canada', 'code': '+1', 'flag': '🇨🇦'},
    {'country': 'Germany', 'code': '+49', 'flag': '🇩🇪'},
    {'country': 'France', 'code': '+33', 'flag': '🇫🇷'},
    {'country': 'Japan', 'code': '+81', 'flag': '🇯🇵'},
    {'country': 'Malaysia', 'code': '+60', 'flag': '🇲🇾'},
    {'country': 'New Zealand', 'code': '+64', 'flag': '🇳🇿'},
    {'country': 'Saudi Arabia', 'code': '+966', 'flag': '🇸🇦'},
    {'country': 'Qatar', 'code': '+974', 'flag': '🇶🇦'},
    {'country': 'South Africa', 'code': '+27', 'flag': '🇿🇦'},
  ];

  String _selectedCountryCode = '+91'; // Persists common country selection across registrations

  (String, String) _parsePhoneAndCountryCode(String? rawPhone) {
    String selectedCode = _selectedCountryCode;
    String digits = '';
    final phoneStr = (rawPhone ?? '').trim();
    if (phoneStr.isNotEmpty) {
      bool matched = false;
      for (final c in _countryDialCodes) {
        if (phoneStr.startsWith(c['code']!)) {
          selectedCode = c['code']!;
          digits = phoneStr.substring(c['code']!.length).replaceAll(RegExp(r'\D'), '').trim();
          matched = true;
          break;
        }
      }
      if (!matched) {
        if (phoneStr.startsWith('+')) {
          final parts = phoneStr.split(' ');
          selectedCode = parts.first;
          digits = parts.skip(1).join('').replaceAll(RegExp(r'\D'), '').trim();
        } else {
          digits = phoneStr.replaceAll(RegExp(r'\D'), '').trim();
        }
      }
    }
    return (selectedCode, digits);
  }

  Widget _buildCleanPhoneField({
    required String selectedCountryCode,
    required ValueChanged<String> onCountryChanged,
    required TextEditingController phoneController,
    String label = 'Phone Number',
  }) {
    final validCode = _countryDialCodes.any((c) => c['code'] == selectedCountryCode)
        ? selectedCountryCode
        : '+91';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.grey.shade400),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: validCode,
              icon: const Icon(Icons.arrow_drop_down, color: Color(0xFF1E40AF)),
              items: _countryDialCodes.map((c) {
                return DropdownMenuItem<String>(
                  value: c['code'],
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(c['flag']!, style: const TextStyle(fontSize: 16)),
                      const SizedBox(width: 6),
                      Text(
                        '${c['code']} (${c['country']})',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                );
              }).toList(),
              onChanged: (newCode) {
                if (newCode != null) onCountryChanged(newCode);
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: phoneController,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(12),
            ],
            decoration: InputDecoration(
              labelText: label,
              hintText: '9606643149',
              helperText: 'Digits only (no dashes)',
              border: const OutlineInputBorder(),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            ),
          ),
        ),
      ],
    );
  }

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
    final mode = (updatedConfig['attendance_mode'] ?? session['class_mode'] ?? widget.batch['class_mode'] ?? 'physical').toString();
    final meetingUrl = mode == 'physical' ? '' : (updatedConfig['meeting_url'] ?? session['meeting_url'] ?? '');
    if (mode == 'physical') {
      updatedConfig.remove('meeting_url');
      updatedConfig.remove('online_student_ids');
    }
    updatedConfig['attendance_mode'] = mode;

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
          // Update in session
          session['attendance_config'] = Map<String, dynamic>.from(updatedConfig);
          session['class_mode'] = mode;
          session['meeting_url'] = meetingUrl;

          // Update in _selectedSession
          if (_selectedSession != null && _selectedSession!['id'] == session['id']) {
            _selectedSession!['attendance_config'] = Map<String, dynamic>.from(updatedConfig);
            _selectedSession!['class_mode'] = mode;
            _selectedSession!['meeting_url'] = meetingUrl;
          }

          // Update in _sessions list
          final idx = _sessions.indexWhere((s) => s['id'] == session['id']);
          if (idx != -1) {
            _sessions[idx]['attendance_config'] = Map<String, dynamic>.from(updatedConfig);
            _sessions[idx]['class_mode'] = mode;
            _sessions[idx]['meeting_url'] = meetingUrl;
          }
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
    _batchCapacity = (widget.batch['max_capacity'] as num?)?.toInt() ?? 30;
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
        if (batchData['max_capacity'] != null) {
          _batchCapacity = (batchData['max_capacity'] as num).toInt();
        }
        if (batchData['start_date'] != null) {
          widget.batch['start_date'] = batchData['start_date'];
        }
        if (batchData['end_date'] != null) {
          widget.batch['end_date'] = batchData['end_date'];
        }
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

      // 5. Fetch All Batch Attendance Records (for accurate term & per-student percentage analytics)
      final allAttendanceData = await supabase
          .from('attendance_records')
          .select('id, session_id, student_id, status, session_date')
          .eq('batch_id', batchId);

      if (mounted) {
        setState(() {
          _sessions = (sessionsData as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _students = (studentsData as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _teachers = (teachersData as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _levels = (levelsData as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _allBatchAttendance = (allAttendanceData as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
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
    final idx = _sessions.indexWhere((s) => s['id'] == session['id']);
    final latestSession = idx != -1 ? _sessions[idx] : session;

    setState(() {
      _selectedSession = latestSession;
      _tempAttendanceStatus.clear();
      _activeCard = 0;
    });

    try {
      final records = await supabase
          .from('attendance_records')
          .select()
          .eq('batch_id', widget.batch['id'])
          .eq('session_id', latestSession['id']);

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
    final defaultTitle = _sessions.isEmpty ? 'Session #1 - Foundation & Kata Drills' : 'Session #${_sessions.length + 1}';
    final titleController = TextEditingController(text: defaultTitle);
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
                          'Mode: ${inheritedMode.toUpperCase()} • Displaying: ${inheritedAttrs.map((a) => _getAttributeDisplayName(a)).join(', ')}',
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
                    setState(() => _activeCard = 0);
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

      // Refresh all batch attendance records for real-time percentage updates
      final allAttendanceData = await supabase
          .from('attendance_records')
          .select('id, session_id, student_id, status, session_date')
          .eq('batch_id', batchId);

      if (mounted) {
        setState(() {
          _allBatchAttendance = (allAttendanceData as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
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

  // ==========================================
  // BATCH TERM / DURATION HELPERS & DIALOG
  // ==========================================

  static String _formatDate(DateTime dt) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  static String _formatDateString(String? str) {
    if (str == null || str.isEmpty) return 'Not set';
    final parsed = DateTime.tryParse(str);
    if (parsed == null) return str;
    return _formatDate(parsed);
  }

  String _getAttributeDisplayName(String key) {
    switch (key.toLowerCase()) {
      case 'name':
        return 'Name';
      case 'roll_number':
        return 'Roll No';
      case 'phone':
        return 'Phone';
      case 'rank':
        return 'Progression / Level';
      case 'dob':
        return 'DOB';
      case 'address':
        return 'Address';
      case 'mode':
        return 'Mode';
      default:
        return key;
    }
  }

  static String _calculateRemainingTimeDetailed(DateTime now, DateTime endDate) {
    final nowDate = DateTime(now.year, now.month, now.day);
    final targetDate = DateTime(endDate.year, endDate.month, endDate.day);

    if (targetDate.isBefore(nowDate)) {
      final daysAgo = nowDate.difference(targetDate).inDays;
      return daysAgo == 0 ? 'Batch term ends today' : 'Term ended ($daysAgo days ago)';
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
      parts.add('$months month${months != 1 ? "s" : ""}');
    }
    if (days > 0 || months == 0) {
      parts.add('$days day${days != 1 ? "s" : ""}');
    }
    return '${parts.join(", ")} remaining';
  }

  void _showEditBatchTermDialog() {
    final now = DateTime.now();
    final startStr = widget.batch['start_date']?.toString();
    final endStr = widget.batch['end_date']?.toString();
    DateTime startDate = (startStr != null ? DateTime.tryParse(startStr) : null) ?? DateTime(now.year, now.month, now.day);
    DateTime endDate = (endStr != null ? DateTime.tryParse(endStr) : null) ?? DateTime(startDate.year + 1, startDate.month, startDate.day);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.edit_calendar_rounded, color: Color(0xFF1E40AF)),
              SizedBox(width: 8),
              Text('Edit Batch Term / Validity'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Set the start and end dates for "${widget.batch['name']}". This benchmarks student attendance percentages over the complete term.',
                style: const TextStyle(fontSize: 13, color: Colors.black87),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        side: BorderSide(color: Colors.grey.shade400),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      icon: const Icon(Icons.calendar_today_rounded, size: 16, color: Color(0xFF1E40AF)),
                      label: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Start Date', style: TextStyle(fontSize: 10, color: Colors.grey)),
                          Text(
                            _formatDate(startDate),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87),
                          ),
                        ],
                      ),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: startDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2040),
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
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        side: BorderSide(color: Colors.grey.shade400),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      icon: const Icon(Icons.event_available_rounded, size: 16, color: Color(0xFF1E40AF)),
                      label: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('End Date', style: TextStyle(fontSize: 10, color: Colors.grey)),
                          Text(
                            _formatDate(endDate),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87),
                          ),
                        ],
                      ),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: endDate.isAfter(startDate) ? endDate : startDate,
                          firstDate: startDate,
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
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.hourglass_top_rounded, size: 16, color: Color(0xFF1E40AF)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '⏳ ${_calculateRemainingTimeDetailed(now, endDate)}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                      ),
                    ),
                  ],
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
                final startStr = '${startDate.year.toString().padLeft(4, '0')}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}';
                final endStr = '${endDate.year.toString().padLeft(4, '0')}-${endDate.month.toString().padLeft(2, '0')}-${endDate.day.toString().padLeft(2, '0')}';

                Navigator.pop(ctx);
                try {
                  await supabase.from('batches').update({
                    'start_date': startStr,
                    'end_date': endStr,
                  }).eq('id', widget.batch['id']);

                  setState(() {
                    widget.batch['start_date'] = startStr;
                    widget.batch['end_date'] = endStr;
                  });

                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Batch term updated: ${_formatDate(startDate)} to ${_formatDate(endDate)}! 📅')),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed to update batch term: $e'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              child: const Text('Save Term'),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // 📊 ATTENDANCE PERCENTAGE & ANALYTICS
  // ==========================================

  Map<String, dynamic> _getStudentAttendanceStats(String studentId) {
    final totalSessions = _sessions.length;
    if (totalSessions == 0) {
      return {
        'total': 0,
        'attended': 0,
        'percent': 100.0,
        'isNew': true,
        'label': 'New (0 Classes Held)',
      };
    }

    final records = _allBatchAttendance.where((r) => r['student_id']?.toString() == studentId);
    final attended = records.where((r) {
      final st = (r['status'] ?? '').toString().toLowerCase();
      return st == 'present' || st == 'late';
    }).length;

    final pct = (attended / totalSessions) * 100.0;
    return {
      'total': totalSessions,
      'attended': attended,
      'percent': pct,
      'isNew': false,
      'label': '${pct.toStringAsFixed(0)}% ($attended/$totalSessions)',
    };
  }

  Map<String, dynamic> _getBatchAttendanceStats() {
    final totalSessions = _sessions.length;
    final totalStudents = _students.length;
    if (totalSessions == 0 || totalStudents == 0) {
      return {
        'avgPercent': 100.0,
        'avgPercentText': '100% (Fresh Term)',
        'eligibleCount': totalStudents,
        'totalSessions': totalSessions,
      };
    }

    double sumPct = 0;
    int eligible = 0;
    for (final s in _students) {
      final stats = _getStudentAttendanceStats(s['id'].toString());
      final pct = (stats['percent'] as num?)?.toDouble() ?? 0.0;
      sumPct += pct;
      if (pct >= 75.0) eligible++;
    }
    final avg = sumPct / totalStudents;
    return {
      'avgPercent': avg,
      'avgPercentText': '${avg.toStringAsFixed(0)}%',
      'eligibleCount': eligible,
      'totalSessions': totalSessions,
    };
  }

  Widget _buildAttendanceBadge(Map<String, dynamic> stats) {
    final bool isNew = stats['isNew'] == true;
    final double pct = (stats['percent'] as num?)?.toDouble() ?? 100.0;
    final int attended = (stats['attended'] as num?)?.toInt() ?? 0;
    final int total = (stats['total'] as num?)?.toInt() ?? 0;

    final Color badgeColor;
    final Color badgeBg;
    final Color badgeBorder;
    final IconData badgeIcon;

    if (isNew) {
      badgeColor = Colors.blueGrey.shade700;
      badgeBg = Colors.blueGrey.shade50;
      badgeBorder = Colors.blueGrey.shade200;
      badgeIcon = Icons.hourglass_empty_rounded;
    } else if (pct >= 85.0) {
      badgeColor = Colors.green.shade800;
      badgeBg = Colors.green.shade50;
      badgeBorder = Colors.green.shade300;
      badgeIcon = Icons.check_circle_rounded;
    } else if (pct >= 75.0) {
      badgeColor = Colors.amber.shade900;
      badgeBg = Colors.amber.shade50;
      badgeBorder = Colors.amber.shade300;
      badgeIcon = Icons.info_outline_rounded;
    } else {
      badgeColor = Colors.red.shade900;
      badgeBg = Colors.red.shade50;
      badgeBorder = Colors.red.shade300;
      badgeIcon = Icons.warning_amber_rounded;
    }

    final String text = isNew ? 'Attendance: Fresh' : '${pct.toStringAsFixed(0)}% ($attended/$total)';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: badgeBg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: badgeBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(badgeIcon, size: 12, color: badgeColor),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: badgeColor),
          ),
        ],
      ),
    );
  }

  Widget _buildTermMetricPill({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    Color? bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor ?? const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            '$label: ',
            style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade700),
          ),
          Text(
            value,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }

  // ⏳ TOP BATCH TERM & COUNTDOWN BANNER (Shows remaining months and days on top of the batch)
  Widget _buildBatchTermCountdownBanner() {
    final startStr = widget.batch['start_date']?.toString();
    final endStr = widget.batch['end_date']?.toString();
    final now = DateTime.now();
    final startDt = startStr != null ? DateTime.tryParse(startStr) : DateTime(now.year, now.month, now.day);
    final endDt = endStr != null ? DateTime.tryParse(endStr) : DateTime(now.year + 1, now.month, now.day);

    final isEnded = endDt != null && endDt.isBefore(DateTime(now.year, now.month, now.day));
    final remainingStr = endDt != null ? _calculateRemainingTimeDetailed(now, endDt) : 'Duration not set';

    final totalDays = (endDt != null && startDt != null) ? endDt.difference(startDt).inDays : 365;
    final int safeTotalDays = totalDays > 0 ? totalDays : 1;
    final int elapsedDays = startDt != null ? now.difference(startDt).inDays.clamp(0, safeTotalDays) : 0;
    final double termProgressRatio = (elapsedDays / safeTotalDays).clamp(0.0, 1.0);
    final String termProgressPct = (termProgressRatio * 100).toStringAsFixed(1);

    final batchStats = _getBatchAttendanceStats();
    final double batchAvgPct = (batchStats['avgPercent'] as num?)?.toDouble() ?? 100.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Column(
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
                child: const Icon(Icons.date_range_rounded, color: Color(0xFF1E40AF), size: 18),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('Batch Term: ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E40AF))),
                      Text(
                        '${startDt != null ? _formatDate(startDt) : "Today"}  ➔  ${endDt != null ? _formatDate(endDt) : "1 Year"}',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Colors.black87),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Used to accurately calculate student attendance percentages & term completion',
                    style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600),
                  ),
                ],
              ),
              const Spacer(),
              // Remaining Months & Days Pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isEnded ? Colors.red.shade50 : Colors.green.shade50,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: isEnded ? Colors.red.shade200 : Colors.green.shade300),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isEnded ? Icons.timer_off_rounded : Icons.hourglass_top_rounded,
                      size: 14,
                      color: isEnded ? Colors.red.shade700 : Colors.green.shade800,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      ' $remainingStr ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isEnded ? Colors.red.shade900 : Colors.green.shade900,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  side: const BorderSide(color: Color(0xFF1E40AF)),
                ),
                icon: const Icon(Icons.edit_calendar_rounded, size: 14, color: Color(0xFF1E40AF)),
                label: const Text('Edit Term', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                onPressed: _showEditBatchTermDialog,
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Term Progress Bar
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: termProgressRatio,
                    minHeight: 6,
                    backgroundColor: Colors.grey.shade100,
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF1E40AF)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '$termProgressPct% elapsed ($elapsedDays / $safeTotalDays days)',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.blueGrey.shade700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Analytics Summary Metrics Row
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _buildTermMetricPill(
                icon: Icons.class_outlined,
                label: 'Conducted Sessions',
                value: '${_sessions.length} Classes',
                color: const Color(0xFF1E40AF),
              ),
              _buildTermMetricPill(
                icon: Icons.analytics_outlined,
                label: 'Batch Avg Attendance',
                value: batchStats['avgPercentText'].toString(),
                color: batchAvgPct >= 75 ? Colors.green.shade800 : Colors.red.shade800,
                bgColor: batchAvgPct >= 75 ? Colors.green.shade50 : Colors.red.shade50,
              ),
              _buildTermMetricPill(
                icon: Icons.verified_user_outlined,
                label: 'Attendance Health (≥75%)',
                value: '${batchStats['eligibleCount']}/${_students.length} Eligible',
                color: Colors.teal.shade800,
                bgColor: Colors.teal.shade50,
              ),
              _buildTermMetricPill(
                icon: Icons.people_outline_rounded,
                label: 'Enrolled Capacity',
                value: '${_students.length}/$_batchCapacity',
                color: _students.length > _batchCapacity ? Colors.red.shade800 : Colors.indigo.shade800,
                bgColor: _students.length > _batchCapacity ? Colors.red.shade50 : Colors.indigo.shade50,
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final batchName = widget.batch['name'] ?? 'Batch';
    final schedule = widget.batch['schedule_description'] ?? 'No schedule';
    final mode = (_attendanceConfig['attendance_mode'] ?? widget.batch['class_mode'] ?? 'physical').toString();
    final startStr = widget.batch['start_date']?.toString();
    final endStr = widget.batch['end_date']?.toString();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(batchName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            Text(
              '$schedule • Term: ${_formatDateString(startStr)} to ${_formatDateString(endStr)} • Mode: ${mode.toUpperCase()}',
              style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade700),
            ),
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
                      // ⏳ Batch Term Countdown Banner (On top of the batch!)
                      _buildBatchTermCountdownBanner(),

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

    // Filter students by search (name, phone, email, roll number, progression rank, or custom attributes)
    final filtered = _students.where((s) {
      final q = _studentSearchQuery.toLowerCase();
      if (q.isEmpty) return true;

      final name = (s['full_name'] ?? '').toString().toLowerCase();
      final email = (s['email'] ?? '').toString().toLowerCase();
      final roll = (s['roll_number'] ?? '').toString().toLowerCase();
      final phone = (s['phone'] ?? '').toString().toLowerCase();
      final dob = (s['date_of_birth'] ?? '').toString().toLowerCase();

      // Normalize digits for flexible phone / roll number search (e.g. '4821', '014', '+1 555-014-4821')
      final qDigits = q.replaceAll(RegExp(r'\D'), '');
      final phoneDigits = phone.replaceAll(RegExp(r'\D'), '');
      final bool matchPhoneDigits = qDigits.isNotEmpty && phoneDigits.contains(qDigits);

      final rollDigits = roll.replaceAll(RegExp(r'\D'), '');
      final bool matchRollDigits = qDigits.isNotEmpty && rollDigits.isNotEmpty && rollDigits.contains(qDigits);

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

      // Check custom attributes as well (e.g. address, custom tags)
      bool matchCustom = false;
      if (s['custom_data'] is Map) {
        for (final val in (s['custom_data'] as Map).values) {
          if (val != null) {
            final valStr = val.toString().toLowerCase();
            if (valStr.contains(q)) {
              matchCustom = true;
              break;
            }
            if (qDigits.isNotEmpty) {
              final valDigits = valStr.replaceAll(RegExp(r'\D'), '');
              if (valDigits.isNotEmpty && valDigits.contains(qDigits)) {
                matchCustom = true;
                break;
              }
            }
          }
        }
      }

      return name.contains(q) ||
          phone.contains(q) ||
          matchPhoneDigits ||
          email.contains(q) ||
          roll.contains(q) ||
          matchRollDigits ||
          dob.contains(q) ||
          rankName.contains(q) ||
          matchCustom;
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
                              'Columns: ${displayedAttrs.map((a) => _getAttributeDisplayName(a)).join(", ")}',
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
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.done_all_rounded, size: 14, color: Colors.green),
                          label: const Text('All Present', style: TextStyle(fontSize: 11, color: Colors.green, fontWeight: FontWeight.bold)),
                          onPressed: () {
                            setState(() {
                              for (final st in _students) {
                                _tempAttendanceStatus[st['id'].toString()] = 'present';
                              }
                            });
                          },
                        ),
                        const SizedBox(width: 4),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.remove_done_rounded, size: 14, color: Colors.red),
                          label: const Text('All Absent', style: TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.bold)),
                          onPressed: () {
                            setState(() {
                              for (final st in _students) {
                                _tempAttendanceStatus[st['id'].toString()] = 'absent';
                              }
                            });
                          },
                        ),
                        const SizedBox(width: 8),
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
          controller: _studentSearchController,
          decoration: InputDecoration(
            hintText: 'Search by name, phone (e.g. 9606643149), roll number, or level...',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _studentSearchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 18),
                    tooltip: 'Clear search',
                    onPressed: () {
                      _studentSearchController.clear();
                      setState(() => _studentSearchQuery = '');
                    },
                  )
                : null,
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
                      const SizedBox(width: 8),
                      _buildAttendanceBadge(_getStudentAttendanceStats(sId)),
                      if (displayedAttrs.contains('mode')) ...[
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
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Builder(builder: (ctx) {
                        final cd = student['custom_data'] is Map ? Map<String, dynamic>.from(student['custom_data'] as Map) : <String, dynamic>{};
                        final dobVal = student['date_of_birth'] ?? cd['dob'];
                        final addrVal = cd['address'];
                        final parts = <String>[
                          if (displayedAttrs.contains('phone') && student['phone'] != null && student['phone'].toString().isNotEmpty)
                            student['phone'].toString(),
                          student['email'] ?? '',
                          if (displayedAttrs.contains('dob') && dobVal != null && dobVal.toString().isNotEmpty)
                            'DOB: $dobVal',
                          if (displayedAttrs.contains('address') && addrVal != null && addrVal.toString().isNotEmpty)
                            '📍 $addrVal',
                        ];
                        return Text(
                          parts.where((e) => e.isNotEmpty).join(' • '),
                          style: const TextStyle(fontSize: 12),
                        );
                      }),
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
                      // 1. Progression Rank Dropdown (ONLY IF displayedAttrs contains 'rank')
                      if (displayedAttrs.contains('rank') && _levels.isNotEmpty) ...[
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
                              hint: const Text('Assign Level', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.amber)),
                              icon: const Icon(Icons.arrow_drop_down, size: 18, color: Colors.amber),
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('No Level', style: TextStyle(color: Colors.grey, fontSize: 12)),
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
                      const SizedBox(width: 6),
                      // Quick Edit Student Details
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18, color: Colors.blueGrey),
                        tooltip: 'Edit Student Profile & Missing Attributes',
                        onPressed: () => _showEditStudentDialog(student),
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

    final batchMode = (_registrationConfig['attendance_mode'] ?? widget.batch['class_mode'] ?? 'physical').toString();
    final isHybrid = batchMode == 'hybrid';
    final collectRoll = _registrationConfig['collect_roll_number'] == true;
    final collectPhone = _registrationConfig['collect_phone'] == true;
    final collectDob = _registrationConfig['collect_dob'] == true;
    final collectAddress = _registrationConfig['collect_address'] == true;
    final collectRank = _registrationConfig['collect_rank'] == true;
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

                  if (collectRoll)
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
                  if (collectPhone)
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
                  if (collectDob)
                    CheckboxListTile(
                      dense: true,
                      title: const Text('Show Date of Birth (DOB)', style: TextStyle(fontSize: 13)),
                      subtitle: const Text('Display student birth date in attendance subtitle', style: TextStyle(fontSize: 11)),
                      value: displayed.contains('dob'),
                      onChanged: (val) {
                        setDialogState(() {
                          val == true ? displayed.add('dob') : displayed.remove('dob');
                        });
                      },
                    ),
                  if (collectAddress)
                    CheckboxListTile(
                      dense: true,
                      title: const Text('Show Address', style: TextStyle(fontSize: 13)),
                      subtitle: const Text('Display student location/address in attendance subtitle', style: TextStyle(fontSize: 11)),
                      value: displayed.contains('address'),
                      onChanged: (val) {
                        setDialogState(() {
                          val == true ? displayed.add('address') : displayed.remove('address');
                        });
                      },
                    ),
                  if (collectRank)
                    CheckboxListTile(
                      dense: true,
                      title: const Text('Show Progression / Level', style: TextStyle(fontSize: 13)),
                      subtitle: const Text('Display progression level badge and promotion dropdown', style: TextStyle(fontSize: 11)),
                      value: displayed.contains('rank'),
                      onChanged: (val) {
                        setDialogState(() {
                          val == true ? displayed.add('rank') : displayed.remove('rank');
                        });
                      },
                    ),
                  if (isHybrid)
                    CheckboxListTile(
                      dense: true,
                      title: const Text('Show Attendance Mode (Physical / Online)', style: TextStyle(fontSize: 13)),
                      subtitle: const Text('Display student attendance badge (Online vs Physical)', style: TextStyle(fontSize: 11)),
                      value: displayed.contains('mode'),
                      onChanged: (val) {
                        setDialogState(() {
                          val == true ? displayed.add('mode') : displayed.remove('mode');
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

                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.sync_alt_rounded, size: 16, color: Color(0xFF1E40AF)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Columns shown here match attributes enabled in "Config Register".',
                            style: TextStyle(fontSize: 11, color: Colors.blue.shade900),
                          ),
                        ),
                      ],
                    ),
                  ),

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
  // BATCH CAPACITY CONTROLS & RESTRICTIONS
  // ==========================================

  void _showCapacityDecreaseBlockedDialog(int targetCapacity) {
    final enrolledCount = _students.length;
    final toRemove = enrolledCount - targetCapacity;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.block_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('Cannot Reduce Capacity'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This batch currently has $enrolledCount active enrolled students.',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Text(
              'You cannot reduce batch capacity to $targetCapacity because it would be lower than the number of currently enrolled students ($enrolledCount).',
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, size: 20, color: Colors.amber),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'To lower capacity to $targetCapacity, please delete or unenroll at least $toRemove student${toRemove > 1 ? "s" : ""} first.',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.amber.shade900),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E40AF), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Understood'),
          ),
        ],
      ),
    );
  }

  void _showEditCapacityDialog() {
    final capCtrl = TextEditingController(text: _batchCapacity.toString());
    String? errorMsg;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.tune_rounded, color: Color(0xFF1E40AF)),
              SizedBox(width: 8),
              Text('Edit Batch Capacity'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Configure the maximum student capacity for "${widget.batch['name']}".',
                style: const TextStyle(fontSize: 13, color: Colors.black87),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: capCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Maximum Student Capacity',
                  hintText: 'e.g. 30',
                  border: const OutlineInputBorder(),
                  errorText: errorMsg,
                  prefixIcon: const Icon(Icons.groups_rounded),
                ),
                onChanged: (val) {
                  final parsed = int.tryParse(val.trim());
                  if (parsed != null && parsed < _students.length) {
                    setDialogState(() {
                      errorMsg = 'Cannot be less than enrolled students (${_students.length})';
                    });
                  } else {
                    setDialogState(() {
                      errorMsg = null;
                    });
                  }
                },
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '• Current Enrollment: ${_students.length} student${_students.length == 1 ? "" : "s"}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '• Decreasing capacity below ${_students.length} is prevented until students are removed.\n'
                      '• New students can still register even if capacity is exceeded, triggering an over-capacity warning.',
                      style: TextStyle(fontSize: 11, color: Colors.blue.shade900, height: 1.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E40AF), foregroundColor: Colors.white),
              onPressed: () async {
                final parsed = int.tryParse(capCtrl.text.trim());
                if (parsed == null || parsed <= 0) {
                  setDialogState(() => errorMsg = 'Please enter a valid positive number');
                  return;
                }
                if (parsed < _students.length) {
                  setDialogState(() => errorMsg = 'Cannot be less than enrolled count (${_students.length})');
                  _showCapacityDecreaseBlockedDialog(parsed);
                  return;
                }
                Navigator.pop(ctx);
                await _updateBatchCapacity(parsed);
              },
              child: const Text('Save Capacity'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _updateBatchCapacity(int newCap) async {
    if (newCap < _students.length) {
      _showCapacityDecreaseBlockedDialog(newCap);
      return;
    }
    try {
      await supabase.from('batches').update({'max_capacity': newCap}).eq('id', widget.batch['id']);
      setState(() {
        _batchCapacity = newCap;
        widget.batch['max_capacity'] = newCap;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Batch capacity updated to $newCap students! 🎯'),
            backgroundColor: const Color(0xFF1E40AF),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update batch capacity: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  // ==========================================
  // CARD 1: ADD STUDENT / TEACHER
  // ==========================================
  Widget _buildStudentsAndTeachersCard() {
    final isExceeded = _students.length > _batchCapacity;
    final excessCount = _students.length - _batchCapacity;
    final batchMode = (_registrationConfig['attendance_mode'] ?? widget.batch['class_mode'] ?? 'physical').toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Batch Members & Capacity', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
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

        // Prominent Warning Banner if Capacity is Exceeded
        if (isExceeded) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFCA5A5), width: 1.5),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 28),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '⚠️ Batch Capacity Exceeded! (${_students.length} Enrolled / $_batchCapacity Capacity)',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF991B1B)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'This batch has ${_students.length} enrolled students, which exceeds the configured capacity of $_batchCapacity by $excessCount student${excessCount > 1 ? "s" : ""}.\n'
                        'Registration is not blocked, but batch size has exceeded maximum capacity. You can delete/unenroll extra students or increase the capacity below to clear this warning.',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF7F1D1D), height: 1.4),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFDC2626),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            ),
                            icon: const Icon(Icons.add_circle_outline, size: 16),
                            label: Text('Increase Capacity to ${_students.length}'),
                            onPressed: () => _updateBatchCapacity(_students.length),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF991B1B),
                              side: const BorderSide(color: Color(0xFFFCA5A5)),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            ),
                            icon: const Icon(Icons.tune_rounded, size: 16),
                            label: const Text('Custom Capacity Settings'),
                            onPressed: _showEditCapacityDialog,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Batch Capacity & Enrollment Status Card
        Card(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: isExceeded ? const Color(0xFFFCA5A5) : Colors.grey.shade200),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isExceeded ? const Color(0xFFFEE2E2) : const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.groups_rounded,
                        color: isExceeded ? const Color(0xFFDC2626) : const Color(0xFF1E40AF),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text('Batch Capacity & Enrollment', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isExceeded ? const Color(0xFFFEE2E2) : const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: isExceeded ? const Color(0xFFFCA5A5) : const Color(0xFFA7F3D0)),
                                ),
                                child: Text(
                                  isExceeded
                                      ? '$excessCount Over Limit'
                                      : '${_batchCapacity - _students.length} spots available',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: isExceeded ? const Color(0xFF991B1B) : const Color(0xFF065F46),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${_students.length} enrolled / $_batchCapacity max capacity (${_batchCapacity > 0 ? ((_students.length / _batchCapacity) * 100).toInt() : 0}% filled)',
                            style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade700),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Capacity Stepper Controls
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Decrease capacity (-1)',
                          icon: const Icon(Icons.remove_circle_outline, color: Color(0xFF1E40AF)),
                          onPressed: () {
                            final target = _batchCapacity - 1;
                            if (target < _students.length) {
                              _showCapacityDecreaseBlockedDialog(target);
                            } else {
                              _updateBatchCapacity(target);
                            }
                          },
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: Text(
                            '$_batchCapacity',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Increase capacity (+1)',
                          icon: const Icon(Icons.add_circle_outline, color: Color(0xFF1E40AF)),
                          onPressed: () => _updateBatchCapacity(_batchCapacity + 1),
                        ),
                        const SizedBox(width: 4),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            side: const BorderSide(color: Color(0xFF1E40AF)),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.edit_outlined, size: 14, color: Color(0xFF1E40AF)),
                          label: const Text('Edit Capacity', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                          onPressed: _showEditCapacityDialog,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: _batchCapacity > 0 ? min(1.0, _students.length / _batchCapacity) : 1.0,
                    backgroundColor: Colors.grey.shade200,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isExceeded ? const Color(0xFFDC2626) : const Color(0xFF2563EB),
                    ),
                    minHeight: 6,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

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
                  leading: _HoverableAvatar(
                    label: '',
                    fallbackIcon: Icons.person,
                    tooltip: 'Click to edit ${t['full_name'] ?? 'Teacher'}',
                    onTap: () => _showEditTeacherDialog(t),
                  ),
                  title: Text(t['full_name'] ?? 'Teacher', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${t['email']} • Privileges: '
                      '${t['can_add_teachers'] ? 'Add Teachers, ' : ''}'
                      '${t['can_add_students'] ? 'Add Students, ' : ''}'
                      '${t['can_edit_saved_attendance'] ? 'Edit Attendance' : 'View Attendance'}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 20, color: Color(0xFF1E40AF)),
                        tooltip: 'Edit Teacher & Privileges',
                        onPressed: () => _showEditTeacherDialog(t),
                      ),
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

                String studentInitial = 'S';
                final sName = (s['full_name'] ?? '').toString().trim();
                if (sName.isNotEmpty) {
                  studentInitial = sName[0].toUpperCase();
                }

                return ListTile(
                  leading: _HoverableAvatar(
                    label: studentInitial,
                    tooltip: 'Click to edit ${s['full_name'] ?? 'Student'}',
                    onTap: () => _showEditStudentDialog(s),
                  ),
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
                      const SizedBox(width: 8),
                      _buildAttendanceBadge(_getStudentAttendanceStats(s['id'].toString())),
                    ],
                  ),
                  subtitle: Builder(builder: (ctx) {
                    final cd = s['custom_data'] is Map ? Map<String, dynamic>.from(s['custom_data'] as Map) : <String, dynamic>{};
                    final dob = s['date_of_birth'] ?? cd['dob'];
                    final addr = cd['address'];
                    final stStats = _getStudentAttendanceStats(s['id'].toString());
                    final parts = <String>[
                      'Email: ${s['email']}',
                      if (s['roll_number'] != null) 'Roll: ${s['roll_number']}',
                      if (s['phone'] != null && s['phone'].toString().isNotEmpty) 'Phone: ${s['phone']}',
                      if (dob != null && dob.toString().isNotEmpty) 'DOB: $dob',
                      if (addr != null && addr.toString().isNotEmpty) 'Address: $addr',
                      if (s['is_online'] == true) 'Mode: Online' else if (batchMode == 'hybrid') 'Mode: Physical',
                      stStats['isNew'] == true ? 'Term Attendance: Fresh' : 'Term Attendance: ${stStats['label']}',
                    ];
                    return Text(parts.join(' • '), style: const TextStyle(fontSize: 12));
                  }),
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
                        icon: const Icon(Icons.edit_outlined, size: 20, color: Color(0xFF1E40AF)),
                        tooltip: 'Edit Student Details',
                        onPressed: () => _showEditStudentDialog(s),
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
                        tooltip: 'Unenroll Student from Batch',
                        onPressed: () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              title: const Text('Unenroll Student?'),
                              content: Text('Are you sure you want to remove "${s['full_name']}" from "${widget.batch['name']}"?'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Remove Student'),
                                ),
                              ],
                            ),
                          );
                          if (confirm == true) {
                            await supabase.from('students').delete().eq('id', s['id']);
                            _fetchBatchData();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('${s['full_name']} removed from batch.')),
                              );
                            }
                          }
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
    String currentStudentCountryCode = _selectedCountryCode;
    final phoneCtrl = TextEditingController();
    final rollCtrl = TextEditingController();
    final dobCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final customData = <String, dynamic>{};

    final batchMode = (_registrationConfig['attendance_mode'] ?? widget.batch['class_mode'] ?? 'physical').toString();
    final isHybrid = batchMode == 'hybrid';
    bool studentIsOnline = batchMode == 'online'; // in hybrid, default to physical (false)

    final collectRank = _registrationConfig['collect_rank'] == true;
    final levelLabel = (widget.organization['terminology']?['level_label'] ?? 'Progression Level').toString();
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
                  if (_students.length >= _batchCapacity) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.shade300),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline_rounded, color: Colors.amber, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Capacity Notice: This batch is at/exceeds capacity (${_students.length} / $_batchCapacity). Registration is permitted (soft cap), and an over-capacity banner will appear.',
                              style: TextStyle(fontSize: 11, color: Colors.amber.shade900),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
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
                      decoration: InputDecoration(
                        labelText: 'Starting $levelLabel *',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.military_tech_rounded, color: Colors.amber),
                        helperText: 'Default $levelLabel for this student (carried forward to each session)',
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
                    TextField(
                      controller: rollCtrl,
                      decoration: InputDecoration(
                        labelText: _registrationConfig['roll_number_as_id'] == true
                            ? 'Roll Number (Primary Key 🔑) *'
                            : 'Roll Number',
                        helperText: _registrationConfig['roll_number_as_id'] == true
                            ? 'Required and must be unique across all students'
                            : null,
                      ),
                    ),
                  ],
                  if (_registrationConfig['collect_phone'] == true) ...[
                    const SizedBox(height: 12),
                    _buildCleanPhoneField(
                      selectedCountryCode: currentStudentCountryCode,
                      onCountryChanged: (newCode) {
                        setDialogState(() {
                          currentStudentCountryCode = newCode;
                          _selectedCountryCode = newCode;
                        });
                      },
                      phoneController: phoneCtrl,
                    ),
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
                final roll = rollCtrl.text.trim();
                if (name.isEmpty || email.isEmpty) return;

                if (_registrationConfig['roll_number_as_id'] == true) {
                  if (roll.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Roll Number is configured as a Primary Key and cannot be empty!'), backgroundColor: Colors.red),
                    );
                    return;
                  }
                  final duplicate = _students.any((s) => (s['roll_number'] ?? '').toString().trim().toLowerCase() == roll.toLowerCase());
                  if (duplicate) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Roll Number "$roll" already exists! Primary Key must be unique.'), backgroundColor: Colors.red),
                    );
                    return;
                  }
                }

                Navigator.pop(ctx);
                final rawPhoneDigits = phoneCtrl.text.replaceAll(RegExp(r'\D'), '').trim();
                final savedPhone = rawPhoneDigits.isNotEmpty ? '$currentStudentCountryCode $rawPhoneDigits' : null;

                final inserted = await supabase.from('students').insert({
                  'organization_id': widget.organization['id'],
                  'batch_id': widget.batch['id'],
                  'full_name': name,
                  'email': email,
                  'password': passwordCtrl.text.trim().isNotEmpty ? passwordCtrl.text.trim() : _generateRandomPassword('Student'),
                  'phone': savedPhone,
                  'roll_number': roll.isNotEmpty ? roll : null,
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
    String currentTeacherCountryCode = _selectedCountryCode;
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
                  _buildCleanPhoneField(
                    selectedCountryCode: currentTeacherCountryCode,
                    onCountryChanged: (newCode) {
                      setDialogState(() {
                        currentTeacherCountryCode = newCode;
                        _selectedCountryCode = newCode;
                      });
                    },
                    phoneController: phoneCtrl,
                  ),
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
                final rawPhoneDigits = phoneCtrl.text.replaceAll(RegExp(r'\D'), '').trim();
                final savedPhone = rawPhoneDigits.isNotEmpty ? '$currentTeacherCountryCode $rawPhoneDigits' : null;

                await supabase.from('batch_teachers').insert({
                  'organization_id': widget.organization['id'],
                  'batch_id': widget.batch['id'],
                  'full_name': name,
                  'email': email,
                  'password': passwordCtrl.text.trim().isNotEmpty ? passwordCtrl.text.trim() : _generateRandomPassword('Teacher'),
                  'phone': savedPhone,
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

  // Edit Student Dialog (Allows admin / teacher to fill missing roll numbers, addresses, custom attributes, etc.)
  void _showEditStudentDialog(Map<String, dynamic> student) {
    final nameCtrl = TextEditingController(text: student['full_name'] ?? '');
    final emailCtrl = TextEditingController(text: student['email'] ?? '');
    bool changePassword = false;
    final newPasswordCtrl = TextEditingController();
    bool showNewPassword = false;
    final (parsedCountryCode, initialPhoneDigits) = _parsePhoneAndCountryCode(student['phone']);
    String editCountryCode = parsedCountryCode;
    final phoneCtrl = TextEditingController(text: initialPhoneDigits);
    final rollCtrl = TextEditingController(text: student['roll_number'] ?? '');

    final customData = Map<String, dynamic>.from(student['custom_data'] is Map ? student['custom_data'] : {});
    final dobCtrl = TextEditingController(text: (student['date_of_birth'] ?? customData['dob'] ?? '').toString());
    final addrCtrl = TextEditingController(text: (customData['address'] ?? '').toString());

    final batchMode = (_registrationConfig['attendance_mode'] ?? widget.batch['class_mode'] ?? 'physical').toString();
    final isHybrid = batchMode == 'hybrid';
    bool studentIsOnline = student['is_online'] == true;

    String? selectedRankId = student['current_level_id']?.toString();

    final customAttrs = List<Map<String, dynamic>>.from(_registrationConfig['custom_attributes'] ?? []);
    final Map<String, TextEditingController> customControllers = {};
    for (final attr in customAttrs) {
      final key = attr['name']?.toString() ?? '';
      if (key.isNotEmpty) {
        customControllers[key] = TextEditingController(text: (customData[key] ?? '').toString());
      }
    }
    for (final entry in customData.entries) {
      if (entry.key != 'dob' && entry.key != 'address' && !customControllers.containsKey(entry.key)) {
        customControllers[entry.key] = TextEditingController(text: entry.value?.toString() ?? '');
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.edit_note_rounded, color: Color(0xFF1E40AF)),
              const SizedBox(width: 8),
              Expanded(child: Text('Edit Student: ${student['full_name'] ?? 'Student'}', overflow: TextOverflow.ellipsis)),
            ],
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 460,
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
                  // Password Container: Protected by default so existing password is NEVER changed unless admin explicitly clicks to change it!
                  if (!changePassword)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.lock_outline_rounded, color: Colors.blueGrey, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Password for Student Login', style: TextStyle(fontSize: 11, color: Colors.grey)),
                                Text(
                                  student['password'] != null && student['password'].toString().isNotEmpty
                                      ? '••••••••  (${student['password']})'
                                      : 'No password set',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.key_rounded, size: 16),
                            label: const Text('Change Password'),
                            onPressed: () {
                              setDialogState(() {
                                changePassword = true;
                                newPasswordCtrl.text = _generateRandomPassword('Student');
                              });
                            },
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50.withAlpha(150),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.blue.shade300),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Set New Password:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E40AF))),
                              TextButton(
                                onPressed: () => setDialogState(() => changePassword = false),
                                child: const Text('Keep Existing Password', style: TextStyle(fontSize: 12)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: newPasswordCtrl,
                                  obscureText: !showNewPassword,
                                  decoration: InputDecoration(
                                    labelText: 'New Password *',
                                    filled: true,
                                    fillColor: Colors.white,
                                    suffixIcon: IconButton(
                                      icon: Icon(showNewPassword ? Icons.visibility_off : Icons.visibility, size: 20),
                                      onPressed: () => setDialogState(() => showNewPassword = !showNewPassword),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                tooltip: 'Generate Random Password 🎲',
                                icon: const Icon(Icons.casino_rounded, size: 20),
                                onPressed: () {
                                  setDialogState(() {
                                    newPasswordCtrl.text = _generateRandomPassword('Student');
                                  });
                                },
                              ),
                              const SizedBox(width: 4),
                              IconButton.filledTonal(
                                tooltip: 'Copy Password to Clipboard 📋',
                                icon: const Icon(Icons.copy_rounded, size: 20),
                                onPressed: () {
                                  final pass = newPasswordCtrl.text.trim();
                                  if (pass.isNotEmpty) {
                                    Clipboard.setData(ClipboardData(text: pass));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Password copied to clipboard! 📋')),
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                  // Hybrid Attendance Mode dropdown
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

                  // Progression Rank Dropdown
                  if (_levels.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Current Progression / Level',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.military_tech_rounded, color: Colors.amber),
                        helperText: 'Current progression level for this student',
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

                  // Roll Number
                  const SizedBox(height: 12),
                  TextField(
                    controller: rollCtrl,
                    decoration: InputDecoration(
                      labelText: _registrationConfig['roll_number_as_id'] == true ? 'Roll Number (Primary Key 🔑) *' : 'Roll Number',
                      helperText: _registrationConfig['roll_number_as_id'] == true ? 'Required and must be unique' : 'Can be empty if not provided yet',
                    ),
                  ),

                  // Phone Number
                  const SizedBox(height: 12),
                  _buildCleanPhoneField(
                    selectedCountryCode: editCountryCode,
                    onCountryChanged: (newCode) {
                      setDialogState(() {
                        editCountryCode = newCode;
                        _selectedCountryCode = newCode;
                      });
                    },
                    phoneController: phoneCtrl,
                  ),

                  // Date of Birth
                  const SizedBox(height: 12),
                  TextField(controller: dobCtrl, decoration: const InputDecoration(labelText: 'Date of Birth (YYYY-MM-DD)')),

                  // Address
                  const SizedBox(height: 12),
                  TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'Physical Address')),

                  // Custom Attributes
                  ...customControllers.entries.map((entry) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextField(
                        controller: entry.value,
                        decoration: InputDecoration(labelText: entry.key),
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
                final roll = rollCtrl.text.trim();

                if (name.isEmpty || email.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Name and Email cannot be empty!'), backgroundColor: Colors.red),
                  );
                  return;
                }

                // If Roll Number is configured as a Primary Key, enforce non-empty & uniqueness!
                if (_registrationConfig['roll_number_as_id'] == true) {
                  if (roll.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Roll Number is set as a Primary Key and cannot be empty!'), backgroundColor: Colors.red),
                    );
                    return;
                  }

                  final duplicate = _students.any((s) =>
                      s['id'] != student['id'] &&
                      (s['roll_number'] ?? '').toString().trim().toLowerCase() == roll.toLowerCase());

                  if (duplicate) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Roll Number "$roll" is already taken by another student!'), backgroundColor: Colors.red),
                    );
                    return;
                  }
                }

                Navigator.pop(ctx);

                final updatedCustom = <String, dynamic>{...customData};
                if (dobCtrl.text.trim().isNotEmpty) updatedCustom['dob'] = dobCtrl.text.trim();
                if (addrCtrl.text.trim().isNotEmpty) updatedCustom['address'] = addrCtrl.text.trim();
                for (final entry in customControllers.entries) {
                  final val = entry.value.text.trim();
                  if (val.isNotEmpty) {
                    updatedCustom[entry.key] = val;
                  } else {
                    updatedCustom.remove(entry.key);
                  }
                }

                final rawPhoneDigits = phoneCtrl.text.replaceAll(RegExp(r'\D'), '').trim();
                final savedPhone = rawPhoneDigits.isNotEmpty ? '$editCountryCode $rawPhoneDigits' : null;

                try {
                  await supabase.from('students').update({
                    'full_name': name,
                    'email': email,
                    'password': changePassword && newPasswordCtrl.text.trim().isNotEmpty ? newPasswordCtrl.text.trim() : student['password'],
                    'phone': savedPhone,
                    'roll_number': roll.isNotEmpty ? roll : null,
                    'current_level_id': selectedRankId,
                    'is_online': isHybrid ? studentIsOnline : (batchMode == 'online'),
                    'custom_data': updatedCustom,
                  }).eq('id', student['id']);

                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Updated details for $name! ✅')),
                    );
                  }
                  _fetchBatchData();
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed to update student: $e'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              child: const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  // Edit Teacher Dialog
  void _showEditTeacherDialog(Map<String, dynamic> teacher) {
    final nameCtrl = TextEditingController(text: teacher['full_name'] ?? '');
    final emailCtrl = TextEditingController(text: teacher['email'] ?? '');
    bool changePassword = false;
    final newPasswordCtrl = TextEditingController();
    bool showNewPassword = false;
    final (parsedTeacherCountryCode, initialTeacherPhoneDigits) = _parsePhoneAndCountryCode(teacher['phone']);
    String editTeacherCountryCode = parsedTeacherCountryCode;
    final phoneCtrl = TextEditingController(text: initialTeacherPhoneDigits);
    bool canAddTeachers = teacher['can_add_teachers'] == true;
    bool canAddStudents = teacher['can_add_students'] == true;
    bool canDeleteStudents = teacher['can_delete_students'] == true;
    bool canEditAttendance = teacher['can_edit_saved_attendance'] == true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.badge_rounded, color: Color(0xFF1E40AF)),
              const SizedBox(width: 8),
              Expanded(child: Text('Edit Teacher: ${teacher['full_name'] ?? 'Teacher'}', overflow: TextOverflow.ellipsis)),
            ],
          ),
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
                  if (!changePassword)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.lock_outline_rounded, color: Colors.blueGrey, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Password for Teacher Login', style: TextStyle(fontSize: 11, color: Colors.grey)),
                                Text(
                                  teacher['password'] != null && teacher['password'].toString().isNotEmpty
                                      ? '••••••••  (${teacher['password']})'
                                      : 'No password set',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.key_rounded, size: 16),
                            label: const Text('Change Password'),
                            onPressed: () {
                              setDialogState(() {
                                changePassword = true;
                                newPasswordCtrl.text = _generateRandomPassword('Teacher');
                              });
                            },
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50.withAlpha(150),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.blue.shade300),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Set New Password:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E40AF))),
                              TextButton(
                                onPressed: () => setDialogState(() => changePassword = false),
                                child: const Text('Keep Existing Password', style: TextStyle(fontSize: 12)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: newPasswordCtrl,
                                  obscureText: !showNewPassword,
                                  decoration: InputDecoration(
                                    labelText: 'New Password *',
                                    filled: true,
                                    fillColor: Colors.white,
                                    suffixIcon: IconButton(
                                      icon: Icon(showNewPassword ? Icons.visibility_off : Icons.visibility, size: 20),
                                      onPressed: () => setDialogState(() => showNewPassword = !showNewPassword),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                tooltip: 'Generate Random Password 🎲',
                                icon: const Icon(Icons.casino_rounded, size: 20),
                                onPressed: () {
                                  setDialogState(() {
                                    newPasswordCtrl.text = _generateRandomPassword('Teacher');
                                  });
                                },
                              ),
                              const SizedBox(width: 4),
                              IconButton.filledTonal(
                                tooltip: 'Copy Password to Clipboard 📋',
                                icon: const Icon(Icons.copy_rounded, size: 20),
                                onPressed: () {
                                  final pass = newPasswordCtrl.text.trim();
                                  if (pass.isNotEmpty) {
                                    Clipboard.setData(ClipboardData(text: pass));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Password copied! 📋')),
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  _buildCleanPhoneField(
                    selectedCountryCode: editTeacherCountryCode,
                    onCountryChanged: (newCode) {
                      setDialogState(() {
                        editTeacherCountryCode = newCode;
                        _selectedCountryCode = newCode;
                      });
                    },
                    phoneController: phoneCtrl,
                  ),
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
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E40AF), foregroundColor: Colors.white),
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final email = emailCtrl.text.trim();
                if (name.isEmpty || email.isEmpty) return;

                Navigator.pop(ctx);
                final rawPhoneDigits = phoneCtrl.text.replaceAll(RegExp(r'\D'), '').trim();
                final savedPhone = rawPhoneDigits.isNotEmpty ? '$editTeacherCountryCode $rawPhoneDigits' : null;

                try {
                  await supabase.from('batch_teachers').update({
                    'full_name': name,
                    'email': email,
                    'password': changePassword && newPasswordCtrl.text.trim().isNotEmpty ? newPasswordCtrl.text.trim() : teacher['password'],
                    'phone': savedPhone,
                    'can_add_teachers': canAddTeachers,
                    'can_add_students': canAddStudents,
                    'can_delete_students': canDeleteStudents,
                    'can_edit_saved_attendance': canEditAttendance,
                  }).eq('id', teacher['id']);

                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Updated teacher $name! ✅')),
                    );
                  }
                  _fetchBatchData();
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed to update teacher: $e'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              child: const Text('Save Changes'),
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
    final batchMode = (_registrationConfig['attendance_mode'] ?? widget.batch['class_mode'] ?? 'physical').toString();
    final isHybrid = batchMode == 'hybrid';
    final collectRoll = _registrationConfig['collect_roll_number'] == true;
    final collectPhone = _registrationConfig['collect_phone'] == true;
    final collectDob = _registrationConfig['collect_dob'] == true;
    final collectAddress = _registrationConfig['collect_address'] == true;
    final collectRank = _registrationConfig['collect_rank'] == true;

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

            if (collectRoll)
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
            if (collectPhone)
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
            if (collectDob)
              CheckboxListTile(
                title: const Text('Show Date of Birth (DOB)'),
                subtitle: const Text('Display student birth date in attendance subtitle'),
                value: displayed.contains('dob'),
                onChanged: (val) {
                  setState(() {
                    val == true ? displayed.add('dob') : displayed.remove('dob');
                    activeConfig['displayed_attributes'] = displayed;
                  });
                },
              ),
            if (collectAddress)
              CheckboxListTile(
                title: const Text('Show Address'),
                subtitle: const Text('Display residential or mailing address in attendance subtitle'),
                value: displayed.contains('address'),
                onChanged: (val) {
                  setState(() {
                    val == true ? displayed.add('address') : displayed.remove('address');
                    activeConfig['displayed_attributes'] = displayed;
                  });
                },
              ),
            if (collectRank)
              CheckboxListTile(
                title: const Text('Show Progression / Level'),
                subtitle: const Text('Display progression level badge and interactive promotion selector'),
                value: displayed.contains('rank'),
                onChanged: (val) {
                  setState(() {
                    val == true ? displayed.add('rank') : displayed.remove('rank');
                    activeConfig['displayed_attributes'] = displayed;
                  });
                },
              ),
            if (isHybrid)
              CheckboxListTile(
                title: const Text('Show Attendance Mode (Physical / Online)'),
                subtitle: const Text('Display whether student attends in-person or remotely'),
                value: displayed.contains('mode'),
                onChanged: (val) {
                  setState(() {
                    val == true ? displayed.add('mode') : displayed.remove('mode');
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

            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.sync_alt_rounded, size: 20, color: Color(0xFF1E40AF)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Attributes available here are synced with your "Config Register" tab. Turn on or off fields (like DOB, Address, Rank, Custom Attributes) in Config Register anytime.',
                      style: TextStyle(fontSize: 12, color: Colors.blue.shade900),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _activeCard = 3),
                    child: const Text('Go to Config Register →', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                  ),
                ],
              ),
            ),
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

  // Primary Key Validation Rule: Any attribute used as Primary Key must have all rows filled (non-null) and unique!
  void _onToggleRollNumberAsPrimaryKey() {
    // 1. If no students are enrolled yet, it is completely valid to enable
    if (_students.isEmpty) {
      setState(() => _registrationConfig['roll_number_as_id'] = true);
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
    setState(() => _registrationConfig['roll_number_as_id'] = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('All enrolled students validated! Roll Number enabled as Primary Key 🔑')),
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
              onChanged: (val) {
                setState(() {
                  _registrationConfig['collect_roll_number'] = val;
                  if (!val) {
                    _registrationConfig['roll_number_as_id'] = false;
                  }
                });
              },
            ),
            if (_registrationConfig['collect_roll_number'] == true)
              Padding(
                padding: const EdgeInsets.only(left: 16.0),
                child: CheckboxListTile(
                  title: const Text('Also use Roll Number as a Primary Key identifier', style: TextStyle(fontSize: 13)),
                  subtitle: const Text('Requires all enrolled students to have a unique, non-empty roll number', style: TextStyle(fontSize: 11, color: Colors.blueGrey)),
                  value: _registrationConfig['roll_number_as_id'] == true,
                  onChanged: (val) {
                    if (val == true) {
                      _onToggleRollNumberAsPrimaryKey();
                    } else {
                      setState(() => _registrationConfig['roll_number_as_id'] = false);
                    }
                  },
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
              title: const Text('Assign Progression / Level on Enrollment'),
              subtitle: const Text('When enabled, allows choosing the student\'s starting Progression / Level from a dropdown in Add Student.'),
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
                // If roll_number_as_id is checked, ensure all students have unique non-empty roll numbers
                if (_registrationConfig['roll_number_as_id'] == true && _students.isNotEmpty) {
                  final missing = _students.any((s) => (s['roll_number'] ?? '').toString().trim().isEmpty);
                  if (missing) {
                    _onToggleRollNumberAsPrimaryKey();
                    return;
                  }
                }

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

// 🎯 Interactive Avatar that shows a Pencil Icon on Hover and opens Edit Dialog on Click
class _HoverableAvatar extends StatefulWidget {
  final String label;
  final IconData? fallbackIcon;
  final VoidCallback onTap;
  final String tooltip;

  const _HoverableAvatar({
    required this.label,
    this.fallbackIcon,
    required this.onTap,
    required this.tooltip,
  });

  @override
  State<_HoverableAvatar> createState() => _HoverableAvatarState();
}

class _HoverableAvatarState extends State<_HoverableAvatar> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    const defaultBg = Color(0xFFEFF6FF);
    const hoveredBg = Color(0xFF1E40AF);

    return Tooltip(
      message: widget.tooltip.isNotEmpty ? widget.tooltip : 'Edit',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _isHovered ? hoveredBg : defaultBg,
              border: Border.all(
                color: _isHovered ? const Color(0xFF1E40AF) : Colors.blue.shade200,
                width: _isHovered ? 2 : 1,
              ),
              boxShadow: _isHovered
                  ? [BoxShadow(color: const Color(0xFF1E40AF).withAlpha(100), blurRadius: 8, spreadRadius: 1)]
                  : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (!_isHovered)
                  widget.fallbackIcon != null
                      ? Icon(widget.fallbackIcon, color: const Color(0xFF1E40AF), size: 22)
                      : Text(
                          widget.label.isNotEmpty ? widget.label : '?',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF1E40AF)),
                        ),
                if (_isHovered)
                  const Icon(Icons.edit_rounded, color: Colors.white, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
