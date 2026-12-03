import 'dart:convert';
import 'package:flutter/material.dart';
import '../constants/verification_words.dart';
import '../main.dart'; // To access the global 'supabase' client
import 'organization_setup_screen.dart';
import 'owner_dashboard_screen.dart';

class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  List<Map<String, dynamic>> _organizations = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchOrganizations();
  }

  // Load existing organizations so the owner can jump directly into their dashboard
  Future<void> _fetchOrganizations() async {
    try {
      final data = await supabase
          .from('organizations')
          .select('id, name, slug, category, attendance_mode, has_levels, terminology')
          .order('created_at', ascending: false);

      if (mounted) {
        setState(() {
          _organizations = (data as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Dialog to edit organization name and auto-updating URL slug
  void _showEditOrganizationDialog(Map<String, dynamic> org) {
    final nameController = TextEditingController(text: org['name']?.toString() ?? '');
    final slugController = TextEditingController(text: org['slug']?.toString() ?? '');
    bool autoSyncSlug = true;
    String? errorMessage;
    bool isSaving = false;

    String cleanSlug(String val) {
      return val
          .toLowerCase()
          .trim()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
          .replaceAll(RegExp(r'^-+|-+$'), '');
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          clipBehavior: Clip.antiAlias,
          titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
          actionsPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.business_rounded, color: Color(0xFF1E40AF), size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Edit Organization',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
            ],
          ),
          content: Container(
            width: 480,
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.65,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blueGrey.shade100),
            ),
            clipBehavior: Clip.antiAlias,
            child: Scrollbar(
              thumbVisibility: true,
              child: SingleChildScrollView(
                clipBehavior: Clip.antiAlias,
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Organization Name
                    const Text(
                      'Organization Name:',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF1E293B)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        hintText: 'e.g. Zenith Martial Arts, Apex Academy',
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                      onChanged: (val) {
                        setDialogState(() {
                          errorMessage = null;
                          if (autoSyncSlug) {
                            slugController.text = cleanSlug(val);
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 18),

                    // Organization URL Slug
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Shareable Portal URL (Slug):',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF1E293B)),
                        ),
                        if (!autoSyncSlug)
                          InkWell(
                            onTap: () {
                              setDialogState(() {
                                autoSyncSlug = true;
                                slugController.text = cleanSlug(nameController.text);
                              });
                            },
                            child: const Text(
                              'Auto-sync with Name',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: slugController,
                      decoration: const InputDecoration(
                        prefixText: 'yourapp.com/',
                        prefixStyle: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                        hintText: 'zenith-martial-arts',
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                      onChanged: (val) {
                        setDialogState(() {
                          errorMessage = null;
                          autoSyncSlug = false;
                        });
                      },
                    ),
                    const SizedBox(height: 12),

                    // Live Preview Banner
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.link_rounded, size: 18, color: Color(0xFF1E40AF)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Live URL Preview',
                                  style: TextStyle(fontSize: 10, color: Colors.blueGrey, fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'yourapp.com/${cleanSlug(slugController.text)}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Warning / Note
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.amber.shade200),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline_rounded, size: 15, color: Colors.amber.shade900),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Changing the organization name will update the URL slug. Existing bookmarks and student links will automatically point to the updated URL.',
                              style: TextStyle(fontSize: 11, color: Colors.amber.shade900, height: 1.35),
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline_rounded, size: 16, color: Colors.red),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                errorMessage!,
                                style: const TextStyle(fontSize: 12, color: Colors.red, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E40AF),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: isSaving
                  ? null
                  : () async {
                      final newName = nameController.text.trim();
                      if (newName.isEmpty) {
                        setDialogState(() => errorMessage = 'Please enter an organization name.');
                        return;
                      }

                      var finalSlug = cleanSlug(slugController.text);
                      if (finalSlug.isEmpty) {
                        finalSlug = cleanSlug(newName);
                      }
                      if (finalSlug.isEmpty) {
                        setDialogState(() => errorMessage = 'Please enter a valid URL slug.');
                        return;
                      }

                      setDialogState(() {
                        isSaving = true;
                        errorMessage = null;
                      });

                      try {
                        final existing = await supabase
                            .from('organizations')
                            .select('id')
                            .eq('slug', finalSlug)
                            .neq('id', org['id'])
                            .maybeSingle();

                        if (existing != null) {
                          setDialogState(() {
                            isSaving = false;
                            errorMessage = 'The URL "yourapp.com/$finalSlug" is already taken. Please choose another.';
                          });
                          return;
                        }

                        await supabase.from('organizations').update({
                          'name': newName,
                          'slug': finalSlug,
                        }).eq('id', org['id']);

                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                        }

                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Updated organization "$newName" (yourapp.com/$finalSlug) successfully.'),
                            ),
                          );
                          _fetchOrganizations();
                        }
                      } catch (e) {
                        setDialogState(() {
                          isSaving = false;
                          errorMessage = 'Failed to update organization: $e';
                        });
                      }
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteOrganization(Map<String, dynamic> org) async {
    final challengeWord = getRandomVerificationWord();
    final wordController = TextEditingController();
    bool isMatch = false;

    final confirm = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.warning_amber_rounded, color: Colors.red.shade700, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Delete "${org['name']}"?',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
                  Text(
                    'This action is irreversible. All batches, class sessions, students, assessments, and fee records for this organization will be permanently removed.',
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'To confirm permanent deletion, please enter this security word:',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Center(
                      child: SelectableText(
                        challengeWord,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2.0,
                          color: Colors.red.shade900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: wordController,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Type "$challengeWord" to confirm',
                      hintText: 'Enter "$challengeWord"',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                    ),
                    onChanged: (val) {
                      final match = val.trim().toLowerCase() == challengeWord.toLowerCase();
                      if (match != isMatch) {
                        setDialogState(() => isMatch = match);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isMatch ? Colors.red.shade700 : Colors.grey.shade300,
                foregroundColor: Colors.white,
                elevation: isMatch ? 2 : 0,
              ),
              onPressed: isMatch ? () => Navigator.pop(ctx, true) : null,
              child: const Text('Delete Permanently'),
            ),
          ],
        ),
      ),
    );

    if (confirm == true) {
      try {
        final deleted = await supabase
            .from('organizations')
            .delete()
            .eq('id', org['id'])
            .select('id');
        if (deleted.isEmpty) {
          throw Exception('Organization could not be deleted (permission denied or already removed).');
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Organization "${org['name']}" deleted permanently.'),
              backgroundColor: Colors.red.shade700,
            ),
          );
          _fetchOrganizations();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Delete failed: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: ScrollConfiguration(
          behavior: const _NoScrollbarBehavior(),
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 40.0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // App Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withAlpha(25),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Universal Studio & Academy ERP',
                      style: TextStyle(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Main Heading
                  Text(
                    'Organization Control Center',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Subtitle
                  Text(
                    'Built for owners of Sports Academies, Music & Dance Studios, and Tuition Centers.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      color: Colors.blueGrey.shade600,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 36),

                  // Primary Action Card: Create Organization
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(color: Colors.blue.shade100, width: 1.5),
                    ),
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(28.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade50,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.add_business_rounded, color: Color(0xFF1E40AF), size: 28),
                              ),
                              const SizedBox(width: 16),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Create New Academy',
                                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                    ),
                                    Text(
                                      'Setup your classes, levels, and get your shareable student link',
                                      style: TextStyle(fontSize: 13, color: Colors.blueGrey),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (context) => const OrganizationSetupScreen(),
                                  ),
                                );
                                _fetchOrganizations(); // Refresh list when returning
                              },
                              icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                              label: const Text('Create Organization Wizard'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF1E40AF),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Section: Your Existing Organizations
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Your Active Organizations',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.refresh, size: 20),
                        tooltip: 'Refresh',
                        onPressed: _fetchOrganizations,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (_isLoading)
                    const Padding(
                      padding: EdgeInsets.all(32.0),
                      child: CircularProgressIndicator(),
                    )
                  else if (_organizations.isEmpty)
                    Card(
                      elevation: 0,
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: Colors.grey.shade200),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.all(24.0),
                        child: Center(
                          child: Text(
                            'No organizations created yet.\nClick the button above to create your first academy!',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.blueGrey, height: 1.4),
                          ),
                        ),
                      ),
                    )
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _organizations.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final org = _organizations[index];
                        final name = org['name']?.toString() ?? 'Unnamed';
                        final slug = org['slug']?.toString() ?? '';
                        final category = org['category']?.toString() ?? 'sports';

                        String? customIcon;
                        final term = org['terminology'];
                        if (term is Map) {
                          customIcon = term['icon']?.toString();
                        } else if (term is String && term.isNotEmpty) {
                          try {
                            final decoded = jsonDecode(term);
                            if (decoded is Map) {
                              customIcon = decoded['icon']?.toString();
                            }
                          } catch (_) {}
                        }

                        String iconText = customIcon ?? '🥋';
                        if (customIcon == null || customIcon.isEmpty) {
                          if (name.toLowerCase().contains('martial') || name.toLowerCase().contains('karate')) {
                            iconText = '🥋';
                          } else if (category == 'sports') {
                            iconText = '🏃';
                          } else if (category == 'hobby') {
                            iconText = '🎨';
                          } else if (category == 'academics') {
                            iconText = '📚';
                          }
                        }

                        return Card(
                          elevation: 0,
                          color: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: Colors.grey.shade200),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            leading: Container(
                              width: 44,
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(iconText, style: const TextStyle(fontSize: 22)),
                            ),
                            title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('yourapp.com/$slug • Category: ${category.toUpperCase()}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined, size: 20, color: Color(0xFF1E40AF)),
                                  tooltip: 'Edit Organization Name & URL',
                                  onPressed: () => _showEditOrganizationDialog(org),
                                ),
                                IconButton(
                                  icon: Icon(Icons.delete_outline_rounded, size: 20, color: Colors.grey.shade400),
                                  tooltip: 'Delete Organization',
                                  onPressed: () => _deleteOrganization(org),
                                ),
                                const SizedBox(width: 4),
                                const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Colors.grey),
                              ],
                            ),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (context) => OwnerDashboardScreen(organization: org),
                                ),
                              ).then((_) => _fetchOrganizations());
                            },
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
}

// Custom ScrollBehavior to completely suppress the scrollbar
class _NoScrollbarBehavior extends ScrollBehavior {
  const _NoScrollbarBehavior();

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    return child;
  }
}
