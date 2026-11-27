// ignore_for_file: invalid_use_of_protected_member

part of '../batch_control_center_screen.dart';

extension _BatchRosterTabPart on _BatchControlCenterScreenState {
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
      updateState(() {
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
                LinearProgressIndicator(
                  value: _batchCapacity > 0 ? min(1.0, _students.length / _batchCapacity) : 1.0,
                  backgroundColor: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(4),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isExceeded ? const Color(0xFFDC2626) : const Color(0xFF2563EB),
                  ),
                  minHeight: 6,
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
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 2),
                      Text('${t['email']}${t['phone'] != null ? ' • ${t['phone']}' : ''}', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _buildTeacherSubjectBadge(t),
                          () {
                            final rawJoin = (t['joining_date'] ?? t['created_at'])?.toString();
                            final parsedJoin = rawJoin != null ? DateTime.tryParse(rawJoin) : null;
                            if (parsedJoin == null) return const SizedBox.shrink();
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: const Color(0xFFBFDBFE)),
                              ),
                              child: Text(
                                'Joined: ${_formatDate(DateTime(parsedJoin.year, parsedJoin.month, parsedJoin.day))}',
                                style: const TextStyle(fontSize: 11, color: Color(0xFF1E40AF), fontWeight: FontWeight.w600),
                              ),
                            );
                          }(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: Text(
                              'Privileges: ${t['can_add_teachers'] == true ? 'Add Faculty, ' : ''}${t['can_add_students'] == true ? 'Add Students, ' : ''}${t['can_edit_saved_attendance'] == true ? 'Edit Attendance' : 'View Attendance'}',
                              style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade700),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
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

                final stStats = _getStudentAttendanceStats(s['id'].toString());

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
                            '${studentLevel['name']}',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                          ),
                        ),
                      ],
                      const SizedBox(width: 8),
                      _buildAttendanceBadge(stStats),
                    ],
                  ),
                  subtitle: Builder(builder: (ctx) {
                    final cd = s['custom_data'] is Map ? Map<String, dynamic>.from(s['custom_data'] as Map) : <String, dynamic>{};
                    final dob = s['date_of_birth'] ?? cd['dob'];
                    final addr = cd['address'];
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
                                    child: Text('${lvl['name']}', style: const TextStyle(fontSize: 12)),
                                  );
                                }),
                              ],
                              onChanged: (newLevelId) async {
                                updateState(() {
                                  s['current_level_id'] = newLevelId;
                                });
                                try {
                                  await supabase.from('students').update({
                                    'current_level_id': newLevelId,
                                  }).eq('id', s['id']);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Updated rank for ${s['full_name']}! 🎗️ (Default carried forward)'),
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

    final batchPlans = _getBatchPlans();
    final batchStart = _getBatchStartDate();
    final batchEnd = _getBatchEndDate();
    final currencySymbol = _batchCurrencySymbol;

    // Default plan from batch config if any, or first plan
    final defaultPlan = batchPlans.firstWhere(
      (p) => p['is_default'] == true,
      orElse: () => batchPlans.isNotEmpty ? batchPlans.first : {'id': 'monthly_1m', 'name': 'Monthly (1 Month)', 'months': 1, 'days': 0, 'amount': 2000},
    );

    String regSelectedPlanId = defaultPlan['id']?.toString() ?? 'monthly_1m';
    final regPlanNameCtrl = TextEditingController(text: defaultPlan['name']?.toString() ?? 'Monthly Plan');
    final regMonthsCtrl = TextEditingController(text: (defaultPlan['months'] ?? 1).toString());
    final regDaysCtrl = TextEditingController(text: (defaultPlan['days'] ?? 0).toString());
    final regTotalAmountCtrl = TextEditingController(text: (defaultPlan['amount'] ?? 2000).toString());
    final regPaidAmountCtrl = TextEditingController(text: (defaultPlan['amount'] ?? 2000).toString());
    DateTime studentJoiningDate = (batchStart != null && DateTime.now().isBefore(batchStart)) ? batchStart : DateTime.now();
    DateTime regStartDate = (batchStart != null && DateTime.now().isBefore(batchStart)) ? batchStart : DateTime.now();
    String regStatus = 'paid'; // 'paid', 'pending', 'unpaid'
    DateTime? regPromisedDate;
    String regPaymentMethod = 'UPI';
    final regRefCtrl = TextEditingController();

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

                  // 🎗️ Progression Rank Dropdown (if enabled in Config Register)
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
                                child: Text(lvl['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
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

                  // 📅 STUDENT JOINING DATE (Restricted to batch start date)
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () async {
                      final effectiveFirst = batchStart ?? DateTime(2020);
                      final safeInit = studentJoiningDate.isBefore(effectiveFirst)
                          ? effectiveFirst
                          : (studentJoiningDate.isAfter(DateTime(2035)) ? DateTime(2035) : studentJoiningDate);
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: safeInit,
                        firstDate: effectiveFirst,
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        setDialogState(() {
                          studentJoiningDate = picked;
                        });
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Joining Date',
                        helperText: 'Date student joined the batch (cannot be before batch start date).',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.event_available_rounded, color: Color(0xFF1E40AF)),
                      ),
                      child: Text(
                        _formatDate(studentJoiningDate),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ),

                  // 💳 FEE PLAN & MEMBERSHIP SUBSCRIPTION
                  const SizedBox(height: 18),
                  const Divider(),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.card_membership_rounded, size: 18, color: Color(0xFF1E40AF)),
                      const SizedBox(width: 8),
                      const Text(
                        'Fee Plan & Subscription',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E40AF)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Fee Plan Selection Dropdown
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Select Fee Plan *',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.loyalty_rounded),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: regSelectedPlanId,
                        items: [
                          ...batchPlans.map((p) => DropdownMenuItem(
                                value: p['id'].toString(),
                                child: Text('${p['name']} • $currencySymbol${p['amount']} (${p['months']} mo${(p['days'] ?? 0) > 0 ? ', ${p['days']} d' : ''})${p['is_default'] == true ? ' [Default]' : ''}'),
                              )),
                          const DropdownMenuItem(
                            value: 'custom',
                            child: Text(
                              '✨ + Custom Plan for this student',
                              style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          if (val == null) return;
                          setDialogState(() {
                            regSelectedPlanId = val;
                            if (val == 'custom') {
                              regPlanNameCtrl.text = 'Custom Plan';
                            } else {
                              final match = batchPlans.where((item) => item['id'].toString() == val);
                              if (match.isNotEmpty) {
                                final p = match.first;
                                regPlanNameCtrl.text = p['name']?.toString() ?? 'Plan';
                                regMonthsCtrl.text = (p['months'] ?? 1).toString();
                                regDaysCtrl.text = (p['days'] ?? 0).toString();
                                regTotalAmountCtrl.text = (p['amount'] ?? 2000).toString();
                                if (regStatus == 'paid') {
                                  regPaidAmountCtrl.text = regTotalAmountCtrl.text;
                                }
                              }
                            }
                          });
                        },
                      ),
                    ),
                  ),

                  // If Custom Plan is selected, allow configuring custom plan name, months, days, fee
                  if (regSelectedPlanId == 'custom') ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: regPlanNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Custom Plan Name *',
                        hintText: 'e.g. 3 Months 5 Days Intensive',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: regMonthsCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Months *',
                              helperText: 'e.g. 3',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setDialogState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: regDaysCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Extra Days',
                              helperText: 'e.g. 5 days',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setDialogState(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: regTotalAmountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Total Fee Amount ($currencySymbol) *',
                        prefixText: '$currencySymbol ',
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (val) {
                        setDialogState(() {
                          if (regStatus == 'paid') {
                            regPaidAmountCtrl.text = val;
                          }
                        });
                      },
                    ),
                  ],

                  const SizedBox(height: 12),

                  // Start Date Picker & Calculated End Date Preview
                  Builder(
                    builder: (context) {
                      final m = int.tryParse(regMonthsCtrl.text.trim()) ?? 1;
                      final d = int.tryParse(regDaysCtrl.text.trim()) ?? 0;
                      final unconstrainedEnd = _calculateEndDate(regStartDate, m, d);
                      final isCapped = batchEnd != null && unconstrainedEnd.isAfter(batchEnd);
                      final calculatedEnd = isCapped ? batchEnd : unconstrainedEnd;

                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text('Start Date', style: TextStyle(fontSize: 11, color: Colors.blueGrey)),
                                      const SizedBox(height: 4),
                                      OutlinedButton.icon(
                                        icon: const Icon(Icons.calendar_today_rounded, size: 14),
                                        label: Text(_formatDate(regStartDate), style: const TextStyle(fontSize: 12)),
                                        onPressed: () async {
                                          final effectiveFirst = batchStart ?? DateTime(2020);
                                          final safeInit = regStartDate.isBefore(effectiveFirst)
                                              ? effectiveFirst
                                              : (regStartDate.isAfter(DateTime(2035)) ? DateTime(2035) : regStartDate);
                                          final picked = await showDatePicker(
                                            context: ctx,
                                            initialDate: safeInit,
                                            firstDate: effectiveFirst,
                                            lastDate: DateTime(2035),
                                          );
                                          if (picked != null) {
                                            setDialogState(() => regStartDate = picked);
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text('Subscription Ends', style: TextStyle(fontSize: 11, color: Colors.blueGrey)),
                                      const SizedBox(height: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: isCapped ? Colors.amber.shade100 : Colors.blue.shade100,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          _formatDate(calculatedEnd),
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: isCapped ? Colors.amber.shade900 : const Color(0xFF1E40AF),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (isCapped) ...[
                              const SizedBox(height: 8),
                              Text(
                                '⚠️ Notice: Plan duration exceeds batch end date (${_formatDate(batchEnd)}). The end date has been capped. Extend the batch term in "Edit Term" to allow dates beyond this.',
                                style: TextStyle(fontSize: 10, color: Colors.amber.shade900, height: 1.2),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 12),

                  // Payment Status Selection
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Payment Status *',
                      border: OutlineInputBorder(),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: regStatus,
                        items: const [
                          DropdownMenuItem(value: 'paid', child: Text('PAID 🟢 (Full Fee Received)')),
                          DropdownMenuItem(value: 'pending', child: Text('PENDING 🟡 (Partial Payment / Balance Due)')),
                          DropdownMenuItem(value: 'unpaid', child: Text('UNPAID 🔴 (Not Yet Paid)')),
                        ],
                        onChanged: (val) {
                          if (val == null) return;
                          setDialogState(() {
                            regStatus = val;
                            if (val == 'paid') {
                              regPaidAmountCtrl.text = regTotalAmountCtrl.text;
                            } else if (val == 'unpaid') {
                              regPaidAmountCtrl.text = '0';
                            }
                          });
                        },
                      ),
                    ),
                  ),

                  // If Pending, show amount paid, balance due and promised date
                  if (regStatus == 'pending') ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: regPaidAmountCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Amount Paid ($currencySymbol)',
                              prefixText: '$currencySymbol ',
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => setDialogState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Builder(
                            builder: (context) {
                              final total = num.tryParse(regTotalAmountCtrl.text.trim()) ?? 0;
                              final paid = num.tryParse(regPaidAmountCtrl.text.trim()) ?? 0;
                              final due = (total - paid).clamp(0, total);
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                                decoration: BoxDecoration(
                                  color: Colors.amber.shade50,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.amber.shade200),
                                ),
                                child: Text('Due: $currencySymbol$due', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.amber.shade900, fontSize: 13)),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.event_available_rounded, size: 14),
                      label: Text(
                        regPromisedDate != null ? 'Promised By: ${_formatDate(regPromisedDate!)}' : 'Select Promised Due Date',
                        style: TextStyle(color: regPromisedDate != null ? Colors.black87 : Colors.blueGrey),
                      ),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: regPromisedDate ?? DateTime.now().add(const Duration(days: 7)),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setDialogState(() => regPromisedDate = picked);
                        }
                      },
                    ),
                  ],

                  if (regStatus != 'unpaid') ...[
                    const SizedBox(height: 12),
                    InputDecorator(
                      decoration: const InputDecoration(labelText: 'Payment Method', border: OutlineInputBorder()),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: regPaymentMethod,
                          items: const [
                            DropdownMenuItem(value: 'UPI', child: Text('UPI (GPay / PhonePe / Paytm)')),
                            DropdownMenuItem(value: 'Cash', child: Text('Cash')),
                            DropdownMenuItem(value: 'Card', child: Text('Card (Debit / Credit)')),
                            DropdownMenuItem(value: 'Bank Transfer', child: Text('Bank Transfer (NEFT / IMPS)')),
                            DropdownMenuItem(value: 'Other', child: Text('Other')),
                          ],
                          onChanged: (val) {
                            if (val != null) setDialogState(() => regPaymentMethod = val);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: regRefCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Transaction Note / Reference ID',
                        hintText: 'e.g. UPI Ref / Receipt #1234',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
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
                    'joining_date': '${studentJoiningDate.year}-${studentJoiningDate.month.toString().padLeft(2, '0')}-${studentJoiningDate.day.toString().padLeft(2, '0')}',
                    if (dobCtrl.text.trim().isNotEmpty) 'dob': dobCtrl.text.trim(),
                    if (addrCtrl.text.trim().isNotEmpty) 'address': addrCtrl.text.trim(),
                  },
                  'enrollment_status': 'active',
                }).select().maybeSingle();

                // Create initial fee subscription record for this student
                if (inserted != null) {
                  final newStudentId = inserted['id'].toString();
                  final finalTotal = num.tryParse(regTotalAmountCtrl.text.trim()) ?? 0;
                  final finalPaid = regStatus == 'paid'
                      ? finalTotal
                      : (regStatus == 'unpaid' ? 0 : (num.tryParse(regPaidAmountCtrl.text.trim()) ?? 0));
                  final finalBalance = (finalTotal - finalPaid).clamp(0, finalTotal);
                  final m = int.tryParse(regMonthsCtrl.text.trim()) ?? 1;
                  final d = int.tryParse(regDaysCtrl.text.trim()) ?? 0;
                  DateTime regCalculatedEnd = _calculateEndDate(regStartDate, m, d);
                  if (batchEnd != null && regCalculatedEnd.isAfter(batchEnd)) {
                    regCalculatedEnd = batchEnd;
                  }

                  try {
                    await supabase.from('batch_fee_records').insert({
                      'batch_id': widget.batch['id'],
                      'student_id': newStudentId,
                      'cycle_period_key': '${regStartDate.year}-${regStartDate.month.toString().padLeft(2, '0')}',
                      'plan_name': regPlanNameCtrl.text.trim().isNotEmpty ? regPlanNameCtrl.text.trim() : 'Subscription Plan',
                      'plan_duration_months': m,
                      'plan_duration_days': d,
                      'start_date': '${regStartDate.year}-${regStartDate.month.toString().padLeft(2, '0')}-${regStartDate.day.toString().padLeft(2, '0')}',
                      'end_date': '${regCalculatedEnd.year}-${regCalculatedEnd.month.toString().padLeft(2, '0')}-${regCalculatedEnd.day.toString().padLeft(2, '0')}',
                      'total_fee': finalTotal,
                      'amount_paid': finalPaid,
                      'balance_due': finalBalance,
                      'status': regStatus,
                      'payment_method': regPaymentMethod,
                      'reference_note': regRefCtrl.text.trim().isNotEmpty ? regRefCtrl.text.trim() : null,
                      'promised_due_date': (regStatus != 'paid' && regPromisedDate != null)
                          ? '${regPromisedDate!.year}-${regPromisedDate!.month.toString().padLeft(2, '0')}-${regPromisedDate!.day.toString().padLeft(2, '0')}'
                          : null,
                    });
                  } catch (e) {
                    debugPrint('Initial fee subscription insert error: $e');
                  }
                }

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

  Widget _buildTeacherSubjectBadge(Map<String, dynamic> t) {
    final rawSlots = t['assigned_slots'];
    final List<int> assignedSlots = (rawSlots is List) ? rawSlots.map((e) => (e as num).toInt()).toList() : [];
    final effectiveTemplates = _getEffectiveDailySessionTemplates();
    final bool isAll = assignedSlots.isEmpty;
    String label = 'All Subjects / Sessions';
    if (!isAll) {
      final names = assignedSlots.map((s) {
        final tmpl = effectiveTemplates.firstWhere((e) => e['slot'] == s, orElse: () => {'name': 'Slot #$s'});
        return _extractSubjectName({'slot_name': tmpl['name']});
      }).toList();
      label = names.join(', ');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: isAll ? const Color(0xFFEFF6FF) : const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: isAll ? const Color(0xFFBFDBFE) : const Color(0xFFBBF7D0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isAll ? Icons.all_inclusive_rounded : Icons.menu_book_rounded,
            size: 12,
            color: isAll ? const Color(0xFF1E40AF) : const Color(0xFF16A34A),
          ),
          const SizedBox(width: 4),
          Text(
            isAll ? 'Authorized: All Subjects' : 'Authorized: $label',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: isAll ? const Color(0xFF1E40AF) : const Color(0xFF15803D),
            ),
          ),
        ],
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
    final List<int> assignedSlots = [];
    bool canAddTeachers = false;
    bool canAddStudents = true;
    bool canDeleteStudents = false;
    bool canEditAttendance = false;
    final batchStart = _getBatchStartDate();
    DateTime teacherJoiningDate = (batchStart != null && DateTime.now().isBefore(batchStart)) ? batchStart : DateTime.now();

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
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () async {
                      final effectiveFirst = batchStart ?? DateTime(2020);
                      final safeInit = teacherJoiningDate.isBefore(effectiveFirst)
                          ? effectiveFirst
                          : (teacherJoiningDate.isAfter(DateTime(2035)) ? DateTime(2035) : teacherJoiningDate);
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: safeInit,
                        firstDate: effectiveFirst,
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        setDialogState(() => teacherJoiningDate = picked);
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Joining Date',
                        helperText: 'Date teacher joined the batch (cannot be before batch start date).',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.event_available_rounded, color: Color(0xFF1E40AF)),
                      ),
                      child: Text(
                        _formatDate(teacherJoiningDate),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text('Subject & Session Attendance Authorization:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 4),
                  const Text('Specify which class sessions / subjects this teacher is authorized to conduct attendance for:', style: TextStyle(fontSize: 11, color: Colors.blueGrey)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('All Sessions (All Subjects)', style: TextStyle(fontSize: 12)),
                        selected: assignedSlots.isEmpty,
                        selectedColor: const Color(0xFF1E40AF),
                        labelStyle: TextStyle(
                          color: assignedSlots.isEmpty ? Colors.white : const Color(0xFF1E40AF),
                          fontWeight: assignedSlots.isEmpty ? FontWeight.bold : FontWeight.normal,
                        ),
                        onSelected: (selected) {
                          if (selected) {
                            setDialogState(() => assignedSlots.clear());
                          }
                        },
                      ),
                      ..._getEffectiveDailySessionTemplates().map((tmpl) {
                        final slotNum = (tmpl['slot'] as num).toInt();
                        final cleanSubject = _extractSubjectName({'slot_name': tmpl['name']});
                        final isSelected = assignedSlots.contains(slotNum);
                        return FilterChip(
                          label: Text('Slot $slotNum: $cleanSubject', style: TextStyle(fontSize: 12, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
                          selected: isSelected,
                          selectedColor: const Color(0xFFDBEAFE),
                          checkmarkColor: const Color(0xFF1E40AF),
                          labelStyle: TextStyle(color: isSelected ? const Color(0xFF1E40AF) : const Color(0xFF334155)),
                          onSelected: (selected) {
                            setDialogState(() {
                              if (selected) {
                                if (!assignedSlots.contains(slotNum)) {
                                  assignedSlots.add(slotNum);
                                  assignedSlots.sort();
                                }
                              } else {
                                assignedSlots.remove(slotNum);
                              }
                            });
                          },
                        );
                      }),
                    ],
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
                  'assigned_slots': assignedSlots,
                  'joining_date': '${teacherJoiningDate.year}-${teacherJoiningDate.month.toString().padLeft(2, '0')}-${teacherJoiningDate.day.toString().padLeft(2, '0')}',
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
    final batchStart = _getBatchStartDate();
    DateTime currentJoiningDate = _getStudentJoiningDate(student);

    final batchMode = (_registrationConfig['attendance_mode'] ?? widget.batch['class_mode'] ?? 'physical').toString();
    final isHybrid = batchMode == 'hybrid';
    bool studentIsOnline = student['is_online'] == true;

    String? selectedRankId = student['current_level_id']?.toString();

    final customAttrs = List<Map<String, dynamic>>.from(_registrationConfig['custom_attributes'] ?? []);
    final Map<String, TextEditingController> customControllers = {};
    for (final attr in customAttrs) {
      final key = attr['name']?.toString() ?? '';
      if (key.isNotEmpty && key != 'joining_date') {
        customControllers[key] = TextEditingController(text: (customData[key] ?? '').toString());
      }
    }
    for (final entry in customData.entries) {
      if (entry.key != 'dob' && entry.key != 'address' && entry.key != 'joining_date' && !customControllers.containsKey(entry.key)) {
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
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.military_tech_rounded, color: Colors.amber),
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
                                child: Text(lvl['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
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

                  // Student Joining Date (Attendance before this date will be marked Nill)
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () async {
                      final effectiveFirst = batchStart ?? DateTime(2020);
                      final safeInit = currentJoiningDate.isBefore(effectiveFirst)
                          ? effectiveFirst
                          : (currentJoiningDate.isAfter(DateTime(2035)) ? DateTime(2035) : currentJoiningDate);
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: safeInit,
                        firstDate: effectiveFirst,
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        setDialogState(() {
                          currentJoiningDate = picked;
                        });
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Joining Date 📅',
                        helperText: 'Date student joined the batch. Prior attendance is marked NILL (not absent).',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.event_available_rounded, color: Color(0xFF1E40AF)),
                      ),
                      child: Text(
                        _formatDate(currentJoiningDate),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ),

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
                  if (entry.key == 'joining_date') continue;
                  final val = entry.value.text.trim();
                  if (val.isNotEmpty) {
                    updatedCustom[entry.key] = val;
                  } else {
                    updatedCustom.remove(entry.key);
                  }
                }
                updatedCustom['joining_date'] =
                    '${currentJoiningDate.year}-${currentJoiningDate.month.toString().padLeft(2, '0')}-${currentJoiningDate.day.toString().padLeft(2, '0')}';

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
    final rawSlots = teacher['assigned_slots'];
    final List<int> assignedSlots = (rawSlots is List) ? rawSlots.map((e) => (e as num).toInt()).toList() : [];
    final batchStart = _getBatchStartDate();
    final rawTeacherJoin = (teacher['joining_date'] ?? teacher['created_at'])?.toString();
    final parsedTeacherJoin = rawTeacherJoin != null ? DateTime.tryParse(rawTeacherJoin) : null;
    DateTime teacherJoiningDate = parsedTeacherJoin != null
        ? DateTime(parsedTeacherJoin.year, parsedTeacherJoin.month, parsedTeacherJoin.day)
        : ((batchStart != null && DateTime.now().isBefore(batchStart)) ? batchStart : DateTime.now());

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
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () async {
                      final effectiveFirst = batchStart ?? DateTime(2020);
                      final safeInit = teacherJoiningDate.isBefore(effectiveFirst)
                          ? effectiveFirst
                          : (teacherJoiningDate.isAfter(DateTime(2035)) ? DateTime(2035) : teacherJoiningDate);
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: safeInit,
                        firstDate: effectiveFirst,
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        setDialogState(() => teacherJoiningDate = picked);
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Joining Date',
                        helperText: 'Date teacher joined the batch (cannot be before batch start date).',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.event_available_rounded, color: Color(0xFF1E40AF)),
                      ),
                      child: Text(
                        _formatDate(teacherJoiningDate),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text('Subject & Session Attendance Authorization:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 4),
                  const Text('Specify which class sessions / subjects this teacher is authorized to conduct attendance for:', style: TextStyle(fontSize: 11, color: Colors.blueGrey)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('All Sessions (All Subjects)', style: TextStyle(fontSize: 12)),
                        selected: assignedSlots.isEmpty,
                        selectedColor: const Color(0xFF1E40AF),
                        labelStyle: TextStyle(
                          color: assignedSlots.isEmpty ? Colors.white : const Color(0xFF1E40AF),
                          fontWeight: assignedSlots.isEmpty ? FontWeight.bold : FontWeight.normal,
                        ),
                        onSelected: (selected) {
                          if (selected) {
                            setDialogState(() => assignedSlots.clear());
                          }
                        },
                      ),
                      ..._getEffectiveDailySessionTemplates().map((tmpl) {
                        final slotNum = (tmpl['slot'] as num).toInt();
                        final cleanSubject = _extractSubjectName({'slot_name': tmpl['name']});
                        final isSelected = assignedSlots.contains(slotNum);
                        return FilterChip(
                          label: Text('Slot $slotNum: $cleanSubject', style: TextStyle(fontSize: 12, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
                          selected: isSelected,
                          selectedColor: const Color(0xFFDBEAFE),
                          checkmarkColor: const Color(0xFF1E40AF),
                          labelStyle: TextStyle(color: isSelected ? const Color(0xFF1E40AF) : const Color(0xFF334155)),
                          onSelected: (selected) {
                            setDialogState(() {
                              if (selected) {
                                if (!assignedSlots.contains(slotNum)) {
                                  assignedSlots.add(slotNum);
                                  assignedSlots.sort();
                                }
                              } else {
                                assignedSlots.remove(slotNum);
                              }
                            });
                          },
                        );
                      }),
                    ],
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
                    'assigned_slots': assignedSlots,
                    'joining_date': '${teacherJoiningDate.year}-${teacherJoiningDate.month.toString().padLeft(2, '0')}-${teacherJoiningDate.day.toString().padLeft(2, '0')}',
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
}
