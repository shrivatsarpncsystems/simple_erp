// ignore_for_file: invalid_use_of_protected_member

part of '../batch_control_center_screen.dart';

extension _BatchConfigAttendanceTabPart on _BatchControlCenterScreenState {
  // ==========================================
  // CARD 2: CONFIGURE ATTENDANCE (ONLY DECIDES ATTRIBUTES TO SHOW)
  // ==========================================

  List<String> _getEffectiveDisplayedAttributes() {
    if (_selectedSession != null) {
      final raw = _selectedSession!['attendance_config'];
      if (raw is Map && raw['displayed_attributes'] is List) {
        return List<String>.from(raw['displayed_attributes']);
      }
    }
    final rawBatch = _attendanceConfig['displayed_attributes'];
    if (rawBatch is List) {
      return List<String>.from(rawBatch);
    }
    return ['name', 'phone', 'rank'];
  }

  void _toggleAttendanceAttribute(String attr, bool enable) {
    updateState(() {
      if (_selectedSession != null) {
        final config = Map<String, dynamic>.from(
          _selectedSession!['attendance_config'] is Map
              ? _selectedSession!['attendance_config'] as Map
              : _attendanceConfig,
        );
        final list = List<String>.from(config['displayed_attributes'] ?? ['name', 'phone', 'rank']);
        if (enable) {
          if (!list.contains(attr)) list.add(attr);
        } else {
          list.remove(attr);
        }
        config['displayed_attributes'] = list;
        _selectedSession!['attendance_config'] = config;

        // Keep _sessions list in sync
        final idx = _sessions.indexWhere((s) => s['id'] == _selectedSession!['id']);
        if (idx != -1) {
          _sessions[idx]['attendance_config'] = Map<String, dynamic>.from(config);
        }
      } else {
        final config = Map<String, dynamic>.from(_attendanceConfig);
        final list = List<String>.from(config['displayed_attributes'] ?? ['name', 'phone', 'rank']);
        if (enable) {
          if (!list.contains(attr)) list.add(attr);
        } else {
          list.remove(attr);
        }
        config['displayed_attributes'] = list;
        _attendanceConfig = config;
      }
    });
  }

  Widget _buildConfigureAttendanceCard() {
    final hasSession = _selectedSession != null;
    final displayed = _getEffectiveDisplayedAttributes();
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

            // Attendance Health Target Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDFA),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF99F6E4)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFCCFBF1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.health_and_safety_rounded, color: Color(0xFF0F766E), size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'Attendance Health Benchmark Target: ',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F766E)),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F766E),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '≥$_attendanceHealthThreshold%',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Minimum attendance percentage required for students to be marked eligible & healthy in this batch (1% to 100%).',
                          style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade700),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFF0F766E)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    icon: const Icon(Icons.edit_rounded, size: 14, color: Color(0xFF0F766E)),
                    label: const Text('Edit Target', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F766E))),
                    onPressed: _showEditAttendanceHealthDialog,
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
                onChanged: (val) => _toggleAttendanceAttribute('roll_number', val == true),
              ),
            if (collectPhone)
              CheckboxListTile(
                title: const Text('Show Phone Number'),
                subtitle: const Text('Display contact number in student subtitle'),
                value: displayed.contains('phone'),
                onChanged: (val) => _toggleAttendanceAttribute('phone', val == true),
              ),
            if (collectDob)
              CheckboxListTile(
                title: const Text('Show Date of Birth (DOB)'),
                subtitle: const Text('Display student birth date in attendance subtitle'),
                value: displayed.contains('dob'),
                onChanged: (val) => _toggleAttendanceAttribute('dob', val == true),
              ),
            if (collectAddress)
              CheckboxListTile(
                title: const Text('Show Address'),
                subtitle: const Text('Display residential or mailing address in attendance subtitle'),
                value: displayed.contains('address'),
                onChanged: (val) => _toggleAttendanceAttribute('address', val == true),
              ),
            if (collectRank)
              CheckboxListTile(
                title: const Text('Show Progression / Level'),
                subtitle: const Text('Display progression level badge and interactive promotion selector'),
                value: displayed.contains('rank'),
                onChanged: (val) => _toggleAttendanceAttribute('rank', val == true),
              ),
            if (isHybrid)
              CheckboxListTile(
                title: const Text('Show Attendance Mode (Physical / Online)'),
                subtitle: const Text('Display whether student attends in-person or remotely'),
                value: displayed.contains('mode'),
                onChanged: (val) => _toggleAttendanceAttribute('mode', val == true),
              ),
            CheckboxListTile(
              title: const Text('Show Fee / Payment Status'),
              subtitle: const Text('Display fee status badge (Paid / Pending / Unpaid) for this session cycle'),
              value: displayed.contains('payment'),
              onChanged: (val) => _toggleAttendanceAttribute('payment', val == true),
            ),
            ...customAttrs.map((attr) {
              final attrName = attr['name']?.toString() ?? '';
              return CheckboxListTile(
                title: Text('Show $attrName (Custom)'),
                value: displayed.contains(attrName),
                onChanged: (val) => _toggleAttendanceAttribute(attrName, val == true),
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
                    onPressed: () => updateState(() => _activeCard = 3),
                    child: const Text('Go to Config Register ➔', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E40AF), foregroundColor: Colors.white),
              onPressed: () async {
                final currentAttrs = _getEffectiveDisplayedAttributes();

                if (hasSession) {
                  final config = Map<String, dynamic>.from(
                    _selectedSession!['attendance_config'] is Map
                        ? _selectedSession!['attendance_config'] as Map
                        : _attendanceConfig,
                  );
                  config['displayed_attributes'] = currentAttrs;

                  await _saveSessionAttendanceConfig(
                    session: _selectedSession!,
                    updatedConfig: config,
                    updateBatchDefault: true,
                  );
                } else {
                  final newConfig = Map<String, dynamic>.from(_attendanceConfig);
                  newConfig['displayed_attributes'] = currentAttrs;

                  await supabase.from('batches').update({
                    'attendance_config': newConfig,
                  }).eq('id', widget.batch['id']);

                  updateState(() {
                    _attendanceConfig = newConfig;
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
