// ignore_for_file: invalid_use_of_protected_member

part of '../batch_control_center_screen.dart';

extension _BatchAttendanceTabPart on _BatchControlCenterScreenState {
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.red),
                            tooltip: 'Delete Session',
                            onPressed: () => _confirmDeleteSession(session),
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
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: _showQrCodePanel ? const Color(0xFFEFF6FF) : Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              side: BorderSide(
                                color: _showQrCodePanel ? const Color(0xFF1E40AF) : Colors.grey.shade400,
                                width: _showQrCodePanel ? 1.5 : 1.0,
                              ),
                            ),
                            onPressed: () => updateState(() => _showQrCodePanel = !_showQrCodePanel),
                            icon: Icon(
                              _showQrCodePanel ? Icons.qr_code_2_rounded : Icons.qr_code_rounded,
                              size: 14,
                              color: const Color(0xFF1E40AF),
                            ),
                            label: Text(
                              _showQrCodePanel ? 'Hide Attendance QR ▴' : 'Show Attendance QR ▾',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                            ),
                          ),
                          if (sessionMode == 'online' || sessionMode == 'hybrid' || (widget.batch['class_mode'] == 'online' || widget.batch['class_mode'] == 'hybrid')) ...[
                            const SizedBox(width: 8),
                            _buildOnlineAttendanceMeetingButton(session),
                          ],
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
            if (_showQrCodePanel) ...[
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 16),
              _buildQrAttendancePanel(session, sessionDate, presentCount, totalCount),
            ],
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
                      if (_qrVerifiedStudentIds.contains(sId) && isPresent) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade50,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: Colors.teal.shade200),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.qr_code_scanner_rounded, size: 10, color: Color(0xFF0F766E)),
                              SizedBox(width: 3),
                              Text('QR Verified', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF0F766E))),
                            ],
                          ),
                        ),
                      ],
                      if (_onlineVerifiedStudentIds.contains(sId) && isPresent) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.indigo.shade50,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: Colors.indigo.shade200),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.videocam_rounded, size: 10, color: Color(0xFF3730A3)),
                              SizedBox(width: 3),
                              Text('Online Meet', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF3730A3))),
                            ],
                          ),
                        ),
                      ],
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

  Widget _buildQrAttendancePanel(
    Map<String, dynamic> session,
    DateTime sessionDate,
    int presentCount,
    int totalCount,
  ) {
    final qrPayload = jsonEncode({
      'action': 'batch_attendance_checkin',
      'batch_id': widget.batch['id'],
      'batch_name': widget.batch['name'],
      'session_id': session['id'],
      'session_title': session['title'] ?? 'Session',
      'session_date': session['session_date'] ?? DateTime.now().toIso8601String().substring(0, 10),
      'organization_id': widget.organization['id'],
    });

    final pct = totalCount > 0 ? ((presentCount / totalCount) * 100).toInt() : 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFBFDBFE), width: 1.2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. QR Code Card
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(15),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 150,
                  height: 150,
                  child: QrImageView(
                    data: qrPayload,
                    version: QrVersions.auto,
                    size: 150.0,
                    backgroundColor: Colors.white,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: Color(0xFF1E40AF),
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.camera_alt_rounded, size: 12, color: Color(0xFF1E40AF)),
                    SizedBox(width: 4),
                    Text(
                      'Scan to Mark Present',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 20),

          // 2. Info, Live Check-in Stats, and Controls
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.qr_code_scanner_rounded, color: Color(0xFF1E40AF), size: 20),
                    const SizedBox(width: 8),
                    const Text(
                      'Daily Attendance QR Code • Student Self Check-in',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF1E40AF)),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18, color: Colors.grey),
                      tooltip: 'Close QR Panel',
                      onPressed: () => updateState(() => _showQrCodePanel = false),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Students can scan this QR code with their mobile device camera at the reception to automatically mark their attendance as PRESENT for today\'s session (${session['title'] ?? 'Session'}).',
                  style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade700, height: 1.4),
                ),
                const SizedBox(height: 12),

                // Live Check-in Progress Bar & Pill
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.how_to_reg_rounded, size: 16, color: Colors.green),
                              const SizedBox(width: 6),
                              Text(
                                'Check-in Progress: $presentCount / $totalCount students ($pct%)',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: presentCount == totalCount && totalCount > 0
                                  ? Colors.green.shade50
                                  : Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              presentCount == totalCount && totalCount > 0
                                  ? '🎉 All Checked In'
                                  : '${totalCount - presentCount} Awaiting Check-in',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: presentCount == totalCount && totalCount > 0
                                    ? Colors.green.shade800
                                    : const Color(0xFF1E40AF),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: totalCount > 0 ? (presentCount / totalCount).clamp(0.0, 1.0) : 0.0,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(4),
                        backgroundColor: Colors.grey.shade100,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          presentCount == totalCount && totalCount > 0 ? Colors.green : const Color(0xFF1E40AF),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Action Buttons Row
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1E40AF),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      icon: const Icon(Icons.fullscreen_rounded, size: 16),
                      label: const Text('Fullscreen / Projector Mode'),
                      onPressed: () => _showFullscreenQrDialog(session, qrPayload, sessionDate, presentCount, totalCount),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        side: BorderSide(color: Colors.grey.shade400),
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 14, color: Color(0xFF1E40AF)),
                      label: const Text('Copy QR Payload', style: TextStyle(fontSize: 12, color: Color(0xFF1E40AF))),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: qrPayload));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Attendance QR payload copied to clipboard! 📋')),
                        );
                      },
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        side: const BorderSide(color: Colors.green),
                      ),
                      icon: const Icon(Icons.touch_app_rounded, size: 14, color: Colors.green),
                      label: const Text('Simulate Student Scan 📱', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.green)),
                      onPressed: () => _showSimulateStudentScanDialog(session),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showFullscreenQrDialog(
    Map<String, dynamic> session,
    String qrPayload,
    DateTime sessionDate,
    int presentCount,
    int totalCount,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 480,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.9,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.qr_code_scanner_rounded, color: Color(0xFF1E40AF), size: 22),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.batch['name'] ?? 'Class Session', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          Text(
                            '${session['title'] ?? 'Session'} • ${_formatDate(sessionDate)}',
                            style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade600),
                          ),
                        ],
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade300, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(20),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: SizedBox(
                  width: 250,
                  height: 250,
                  child: QrImageView(
                    data: qrPayload,
                    version: QrVersions.auto,
                    size: 250.0,
                    backgroundColor: Colors.white,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: Color(0xFF1E40AF),
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Point Camera or Student App at QR Code',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
              ),
              const SizedBox(height: 6),
              Text(
                'Attendance is automatically recorded the moment your phone detects the code.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade600),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.green.shade300),
                ),
                child: Text(
                  '🟢 $presentCount of $totalCount students checked in today',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.green.shade900),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  }

  Future<void> _processStudentQrCheckIn(String studentId, Map<String, dynamic> session) async {
    final st = _students.firstWhere(
      (s) => s['id'].toString() == studentId,
      orElse: () => {},
    );
    if (st.isEmpty) return;

    final studentName = st['full_name'] ?? 'Student';
    final alreadyPresent = _tempAttendanceStatus[studentId] == 'present';

    if (alreadyPresent) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('ℹ️ $studentName is already marked PRESENT today! No duplicate created. 👍'),
          backgroundColor: const Color(0xFF1E40AF),
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }

    // 1. Instantly update UI state
    updateState(() {
      _tempAttendanceStatus[studentId] = 'present';
      _qrVerifiedStudentIds.add(studentId);
    });

    // 2. Instantly persist to Supabase database (no need to wait for teacher's "Save Attendance")
    try {
      final sessionDate = session['session_date']?.toString() ?? DateTime.now().toIso8601String().substring(0, 10);
      await supabase.from('attendance_records').upsert({
        'session_id': session['id'],
        'batch_id': widget.batch['id'],
        'organization_id': widget.organization['id'],
        'student_id': studentId,
        'session_date': sessionDate,
        'status': 'present',
        'verification_mode': 'qr_scan',
        'marked_at': DateTime.now().toIso8601String(),
      }, onConflict: 'student_id, session_date, batch_id');

      // Refresh all batch attendance stats in background so header badges update live
      final allAttendanceData = await supabase
          .from('attendance_records')
          .select('id, session_id, student_id, status, session_date')
          .eq('batch_id', widget.batch['id']);
      if (mounted) {
        updateState(() {
          _allBatchAttendance = (allAttendanceData as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        });
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('📱 QR Check-in Success: $studentName marked PRESENT instantly in database! ✅'),
            backgroundColor: Colors.green.shade800,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('📱 Marked present locally, but cloud save error: $e'),
            backgroundColor: Colors.orange.shade800,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  }

  void _showSimulateStudentScanDialog(Map<String, dynamic> session) {
    if (_students.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No students enrolled in this batch yet.')),
      );
      return;
    }

    // Default to first absent student, or first student if all are present
    final absentStudents = _students.where((s) => _tempAttendanceStatus[s['id'].toString()] != 'present').toList();
    final defaultStudent = absentStudents.isNotEmpty ? absentStudents.first : _students.first;
    String? selectedStudentId = defaultStudent['id'].toString();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.qr_code_scanner_rounded, color: Colors.green),
              SizedBox(width: 8),
              Text('Simulate Student QR Scan'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Select any student who just arrived and scanned the center QR code:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: selectedStudentId,
                decoration: const InputDecoration(
                  labelText: 'Select Student',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person),
                ),
                items: _students.map((s) {
                  final sId = s['id'].toString();
                  final isAlreadyPresent = _tempAttendanceStatus[sId] == 'present';
                  return DropdownMenuItem<String>(
                    value: sId,
                    child: Text(
                      '${s['full_name']} ${isAlreadyPresent ? "(Already Present ✅)" : "(Absent ⏳)"}',
                      style: TextStyle(
                        fontSize: 13,
                        color: isAlreadyPresent ? Colors.green.shade800 : Colors.black87,
                        fontWeight: isAlreadyPresent ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  );
                }).toList(),
                onChanged: (val) => setDlgState(() => selectedStudentId = val),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
              icon: const Icon(Icons.check_rounded, size: 16),
              label: const Text('Simulate Scan & Check In'),
              onPressed: () {
                if (selectedStudentId != null) {
                  Navigator.pop(ctx);
                  _processStudentQrCheckIn(selectedStudentId!, session);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // ONLINE ATTENDANCE & LIVE MEETING LINK
  // ==========================================

  Widget _buildOnlineAttendanceMeetingButton(Map<String, dynamic> session) {
    final sessionConfig = _getSessionAttendanceConfig(session);
    final isActive = _isOnlineAttendanceActive(session);
    final remaining = _getOnlineAttendanceRemainingTime(session);
    final currentUrl = (sessionConfig['meeting_url'] ?? session['meeting_url'] ?? '').toString().trim();

    String timeLabel = '';
    if (isActive && remaining != null) {
      final mins = remaining.inMinutes;
      final secs = remaining.inSeconds % 60;
      timeLabel = ' (${mins}m ${secs.toString().padLeft(2, '0')}s)';
    }

    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        backgroundColor: isActive ? Colors.green.shade50 : (currentUrl.isNotEmpty ? Colors.red.shade50 : Colors.white),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        side: BorderSide(
          color: isActive ? Colors.green.shade600 : (currentUrl.isNotEmpty ? Colors.red.shade400 : Colors.grey.shade400),
          width: isActive ? 1.5 : 1.0,
        ),
      ),
      onPressed: () => _showOnlineMeetingAttendanceDialog(session),
      icon: Icon(
        isActive ? Icons.videocam_rounded : Icons.videocam_off_rounded,
        size: 14,
        color: isActive ? Colors.green.shade800 : (currentUrl.isNotEmpty ? Colors.red.shade700 : Colors.grey.shade700),
      ),
      label: Text(
        isActive
            ? 'Online Attendance: OPEN 🟢$timeLabel'
            : (currentUrl.isNotEmpty ? 'Online Attendance: CLOSED 🔴' : 'Meeting Link / Online Attendance 🔴'),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: isActive ? Colors.green.shade900 : (currentUrl.isNotEmpty ? Colors.red.shade800 : Colors.blueGrey.shade800),
        ),
      ),
    );
  }

  void _showOnlineMeetingAttendanceDialog(Map<String, dynamic> session) {
    final sessionConfig = _getSessionAttendanceConfig(session);
    final initialUrl = (sessionConfig['meeting_url'] ?? session['meeting_url'] ?? widget.batch['online_meeting_url'] ?? '').toString();
    final urlCtrl = TextEditingController(text: initialUrl);

    bool isCurrentlyActive = _isOnlineAttendanceActive(session);
    bool enableAttendance = isCurrentlyActive;
    int selectedMinutes = (sessionConfig['online_window_minutes'] as int?) ?? 10;
    if (selectedMinutes <= 0) selectedMinutes = 10;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final liveRemaining = _getOnlineAttendanceRemainingTime(session);
          final bool isLiveActive = _isOnlineAttendanceActive(session);

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isLiveActive ? Colors.green.shade50 : const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.videocam_rounded,
                    color: isLiveActive ? Colors.green.shade700 : const Color(0xFF1E40AF),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Online Attendance & Meeting Link',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${session['title'] ?? 'Session'} (${session['session_date']})',
                        style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade600),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Status Banner
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isLiveActive ? Colors.green.shade50 : Colors.red.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isLiveActive ? Colors.green.shade300 : Colors.red.shade200,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isLiveActive ? Icons.check_circle_rounded : Icons.lock_clock_rounded,
                            color: isLiveActive ? Colors.green.shade800 : Colors.red.shade800,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isLiveActive
                                      ? '🟢 Online Attendance is Currently OPEN'
                                      : '🔴 Online Attendance is Currently CLOSED',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: isLiveActive ? Colors.green.shade900 : Colors.red.shade900,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isLiveActive
                                      ? 'Students joining will be marked PRESENT automatically. '
                                          '${liveRemaining != null ? "Time remaining: ${liveRemaining.inMinutes}m ${liveRemaining.inSeconds % 60}s" : ""}'
                                      : 'Students clicking Join will NOT be marked present until you enable the window.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isLiveActive ? Colors.green.shade800 : Colors.red.shade800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Meeting URL TextField
                    TextField(
                      controller: urlCtrl,
                      decoration: InputDecoration(
                        labelText: 'Google Meet / Zoom / MS Teams Link',
                        hintText: 'https://meet.google.com/abc-defg-hij',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.link_rounded),
                        suffixIcon: urlCtrl.text.trim().isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.copy_rounded, size: 18),
                                tooltip: 'Copy Meeting Link',
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: urlCtrl.text.trim()));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Meeting link copied to clipboard! 📋')),
                                  );
                                },
                              )
                            : null,
                      ),
                      onChanged: (_) => setDlgState(() {}),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'ℹ️ This link stays saved for this session whether open or closed. You can update it anytime.',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 16),
                    const Divider(height: 1),
                    const SizedBox(height: 12),

                    // Toggle Enable Attendance Window
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Enable Online Attendance for Students',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      subtitle: const Text(
                        'When turned ON, students who click "Join Meeting" are automatically marked PRESENT in real time.',
                        style: TextStyle(fontSize: 12),
                      ),
                      value: enableAttendance,
                      activeThumbColor: Colors.green.shade700,
                      activeTrackColor: Colors.green.shade200,
                      onChanged: (val) {
                        setDlgState(() => enableAttendance = val);
                      },
                    ),

                    // Minutes duration picker if enabled
                    if (enableAttendance) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.blueGrey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Attendance Window Duration:',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [5, 10, 15, 20, 30, 45, 60].map((mins) {
                                final isSel = selectedMinutes == mins;
                                return ChoiceChip(
                                  label: Text('$mins mins'),
                                  selected: isSel,
                                  selectedColor: Colors.green.shade600,
                                  labelStyle: TextStyle(
                                    color: isSel ? Colors.white : Colors.black87,
                                    fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                                    fontSize: 12,
                                  ),
                                  onSelected: (sel) {
                                    if (sel) setDlgState(() => selectedMinutes = mins);
                                  },
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '⏱️ The widget will stay GREEN for $selectedMinutes minutes from when you save. After that, it turns RED automatically.',
                              style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade700, fontStyle: FontStyle.italic),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),
                    const Divider(height: 1),
                    const SizedBox(height: 12),

                    // Test Simulation button
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF1E40AF),
                        side: const BorderSide(color: Color(0xFF1E40AF)),
                      ),
                      icon: const Icon(Icons.laptop_chromebook_rounded, size: 16),
                      label: const Text('Simulate Student Online Join & Check-In 💻', style: TextStyle(fontSize: 12)),
                      onPressed: () {
                        _showSimulateStudentOnlineJoinDialog(session);
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              if (isLiveActive)
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
                  icon: const Icon(Icons.stop_circle_outlined, size: 16),
                  label: const Text('Turn Off Now 🔴'),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _toggleOnlineAttendance(
                      session: session,
                      meetingUrl: urlCtrl.text.trim(),
                      enable: false,
                      minutes: selectedMinutes,
                    );
                  },
                ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: enableAttendance ? Colors.green.shade700 : const Color(0xFF1E40AF),
                  foregroundColor: Colors.white,
                ),
                icon: Icon(enableAttendance ? Icons.timer_outlined : Icons.save_rounded, size: 16),
                label: Text(enableAttendance ? 'Save & Start Window ($selectedMinutes mins) 🟢' : 'Save Meeting Link 💾'),
                onPressed: () async {
                  Navigator.pop(ctx);
                  await _toggleOnlineAttendance(
                    session: session,
                    meetingUrl: urlCtrl.text.trim(),
                    enable: enableAttendance,
                    minutes: selectedMinutes,
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _toggleOnlineAttendance({
    required Map<String, dynamic> session,
    required String meetingUrl,
    required bool enable,
    required int minutes,
  }) async {
    final updatedConfig = _getSessionAttendanceConfig(session);
    final expiresAt = enable ? DateTime.now().add(Duration(minutes: minutes)).toIso8601String() : null;

    updatedConfig['meeting_url'] = meetingUrl;
    updatedConfig['online_attendance_enabled'] = enable;
    updatedConfig['online_attendance_expires_at'] = expiresAt;
    updatedConfig['online_window_minutes'] = minutes;

    try {
      await supabase.from('class_sessions').update({
        'meeting_url': meetingUrl,
        'attendance_config': updatedConfig,
      }).eq('id', session['id']);

      updateState(() {
        session['meeting_url'] = meetingUrl;
        session['attendance_config'] = updatedConfig;
        if (_selectedSession != null && _selectedSession!['id'] == session['id']) {
          _selectedSession!['meeting_url'] = meetingUrl;
          _selectedSession!['attendance_config'] = updatedConfig;
        }
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              enable
                  ? '🟢 Online Attendance is now OPEN for $minutes minutes! Widget is green.'
                  : '🔴 Online Attendance window is now CLOSED. Widget turned red.',
            ),
            backgroundColor: enable ? Colors.green.shade800 : Colors.red.shade800,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update online attendance: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _processStudentOnlineCheckIn(String studentId, Map<String, dynamic> session) async {
    final st = _students.firstWhere(
      (s) => s['id'].toString() == studentId,
      orElse: () => {},
    );
    if (st.isEmpty) return;

    final studentName = st['full_name'] ?? 'Student';
    final isWindowOpen = _isOnlineAttendanceActive(session);

    if (!isWindowOpen) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔴 Online attendance window is currently CLOSED for this session. Teacher must enable the window to record attendance.'),
          backgroundColor: Color(0xFF991B1B),
          duration: Duration(seconds: 4),
        ),
      );
      return;
    }

    final alreadyPresent = _tempAttendanceStatus[studentId] == 'present';
    if (alreadyPresent) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('ℹ️ $studentName is already marked PRESENT today! No duplicate created. 👍'),
          backgroundColor: const Color(0xFF1E40AF),
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }

    // 1. Instantly update UI state
    updateState(() {
      _tempAttendanceStatus[studentId] = 'present';
      _onlineVerifiedStudentIds.add(studentId);
    });

    // 2. Instantly persist to Supabase database (no need to wait for teacher's "Save Attendance")
    try {
      final sessionDate = session['session_date']?.toString() ?? DateTime.now().toIso8601String().substring(0, 10);
      await supabase.from('attendance_records').upsert({
        'session_id': session['id'],
        'batch_id': widget.batch['id'],
        'organization_id': widget.organization['id'],
        'student_id': studentId,
        'session_date': sessionDate,
        'status': 'present',
        'verification_mode': 'online_meet',
        'marked_at': DateTime.now().toIso8601String(),
      }, onConflict: 'student_id, session_date, batch_id');

      // Refresh all batch attendance stats in background so header badges update live
      final allAttendanceData = await supabase
          .from('attendance_records')
          .select('id, session_id, student_id, status, session_date')
          .eq('batch_id', widget.batch['id']);
      if (mounted) {
        updateState(() {
          _allBatchAttendance = (allAttendanceData as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        });
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('💻 Online Check-in Success: $studentName joined meeting and marked PRESENT in database! ✅'),
            backgroundColor: Colors.indigo.shade800,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('💻 Marked present locally, but cloud save error: $e'),
            backgroundColor: Colors.orange.shade800,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  }

  void _showSimulateStudentOnlineJoinDialog(Map<String, dynamic> session) {
    if (_students.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No students enrolled in this batch yet.')),
      );
      return;
    }

    final absentStudents = _students.where((s) => _tempAttendanceStatus[s['id'].toString()] != 'present').toList();
    final defaultStudent = absentStudents.isNotEmpty ? absentStudents.first : _students.first;
    String? selectedStudentId = defaultStudent['id'].toString();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.videocam_rounded, color: Colors.indigo),
              SizedBox(width: 8),
              Text('Simulate Student Online Join'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Select a student who just clicked "Join Meeting" from their student portal:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: selectedStudentId,
                decoration: const InputDecoration(
                  labelText: 'Select Student',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person),
                ),
                items: _students.map((s) {
                  final sId = s['id'].toString();
                  final isAlreadyPresent = _tempAttendanceStatus[sId] == 'present';
                  return DropdownMenuItem<String>(
                    value: sId,
                    child: Text(
                      '${s['full_name']} ${isAlreadyPresent ? "(Already Present ✅)" : "(Absent ⏳)"}',
                      style: TextStyle(
                        fontSize: 13,
                        color: isAlreadyPresent ? Colors.green.shade800 : Colors.black87,
                        fontWeight: isAlreadyPresent ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  );
                }).toList(),
                onChanged: (val) => setDlgState(() => selectedStudentId = val),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo, foregroundColor: Colors.white),
              icon: const Icon(Icons.login_rounded, size: 16),
              label: const Text('Simulate Join & Check In'),
              onPressed: () {
                if (selectedStudentId != null) {
                  Navigator.pop(ctx);
                  _processStudentOnlineCheckIn(selectedStudentId!, session);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
