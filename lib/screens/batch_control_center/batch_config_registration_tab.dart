import 'package:flutter/material.dart';
import '../../main.dart';

class BatchConfigRegistrationTab extends StatefulWidget {
  final Map<String, dynamic> batch;
  final Map<String, dynamic> registrationConfig;
  final List<Map<String, dynamic>> levels;
  final List<Map<String, dynamic>> students;
  final VoidCallback onToggleRollNumberAsPrimaryKey;
  final ValueChanged<Map<String, dynamic>> onConfigSaved;

  const BatchConfigRegistrationTab({
    super.key,
    required this.batch,
    required this.registrationConfig,
    required this.levels,
    required this.students,
    required this.onToggleRollNumberAsPrimaryKey,
    required this.onConfigSaved,
  });

  @override
  State<BatchConfigRegistrationTab> createState() => _BatchConfigRegistrationTabState();
}

class _BatchConfigRegistrationTabState extends State<BatchConfigRegistrationTab> {
  Map<String, dynamic> get _registrationConfig => widget.registrationConfig;
  List<Map<String, dynamic>> get _levels => widget.levels;
  List<Map<String, dynamic>> get _students => widget.students;
  void _onToggleRollNumberAsPrimaryKey() => widget.onToggleRollNumberAsPrimaryKey();
  void updateState(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  @override
  Widget build(BuildContext context) => _buildConfigureRegistrationCard();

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
            const Text('Student Registration Configuration', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text('Specify what details and form fields to collect when enrolling students into this batch:'),
            const SizedBox(height: 20),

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
                updateState(() {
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
                      updateState(() => _registrationConfig['roll_number_as_id'] = false);
                    }
                  },
                ),
              ),
            SwitchListTile(
              title: const Text('Collect Phone Number'),
              value: _registrationConfig['collect_phone'] == true,
              onChanged: (val) => updateState(() => _registrationConfig['collect_phone'] = val),
            ),
            SwitchListTile(
              title: const Text('Collect Date of Birth'),
              value: _registrationConfig['collect_dob'] == true,
              onChanged: (val) => updateState(() => _registrationConfig['collect_dob'] = val),
            ),
            SwitchListTile(
              title: const Text('Collect Physical Address'),
              value: _registrationConfig['collect_address'] == true,
              onChanged: (val) => updateState(() => _registrationConfig['collect_address'] = val),
            ),
            SwitchListTile(
              title: const Text('Assign Progression / Level on Enrollment'),
              subtitle: const Text('When enabled, allows choosing the student\'s starting Progression / Level from a dropdown in Add Student.'),
              secondary: const Icon(Icons.military_tech_rounded, color: Colors.amber),
              value: _registrationConfig['collect_rank'] == true,
              onChanged: (val) => updateState(() => _registrationConfig['collect_rank'] = val),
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
                              ? 'Configured Ranks (${_levels.length}): ${_levels.map((l) => "${l['name']}").join("  ➔  ")}\nThis selected rank becomes the student\'s default rank and automatically carries forward each session.'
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
                      updateState(() {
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

                await supabase.from('batches').update({
                  'registration_config': _registrationConfig,
                }).eq('id', widget.batch['id']);

                widget.onConfigSaved(_registrationConfig);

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
                updateState(() => _registrationConfig['custom_attributes'] = list);
              },
              child: const Text('Add Attribute'),
            ),
          ],
        ),
      ),
    );
  }
}
