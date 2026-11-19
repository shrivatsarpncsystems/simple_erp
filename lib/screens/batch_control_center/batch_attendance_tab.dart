// ignore_for_file: invalid_use_of_protected_member

part of '../batch_control_center_screen.dart';

extension BatchAttendanceTabPart on _BatchControlCenterScreenState {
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

    final sessionDateStr = session['session_date']?.toString();
    final sessionDate = sessionDateStr != null ? (DateTime.tryParse(sessionDateStr) ?? DateTime.now()) : DateTime.now();

    int presentCount = 0;
    for (final s in _students) {
      if (_tempAttendanceStatus[s['id'].toString()] == 'present') {
        presentCount++;
      }
    }
    final int totalCount = _students.length;
    final int absentCount = totalCount - presentCount;

    // Filter students by attendance status filter (Total, Present, Absent) and search query
    final filtered = _students.where((s) {
      final sId = s['id'].toString();
      final isPresent = _tempAttendanceStatus[sId] == 'present';

      // 1. Status Filter
      if (_attendanceFilterStatus == 'present' && !isPresent) return false;
      if (_attendanceFilterStatus == 'absent' && isPresent) return false;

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
                            updateState(() {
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
                            updateState(() {
                              for (final st in _students) {
                                _tempAttendanceStatus[st['id'].toString()] = 'absent';
                              }
                            });
                          },
                        ),
                        const SizedBox(width: 8),
                        _buildAttendanceFilterTab(
                          filter: 'total',
                          label: 'Total',
                          count: totalCount,
                          activeBgColor: const Color(0xFF1E40AF),
                          activeTextColor: Colors.white,
                          inactiveBgColor: Colors.blue.shade50,
                          inactiveBorderColor: Colors.blue.shade200,
                          inactiveTextColor: const Color(0xFF1E40AF),
                          icon: Icons.groups_rounded,
                        ),
                        const SizedBox(width: 6),
                        _buildAttendanceFilterTab(
                          filter: 'present',
                          label: 'Present',
                          count: presentCount,
                          activeBgColor: Colors.green.shade600,
                          activeTextColor: Colors.white,
                          inactiveBgColor: Colors.green.shade50,
                          inactiveBorderColor: Colors.green.shade200,
                          inactiveTextColor: Colors.green.shade800,
                          icon: Icons.check_circle_rounded,
                        ),
                        const SizedBox(width: 6),
                        _buildAttendanceFilterTab(
                          filter: 'absent',
                          label: 'Absent',
                          count: absentCount,
                          activeBgColor: Colors.red.shade600,
                          activeTextColor: Colors.white,
                          inactiveBgColor: Colors.red.shade50,
                          inactiveBorderColor: Colors.red.shade200,
                          inactiveTextColor: Colors.red.shade800,
                          icon: Icons.cancel_rounded,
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
                      updateState(() => _studentSearchQuery = '');
                    },
                  )
                : null,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
          ),
          onChanged: (val) => updateState(() => _studentSearchQuery = val.trim()),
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
                      onPressed: () => updateState(() => _activeCard = 1),
                      icon: const Icon(Icons.person_add_rounded),
                      label: const Text('Add Student'),
                    ),
                  ],
                ),
              ),
            ),
          )
        else if (filtered.isEmpty)
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: Center(
                child: Column(
                  children: [
                    const Icon(Icons.filter_alt_off_rounded, size: 36, color: Colors.blueGrey),
                    const SizedBox(height: 8),
                    Text(
                      _attendanceFilterStatus == 'present'
                          ? 'No students marked present yet for this session.'
                          : _attendanceFilterStatus == 'absent'
                              ? 'No students marked absent! All are present. 🎉'
                              : 'No students found matching "$_studentSearchQuery".',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: Colors.blueGrey, fontWeight: FontWeight.w500),
                    ),
                    if (_attendanceFilterStatus != 'total' || _studentSearchQuery.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFF1E40AF)),
                          foregroundColor: const Color(0xFF1E40AF),
                        ),
                        onPressed: () {
                          _studentSearchController.clear();
                          updateState(() {
                            _studentSearchQuery = '';
                            _attendanceFilterStatus = 'total';
                          });
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 14),
                        label: const Text('Show All Students (Total)'),
                      ),
                    ],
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
                      if (displayedAttrs.contains('payment')) ...[
                        const SizedBox(width: 8),
                        _buildPaymentStatusBadgeForSession(
                          _getStudentActivePlanForDate(sId, sessionDate),
                          sessionDate,
                        ),
                      ],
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
                                updateState(() {
                                  student['current_level_id'] = newLevelId;
                                });
                                try {
                                  await supabase.from('students').update({
                                    'current_level_id': newLevelId,
                                  }).eq('id', student['id']);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Updated rank for ${student['full_name']}! 🎗️'),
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
                          updateState(() {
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
                  CheckboxListTile(
                    dense: true,
                    title: const Text('Show Fee / Payment Status', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: const Text('Display fee status badge (Paid / Pending / Unpaid) for this session cycle', style: TextStyle(fontSize: 11)),
                    value: displayed.contains('payment'),
                    onChanged: (val) {
                      setDialogState(() {
                        val == true ? displayed.add('payment') : displayed.remove('payment');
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

  Widget _buildAttendanceFilterTab({
    required String filter,
    required String label,
    required int count,
    required Color activeBgColor,
    required Color activeTextColor,
    required Color inactiveBgColor,
    required Color inactiveBorderColor,
    required Color inactiveTextColor,
    required IconData icon,
  }) {
    final isSelected = _attendanceFilterStatus == filter;
    return InkWell(
      onTap: () => updateState(() => _attendanceFilterStatus = filter),
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? activeBgColor : inactiveBgColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? activeBgColor : inactiveBorderColor,
            width: isSelected ? 1.5 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: activeBgColor.withAlpha(50),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: isSelected ? activeTextColor : inactiveTextColor,
            ),
            const SizedBox(width: 5),
            Text(
              '$label: $count',
              style: TextStyle(
                color: isSelected ? activeTextColor : inactiveTextColor,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
