import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart'; // To access the global 'supabase' client

class OrganizationSetupScreen extends StatefulWidget {
  const OrganizationSetupScreen({super.key});

  @override
  State<OrganizationSetupScreen> createState() => _OrganizationSetupScreenState();
}

class _OrganizationSetupScreenState extends State<OrganizationSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _slugController = TextEditingController();

  // Wizard State
  String _selectedCategory = 'sports'; // 'sports', 'hobby', 'academics'
  String _selectedEmoji = '🥋'; // Selected discipline icon
  String _attendanceMode = 'hybrid'; // 'offline', 'online_meet', 'hybrid'
  bool _hasLevels = true;
  final String _themeColor = '#1E40AF'; // Default navy blue
  bool _isLoading = false;

  // Available emojis based on category (static const so it survives hot-reloads)
  static const Map<String, List<String>> _categoryEmojis = {
    'sports': ['🥋', '🏃', '🏊', '🏸', '🎾', '⚽', '🏋️', '🥊', '🧘', '🏀'],
    'hobby': ['🎨', '💃', '🎵', '🎸', '🎹', '♟️', '🎭', '📸', '🏺', '✍️'],
    'academics': ['📚', '📐', '🔬', '💻', '🧪', '🌍', '🤖', '🧮', '📖', '🎓'],
  };

  // Auto-generate slug from name
  void _onNameChanged(String value) {
    final cleanSlug = value
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    _slugController.text = cleanSlug;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _slugController.dispose();
    super.dispose();
  }

  // 🚀 Write directly to live Supabase database
  Future<void> _handleGoLive() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final name = _nameController.text.trim();
      final slug = _slugController.text.trim();

      // Configure universal terminology based on category
      Map<String, String> terminology;
      if (_selectedCategory == 'sports') {
        terminology = {
          'icon': _selectedEmoji,
          'level_label': 'Rank',
          'instructor_label': 'Coach / Instructor',
          'batch_label': 'Batch',
        };
      } else if (_selectedCategory == 'hobby') {
        terminology = {
          'icon': _selectedEmoji,
          'level_label': 'Grade / Level',
          'instructor_label': 'Teacher / Guru',
          'batch_label': 'Batch',
        };
      } else {
        terminology = {
          'icon': _selectedEmoji,
          'level_label': 'Level / Standard',
          'instructor_label': 'Faculty / Tutor',
          'batch_label': 'Batch',
        };
      }

      // Insert into Supabase
      await supabase.from('organizations').insert({
        'name': name,
        'slug': slug,
        'category': _selectedCategory,
        'attendance_mode': _attendanceMode,
        'has_levels': _hasLevels,
        'theme_color': _themeColor,
        'terminology': terminology,
        'is_live': true,
      });

      if (!mounted) return;

      // Show Success Dialog with their new shareable URL
      _showSuccessDialog(name, slug);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save organization: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSuccessDialog(String name, String slug) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Colors.green, size: 28),
            SizedBox(width: 10),
            Text('Academy is Live! 🚀'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Congratulations! "$name" has been created and saved in Supabase.',
              style: const TextStyle(height: 1.4),
            ),
            const SizedBox(height: 16),
            const Text(
              'Your Shareable Student URL:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      'yourapp.com/$slug',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, size: 18, color: Color(0xFF1E40AF)),
                    tooltip: 'Copy Link',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: 'yourapp.com/$slug'));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Copied link to clipboard! 📋')),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop(); // Close dialog
              Navigator.of(context).pop(); // Back to landing page
            },
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Your Organization'),
        centerTitle: true,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Step 1: Pick Your Domain',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _buildCategoryOption('sports', 'Sports & Fitness', 'Athletics, Swimming, Martial Arts'),
                          const SizedBox(width: 10),
                          _buildCategoryOption('hobby', 'Arts & Music', 'Dance, Music, Fine Arts'),
                          const SizedBox(width: 10),
                          _buildCategoryOption('academics', 'Academics & STEM', 'Tuition, Science, Coding'),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Choose Your Discipline Icon:',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.grey.shade700),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: (_categoryEmojis[_selectedCategory] ?? []).map((emoji) {
                          final isSelected = _selectedEmoji == emoji;
                          return InkWell(
                            onTap: () => setState(() => _selectedEmoji = emoji),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              width: 44,
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isSelected ? Colors.blue.shade50 : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isSelected ? const Color(0xFF1E40AF) : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                              child: Text(emoji, style: const TextStyle(fontSize: 22)),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 28),

                      const Text(
                        'Step 2: Academy Identity',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _nameController,
                        onChanged: _onNameChanged,
                        decoration: const InputDecoration(
                          labelText: 'Academy / Business Name',
                          hintText: 'e.g. Zenith Martial Arts',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty ? 'Please enter a name' : null,
                      ),
                      const SizedBox(height: 16),

                      TextFormField(
                        controller: _slugController,
                        readOnly: true, // Non-editable, automatically generated
                        decoration: InputDecoration(
                          labelText: 'Shareable URL (Auto-generated)',
                          prefixText: 'yourapp.com/',
                          prefixStyle: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                          filled: true,
                          fillColor: Colors.grey.shade50,
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.copy_rounded, size: 20),
                            tooltip: 'Copy URL',
                            onPressed: () {
                              final slug = _slugController.text.trim();
                              if (slug.isNotEmpty) {
                                Clipboard.setData(ClipboardData(text: 'yourapp.com/$slug'));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Copied URL to clipboard! 📋'),
                                    duration: Duration(seconds: 2),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty ? 'Please enter an academy name above' : null,
                      ),
                      const SizedBox(height: 28),

                      const Text(
                        'Step 3: Class Rules',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: _attendanceMode,
                        decoration: const InputDecoration(
                          labelText: 'Attendance Mode',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'hybrid', child: Text('Both Offline & Google Meet (Hybrid)')),
                          DropdownMenuItem(value: 'offline', child: Text('Physical / Offline Only')),
                          DropdownMenuItem(value: 'online_meet', child: Text('Google Meet Online Only')),
                        ],
                        onChanged: (val) => setState(() => _attendanceMode = val!),
                      ),
                      const SizedBox(height: 16),

                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Track Levels / Belts / Grades?', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('Toggle OFF for casual classes or standard tuition'),
                        value: _hasLevels,
                        onChanged: (val) => setState(() => _hasLevels = val),
                      ),
                      const SizedBox(height: 32),

                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _handleGoLive,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1E40AF),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Go Live ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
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
    );
  }

  Widget _buildCategoryOption(String value, String title, String subtitle) {
    final isSelected = _selectedCategory == value;
    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() {
            _selectedCategory = value;
            _selectedEmoji = (_categoryEmojis[value] ?? ['⭐']).first;
          });
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFFEFF6FF) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? const Color(0xFF1E40AF) : Colors.grey.shade300,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: isSelected ? const Color(0xFF1E40AF) : Colors.black87,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

