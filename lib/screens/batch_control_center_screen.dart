// ignore_for_file: invalid_use_of_protected_member

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:excel/excel.dart' as xl;
import 'package:pdf/pdf.dart' as p;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../main.dart'; // Access global 'supabase' client
import '../utils/file_download_helper.dart';
import 'batch_assessment_screen.dart';

part 'batch_control_center/batch_attendance_tab.dart';
part 'batch_control_center/batch_roster_tab.dart';
part 'batch_control_center/batch_config_attendance_tab.dart';
part 'batch_control_center/batch_config_registration_tab.dart';
part 'batch_control_center/batch_payments_tab.dart';
part 'batch_control_center/batch_download_attendance_tab.dart';

const List<String> kMonths = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'
];

const List<String> kMonthsShort = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

const List<Map<String, String>> kCountryDialCodes = [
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

const List<Map<String, String>> kWorldCurrencies = [
  {'code': 'INR', 'symbol': '₹', 'name': 'Indian Rupee', 'country': 'India'},
  {'code': 'USD', 'symbol': '\$', 'name': 'US Dollar', 'country': 'United States'},
  {'code': 'EUR', 'symbol': '€', 'name': 'Euro', 'country': 'European Union'},
  {'code': 'GBP', 'symbol': '£', 'name': 'British Pound', 'country': 'United Kingdom'},
  {'code': 'AED', 'symbol': 'AED', 'name': 'UAE Dirham', 'country': 'United Arab Emirates'},
  {'code': 'CAD', 'symbol': 'CA\$', 'name': 'Canadian Dollar', 'country': 'Canada'},
  {'code': 'AUD', 'symbol': 'A\$', 'name': 'Australian Dollar', 'country': 'Australia'},
  {'code': 'SGD', 'symbol': 'S\$', 'name': 'Singapore Dollar', 'country': 'Singapore'},
  {'code': 'JPY', 'symbol': '¥', 'name': 'Japanese Yen', 'country': 'Japan'},
  {'code': 'SAR', 'symbol': 'SAR', 'name': 'Saudi Riyal', 'country': 'Saudi Arabia'},
  {'code': 'QAR', 'symbol': 'QAR', 'name': 'Qatari Riyal', 'country': 'Qatar'},
  {'code': 'KWD', 'symbol': 'KWD', 'name': 'Kuwaiti Dinar', 'country': 'Kuwait'},
  {'code': 'BHD', 'symbol': 'BHD', 'name': 'Bahraini Dinar', 'country': 'Bahrain'},
  {'code': 'OMR', 'symbol': 'OMR', 'name': 'Omani Rial', 'country': 'Oman'},
  {'code': 'MYR', 'symbol': 'RM', 'name': 'Malaysian Ringgit', 'country': 'Malaysia'},
  {'code': 'NZD', 'symbol': 'NZ\$', 'name': 'New Zealand Dollar', 'country': 'New Zealand'},
  {'code': 'CHF', 'symbol': 'CHF', 'name': 'Swiss Franc', 'country': 'Switzerland'},
  {'code': 'ZAR', 'symbol': 'R', 'name': 'South African Rand', 'country': 'South Africa'},
  {'code': 'CNY', 'symbol': '¥', 'name': 'Chinese Yuan', 'country': 'China'},
  {'code': 'HKD', 'symbol': 'HK\$', 'name': 'Hong Kong Dollar', 'country': 'Hong Kong'},
  {'code': 'KRW', 'symbol': '₩', 'name': 'South Korean Won', 'country': 'South Korea'},
  {'code': 'THB', 'symbol': '฿', 'name': 'Thai Baht', 'country': 'Thailand'},
  {'code': 'IDR', 'symbol': 'Rp', 'name': 'Indonesian Rupiah', 'country': 'Indonesia'},
  {'code': 'PHP', 'symbol': '₱', 'name': 'Philippine Peso', 'country': 'Philippines'},
  {'code': 'VND', 'symbol': '₫', 'name': 'Vietnamese Dong', 'country': 'Vietnam'},
  {'code': 'BRL', 'symbol': 'R\$', 'name': 'Brazilian Real', 'country': 'Brazil'},
  {'code': 'MXN', 'symbol': 'Mex\$', 'name': 'Mexican Peso', 'country': 'Mexico'},
  {'code': 'TRY', 'symbol': '₺', 'name': 'Turkish Lira', 'country': 'Turkey'},
  {'code': 'RUB', 'symbol': '₽', 'name': 'Russian Ruble', 'country': 'Russia'},
  {'code': 'NGN', 'symbol': '₦', 'name': 'Nigerian Naira', 'country': 'Nigeria'},
  {'code': 'KES', 'symbol': 'KSh', 'name': 'Kenyan Shilling', 'country': 'Kenya'},
  {'code': 'EGP', 'symbol': 'E£', 'name': 'Egyptian Pound', 'country': 'Egypt'},
  {'code': 'PKR', 'symbol': 'PKR', 'name': 'Pakistani Rupee', 'country': 'Pakistan'},
  {'code': 'BDT', 'symbol': '৳', 'name': 'Bangladeshi Taka', 'country': 'Bangladesh'},
  {'code': 'LKR', 'symbol': 'Rs', 'name': 'Sri Lankan Rupee', 'country': 'Sri Lanka'},
  {'code': 'NPR', 'symbol': 'Rs', 'name': 'Nepalese Rupee', 'country': 'Nepal'},
];

String _formatDate(DateTime? dt) {
  if (dt == null) return 'Not set';
  return '${dt.day} ${kMonthsShort[dt.month - 1]} ${dt.year}';
}

String _formatDateWithDay(DateTime? dt) {
  if (dt == null) return 'Not set';
  const weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final wd = weekdayNames[dt.weekday - 1];
  return '$wd, ${dt.day} ${kMonthsShort[dt.month - 1]} ${dt.year}';
}

String _formatDateString(String? str) {
  if (str == null || str.isEmpty) return 'Not set';
  final parsed = DateTime.tryParse(str);
  if (parsed == null) return str;
  return _formatDate(parsed);
}

class BatchControlCenterScreen extends StatefulWidget {
  final Map<String, dynamic> organization;
  final Map<String, dynamic> batch;

  const BatchControlCenterScreen({
    super.key,
    required this.organization,
    required this.batch,
  });

  static final Set<String> _prefetchInFlight = {};

  /// Silently pre-warms the in-memory batch cache in the background so
  /// opening the Batch Control Center feels instantaneous.
  static Future<void> prefetchBatch(String batchId, String orgId) async {
    if (batchId.isEmpty || orgId.isEmpty) return;
    if (_BatchControlCenterScreenState._globalBatchDataCache.containsKey(batchId)) return;
    if (_prefetchInFlight.contains(batchId)) return;
    _prefetchInFlight.add(batchId);
    try {
      final results = await Future.wait([
        supabase.from('class_sessions').select().eq('batch_id', batchId).order('session_date', ascending: true).order('created_at', ascending: true),
        supabase.from('students').select().eq('batch_id', batchId).order('full_name', ascending: true),
        supabase.from('batch_teachers').select().eq('batch_id', batchId).order('full_name', ascending: true),
        supabase.from('organization_levels').select().eq('organization_id', orgId).order('level_order', ascending: true),
        supabase.from('attendance_records').select('id, session_id, student_id, status, session_date, verification_mode').eq('batch_id', batchId),
        supabase.from('batch_fee_records').select().eq('batch_id', batchId),
        supabase.from('assessments').select('*, assessment_results(*)').eq('batch_id', batchId).order('assessment_date', ascending: true),
      ]);

      _BatchControlCenterScreenState._globalBatchDataCache[batchId] = {
        'sessions': (results[0] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        'students': (results[1] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        'teachers': (results[2] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        'levels': (results[3] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        'allBatchAttendance': (results[4] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        'feeRecords': (results[5] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        'assessments': (results[6] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
      };
    } catch (_) {
      // Ignore background prefetch errors; normal load will handle them
    } finally {
      _prefetchInFlight.remove(batchId);
    }
  }

  @override
  State<BatchControlCenterScreen> createState() => _BatchControlCenterScreenState();
}

class _BatchControlCenterScreenState extends State<BatchControlCenterScreen> {
  // Navigation / Active View: 0 = Take Attendance / Active Session, 1 = Add Student / Teacher, 2 = Configure Attendance, 3 = Config Register
  int _activeCard = 0;
  final Set<int> _loadedTabs = {0};
  bool _isLoading = true;

  // Hierarchical Session Explorer Navigation & Contextual Scopes
  String _explorerViewMode = 'session'; // 'session', 'date', 'month', 'year'
  String? _selectedDateStr;
  int? _selectedYear;
  int? _selectedMonth;
  String _sessionStatsScope = 'subject_till_date'; // 'subject_till_date', 'overall_till_date', 'all_term'
  String _monthSubjectFilter = 'all';
  String _monthScopeFilter = 'till_date'; // 'till_date', 'this_month'
  String _yearSubjectFilter = 'all';
  int? _yearSelectedMonth; // null = all months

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
      'attendance_threshold': 75,
    };
  }
  set _attendanceConfig(Map<String, dynamic> val) {
    _attendanceConfigInternal = val;
  }

  int get _attendanceHealthThreshold {
    final cfg = _attendanceConfig['attendance_threshold'];
    if (cfg is num) {
      return cfg.toInt().clamp(1, 100);
    }
    return 75; // Default 75%
  }

  int get _dailySessionsCount {
    final val = _attendanceConfig['daily_sessions_count'];
    if (val is num && val.toInt() >= 1) return val.toInt();
    if (_sessions.isNotEmpty) {
      int maxSlot = 1;
      for (final s in _sessions) {
        final slot = (s['slot_index'] as num?)?.toInt() ?? 1;
        if (slot > maxSlot) maxSlot = slot;
      }
      return maxSlot;
    }
    return 1;
  }

  List<Map<String, dynamic>> get _dailySessionTemplates {
    final raw = _attendanceConfig['daily_session_templates'];
    if (raw is List && raw.isNotEmpty) {
      return List<Map<String, dynamic>>.from(raw.map((e) => Map<String, dynamic>.from(e is Map ? e : {})));
    }
    if (_sessions.isNotEmpty) {
      final slotMap = <int, Map<String, dynamic>>{};
      for (final s in _sessions) {
        final slot = (s['slot_index'] as num?)?.toInt() ?? 1;
        if (!slotMap.containsKey(slot)) {
          final cleanTitle = _extractSubjectName(s);
          slotMap[slot] = {
            'slot': slot,
            'name': '$cleanTitle #(subject_auto)',
            'duration': (s['duration_minutes'] as num?)?.toInt() ?? 60,
          };
        }
      }
      final sortedSlots = slotMap.keys.toList()..sort();
      return sortedSlots.map((k) => slotMap[k]!).toList();
    }
    return [
      {'slot': 1, 'name': 'Session #(auto)', 'duration': 60},
    ];
  }

  List<Map<String, dynamic>> _getEffectiveDailySessionTemplates() {
    final count = _dailySessionsCount;
    final current = _dailySessionTemplates;
    final List<Map<String, dynamic>> result = [];
    for (int i = 0; i < count; i++) {
      if (i < current.length) {
        final item = Map<String, dynamic>.from(current[i]);
        item['slot'] = i + 1;
        if ((item['name'] ?? '').toString().trim().isEmpty) {
          item['name'] = count == 1 ? 'Session #(auto)' : 'Session #${i + 1}';
        }
        final rawDur = item['duration'];
        item['duration'] = (rawDur is num) ? rawDur.toInt() : 60;
        item['date_scope'] = item['date_scope']?.toString() ?? 'forever';
        item['start_date'] = item['start_date']?.toString();
        item['end_date'] = item['end_date']?.toString();
        result.add(item);
      } else {
        result.add({
          'slot': i + 1,
          'name': count == 1 ? 'Session #(auto)' : 'Session #${i + 1}',
          'duration': 60,
          'date_scope': 'forever',
          'start_date': null,
          'end_date': null,
        });
      }
    }
    return result;
  }

  final Map<int, TextEditingController> _slotNameControllers = {};
  TextEditingController _getSlotNameController(int slot, String initialText) {
    final existing = _slotNameControllers[slot];
    if (existing != null) {
      if ((existing.text.isEmpty || existing.text.startsWith('Session #')) && initialText.isNotEmpty && !initialText.startsWith('Session #')) {
        existing.text = initialText;
      }
      return existing;
    }
    final ctrl = TextEditingController(text: initialText);
    _slotNameControllers[slot] = ctrl;
    return ctrl;
  }

  final Map<int, Map<String, dynamic>> _slotDateConfigs = {};
  Map<String, dynamic> _getSlotDateConfig(int slot, Map<String, dynamic>? tmpl) {
    if (_slotDateConfigs.containsKey(slot)) {
      return _slotDateConfigs[slot]!;
    }
    final cfg = {
      'date_scope': tmpl?['date_scope']?.toString() ?? 'forever',
      'start_date': tmpl?['start_date']?.toString(),
      'end_date': tmpl?['end_date']?.toString(),
    };
    _slotDateConfigs[slot] = cfg;
    return cfg;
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

  // Batch Fee Configuration
  Map<String, dynamic>? _feeConfigInternal;
  Map<String, dynamic> get _feeConfig {
    if (_feeConfigInternal != null) return _feeConfigInternal!;
    final rawFee = widget.batch['fee_config'];
    if (rawFee is Map) {
      return _feeConfigInternal = Map<String, dynamic>.from(rawFee);
    }
    return _feeConfigInternal = {
      'frequency': 'monthly',
      'amount': 2000,
      'due_day': 5,
    };
  }
  set _feeConfig(Map<String, dynamic> val) {
    _feeConfigInternal = val;
  }

  // ==========================================
  // BATCH CURRENCY GETTERS & PICKER
  // ==========================================
  String get _batchCurrencySymbol {
    final sym = _feeConfig['currency_symbol']?.toString().trim();
    if (sym != null && sym.isNotEmpty) return sym;
    final orgSym = widget.organization['currency']?.toString().trim();
    if (orgSym != null && orgSym.isNotEmpty) return orgSym;
    return '₹';
  }

  String get _batchCurrencyCode {
    final code = _feeConfig['currency_code']?.toString().trim();
    if (code != null && code.isNotEmpty) return code.toUpperCase();
    final sym = _batchCurrencySymbol;
    for (final c in kWorldCurrencies) {
      if (c['symbol'] == sym) return c['code']!;
    }
    return 'INR';
  }

  String get _batchCurrencyName {
    final code = _batchCurrencyCode;
    for (final c in kWorldCurrencies) {
      if (c['code'] == code) return c['name'] ?? code;
    }
    return code;
  }

  Future<void> _showCurrencyPickerDialog() async {
    final searchCtrl = TextEditingController();
    String currentCode = _batchCurrencyCode;
    String currentSymbol = _batchCurrencySymbol;
    String currentName = _batchCurrencyName;
    bool alsoSetOrgDefault = true;

    // Custom fields if user chooses Custom
    final customCodeCtrl = TextEditingController();
    final customSymbolCtrl = TextEditingController();
    final customNameCtrl = TextEditingController();
    bool isCustomSelected = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final query = searchCtrl.text.trim().toLowerCase();
          final filtered = kWorldCurrencies.where((c) {
            if (query.isEmpty) return true;
            final code = (c['code'] ?? '').toLowerCase();
            final name = (c['name'] ?? '').toLowerCase();
            final country = (c['country'] ?? '').toLowerCase();
            final sym = (c['symbol'] ?? '').toLowerCase();
            return code.contains(query) || name.contains(query) || country.contains(query) || sym.contains(query);
          }).toList();

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.currency_exchange_rounded, color: Color(0xFF1E40AF), size: 24),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Select Batch Currency', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                      SizedBox(height: 2),
                      Text('Used across fees, registers, and PDF/Excel exports', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 520,
              height: 520,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Currently active badge
                  Container(
                    margin: const EdgeInsets.only(top: 8, bottom: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDBEAFE),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.currency_exchange_rounded, color: Color(0xFF1E40AF), size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Selected: $currentSymbol $currentCode',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF1E3A8A)),
                              ),
                              Text(
                                currentName,
                                style: TextStyle(fontSize: 12, color: Colors.blue.shade800),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Search bar
                  TextField(
                    controller: searchCtrl,
                    decoration: InputDecoration(
                      hintText: 'Search by country, code (USD, INR), symbol (₹, \$), name...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                searchCtrl.clear();
                                setDlgState(() {});
                              },
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      isDense: true,
                    ),
                    onChanged: (_) => setDlgState(() {}),
                  ),
                  const SizedBox(height: 10),

                  // Currencies List
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: ListView.separated(
                        itemCount: filtered.length + 1, // +1 for Custom Option
                        separatorBuilder: (c, i) => const Divider(height: 1),
                        itemBuilder: (ctx, idx) {
                          if (idx == filtered.length) {
                            // Custom Currency Option
                            return ListTile(
                              dense: true,
                              leading: const Icon(Icons.edit_note_rounded, color: Color(0xFF1E40AF), size: 24),
                              title: const Text('Custom Currency / Token', style: TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: const Text('Enter any custom currency code and symbol', style: TextStyle(fontSize: 11)),
                              trailing: isCustomSelected
                                  ? const Icon(Icons.check_circle_rounded, color: Color(0xFF1E40AF), size: 20)
                                  : null,
                              selected: isCustomSelected,
                              selectedTileColor: Colors.blue.shade50,
                              onTap: () {
                                setDlgState(() {
                                  isCustomSelected = true;
                                  if (customCodeCtrl.text.isEmpty) customCodeCtrl.text = currentCode;
                                  if (customSymbolCtrl.text.isEmpty) customSymbolCtrl.text = currentSymbol;
                                });
                              },
                            );
                          }

                          final item = filtered[idx];
                          final code = item['code'] ?? '';
                          final sym = item['symbol'] ?? '';
                          final name = item['name'] ?? '';
                          final country = item['country'] ?? '';
                          final isSelected = !isCustomSelected && currentCode == code;

                          return ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                            leading: Container(
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isSelected ? const Color(0xFF1E40AF) : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                sym,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: isSelected ? Colors.white : const Color(0xFF1E40AF),
                                ),
                              ),
                            ),
                            title: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isSelected ? const Color(0xFF1E40AF) : Colors.grey.shade200,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    code,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                      color: isSelected ? Colors.white : Colors.blueGrey.shade800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '$name ($country)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            trailing: isSelected
                                ? const Icon(Icons.check_circle_rounded, color: Color(0xFF1E40AF), size: 20)
                                : null,
                            selected: isSelected,
                            selectedTileColor: Colors.blue.shade50,
                            onTap: () {
                              setDlgState(() {
                                isCustomSelected = false;
                                currentCode = code;
                                currentSymbol = sym;
                                currentName = name;
                              });
                            },
                          );
                        },
                      ),
                    ),
                  ),

                  // If custom currency is active, show inputs
                  if (isCustomSelected) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        border: Border.all(color: Colors.amber.shade300),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: customCodeCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Code (e.g. USD)',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              textCapitalization: TextCapitalization.characters,
                              onChanged: (v) {
                                currentCode = v.trim().toUpperCase();
                                setDlgState(() {});
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: customSymbolCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Symbol (e.g. \$)',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (v) {
                                currentSymbol = v.trim();
                                setDlgState(() {});
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: customNameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Name (optional)',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (v) {
                                currentName = v.trim().isEmpty ? currentCode : v.trim();
                                setDlgState(() {});
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 8),

                  // Option to also set as org default
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: alsoSetOrgDefault,
                    title: Text(
                      'Also set "$currentSymbol" as default currency for ${widget.organization['name'] ?? "Organization"}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    onChanged: (val) {
                      setDlgState(() {
                        alsoSetOrgDefault = val ?? true;
                      });
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E40AF),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Save & Apply Currency', style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: () async {
                  if (isCustomSelected) {
                    if (customCodeCtrl.text.trim().isNotEmpty) currentCode = customCodeCtrl.text.trim().toUpperCase();
                    if (customSymbolCtrl.text.trim().isNotEmpty) currentSymbol = customSymbolCtrl.text.trim();
                    if (customNameCtrl.text.trim().isNotEmpty) currentName = customNameCtrl.text.trim();
                  }

                  Navigator.pop(ctx);

                  try {
                    final newConfig = Map<String, dynamic>.from(_feeConfig);
                    newConfig['currency_code'] = currentCode;
                    newConfig['currency_symbol'] = currentSymbol;
                    newConfig['currency_name'] = currentName;
                    _feeConfig = newConfig;
                    widget.batch['fee_config'] = newConfig;

                    await supabase.from('batches').update({'fee_config': newConfig}).eq('id', widget.batch['id']);

                    if (alsoSetOrgDefault && widget.organization['id'] != null) {
                      await supabase.from('organizations').update({
                        'currency': currentSymbol,
                        'currency_code': currentCode,
                      }).eq('id', widget.organization['id']);
                      widget.organization['currency'] = currentSymbol;
                      widget.organization['currency_code'] = currentCode;
                    }

                    _invalidateOptimizationCaches();
                    if (mounted) {
                      setState(() {});
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Currency updated to $currentSymbol $currentCode ($currentName)!'),
                          backgroundColor: const Color(0xFF15803D),
                        ),
                      );
                    }
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Failed to update currency: $e'), backgroundColor: Colors.red),
                      );
                    }
                  }
                },
              ),
            ],
          );
        },
      ),
    );
  }

  // Payments & Fee Management State (backed by safe getters for hot reload resilience)
  List<Map<String, dynamic>>? _feeRecordsInternal;
  List<Map<String, dynamic>> get _feeRecords => _feeRecordsInternal ??= [];
  set _feeRecords(List<Map<String, dynamic>> val) => _feeRecordsInternal = val;

  String? _paymentFilterStatusInternal;
  String get _paymentFilterStatus => _paymentFilterStatusInternal ??= 'all';
  set _paymentFilterStatus(String val) => _paymentFilterStatusInternal = val;

  // Data Lists (backed by safe getters for hot reload resilience)
  List<Map<String, dynamic>>? _sessionsInternal;
  List<Map<String, dynamic>> get _sessions => _sessionsInternal ??= [];
  set _sessions(List<Map<String, dynamic>> val) => _sessionsInternal = val;

  List<Map<String, dynamic>>? _studentsInternal;
  List<Map<String, dynamic>> get _students => _studentsInternal ??= [];
  set _students(List<Map<String, dynamic>> val) => _studentsInternal = val;

  List<Map<String, dynamic>>? _teachersInternal;
  List<Map<String, dynamic>> get _teachers => _teachersInternal ??= [];
  set _teachers(List<Map<String, dynamic>> val) => _teachersInternal = val;

  List<Map<String, dynamic>>? _levelsInternal;
  List<Map<String, dynamic>> get _levels => _levelsInternal ??= [];
  set _levels(List<Map<String, dynamic>> val) => _levelsInternal = val;

  List<Map<String, dynamic>>? _assessmentsInternal;
  List<Map<String, dynamic>> get _assessments => _assessmentsInternal ??= [];
  set _assessments(List<Map<String, dynamic>> val) => _assessmentsInternal = val;

  List<Map<String, dynamic>>? _allBatchAttendanceInternal;
  List<Map<String, dynamic>> get _allBatchAttendance => _allBatchAttendanceInternal ??= [];
  set _allBatchAttendance(List<Map<String, dynamic>> val) {
    _allBatchAttendanceInternal = val;
    _attendedCountCache = null;
  }

  Map<String, int>? _attendedCountCache;
  Map<String, Set<String>>? _attendedSessionIdsCache;
  List<Map<String, dynamic>>? _chronologicalSessionsCache;
  final Map<String, String> _sessionSubjectCache = {};

  static final RegExp _durationRx = RegExp(r'\(\s*\d+\s*(?:m|min|minutes)?\s*\)', caseSensitive: false);
  static final RegExp _autoTagRx = RegExp(r'#?\s*\(?\s*subject_auto\s*\)?', caseSensitive: false);
  static final RegExp _hashNumRx = RegExp(r'#\s*\d+');
  static final RegExp _trailingPunctRx = RegExp(r'[-:\(\)]+$');

  Map<String, int> get _studentAttendedCountMap {
    if (_attendedCountCache != null) return _attendedCountCache!;
    final map = <String, int>{};
    for (final r in _allBatchAttendance) {
      final st = (r['status'] ?? '').toString().toLowerCase();
      if (st == 'present' || st == 'late') {
        final sId = r['student_id']?.toString();
        if (sId != null) {
          map[sId] = (map[sId] ?? 0) + 1;
        }
      }
    }
    return _attendedCountCache = map;
  }

  Map<String, Set<String>> get _studentAttendedSessionIdsMap {
    if (_attendedSessionIdsCache != null) return _attendedSessionIdsCache!;
    final map = <String, Set<String>>{};
    for (final r in _allBatchAttendance) {
      final st = (r['status'] ?? '').toString().toLowerCase();
      if (st == 'present' || st == 'late') {
        final sId = r['student_id']?.toString();
        final sessId = r['session_id']?.toString();
        if (sId != null && sessId != null) {
          (map[sId] ??= <String>{}).add(sessId);
        }
      }
    }
    return _attendedSessionIdsCache = map;
  }

  Map<String, DateTime>? _studentJoiningDateCache;
  Map<String, Map<String, dynamic>>? _studentLatestFeePlanCache;
  Map<String, List<Map<String, dynamic>>>? _feeRecordsByStudentCache;
  final ScrollController _dayRegisterHScrollCtrl = ScrollController();

  Map<String, List<Map<String, dynamic>>> get _feeRecordsByStudentMap {
    if (_feeRecordsByStudentCache != null) return _feeRecordsByStudentCache!;
    final map = <String, List<Map<String, dynamic>>>{};
    for (final r in _feeRecords) {
      final sId = r['student_id']?.toString();
      if (sId != null) {
        (map[sId] ??= <Map<String, dynamic>>[]).add(r);
      }
    }
    return _feeRecordsByStudentCache = map;
  }

  // Global in-memory cache across batch screens for instant 0ms loads
  static final Map<String, Map<String, dynamic>> _globalBatchDataCache = {};

  void _invalidateTabCaches() {
    // Dynamic tab rendering ensures fresh UI on every tab change
  }

  void _invalidateOptimizationCaches() {
    _attendedCountCache = null;
    _attendedSessionIdsCache = null;
    _chronologicalSessionsCache = null;
    _sessionSubjectCache.clear();
    _studentJoiningDateCache = null;
    _studentLatestFeePlanCache = null;
    _feeRecordsByStudentCache = null;
    _slotNameControllers.clear();
    _invalidateTabCaches();
  }

  @override
  void reassemble() {
    super.reassemble();
    _invalidateOptimizationCaches();
  }

  // Active Session & Attendance State
  Map<String, dynamic>? _selectedSession;
  Map<String, String>? _tempAttendanceStatusInternal;
  Map<String, String> get _tempAttendanceStatus => _tempAttendanceStatusInternal ??= {};

  Set<String>? _qrVerifiedStudentIdsInternal;
  Set<String> get _qrVerifiedStudentIds => _qrVerifiedStudentIdsInternal ??= {};
  set _qrVerifiedStudentIds(Set<String> val) => _qrVerifiedStudentIdsInternal = val;

  Set<String>? _onlineVerifiedStudentIdsInternal;
  Set<String> get _onlineVerifiedStudentIds => _onlineVerifiedStudentIdsInternal ??= {};
  set _onlineVerifiedStudentIds(Set<String> val) => _onlineVerifiedStudentIdsInternal = val;

  Timer? _onlineAttendanceTimer;

  bool _isOnlineAttendanceActive(Map<String, dynamic>? session) {
    if (session == null) return false;
    final config = _getSessionAttendanceConfig(session);
    if (config['online_attendance_enabled'] != true) return false;
    final expiresStr = config['online_attendance_expires_at']?.toString();
    if (expiresStr == null) return false;
    final exp = DateTime.tryParse(expiresStr);
    if (exp == null) return false;
    return DateTime.now().isBefore(exp);
  }

  Duration? _getOnlineAttendanceRemainingTime(Map<String, dynamic>? session) {
    if (session == null) return null;
    final config = _getSessionAttendanceConfig(session);
    if (config['online_attendance_enabled'] != true) return null;
    final expiresStr = config['online_attendance_expires_at']?.toString();
    if (expiresStr == null) return null;
    final exp = DateTime.tryParse(expiresStr);
    if (exp == null) return null;
    final diff = exp.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  String? _attendanceFilterStatusInternal;
  String get _attendanceFilterStatus => _attendanceFilterStatusInternal ??= 'total';
  set _attendanceFilterStatus(String val) => _attendanceFilterStatusInternal = val;

  bool _isAttendanceSaving = false;
  bool _isDayAttendanceUpdating = false;
  final Map<String, Map<String, dynamic>> _pendingDayAttendanceChanges = {};
  bool _showQrCodePanel = false;
  String? _studentSearchQueryInternal;
  String get _studentSearchQuery => _studentSearchQueryInternal ??= '';
  set _studentSearchQuery(String val) => _studentSearchQueryInternal = val;
  final TextEditingController _studentSearchController = TextEditingController();

  // Download Attendance & Date-wise Export State (backed by safe getters for hot reload resilience)
  bool? _downloadIncludeAttendanceInternal;
  bool get _downloadIncludeAttendance => _downloadIncludeAttendanceInternal ??= true;
  set _downloadIncludeAttendance(bool val) => _downloadIncludeAttendanceInternal = val;

  bool? _downloadIncludeFeesInternal;
  bool get _downloadIncludeFees => _downloadIncludeFeesInternal ??= false;
  set _downloadIncludeFees(bool val) => _downloadIncludeFeesInternal = val;

  bool? _downloadIncludeAssessmentsInternal;
  bool get _downloadIncludeAssessments => _downloadIncludeAssessmentsInternal ??= false;
  set _downloadIncludeAssessments(bool val) => _downloadIncludeAssessmentsInternal = val;

  Set<String>? _downloadSelectedAssessmentIdsInternal;
  Set<String> get _downloadSelectedAssessmentIds => _downloadSelectedAssessmentIdsInternal ??= {};

  String get _downloadReportMode {
    if (_downloadIncludeAttendance && _downloadIncludeFees) return 'combined';
    if (_downloadIncludeFees && !_downloadIncludeAttendance) return 'payments';
    return 'attendance';
  }

  DateTime? _downloadStartDate;
  DateTime? _downloadEndDate;
  Set<String>? _downloadExcludedDatesInternal;
  Set<String> get _downloadExcludedDates => _downloadExcludedDatesInternal ??= {};
  set _downloadExcludedDates(Set<String> val) => _downloadExcludedDatesInternal = val;

  Set<String>? _downloadExcludedSessionIdsInternal;
  Set<String> get _downloadExcludedSessionIds => _downloadExcludedSessionIdsInternal ??= {};
  set _downloadExcludedSessionIds(Set<String> val) => _downloadExcludedSessionIdsInternal = val;
  int? _downloadSelectedSlotFilter; // legacy fallback
  Set<int>? _downloadSelectedSlotsInternal;
  Set<int> get _downloadSelectedSlots => _downloadSelectedSlotsInternal ??= {};

  String? _downloadSessionSortModeInternal;
  String get _downloadSessionSortMode => _downloadSessionSortModeInternal ??= 'date'; // 'date' (By Date) or 'slot' (Group by Session)
  set _downloadSessionSortMode(String val) => _downloadSessionSortModeInternal = val;

  String? _downloadSearchQueryInternal;
  String get _downloadSearchQuery => _downloadSearchQueryInternal ??= '';
  set _downloadSearchQuery(String val) => _downloadSearchQueryInternal = val;

  Set<String>? _downloadSelectedColumnsInternal;
  Set<String> get _downloadSelectedColumns {
    return _downloadSelectedColumnsInternal ??= {
      'name',
      'roll_number',
      'phone',
      'rank',
      'joining_date',
      'sessions',
      'present',
      'absent',
      'attendance_pct',
    };
  }
  set _downloadSelectedColumns(Set<String> val) => _downloadSelectedColumnsInternal = val;

  int? _downloadSessionColumnsLimitInternal;
  int get _downloadSessionColumnsLimit => _downloadSessionColumnsLimitInternal ??= 30;
  set _downloadSessionColumnsLimit(int val) => _downloadSessionColumnsLimitInternal = val;

  final Map<int, ScrollController> _downloadChunkHorizontalControllers = {};
  // ignore: unused_element
  ScrollController get _downloadTableHorizontalScrollController =>
      _downloadChunkHorizontalControllers.putIfAbsent(0, () => ScrollController());

  DateTime get _effectiveDownloadStartDate {
    final batchStart = _getBatchStartDate();
    if (_downloadStartDate != null) {
      if (batchStart != null && _downloadStartDate!.isBefore(batchStart)) {
        return batchStart;
      }
      return _downloadStartDate!;
    }
    if (_sessions.isNotEmpty) {
      final firstDateStr = _sessions.first['session_date']?.toString();
      final parsed = firstDateStr != null ? DateTime.tryParse(firstDateStr) : null;
      if (parsed != null) {
        final d = DateTime(parsed.year, parsed.month, parsed.day);
        if (batchStart != null && d.isBefore(batchStart)) return batchStart;
        return d;
      }
    }
    if (batchStart != null) return batchStart;
    final now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  DateTime get _effectiveDownloadEndDate {
    final batchEnd = _getBatchEndDate();
    if (_downloadEndDate != null) {
      if (batchEnd != null && _downloadEndDate!.isAfter(batchEnd)) {
        return batchEnd;
      }
      return _downloadEndDate!;
    }
    if (_sessions.isNotEmpty) {
      final lastDateStr = _sessions.last['session_date']?.toString();
      final parsed = lastDateStr != null ? DateTime.tryParse(lastDateStr) : null;
      if (parsed != null) {
        final d = DateTime(parsed.year, parsed.month, parsed.day);
        if (batchEnd != null && d.isAfter(batchEnd)) return batchEnd;
        return d;
      }
    }
    if (batchEnd != null) return batchEnd;
    return DateTime.now();
  }

  /// Calculates student's joining date to guarantee that attendance before joining is marked NILL (not absent).
  DateTime _getStudentJoiningDate(Map<String, dynamic> student) {
    final sId = student['id']?.toString() ?? '';
    _studentJoiningDateCache ??= {};
    if (sId.isNotEmpty && _studentJoiningDateCache!.containsKey(sId)) {
      return _studentJoiningDateCache![sId]!;
    }

    DateTime calculatedDate;
    // 1. Explicit joining_date on student or inside custom_data
    final explicit = student['joining_date'] ?? student['custom_data']?['joining_date'];
    if (explicit != null) {
      final parsed = DateTime.tryParse(explicit.toString());
      if (parsed != null) {
        calculatedDate = DateTime(parsed.year, parsed.month, parsed.day);
        if (sId.isNotEmpty) _studentJoiningDateCache![sId] = calculatedDate;
        return calculatedDate;
      }
    }

    // 2. Earliest fee plan start date for this student
    if (sId.isNotEmpty) {
      final studentFees = _feeRecords.where((f) => f['student_id']?.toString() == sId).toList();
      if (studentFees.isNotEmpty) {
        studentFees.sort((a, b) {
          final da = DateTime.tryParse(a['start_date']?.toString() ?? '') ?? DateTime(2099);
          final db = DateTime.tryParse(b['start_date']?.toString() ?? '') ?? DateTime(2099);
          return da.compareTo(db);
        });
        final feeStartStr = studentFees.first['start_date']?.toString();
        if (feeStartStr != null) {
          final parsedFeeDate = DateTime.tryParse(feeStartStr);
          if (parsedFeeDate != null) {
            calculatedDate = DateTime(parsedFeeDate.year, parsedFeeDate.month, parsedFeeDate.day);
            _studentJoiningDateCache![sId] = calculatedDate;
            return calculatedDate;
          }
        }
      }
    }

    // 3. Created_at timestamp
    final createdAtStr = student['created_at']?.toString();
    if (createdAtStr != null) {
      final parsedCreated = DateTime.tryParse(createdAtStr);
      if (parsedCreated != null) {
        calculatedDate = DateTime(parsedCreated.year, parsedCreated.month, parsedCreated.day);
        if (sId.isNotEmpty) _studentJoiningDateCache![sId] = calculatedDate;
        return calculatedDate;
      }
    }

    // 4. Batch term start date
    final batchStartStr = widget.batch['term_start_date']?.toString() ?? widget.batch['start_date']?.toString();
    if (batchStartStr != null) {
      final parsedBatchStart = DateTime.tryParse(batchStartStr);
      if (parsedBatchStart != null) {
        calculatedDate = DateTime(parsedBatchStart.year, parsedBatchStart.month, parsedBatchStart.day);
        if (sId.isNotEmpty) _studentJoiningDateCache![sId] = calculatedDate;
        return calculatedDate;
      }
    }

    calculatedDate = DateTime(2000, 1, 1);
    if (sId.isNotEmpty) _studentJoiningDateCache![sId] = calculatedDate;
    return calculatedDate;
  }

  /// Safely triggers a state update from extension tabs without triggering
  /// [invalid_use_of_protected_member] analyzer warnings.
  void updateState(VoidCallback fn) {
    if (mounted) {
      _invalidateTabCaches();
      setState(fn);
    }
  }

  @override
  void dispose() {
    _onlineAttendanceTimer?.cancel();
    _studentSearchController.dispose();
    for (final c in _slotNameControllers.values) {
      c.dispose();
    }
    _slotNameControllers.clear();
    for (final c in _downloadChunkHorizontalControllers.values) {
      c.dispose();
    }
    _downloadChunkHorizontalControllers.clear();
    super.dispose();
  }

  // Explorer Tree Expansion State: "year" -> bool, "year-month" -> bool
  Map<String, bool>? _expandedFoldersInternal;
  Map<String, bool> get _expandedFolders => _expandedFoldersInternal ??= {};

  List<String> get _months => kMonths;
  List<String> get _monthsShort => kMonthsShort;
  List<Map<String, String>> get _countryDialCodes => kCountryDialCodes;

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

    // Instant load from cache if previously visited
    final bId = widget.batch['id']?.toString() ?? '';
    if (bId.isNotEmpty && _globalBatchDataCache.containsKey(bId)) {
      final cached = _globalBatchDataCache[bId]!;
      _sessions = List<Map<String, dynamic>>.from(cached['sessions'] ?? []);
      _students = List<Map<String, dynamic>>.from(cached['students'] ?? []);
      _teachers = List<Map<String, dynamic>>.from(cached['teachers'] ?? []);
      _levels = List<Map<String, dynamic>>.from(cached['levels'] ?? []);
      _allBatchAttendance = List<Map<String, dynamic>>.from(cached['allBatchAttendance'] ?? []);
      _feeRecords = List<Map<String, dynamic>>.from(cached['feeRecords'] ?? []);
      _assessments = List<Map<String, dynamic>>.from(cached['assessments'] ?? []);
      _isLoading = false;
      if (_sessions.isNotEmpty && _selectedSession == null) {
        final todayStr = DateTime.now().toIso8601String().substring(0, 10);
        final todaySession = _sessions.firstWhere(
          (s) => (s['session_date']?.toString() ?? '').startsWith(todayStr),
          orElse: () => _sessions.last,
        );
        _hydrateSessionFromLocalCache(todaySession);
      }
    }

    // Defer network fetch until after the route transition finishes so the
    // loading spinner animates smoothly at 60fps on initial open.
    final bool hasCache = bId.isNotEmpty && _globalBatchDataCache.containsKey(bId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (hasCache) {
        _fetchBatchData();
      } else {
        Future.delayed(const Duration(milliseconds: 180), () {
          if (mounted) _fetchBatchData();
        });
      }
    });

    // 1-second timer to update countdown for live online attendance windows
    _onlineAttendanceTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted && _selectedSession != null) {
        final config = _getSessionAttendanceConfig(_selectedSession);
        final expiresStr = config['online_attendance_expires_at']?.toString();
        if (expiresStr != null) {
          final exp = DateTime.tryParse(expiresStr);
          if (exp != null) {
            final diff = exp.difference(DateTime.now()).inSeconds;
            // Update UI while counting down and for 1 second after expiration
            if (diff >= -1 && diff <= 7200) {
              setState(() {});
            }
          }
        }
      }
    });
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
      // _sessions is ordered chronologically ascending, so the latest session is the last element
      final lastSession = _sessions.last;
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
        final currentBatchConfig = Map<String, dynamic>.from(_attendanceConfig);
        // Only update attendance mode & displayed attributes for future sessions
        // Strictly preserve daily_sessions_count & daily_session_templates!
        if (updatedConfig['attendance_mode'] != null) {
          currentBatchConfig['attendance_mode'] = updatedConfig['attendance_mode'];
        }
        if (updatedConfig['displayed_attributes'] != null) {
          currentBatchConfig['displayed_attributes'] = updatedConfig['displayed_attributes'];
        }
        await supabase.from('batches').update({
          'attendance_config': currentBatchConfig,
          'class_mode': mode,
          'online_meeting_url': mode == 'physical' ? null : meetingUrl,
        }).eq('id', widget.batch['id']);
        _attendanceConfig = currentBatchConfig;
      }

      if (mounted) {
        _invalidateOptimizationCaches();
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
                  ? 'Format updated for today\'s class & set as default for future sessions.'
                  : 'Format updated for this session.',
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
        'attendance_threshold': 75,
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

    final rawFee = widget.batch['fee_config'];
    if (rawFee is Map) {
      _feeConfig = Map<String, dynamic>.from(rawFee);
    } else {
      _feeConfig = {
        'frequency': 'monthly',
        'amount': 2000,
        'due_day': 5,
      };
    }
  }

  Future<void> _fetchBatchData() async {
    // Only show full-screen spinner if we have no cached data at all
    if (_sessions.isEmpty && _students.isEmpty && !_isLoading) {
      setState(() => _isLoading = true);
    }
    final batchId = widget.batch['id'];
    final orgId = widget.organization['id'];

    try {
      // 🚀 Concurrent Fetch: Run all 8 database queries in parallel instead of sequentially
      final results = await Future.wait([
        supabase.from('batches').select().eq('id', batchId).maybeSingle(),
        supabase.from('class_sessions').select().eq('batch_id', batchId).order('session_date', ascending: true).order('created_at', ascending: true),
        supabase.from('students').select().eq('batch_id', batchId).order('full_name', ascending: true),
        supabase.from('batch_teachers').select().eq('batch_id', batchId).order('full_name', ascending: true),
        supabase.from('organization_levels').select().eq('organization_id', orgId).order('level_order', ascending: true),
        supabase.from('attendance_records').select('id, session_id, student_id, status, session_date, verification_mode').eq('batch_id', batchId),
        supabase.from('batch_fee_records').select().eq('batch_id', batchId),
        supabase.from('assessments').select('*, assessment_results(*)').eq('batch_id', batchId).order('assessment_date', ascending: true),
      ]);

      final batchData = results[0] as Map<String, dynamic>?;
      final sessionsData = results[1] as List;
      final studentsData = results[2] as List;
      final teachersData = results[3] as List;
      final levelsData = results[4] as List;
      final allAttendanceData = results[5] as List;
      final feeRecordsData = results[6] as List;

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
        if (batchData['class_mode'] != null) {
          widget.batch['class_mode'] = batchData['class_mode'];
        }
        if (batchData['attendance_config'] is Map) {
          _attendanceConfig = Map<String, dynamic>.from(batchData['attendance_config']);
          if (batchData['class_mode'] != null && _attendanceConfig['attendance_mode'] == null) {
            _attendanceConfig['attendance_mode'] = batchData['class_mode'];
          }
        }
        if (batchData['registration_config'] is Map) {
          _registrationConfig = Map<String, dynamic>.from(batchData['registration_config']);
        }
        if (batchData['fee_config'] is Map) {
          _feeConfig = Map<String, dynamic>.from(batchData['fee_config']);
        }
      }

      if (mounted) {
        _invalidateOptimizationCaches();
        Map<String, dynamic>? sessionToSelect;
        setState(() {
          _sessions = (sessionsData).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _students = (studentsData).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _teachers = (teachersData).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _levels = (levelsData).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _allBatchAttendance = (allAttendanceData).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _feeRecords = (feeRecordsData).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _assessments = (results[7] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _isLoading = false;

          // Select today's session or the latest session if available
          if (_sessions.isNotEmpty && _selectedSession == null) {
            final todayStr = DateTime.now().toIso8601String().substring(0, 10);
            sessionToSelect = _sessions.firstWhere(
              (s) => (s['session_date']?.toString() ?? '').startsWith(todayStr),
              orElse: () => _sessions.last,
            );
          } else if (_selectedSession != null) {
            // Keep selected session updated with latest data
            final match = _sessions.where((s) => s['id'] == _selectedSession!['id']);
            if (match.isNotEmpty) {
              _selectedSession = match.first;
            } else if (_sessions.isNotEmpty) {
              sessionToSelect = _sessions.last;
            }
            // Ensure all loaded students have an attendance entry in temp map
            for (final s in _students) {
              final sId = s['id'].toString();
              _tempAttendanceStatus.putIfAbsent(sId, () => 'absent');
            }
          }
        });

        if (sessionToSelect != null) {
          await _selectSession(sessionToSelect!, useLocalCache: true);
        }

        // Store into fast global in-memory cache
        _globalBatchDataCache[batchId.toString()] = {
          'sessions': _sessions,
          'students': _students,
          'teachers': _teachers,
          'levels': _levels,
          'allBatchAttendance': _allBatchAttendance,
          'feeRecords': _feeRecords,
          'assessments': _assessments,
        };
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

  void _selectDate(String dateStr) {
    setState(() {
      _explorerViewMode = 'date';
      _selectedDateStr = dateStr;
      _activeCard = 0;
    });
  }

  void _selectMonth(int year, int month) {
    setState(() {
      _explorerViewMode = 'month';
      _selectedYear = year;
      _selectedMonth = month;
      _activeCard = 0;
    });
  }

  void _selectYear(int year) {
    setState(() {
      _explorerViewMode = 'year';
      _selectedYear = year;
      _yearSelectedMonth = null;
      _activeCard = 0;
    });
  }

  void _hydrateSessionFromLocalCache(Map<String, dynamic> latestSession) {
    final targetSessId = latestSession['id']?.toString();
    final map = <String, String>{};
    final qrSet = <String>{};
    final onlineSet = <String>{};
    for (final r in _allBatchAttendance) {
      if (r['session_id']?.toString() != targetSessId) continue;
      final stId = r['student_id']?.toString();
      final status = r['status']?.toString() ?? 'absent';
      if (stId != null) {
        map[stId] = status;
        if (r['verification_mode'] == 'qr_scan') {
          qrSet.add(stId);
        } else if (r['verification_mode'] == 'online_meet') {
          onlineSet.add(stId);
        }
      }
    }
    _selectedSession = latestSession;
    _explorerViewMode = 'session';
    _attendanceFilterStatus = 'total';
    _activeCard = 0;
    _qrVerifiedStudentIds = qrSet;
    _onlineVerifiedStudentIds = onlineSet;
    _tempAttendanceStatus.clear();
    for (final s in _students) {
      final sId = s['id'].toString();
      _tempAttendanceStatus[sId] = map[sId] ?? 'absent';
    }
  }

  // Load attendance records for the selected session
  Future<void> _selectSession(Map<String, dynamic> session, {bool useLocalCache = false}) async {
    final idx = _sessions.indexWhere((s) => s['id'] == session['id']);
    final latestSession = idx != -1 ? _sessions[idx] : session;

    if (useLocalCache) {
      if (!mounted) return;
      setState(() {
        _hydrateSessionFromLocalCache(latestSession);
      });
      return;
    }

    setState(() {
      _selectedSession = latestSession;
      _explorerViewMode = 'session';
      _tempAttendanceStatus.clear();
      _attendanceFilterStatus = 'total';
      _activeCard = 0;
    });

    try {
      final records = await supabase
          .from('attendance_records')
          .select()
          .eq('batch_id', widget.batch['id'])
          .eq('session_id', latestSession['id']);

      final map = <String, String>{};
      final qrSet = <String>{};
      final onlineSet = <String>{};
      for (final r in records as List) {
        final stId = r['student_id']?.toString();
        final status = r['status']?.toString() ?? 'absent';
        if (stId != null) {
          map[stId] = status;
          if (r['verification_mode'] == 'qr_scan') {
            qrSet.add(stId);
          } else if (r['verification_mode'] == 'online_meet') {
            onlineSet.add(stId);
          }
        }
      }

      if (mounted) {
        _invalidateOptimizationCaches();
        setState(() {
          _qrVerifiedStudentIds = qrSet;
          _onlineVerifiedStudentIds = onlineSet;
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
        _invalidateOptimizationCaches();
        setState(() {
          for (final s in _students) {
            _tempAttendanceStatus[s['id'].toString()] = 'absent';
          }
        });
      }
    }
  }

  /// Evaluates dynamic tokens in session templates to produce the final session title.
  /// Tokens supported:
  /// - `#(auto)` / `(auto)`: Continuous overall batch session count (Session #1, Session #2...)
  /// - `#(subject_auto)` / `(subject_auto)` / `#(subject_count)`: Subject-specific lecture counter (Science #1, Science #2, Maths #1...)
  /// - `(day.sub)`: Main Day + Sub-sessions (4 on slot 1, 4.1 on slot 2, 4.2 on slot 3)
  /// - `(day.sub0)`: Main Day + 0-based Sub (4 on slot 1, 4.0 on slot 2, 4.1 on slot 3)
  /// - `(day).(slot)`: 4.1, 4.2...
  /// - `(day).(slot0)`: 4.0, 4.1...
  /// - `(day)`: Day integer alone (4)
  String resolveSessionTitle({
    required String template,
    required int slot,
    required DateTime date,
  }) {
    final fDate = _formatDate(date);
    final uniqueDatesList = _sessions
        .map((s) => s['session_date']?.toString())
        .whereType<String>()
        .toSet()
        .toList()
      ..sort();
    int dayNumber = uniqueDatesList.indexOf(fDate) + 1;
    if (dayNumber == 0) {
      dayNumber = uniqueDatesList.length + 1;
    }

    final globalSessionNum = _sessions.length + 1;
    final dailyCount = _dailySessionsCount;

    // Subject/slot-specific session count (cleanly matches subject name or slot index):
    final cleanSubject = template
        .replaceAll(RegExp(r'#?\(auto\)|#?\{auto\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'#?\(subject_auto\)|#?\{subject_auto\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'#?\(subject_count\)|#?\{subject_count\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'#?\(sub_auto\)|#?\{sub_auto\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'\(day[^)]*\)|\{day[^}]*\}', caseSensitive: false), '')
        .replaceAll(RegExp(r'\(slot[^)]*\)|\{slot[^}]*\}', caseSensitive: false), '')
        .replaceAll('#', '')
        .trim()
        .toLowerCase();

    final subjectCount = _sessions.where((s) {
      final sSlot = (s['slot_index'] as num?)?.toInt() ?? 1;
      final sTitle = (s['title'] ?? '').toString().trim().toLowerCase();
      final sSlotName = (s['slot_name'] ?? '').toString().trim().toLowerCase();
      if (cleanSubject.isNotEmpty && (sTitle.contains(cleanSubject) || sSlotName.contains(cleanSubject))) {
        return true;
      }
      return sSlot == slot;
    }).length + 1;

    String title = template.trim();
    if (title.isEmpty) {
      return dailyCount > 1 ? 'Slot #$slot' : 'Session #$globalSessionNum';
    }

    // Sub-session numbering calculations:
    // (day.sub): 4 on slot 1, 4.1 on slot 2, 4.2 on slot 3
    final daySub = (slot == 1) ? '$dayNumber' : '$dayNumber.${slot - 1}';
    // (day.sub0): 4 on slot 1, 4.0 on slot 2, 4.1 on slot 3, 4.2 on slot 4
    final daySub0 = (slot == 1) ? '$dayNumber' : (slot == 2 ? '$dayNumber.0' : '$dayNumber.${slot - 2}');
    final slotSub = (slot == 1) ? '' : '.${slot - 1}';
    final slotSub0 = (slot == 1) ? '' : (slot == 2 ? '.0' : '.${slot - 2}');

    // Replace day and slot placeholders anywhere in the template:
    title = title
        .replaceAll('(day.sub0)', daySub0)
        .replaceAll('{day.sub0}', daySub0)
        .replaceAll('(day.sub)', daySub)
        .replaceAll('{day.sub}', daySub)
        .replaceAll('(day).(slot0)', '$dayNumber.${slot - 1}')
        .replaceAll('(day).(slot)', '$dayNumber.$slot')
        .replaceAll('{day}.{slot0}', '$dayNumber.${slot - 1}')
        .replaceAll('{day}.{slot}', '$dayNumber.$slot')
        .replaceAll('(slot_sub0)', slotSub0)
        .replaceAll('{slot_sub0}', slotSub0)
        .replaceAll('(slot_sub)', slotSub)
        .replaceAll('{slot_sub}', slotSub)
        .replaceAll('(day)', '$dayNumber')
        .replaceAll('{day}', '$dayNumber')
        .replaceAll('(slot0)', '${slot - 1}')
        .replaceAll('(slot)', '$slot')
        .replaceAll('{slot0}', '${slot - 1}')
        .replaceAll('{slot}', '$slot');

    // Replace subject-specific counter tokens (distinct from main batch auto counter):
    title = title
        .replaceAll('#(subject_auto)', '#$subjectCount')
        .replaceAll('(subject_auto)', '$subjectCount')
        .replaceAll('#{subject_auto}', '#$subjectCount')
        .replaceAll('{subject_auto}', '$subjectCount')
        .replaceAll('#(subject_count)', '#$subjectCount')
        .replaceAll('(subject_count)', '$subjectCount')
        .replaceAll('#{subject_count}', '#$subjectCount')
        .replaceAll('{subject_count}', '$subjectCount')
        .replaceAll('#(sub_auto)', '#$subjectCount')
        .replaceAll('(sub_auto)', '$subjectCount')
        .replaceAll('#{sub_auto}', '#$subjectCount')
        .replaceAll('{sub_auto}', '$subjectCount');

    // Replace main overall auto counter (always continuous session count for entire batch):
    title = title
        .replaceAll('#(auto)', '#$globalSessionNum')
        .replaceAll('(auto)', '$globalSessionNum')
        .replaceAll('#{auto}', '#$globalSessionNum')
        .replaceAll('{auto}', '$globalSessionNum');

    return title;
  }

  // Create a new Class Session (inheriting configuration from previous session or batch defaults)
  Future<void> _createNewSession() async {
    final inheritedConfig = _getInheritedConfigForNewSession();
    final inheritedAttrs = List<String>.from(inheritedConfig['displayed_attributes'] ?? ['name', 'roll_number', 'phone']);
    final dailyCount = _dailySessionsCount;
    final templates = _getEffectiveDailySessionTemplates();

    String formatDate(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    List<Map<String, dynamic>> getExistingOnDate(DateTime d) {
      final f = formatDate(d);
      final list = _sessions.where((s) => s['session_date']?.toString() == f).toList();
      list.sort((a, b) => ((a['slot_index'] as num?) ?? 1).compareTo((b['slot_index'] as num?) ?? 1));
      return list;
    }

    int getNextSlot(DateTime d) {
      return getExistingOnDate(d).length + 1;
    }

    String getDefaultTitleForSlot(int slot, DateTime date) {
      final fDate = formatDate(date);
      if (slot <= templates.length) {
        final tmpl = templates[slot - 1];
        final tmplName = (tmpl['name'] ?? '').toString().trim();
        final dateScope = tmpl['date_scope']?.toString() ?? 'forever';
        if (dateScope == 'range') {
          final sDate = tmpl['start_date']?.toString();
          final eDate = tmpl['end_date']?.toString();
          if (sDate != null && eDate != null && sDate.isNotEmpty && eDate.isNotEmpty) {
            if (fDate.compareTo(sDate) >= 0 && fDate.compareTo(eDate) <= 0) {
              if (tmplName.isNotEmpty) {
                return resolveSessionTitle(template: tmplName, slot: slot, date: date);
              }
            } else if (fDate.compareTo(eDate) > 0) {
              // Range is over: format as e.g. "24 Nov Session 3"
              return '${date.day} ${kMonthsShort[date.month - 1]} Session $slot';
            }
          }
        } else if (dateScope == 'forever') {
          if (tmplName.isNotEmpty) {
            return resolveSessionTitle(template: tmplName, slot: slot, date: date);
          }
        }
      }
      return '${date.day} ${kMonthsShort[date.month - 1]} Session $slot';
    }

    int getDefaultDurationForSlot(int slot) {
      if (slot <= templates.length) {
        final dur = templates[slot - 1]['duration'];
        if (dur is num && dur > 0) return dur.toInt();
      }
      return 60;
    }

    final startStr = widget.batch['start_date']?.toString();
    final endStr = widget.batch['end_date']?.toString();
    final rawStart = startStr != null ? DateTime.tryParse(startStr) : null;
    final rawEnd = endStr != null ? DateTime.tryParse(endStr) : null;
    final DateTime? batchStart = rawStart != null ? DateTime(rawStart.year, rawStart.month, rawStart.day) : null;
    final DateTime? batchEnd = rawEnd != null ? DateTime(rawEnd.year, rawEnd.month, rawEnd.day) : null;

    final today = DateTime.now();
    DateTime selectedDate = DateTime(today.year, today.month, today.day);
    if (batchStart != null && selectedDate.isBefore(batchStart)) {
      selectedDate = batchStart;
    } else if (batchEnd != null && selectedDate.isAfter(batchEnd)) {
      selectedDate = batchEnd;
    }

    int nextSlot = getNextSlot(selectedDate);
    String autoTitle = getDefaultTitleForSlot(nextSlot, selectedDate);
    final titleController = TextEditingController(text: autoTitle);
    final descController = TextEditingController();
    int duration = getDefaultDurationForSlot(nextSlot);
    bool isCustomTitle = false;
    String sessionDeliveryMode = (widget.batch['class_mode'] ?? inheritedConfig['attendance_mode'] ?? 'physical').toString();

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final existingOnDate = getExistingOnDate(selectedDate);
          final isExceeding = existingOnDate.length >= dailyCount;
          final currentSlot = existingOnDate.length + 1;
          final slotTemplateName = (currentSlot <= templates.length) ? templates[currentSlot - 1]['name'] : null;

          final bool isBeforeBatchStart = batchStart != null && selectedDate.isBefore(batchStart);
          final bool isAfterBatchEnd = batchEnd != null && selectedDate.isAfter(batchEnd);
          final bool isOutsideBatch = isBeforeBatchStart || isAfterBatchEnd;
          final bool canCreate = !isExceeding && !isOutsideBatch;

          return AlertDialog(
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
                width: 460,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Slot Sequence Badge & Daily Count Indicator
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.layers_rounded, size: 16, color: Color(0xFF1E40AF)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: RichText(
                              text: TextSpan(
                                style: const TextStyle(fontSize: 12, color: Color(0xFF1E293B)),
                                children: [
                                  const TextSpan(text: 'Creating: '),
                                  TextSpan(
                                    text: 'Slot #$currentSlot',
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                  ),
                                  TextSpan(
                                    text: ' (Daily limit: $dailyCount ${dailyCount == 1 ? "session" : "sessions"}/day)',
                                    style: const TextStyle(color: Colors.blueGrey),
                                  ),
                                  if (slotTemplateName != null) ...[
                                    const TextSpan(text: ' • Template: '),
                                    TextSpan(
                                      text: '$slotTemplateName',
                                      style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F766E)),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isExceeding) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade300),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.block_rounded, size: 18, color: Colors.red.shade900),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Daily limit reached ($dailyCount of $dailyCount ${dailyCount == 1 ? "session" : "sessions"} already created for this date). To create more sessions per day, increase the limit in "Configure Session".',
                                style: TextStyle(fontSize: 12, color: Colors.red.shade900, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    if (isOutsideBatch) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFBFDBFE)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFF1E40AF)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isBeforeBatchStart
                                    ? 'Note: ${_formatDate(selectedDate)} is before the current batch start date (${_formatDate(batchStart)}). Creating this session will automatically move the batch start date back to ${_formatDate(selectedDate)}.'
                                    : 'Note: ${_formatDate(selectedDate)} is after the current batch end date (${_formatDate(batchEnd)}). Creating this session will automatically extend the batch end date to ${_formatDate(selectedDate)}.',
                                style: const TextStyle(fontSize: 12, color: Color(0xFF1E40AF), fontWeight: FontWeight.w600, height: 1.3),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // 1-Click All Sessions Generator (when date has 0 sessions and dailyCount > 1)
                    if (existingOnDate.isEmpty && dailyCount > 1) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFBBF7D0)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.auto_awesome_rounded, size: 18, color: Color(0xFF15803D)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Create All $dailyCount Daily Sessions at Once',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF15803D)),
                                  ),
                                  Text(
                                    templates.take(dailyCount).map((t) {
                                      final idx = templates.indexOf(t) + 1;
                                      final tmplName = t['name']?.toString() ?? 'Slot #$idx';
                                      return resolveSessionTitle(template: tmplName, slot: idx, date: selectedDate);
                                    }).join(', '),
                                    style: const TextStyle(fontSize: 11, color: Color(0xFF166534)),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF15803D),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                              ),
                              onPressed: () async {
                                final fDate = formatDate(selectedDate);
                                try {
                                  for (int i = 0; i < dailyCount; i++) {
                                    final tmpl = i < templates.length ? templates[i] : null;
                                    String tmplName = tmpl?['name']?.toString() ?? 'Slot #${i + 1}';
                                    if (tmpl != null && tmpl['date_scope'] == 'range') {
                                      final sDate = tmpl['start_date']?.toString();
                                      final eDate = tmpl['end_date']?.toString();
                                      if (sDate != null && eDate != null && sDate.isNotEmpty && eDate.isNotEmpty) {
                                        if (fDate.compareTo(sDate) < 0 || fDate.compareTo(eDate) > 0) {
                                          tmplName = '${selectedDate.day} ${kMonthsShort[selectedDate.month - 1]} Session ${i + 1}';
                                        }
                                      }
                                    }
                                    final sName = resolveSessionTitle(
                                      template: tmplName,
                                      slot: i + 1,
                                      date: selectedDate,
                                    );
                                    final rawDur = tmpl?['duration'];
                                    final sDur = (rawDur is num) ? rawDur.toInt() : 60;
                                    await supabase.from('class_sessions').insert({
                                      'organization_id': widget.organization['id'],
                                      'batch_id': widget.batch['id'],
                                      'title': sName,
                                      'description': '',
                                      'session_date': fDate,
                                      'duration_minutes': sDur,
                                      'slot_index': i + 1,
                                      'slot_name': sName,
                                      'class_mode': sessionDeliveryMode,
                                      'meeting_url': inheritedConfig['meeting_url'] ?? '',
                                      'attendance_config': {
                                        ...inheritedConfig,
                                        'attendance_mode': sessionDeliveryMode,
                                        'slot_index': i + 1,
                                        'slot_name': sName,
                                      },
                                    });
                                  }
                                  try {
                                    await supabase.from('batches').update({'class_mode': sessionDeliveryMode}).eq('id', widget.batch['id']);
                                    widget.batch['class_mode'] = sessionDeliveryMode;
                                  } catch (_) {}
                                  if (isBeforeBatchStart) {
                                    await supabase.from('batches').update({'start_date': fDate}).eq('id', widget.batch['id']);
                                    widget.batch['start_date'] = fDate;
                                  } else if (isAfterBatchEnd) {
                                    await supabase.from('batches').update({'end_date': fDate}).eq('id', widget.batch['id']);
                                    widget.batch['end_date'] = fDate;
                                  }
                                  if (ctx.mounted) Navigator.pop(ctx, true);
                                  if (mounted) {
                                    await _fetchBatchData();
                                    if (!mounted) return;
                                    final createdOnDate = _sessions.where((s) => s['session_date']?.toString() == fDate).toList();
                                    if (createdOnDate.isNotEmpty) _selectSession(createdOnDate.first);
                                    setState(() => _activeCard = 0);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Created all $dailyCount class sessions for $fDate.'),
                                        backgroundColor: const Color(0xFF15803D),
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Failed to create daily sessions: $e'), backgroundColor: Colors.red),
                                    );
                                  }
                                }
                              },
                              child: const Text('1-Click Generate', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 14),
                    TextField(
                      controller: titleController,
                      onChanged: (val) {
                        isCustomTitle = true;
                      },
                      decoration: InputDecoration(
                        labelText: 'Session Title / Subject',
                        hintText: slotTemplateName ?? 'e.g. Science, Maths, Foundation',
                        border: const OutlineInputBorder(),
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
                              final pickerFirst = batchStart ?? DateTime(2020);
                              final pickerLast = batchEnd ?? DateTime(2045);
                              final initial = selectedDate.isBefore(pickerFirst)
                                  ? pickerFirst
                                  : (selectedDate.isAfter(pickerLast) ? pickerLast : selectedDate);
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: initial,
                                firstDate: pickerFirst,
                                lastDate: pickerLast,
                              );
                              if (picked != null) {
                                setDialogState(() {
                                  selectedDate = DateTime(picked.year, picked.month, picked.day);
                                  final newSlot = getNextSlot(selectedDate);
                                  if (!isCustomTitle) {
                                    autoTitle = getDefaultTitleForSlot(newSlot, selectedDate);
                                    titleController.text = autoTitle;
                                  }
                                  duration = getDefaultDurationForSlot(newSlot);
                                });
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
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: ['physical', 'hybrid', 'online'].contains(sessionDeliveryMode) ? sessionDeliveryMode : 'physical',
                      decoration: const InputDecoration(
                        labelText: 'Session Delivery Mode',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.class_outlined),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'physical', child: Text('🏢 Physical (In-Person Class)')),
                        DropdownMenuItem(value: 'hybrid', child: Text('🔀 Hybrid (In-Person & Online)')),
                        DropdownMenuItem(value: 'online', child: Text('💻 Online (Meeting Link)')),
                      ],
                      onChanged: (val) {
                        if (val != null) setDialogState(() => sessionDeliveryMode = val);
                      },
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
                            'Mode: ${sessionDeliveryMode.toUpperCase()} • Displaying: ${inheritedAttrs.map((a) => _getAttributeDisplayName(a)).join(', ')}',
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
                style: ElevatedButton.styleFrom(
                  backgroundColor: !canCreate ? Colors.grey.shade400 : const Color(0xFF1E40AF),
                  foregroundColor: Colors.white,
                ),
                onPressed: !canCreate
                    ? null
                    : () async {
                  final title = titleController.text.trim().isEmpty ? 'Untitled' : titleController.text.trim();
                  final formattedDate = formatDate(selectedDate);
                  final thisSlot = getNextSlot(selectedDate);
                  final slotName = (thisSlot <= templates.length && templates[thisSlot - 1]['name'] != null)
                      ? resolveSessionTitle(template: templates[thisSlot - 1]['name'].toString(), slot: thisSlot, date: selectedDate)
                      : title;

                  try {
                    final res = await supabase.from('class_sessions').insert({
                      'organization_id': widget.organization['id'],
                      'batch_id': widget.batch['id'],
                      'title': title,
                      'description': descController.text.trim(),
                      'session_date': formattedDate,
                      'duration_minutes': duration,
                      'slot_index': thisSlot,
                      'slot_name': slotName,
                      'class_mode': sessionDeliveryMode,
                      'meeting_url': inheritedConfig['meeting_url'] ?? '',
                      'attendance_config': {
                        ...inheritedConfig,
                        'attendance_mode': sessionDeliveryMode,
                        'slot_index': thisSlot,
                        'slot_name': slotName,
                      },
                    }).select().single();

                    try {
                      await supabase.from('batches').update({'class_mode': sessionDeliveryMode}).eq('id', widget.batch['id']);
                      widget.batch['class_mode'] = sessionDeliveryMode;
                    } catch (_) {}

                    if (isBeforeBatchStart) {
                      await supabase.from('batches').update({'start_date': formattedDate}).eq('id', widget.batch['id']);
                      widget.batch['start_date'] = formattedDate;
                    } else if (isAfterBatchEnd) {
                      await supabase.from('batches').update({'end_date': formattedDate}).eq('id', widget.batch['id']);
                      widget.batch['end_date'] = formattedDate;
                    }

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
          );
        },
      ),
    );

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('New class session created successfully!')),
      );
    }
  }

  // Permanently delete a class session & its attendance records
  Future<void> _confirmDeleteSession(Map<String, dynamic> session) async {
    final title = session['title'] ?? 'Untitled';
    final date = session['session_date']?.toString() ?? '';
    final id = session['id'];

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red, size: 22),
            SizedBox(width: 8),
            Text('Are you sure you want to delete?'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to permanently delete "$title" on $date?',
              style: const TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: Colors.red.shade800),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'All student attendance records recorded for this session will also be permanently deleted. This action cannot be undone.',
                      style: TextStyle(fontSize: 12, color: Colors.red.shade900),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel, Keep Session', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yes, Delete Permanently'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await supabase.from('attendance_records').delete().eq('session_id', id);
        await supabase.from('class_sessions').delete().eq('id', id);

        if (mounted) {
          await _fetchBatchData();
          if (!mounted) return;
          if (_selectedSession?['id'] == id) {
            _selectedSession = _sessions.isNotEmpty ? _sessions.first : null;
          }
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Session "$title" has been deleted.'),
              backgroundColor: Colors.red.shade800,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to delete session: $e'), backgroundColor: Colors.red),
          );
        }
      }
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
        final isQr = _qrVerifiedStudentIds.contains(entry.key);
        final isOnline = _onlineVerifiedStudentIds.contains(entry.key);
        final mode = isQr
            ? 'qr_scan'
            : isOnline
                ? 'online_meet'
                : (sessionConfig['attendance_mode'] ?? 'physical');
        return {
          'session_id': sessionId,
          'batch_id': batchId,
          'organization_id': orgId,
          'student_id': entry.key,
          'session_date': dateStr,
          'status': entry.value,
          'verification_mode': mode,
          'marked_at': DateTime.now().toIso8601String(),
        };
      }).toList();

      // Upsert attendance records
      await supabase.from('attendance_records').upsert(
            rows,
            onConflict: 'student_id, session_id',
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
        _invalidateOptimizationCaches();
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

  String _getAttributeDisplayName(String key) {
    if (key.startsWith('assessment_')) {
      final aId = key.replaceFirst('assessment_', '');
      final aMatch = _assessments.where((a) => a['id']?.toString() == aId);
      if (aMatch.isNotEmpty) {
        return 'Test: ${aMatch.first['title']}';
      }
      return 'Assessment';
    }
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
      case 'payment':
        return 'Fee Status';
      default:
        return key;
    }
  }

  String _formatDurationSpan(DateTime start, DateTime end) {
    final sDate = DateTime(start.year, start.month, start.day);
    final eDate = DateTime(end.year, end.month, end.day);
    if (eDate.isBefore(sDate)) return '0 days';
    if (eDate.isAtSameMomentAs(sDate)) return '1 day';

    int months = 0;
    DateTime temp = sDate;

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

      if (nextDate.isAfter(eDate)) {
        break;
      }
      temp = nextDate;
      months++;
    }

    final days = eDate.difference(temp).inDays;

    final parts = <String>[];
    if (months > 0) {
      parts.add('$months month${months != 1 ? "s" : ""}');
    }
    if (days > 0 || months == 0) {
      parts.add('$days day${days != 1 ? "s" : ""}');
    }
    return parts.join(', ');
  }

  String _calculateRemainingTimeDetailed(DateTime? now, DateTime? endDate) {
    if (endDate == null) return 'Duration not set';
    final safeNow = now ?? DateTime.now();
    final nowDate = DateTime(safeNow.year, safeNow.month, safeNow.day);
    final targetDate = DateTime(endDate.year, endDate.month, endDate.day);

    if (targetDate.isBefore(nowDate)) {
      final daysAgo = nowDate.difference(targetDate).inDays;
      return daysAgo == 0 ? 'Batch term ends today' : 'Term ended ($daysAgo days ago)';
    }
    if (targetDate.isAtSameMomentAs(nowDate)) {
      return 'Ends today';
    }

    final span = _formatDurationSpan(nowDate, targetDate);
    return '$span remaining';
  }

  void _showEditBatchTermDialog() {
    final now = DateTime.now();
    final startStr = widget.batch['start_date']?.toString();
    final endStr = widget.batch['end_date']?.toString();
    DateTime startDate = (startStr != null ? DateTime.tryParse(startStr) : null) ?? DateTime(now.year, now.month, now.day);
    DateTime endDate = (endStr != null ? DateTime.tryParse(endStr) : null) ?? DateTime(startDate.year + 1, startDate.month, startDate.day);

    // Compute minimum allowed end date based on active student fee plans and sessions
    DateTime? minAllowedEndDate;
    String? maxStudentName;

    // Compute maximum allowed start date based on earliest existing sessions and student fee plans
    DateTime? maxAllowedStartDate;
    String? earliestItemDesc;

    for (final f in _feeRecords) {
      final eStr = f['end_date']?.toString();
      if (eStr != null) {
        final eDt = DateTime.tryParse(eStr);
        if (eDt != null) {
          final midnight = DateTime(eDt.year, eDt.month, eDt.day);
          if (minAllowedEndDate == null || midnight.isAfter(minAllowedEndDate)) {
            minAllowedEndDate = midnight;
            final sId = f['student_id']?.toString();
            final s = _students.firstWhere(
              (stu) => stu['id']?.toString() == sId,
              orElse: () => <String, dynamic>{},
            );
            maxStudentName = (s['full_name'] ?? s['name'] ?? 'Enrolled student').toString();
          }
        }
      }
      final sStr = f['start_date']?.toString();
      if (sStr != null) {
        final sDt = DateTime.tryParse(sStr);
        if (sDt != null) {
          final midnight = DateTime(sDt.year, sDt.month, sDt.day);
          if (maxAllowedStartDate == null || midnight.isBefore(maxAllowedStartDate)) {
            maxAllowedStartDate = midnight;
            final sId = f['student_id']?.toString();
            final s = _students.firstWhere(
              (stu) => stu['id']?.toString() == sId,
              orElse: () => <String, dynamic>{},
            );
            earliestItemDesc = 'Student enrollment (${s['full_name'] ?? s['name'] ?? 'Student'})';
          }
        }
      }
    }

    for (final sess in _sessions) {
      final sDateStr = sess['session_date']?.toString();
      if (sDateStr != null) {
        final sDt = DateTime.tryParse(sDateStr);
        if (sDt != null) {
          final midnight = DateTime(sDt.year, sDt.month, sDt.day);
          if (minAllowedEndDate == null || midnight.isAfter(minAllowedEndDate)) {
            minAllowedEndDate = midnight;
            maxStudentName = 'Scheduled class session';
          }
          if (maxAllowedStartDate == null || midnight.isBefore(maxAllowedStartDate)) {
            maxAllowedStartDate = midnight;
            final sTitle = sess['title']?.toString();
            earliestItemDesc = 'Class session "${(sTitle != null && sTitle.isNotEmpty) ? sTitle : "Class"}"';
          }
        }
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isBlocked = minAllowedEndDate != null && endDate.isBefore(minAllowedEndDate);
          final isStartBlocked = maxAllowedStartDate != null && startDate.isAfter(maxAllowedStartDate);

          return AlertDialog(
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
                          side: BorderSide(
                            color: isStartBlocked ? Colors.red.shade400 : Colors.grey.shade400,
                            width: isStartBlocked ? 1.5 : 1.0,
                          ),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        icon: Icon(
                          Icons.calendar_today_rounded,
                          size: 16,
                          color: isStartBlocked ? Colors.red : const Color(0xFF1E40AF),
                        ),
                        label: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Start Date', style: TextStyle(fontSize: 10, color: Colors.grey)),
                            Text(
                              _formatDate(startDate),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isStartBlocked ? Colors.red.shade900 : Colors.black87,
                              ),
                            ),
                          ],
                        ),
                        onPressed: () async {
                          final pickerLastDate = (maxAllowedStartDate != null && maxAllowedStartDate.isBefore(endDate))
                              ? maxAllowedStartDate
                              : endDate;
                          final initial = startDate.isAfter(pickerLastDate) ? pickerLastDate : startDate;
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: initial,
                            firstDate: DateTime(2020),
                            lastDate: pickerLastDate,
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
                          side: BorderSide(
                            color: isBlocked ? Colors.red.shade400 : Colors.grey.shade400,
                            width: isBlocked ? 1.5 : 1.0,
                          ),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        icon: Icon(
                          Icons.event_available_rounded,
                          size: 16,
                          color: isBlocked ? Colors.red : const Color(0xFF1E40AF),
                        ),
                        label: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('End Date', style: TextStyle(fontSize: 10, color: Colors.grey)),
                            Text(
                              _formatDate(endDate),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isBlocked ? Colors.red.shade900 : Colors.black87,
                              ),
                            ),
                          ],
                        ),
                        onPressed: () async {
                          final pickerFirstDate = (minAllowedEndDate != null && minAllowedEndDate.isAfter(startDate))
                              ? minAllowedEndDate
                              : startDate;
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: endDate.isAfter(pickerFirstDate) ? endDate : pickerFirstDate,
                            firstDate: pickerFirstDate,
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
                if (isStartBlocked) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.warning_amber_rounded, size: 18, color: Colors.red),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Cannot move batch start date forward to ${_formatDate(startDate)}. $earliestItemDesc already exists on ${_formatDate(maxAllowedStartDate)}. The batch start date must be on or before ${_formatDate(maxAllowedStartDate)} (or delete that item first).',
                            style: const TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.w600, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (maxAllowedStartDate != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blueGrey.shade200),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.shield_outlined, size: 15, color: Color(0xFF1E40AF)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Maximum allowed start date: ${_formatDate(maxAllowedStartDate)} ($earliestItemDesc scheduled on this date)',
                            style: const TextStyle(fontSize: 11, color: Color(0xFF1E293B), fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (isBlocked) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.warning_amber_rounded, size: 18, color: Colors.red),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Cannot reduce batch end date to ${_formatDate(endDate)}. Student "$maxStudentName" has an active plan enrolled until ${_formatDate(minAllowedEndDate)}.',
                            style: const TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.w600, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (minAllowedEndDate != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blueGrey.shade200),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.shield_outlined, size: 15, color: Color(0xFF1E40AF)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Minimum allowed end date: ${_formatDate(minAllowedEndDate)} ($maxStudentName enrolled up to this date)',
                            style: const TextStyle(fontSize: 11, color: Color(0xFF1E293B), fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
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
                          'Total Term: ${_formatDurationSpan(startDate, endDate)} • ${_calculateRemainingTimeDetailed(now, endDate)}',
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
                  backgroundColor: (isBlocked || isStartBlocked) ? Colors.grey : const Color(0xFF1E40AF),
                  foregroundColor: Colors.white,
                ),
                onPressed: (isBlocked || isStartBlocked)
                    ? null
                    : () async {
                        final startStr = '${startDate.year.toString().padLeft(4, '0')}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}';
                        final endStr = '${endDate.year.toString().padLeft(4, '0')}-${endDate.month.toString().padLeft(2, '0')}-${endDate.day.toString().padLeft(2, '0')}';

                        Navigator.pop(ctx);
                        try {
                          await supabase.from('batches').update({
                            'start_date': startStr,
                            'end_date': endStr,
                          }).eq('id', widget.batch['id']);

                          updateState(() {
                            widget.batch['start_date'] = startStr;
                            widget.batch['end_date'] = endStr;
                          });

                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Batch term updated: ${_formatDate(startDate)} to ${_formatDate(endDate)}.')),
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
          );
        },
      ),
    );
  }

  Future<void> _updateAttendanceHealthThreshold(int newThreshold) async {
    final clamped = newThreshold.clamp(1, 100);
    try {
      final updatedConfig = Map<String, dynamic>.from(_attendanceConfig);
      updatedConfig['attendance_threshold'] = clamped;

      await supabase.from('batches').update({
        'attendance_config': updatedConfig,
      }).eq('id', widget.batch['id']);

      updateState(() {
        _attendanceConfig = updatedConfig;
        widget.batch['attendance_config'] = updatedConfig;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Attendance Health threshold updated to $clamped%! 🛡️'),
            backgroundColor: const Color(0xFF0F766E),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update attendance health threshold: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showEditAttendanceHealthDialog() {
    int currentThreshold = _attendanceHealthThreshold;
    final textController = TextEditingController(text: currentThreshold.toString());

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          int previewEligible = 0;
          for (final s in _students) {
            final stats = _getStudentAttendanceStats(s['id'].toString());
            final pct = (stats['percent'] as num?)?.toDouble() ?? 0.0;
            if (pct >= currentThreshold) previewEligible++;
          }

          final healthColor = currentThreshold >= 75
              ? Colors.teal.shade700
              : (currentThreshold >= 50 ? Colors.amber.shade800 : Colors.deepOrange.shade800);

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.health_and_safety_rounded, color: Color(0xFF0F766E)),
                SizedBox(width: 8),
                Text('Edit Attendance Health Target'),
              ],
            ),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Set the minimum attendance threshold (1% - 100%) required for a student to be considered eligible or having healthy attendance.',
                      style: TextStyle(fontSize: 13, color: Colors.black87),
                    ),
                    const SizedBox(height: 18),

                    // Big Current Value Display
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        decoration: BoxDecoration(
                          color: healthColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: healthColor.withValues(alpha: 0.3), width: 1.5),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '$currentThreshold%',
                              style: TextStyle(
                                fontSize: 36,
                                fontWeight: FontWeight.bold,
                                color: healthColor,
                                letterSpacing: -0.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Minimum Target Percentage',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: healthColor),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Slider (1 to 100)
                    SliderTheme(
                      data: SliderTheme.of(ctx).copyWith(
                        activeTrackColor: healthColor,
                        thumbColor: healthColor,
                        inactiveTrackColor: Colors.grey.shade200,
                        overlayColor: healthColor.withValues(alpha: 0.15),
                      ),
                      child: Slider(
                        value: currentThreshold.toDouble().clamp(1.0, 100.0),
                        min: 1,
                        max: 100,
                        divisions: 99,
                        label: '$currentThreshold%',
                        onChanged: (val) {
                          setDialogState(() {
                            currentThreshold = val.round().clamp(1, 100);
                            textController.text = currentThreshold.toString();
                          });
                        },
                      ),
                    ),

                    // Direct Number input
                    Row(
                      children: [
                        const Text('Or enter custom number (1 - 100): ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        const Spacer(),
                        SizedBox(
                          width: 85,
                          height: 40,
                          child: TextFormField(
                            controller: textController,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(3),
                            ],
                            decoration: InputDecoration(
                              suffixText: '%',
                              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            onChanged: (text) {
                              final val = int.tryParse(text);
                              if (val != null) {
                                final clamped = val.clamp(1, 100);
                                setDialogState(() {
                                  currentThreshold = clamped;
                                });
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Quick presets chips
                    const Text('Quick Presets:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [50, 60, 75, 80, 85, 90].map((preset) {
                        final isSelected = currentThreshold == preset;
                        return ChoiceChip(
                          label: Text('$preset%'),
                          selected: isSelected,
                          selectedColor: const Color(0xFF0F766E).withValues(alpha: 0.2),
                          labelStyle: TextStyle(
                            fontSize: 11,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            color: isSelected ? const Color(0xFF0F766E) : Colors.black87,
                          ),
                          onSelected: (_) {
                            setDialogState(() {
                              currentThreshold = preset;
                              textController.text = preset.toString();
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),

                    // Live Impact Preview
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle_outline_rounded, size: 16, color: Color(0xFF15803D)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Live Preview: $previewEligible of ${_students.length} students meet this target (≥$currentThreshold%).',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF15803D)),
                            ),
                          ),
                        ],
                      ),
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
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.check_rounded, size: 16),
                label: const Text('Save Target'),
                onPressed: () async {
                  final parsed = int.tryParse(textController.text);
                  final finalThreshold = (parsed ?? currentThreshold).clamp(1, 100);
                  Navigator.pop(ctx);
                  await _updateAttendanceHealthThreshold(finalThreshold);
                },
              ),
            ],
          );
        },
      ),
    );
  }

  // ==========================================
  // 📊 ATTENDANCE PERCENTAGE & ANALYTICS
  // ==========================================

  String _extractSubjectName(Map<String, dynamic> session) {
    final sessId = session['id']?.toString();
    if (sessId != null && _sessionSubjectCache.containsKey(sessId)) {
      return _sessionSubjectCache[sessId]!;
    }
    String raw = (session['slot_name'] ?? session['title'] ?? '').toString().trim();
    if (raw.isEmpty) raw = (session['title'] ?? '').toString().trim();
    String result;
    if (raw.isEmpty) {
      result = 'General';
    } else {
      raw = raw.replaceAll(_durationRx, '').trim();
      raw = raw.replaceAll(_autoTagRx, '').trim();
      raw = raw.replaceAll(_hashNumRx, '').trim();
      raw = raw.replaceAll(_trailingPunctRx, '').trim();
      result = raw.isEmpty ? 'General' : raw;
    }
    if (sessId != null) {
      _sessionSubjectCache[sessId] = result;
    }
    return result;
  }

  List<String> get _allBatchSubjects {
    final set = <String>{};
    for (final s in _sessions) {
      final name = _extractSubjectName(s);
      if (name.isNotEmpty) set.add(name);
    }
    final list = set.toList()..sort();
    return list;
  }

  List<Map<String, dynamic>> get _chronologicalSessions {
    if (_chronologicalSessionsCache != null) return _chronologicalSessionsCache!;
    final list = List<Map<String, dynamic>>.from(_sessions);
    list.sort((a, b) {
      final dateA = a['session_date']?.toString() ?? '';
      final dateB = b['session_date']?.toString() ?? '';
      final cmp = dateA.compareTo(dateB);
      if (cmp != 0) return cmp;
      final slotA = (a['slot_index'] as num?) ?? 1;
      final slotB = (b['slot_index'] as num?) ?? 1;
      final slotCmp = slotA.compareTo(slotB);
      if (slotCmp != 0) return slotCmp;
      final createdA = a['created_at']?.toString() ?? '';
      final createdB = b['created_at']?.toString() ?? '';
      return createdA.compareTo(createdB);
    });
    return _chronologicalSessionsCache = list;
  }

  Map<String, dynamic> _getStudentAttendanceStats(
    String studentId, {
    Map<String, dynamic>? session,
    String? scope, // 'subject_till_date', 'overall_till_date', 'all_term'
    List<Map<String, dynamic>>? customSessions,
  }) {
    List<Map<String, dynamic>> targetSessions;
    String badgeScopeLabel = '';

    if (customSessions != null) {
      targetSessions = customSessions;
    } else {
      final effectiveScope = scope ?? _sessionStatsScope;
      final chronSessions = _chronologicalSessions;
      final currentSession = session ?? _selectedSession;

      if (currentSession != null && (effectiveScope == 'subject_till_date' || effectiveScope == 'overall_till_date')) {
        final currentIdx = chronSessions.indexWhere((s) => s['id'] == currentSession['id']);
        final cutoffSessions = currentIdx != -1 ? chronSessions.sublist(0, currentIdx + 1) : chronSessions;

        if (effectiveScope == 'subject_till_date') {
          final subj = _extractSubjectName(currentSession);
          targetSessions = cutoffSessions.where((s) => _extractSubjectName(s).toLowerCase() == subj.toLowerCase()).toList();
          badgeScopeLabel = subj;
        } else {
          targetSessions = cutoffSessions;
          badgeScopeLabel = 'Till Date';
        }
      } else {
        targetSessions = chronSessions;
        badgeScopeLabel = 'Batch Total';
      }
    }

    final totalTarget = targetSessions.length;
    if (totalTarget == 0) {
      return {
        'total': 0,
        'attended': 0,
        'percent': 100.0,
        'isNew': true,
        'label': 'New (0 Held)',
        'scopeLabel': badgeScopeLabel,
      };
    }

    int attended = 0;
    if (customSessions == null && (scope ?? _sessionStatsScope) == 'all_term') {
      attended = _studentAttendedCountMap[studentId] ?? 0;
    } else {
      final attendedSet = _studentAttendedSessionIdsMap[studentId];
      if (attendedSet != null && attendedSet.isNotEmpty) {
        for (final s in targetSessions) {
          if (attendedSet.contains(s['id'].toString())) {
            attended++;
          }
        }
      }
    }

    final pct = (attended / totalTarget) * 100.0;
    final String labelText = badgeScopeLabel.isNotEmpty
        ? '${pct.toStringAsFixed(0)}% ($attended/$totalTarget $badgeScopeLabel)'
        : '${pct.toStringAsFixed(0)}% ($attended/$totalTarget)';

    return {
      'total': totalTarget,
      'attended': attended,
      'percent': pct,
      'isNew': false,
      'label': labelText,
      'scopeLabel': badgeScopeLabel,
    };
  }

  Map<String, dynamic> _getBatchAttendanceStats({
    List<Map<String, dynamic>>? customSessions,
    String? subjectFilter,
  }) {
    List<Map<String, dynamic>> targetSessions = customSessions ?? _chronologicalSessions;

    if (subjectFilter != null && subjectFilter != 'all') {
      targetSessions = targetSessions.where((s) => _extractSubjectName(s).toLowerCase() == subjectFilter.toLowerCase()).toList();
    }

    final totalSessions = targetSessions.length;
    final totalStudents = _students.length;
    if (totalSessions == 0 || totalStudents == 0) {
      return {
        'avgPercent': 100.0,
        'avgPercentText': '100% (Fresh Term)',
        'eligibleCount': totalStudents,
        'totalSessions': totalSessions,
      };
    }

    final double threshold = _attendanceHealthThreshold.toDouble();
    double sumPct = 0;
    int eligible = 0;
    for (final s in _students) {
      final stats = _getStudentAttendanceStats(s['id'].toString(), customSessions: targetSessions);
      final pct = (stats['percent'] as num?)?.toDouble() ?? 0.0;
      sumPct += pct;
      if (pct >= threshold) eligible++;
    }
    final avg = sumPct / totalStudents;
    return {
      'avgPercent': avg,
      'avgPercentText': '${avg.toStringAsFixed(0)}%',
      'eligibleCount': eligible,
      'totalSessions': totalSessions,
    };
  }

  String _getDynamicConductedLabel() {
    switch (_explorerViewMode) {
      case 'date':
        final daySessions = _sessions.where((s) => s['session_date']?.toString() == _selectedDateStr).toList();
        final dt = _selectedDateStr != null ? DateTime.tryParse(_selectedDateStr!) : null;
        final fDate = dt != null ? '${dt.day} ${_monthsShort[dt.month - 1]}' : (_selectedDateStr ?? '');
        return '${daySessions.length} Classes ($fDate)';
      case 'month':
        final y = _selectedYear ?? DateTime.now().year;
        final m = _selectedMonth ?? DateTime.now().month;
        final mSessions = _sessions.where((s) {
          final dt = DateTime.tryParse(s['session_date']?.toString() ?? '');
          return dt != null && dt.year == y && dt.month == m;
        }).toList();
        final effectiveSessions = _monthSubjectFilter != 'all'
            ? mSessions.where((s) => _extractSubjectName(s).toLowerCase() == _monthSubjectFilter.toLowerCase()).toList()
            : mSessions;
        return '${effectiveSessions.length} Classes (${_monthsShort[m - 1]} $y)';
      case 'year':
        final y = _selectedYear ?? DateTime.now().year;
        final ySessions = _sessions.where((s) {
          final dt = DateTime.tryParse(s['session_date']?.toString() ?? '');
          if (dt == null || dt.year != y) return false;
          if (_yearSelectedMonth != null && dt.month != _yearSelectedMonth) return false;
          return true;
        }).toList();
        final effectiveSessions = _yearSubjectFilter != 'all'
            ? ySessions.where((s) => _extractSubjectName(s).toLowerCase() == _yearSubjectFilter.toLowerCase()).toList()
            : ySessions;
        return '${effectiveSessions.length} Classes ($y)';
      case 'session':
      default:
        if (_selectedSession != null) {
          final subj = _extractSubjectName(_selectedSession!);
          final chron = _chronologicalSessions;
          final curIdx = chron.indexWhere((s) => s['id'] == _selectedSession!['id']);
          final cutoff = curIdx != -1 ? chron.sublist(0, curIdx + 1) : chron;
          if (_sessionStatsScope == 'subject_till_date') {
            final subjCutoff = cutoff.where((s) => _extractSubjectName(s).toLowerCase() == subj.toLowerCase()).toList();
            final allSubj = chron.where((s) => _extractSubjectName(s).toLowerCase() == subj.toLowerCase()).toList();
            return '$subj Class #${subjCutoff.length} of ${allSubj.length}';
          } else if (_sessionStatsScope == 'overall_till_date') {
            return '${cutoff.length} of ${_sessions.length} Classes (Till Date)';
          }
        }
        return '${_sessions.length} Classes (Term Total)';
    }
  }

  Map<String, dynamic> _getActiveContextBatchStats() {
    switch (_explorerViewMode) {
      case 'date':
        final daySessions = _sessions.where((s) => s['session_date']?.toString() == _selectedDateStr).toList();
        return _getBatchAttendanceStats(customSessions: daySessions);
      case 'month':
        final y = _selectedYear ?? DateTime.now().year;
        final m = _selectedMonth ?? DateTime.now().month;
        final mSessions = _sessions.where((s) {
          final dt = DateTime.tryParse(s['session_date']?.toString() ?? '');
          return dt != null && dt.year == y && dt.month == m;
        }).toList();
        return _getBatchAttendanceStats(customSessions: mSessions, subjectFilter: _monthSubjectFilter);
      case 'year':
        final y = _selectedYear ?? DateTime.now().year;
        final ySessions = _sessions.where((s) {
          final dt = DateTime.tryParse(s['session_date']?.toString() ?? '');
          if (dt == null || dt.year != y) return false;
          if (_yearSelectedMonth != null && dt.month != _yearSelectedMonth) return false;
          return true;
        }).toList();
        return _getBatchAttendanceStats(customSessions: ySessions, subjectFilter: _yearSubjectFilter);
      case 'session':
      default:
        if (_selectedSession != null) {
          final chron = _chronologicalSessions;
          final curIdx = chron.indexWhere((s) => s['id'] == _selectedSession!['id']);
          final cutoff = curIdx != -1 ? chron.sublist(0, curIdx + 1) : chron;
          if (_sessionStatsScope == 'subject_till_date') {
            final subj = _extractSubjectName(_selectedSession!);
            final subjCutoff = cutoff.where((s) => _extractSubjectName(s).toLowerCase() == subj.toLowerCase()).toList();
            return _getBatchAttendanceStats(customSessions: subjCutoff);
          } else if (_sessionStatsScope == 'overall_till_date') {
            return _getBatchAttendanceStats(customSessions: cutoff);
          }
        }
        return _getBatchAttendanceStats();
    }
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

    final String text = stats['label']?.toString() ?? (isNew ? 'Attendance: Fresh' : '${pct.toStringAsFixed(0)}% ($attended/$total)');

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
    VoidCallback? onTap,
    String? tooltip,
    bool isEditable = false,
  }) {
    final pill = Container(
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
          if (isEditable) ...[
            const SizedBox(width: 5),
            Icon(Icons.edit_rounded, size: 11, color: color.withValues(alpha: 0.7)),
          ],
        ],
      ),
    );

    if (onTap != null) {
      return Tooltip(
        message: tooltip ?? 'Click to edit',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(6),
            child: pill,
          ),
        ),
      );
    }
    return pill;
  }

  // ⏳ TOP BATCH TERM & COUNTDOWN BANNER (Shows remaining months and days on top of the batch)
  Widget _buildBatchTermCountdownBanner() {
    final startStr = widget.batch['start_date']?.toString();
    final endStr = widget.batch['end_date']?.toString();
    final now = DateTime.now();
    final startDt = (startStr != null ? DateTime.tryParse(startStr) : null) ?? DateTime(now.year, now.month, now.day);
    final endDt = (endStr != null ? DateTime.tryParse(endStr) : null) ?? DateTime(now.year + 1, now.month, now.day);

    final isEnded = endDt.isBefore(DateTime(now.year, now.month, now.day));
    final remainingStr = _calculateRemainingTimeDetailed(now, endDt);
    final totalDurationStr = _formatDurationSpan(startDt, endDt);

    final totalDays = endDt.difference(startDt).inDays;
    final int safeTotalDays = totalDays > 0 ? totalDays : 1;
    final int elapsedDays = now.difference(startDt).inDays.clamp(0, safeTotalDays);
    final double termProgressRatio = (elapsedDays / safeTotalDays).clamp(0.0, 1.0);
    final String termProgressPct = (termProgressRatio * 100).toStringAsFixed(1);

    final batchStats = _getActiveContextBatchStats();
    final String conductedText = _getDynamicConductedLabel();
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
                        '${_formatDate(startDt)}  ➔  ${_formatDate(endDt)}',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Colors.black87),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFBFDBFE)),
                        ),
                        child: Text(
                          'Total: $totalDurationStr',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                        ),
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
              // 📊 Assessment Elevated Action Button
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E40AF),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.assessment_rounded, size: 16),
                label: const Text(
                  'Assessment',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => BatchAssessmentScreen(
                        organization: widget.organization,
                        batch: widget.batch,
                        initialStudents: _students,
                        dailySessionTemplates: _getEffectiveDailySessionTemplates(),
                      ),
                    ),
                  );
                  _fetchBatchData();
                },
              ),
              const SizedBox(width: 12),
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
                child: LinearProgressIndicator(
                  value: termProgressRatio,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(4),
                  backgroundColor: Colors.grey.shade100,
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF1E40AF)),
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildTermMetricPill(
                  icon: Icons.class_outlined,
                  label: 'Conducted',
                  value: conductedText,
                  color: const Color(0xFF1E40AF),
                ),
                const SizedBox(width: 8),
                _buildTermMetricPill(
                  icon: Icons.analytics_outlined,
                  label: 'Avg Attendance',
                  value: batchStats['avgPercentText'].toString(),
                  color: batchAvgPct >= _attendanceHealthThreshold ? Colors.green.shade800 : Colors.red.shade800,
                  bgColor: batchAvgPct >= _attendanceHealthThreshold ? Colors.green.shade50 : Colors.red.shade50,
                ),
                const SizedBox(width: 8),
                _buildTermMetricPill(
                  icon: Icons.verified_user_outlined,
                  label: 'Health (≥$_attendanceHealthThreshold%)',
                  value: '${batchStats['eligibleCount']}/${_students.length} Eligible',
                  color: Colors.teal.shade800,
                  bgColor: Colors.teal.shade50,
                  onTap: _showEditAttendanceHealthDialog,
                  tooltip: 'Click to edit Attendance Health benchmark (currently $_attendanceHealthThreshold%)',
                  isEditable: true,
                ),
                const SizedBox(width: 8),
                _buildTermMetricPill(
                  icon: Icons.people_outline_rounded,
                  label: 'Enrolled Capacity',
                  value: '${_students.length}/$_batchCapacity',
                  color: _students.length > _batchCapacity ? Colors.red.shade800 : Colors.indigo.shade800,
                  bgColor: _students.length > _batchCapacity ? Colors.red.shade50 : Colors.indigo.shade50,
                  onTap: _showEditCapacityDialog,
                  tooltip: 'Click to edit batch capacity (currently $_batchCapacity)',
                  isEditable: true,
                ),
                const SizedBox(width: 8),
                _buildTermMetricPill(
                  icon: Icons.currency_exchange_rounded,
                  label: 'Currency',
                  value: '$_batchCurrencySymbol $_batchCurrencyCode',
                  color: const Color(0xFF0F766E),
                  bgColor: const Color(0xFFCCFBF1),
                  onTap: _showCurrencyPickerDialog,
                  tooltip: 'Click to configure app & batch currency',
                  isEditable: true,
                ),
              ],
            ),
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
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 14),
                  Text(
                    'Loading $batchName...',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.blueGrey.shade700),
                  ),
                ],
              ),
            )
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

                      // Active View Body (Zero-lag Persistent Lazy IndexedStack)
                      Expanded(
                        child: _buildActiveCardsStack(),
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
                    children: (tree.keys.toList()..sort()).map((year) {
                      final yearKey = '$year';
                      final isYearExpanded = _expandedFolders[yearKey] ?? true;
                      final isYearSelected = _explorerViewMode == 'year' && _selectedYear == year;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Year Folder
                          InkWell(
                                onTap: () {
                                  updateState(() => _expandedFolders[yearKey] = !isYearExpanded);
                                  _selectYear(year);
                                },
                                child: Container(
                                  margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: isYearSelected ? const Color(0xFFFEF3C7) : Colors.transparent,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: isYearSelected ? Colors.amber.shade700 : Colors.transparent,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(isYearExpanded ? Icons.folder_open_rounded : Icons.folder_rounded,
                                          size: 18, color: Colors.amber.shade700),
                                      const SizedBox(width: 8),
                                      Text('$year',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            color: isYearSelected ? Colors.amber.shade900 : Colors.black87,
                                          )),
                                      const Spacer(),
                                      Icon(isYearExpanded ? Icons.expand_more_rounded : Icons.chevron_right_rounded,
                                          size: 16, color: Colors.grey),
                                    ],
                                  ),
                                ),
                              ),

                              // Month Folders
                              if (isYearExpanded)
                                ...(tree[year]!.keys.toList()..sort()).map((month) {
                                  final monthKey = '$year-$month';
                                  final isMonthExpanded = _expandedFolders[monthKey] ?? true;
                                  final isMonthSelected = _explorerViewMode == 'month' && _selectedYear == year && _selectedMonth == month;
                                  final monthSessions = List<Map<String, dynamic>>.from(tree[year]![month]!);
                                  monthSessions.sort((a, b) {
                                    final dateA = a['session_date']?.toString() ?? '';
                                    final dateB = b['session_date']?.toString() ?? '';
                                    final cmp = dateA.compareTo(dateB);
                                    if (cmp != 0) return cmp;
                                    final createdA = a['created_at']?.toString() ?? '';
                                    final createdB = b['created_at']?.toString() ?? '';
                                    return createdA.compareTo(createdB);
                                  });

                                  return Padding(
                                    padding: const EdgeInsets.only(left: 16.0),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        InkWell(
                                          onTap: () {
                                            updateState(() => _expandedFolders[monthKey] = !isMonthExpanded);
                                            _selectMonth(year, month);
                                          },
                                          child: Container(
                                            margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                            decoration: BoxDecoration(
                                              color: isMonthSelected ? const Color(0xFFEFF6FF) : Colors.transparent,
                                              borderRadius: BorderRadius.circular(6),
                                              border: Border.all(
                                                color: isMonthSelected ? const Color(0xFF3B82F6) : Colors.transparent,
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(isMonthExpanded ? Icons.folder_open_rounded : Icons.folder_rounded,
                                                    size: 16, color: Colors.blue.shade500),
                                                const SizedBox(width: 6),
                                                Text(_months[month - 1],
                                                    style: TextStyle(
                                                      fontWeight: FontWeight.w600,
                                                      fontSize: 12,
                                                      color: isMonthSelected ? const Color(0xFF1E40AF) : Colors.black87,
                                                    )),
                                                const SizedBox(width: 6),
                                                Text('(${monthSessions.length})',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: isMonthSelected ? const Color(0xFF2563EB) : Colors.grey.shade500,
                                                    )),
                                                const Spacer(),
                                                Icon(isMonthExpanded ? Icons.expand_more_rounded : Icons.chevron_right_rounded,
                                                    size: 14, color: Colors.grey),
                                              ],
                                            ),
                                          ),
                                        ),

                                    // Sessions inside month (Grouped by date into folders if multiple sessions per day)
                                    if (isMonthExpanded)
                                      ...() {
                                        final sessionsByDate = <String, List<Map<String, dynamic>>>{};
                                        for (final session in monthSessions) {
                                          final d = session['session_date']?.toString() ?? 'unknown';
                                          sessionsByDate.putIfAbsent(d, () => []).add(session);
                                        }
                                        final sortedDates = sessionsByDate.keys.toList()..sort();

                                        return sortedDates.map((dateStr) {
                                          final daySessions = sessionsByDate[dateStr]!;
                                          daySessions.sort((a, b) {
                                            final slotA = (a['slot_index'] as num?) ?? 1;
                                            final slotB = (b['slot_index'] as num?) ?? 1;
                                            final cmp = slotA.compareTo(slotB);
                                            if (cmp != 0) return cmp;
                                            final createdA = a['created_at']?.toString() ?? '';
                                            final createdB = b['created_at']?.toString() ?? '';
                                            return createdA.compareTo(createdB);
                                          });

                                          final dt = DateTime.tryParse(dateStr);
                                          final dateFormatted = dt != null ? '${dt.day} ${_monthsShort[dt.month - 1]}' : dateStr;

                                          // Single session on this date: Render clean flat row
                                          if (daySessions.length == 1) {
                                            final session = daySessions.first;
                                            final isSelected = _explorerViewMode == 'session' && _selectedSession?['id'] == session['id'];
                                            final title = session['title'] ?? 'Untitled';
                                            final isLocked = session['is_attendance_locked'] == true;
                                            final slotIdx = (session['slot_index'] as num?)?.toInt() ?? 1;
                                            final slotName = session['slot_name']?.toString() ?? '';
                                            final hasCustomSlot = slotIdx > 1 || (slotName.isNotEmpty && slotName != title);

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
                                                    if (hasCustomSlot) ...[
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                                        margin: const EdgeInsets.only(right: 6),
                                                        decoration: BoxDecoration(
                                                          color: isSelected ? const Color(0xFF1E40AF) : Colors.grey.shade200,
                                                          borderRadius: BorderRadius.circular(3),
                                                        ),
                                                        child: Text(
                                                          'S$slotIdx',
                                                          style: TextStyle(
                                                            fontSize: 9,
                                                            fontWeight: FontWeight.bold,
                                                            color: isSelected ? Colors.white : Colors.blueGrey.shade800,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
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
                                                    InkWell(
                                                      onTap: () => _confirmDeleteSession(session),
                                                      borderRadius: BorderRadius.circular(4),
                                                      child: Padding(
                                                        padding: const EdgeInsets.all(2.0),
                                                        child: Icon(Icons.delete_outline_rounded, size: 14, color: Colors.grey.shade400),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            );
                                          }

                                          // Multiple sessions on this date: Render Expandable Date Folder
                                          final dateFolderKey = '$year-$month-$dateStr';
                                          final isDateSelected = _explorerViewMode == 'date' && _selectedDateStr == dateStr;
                                          final hasSelected = daySessions.any((s) => s['id'] == _selectedSession?['id']);
                                          final isDateExpanded = _expandedFolders[dateFolderKey] ?? hasSelected;

                                          return Padding(
                                            padding: const EdgeInsets.symmetric(vertical: 2.0),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                InkWell(
                                                  onTap: () {
                                                    updateState(() => _expandedFolders[dateFolderKey] = !isDateExpanded);
                                                    _selectDate(dateStr);
                                                  },
                                                  child: Container(
                                                    margin: const EdgeInsets.symmetric(horizontal: 6),
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                                    decoration: BoxDecoration(
                                                      color: isDateSelected
                                                          ? const Color(0xFFDBEAFE)
                                                          : (hasSelected ? const Color(0xFFEFF6FF).withValues(alpha: 0.6) : Colors.transparent),
                                                      borderRadius: BorderRadius.circular(6),
                                                      border: Border.all(
                                                        color: isDateSelected ? const Color(0xFF2563EB) : Colors.transparent,
                                                      ),
                                                    ),
                                                    child: Row(
                                                      children: [
                                                        Icon(
                                                          isDateExpanded ? Icons.folder_open_rounded : Icons.folder_rounded,
                                                          size: 15,
                                                          color: const Color(0xFF2563EB),
                                                        ),
                                                        const SizedBox(width: 6),
                                                        Text(
                                                          dateFormatted,
                                                          style: TextStyle(
                                                            fontWeight: FontWeight.bold,
                                                            fontSize: 11,
                                                            color: isDateSelected ? const Color(0xFF1E40AF) : const Color(0xFF1E293B),
                                                          ),
                                                        ),
                                                        const SizedBox(width: 6),
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                          decoration: BoxDecoration(
                                                            color: isDateSelected ? Colors.white : const Color(0xFFDBEAFE),
                                                            borderRadius: BorderRadius.circular(4),
                                                          ),
                                                          child: Text(
                                                            '${daySessions.length} Sessions',
                                                            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                                          ),
                                                        ),
                                                        const Spacer(),
                                                        Icon(
                                                          isDateExpanded ? Icons.expand_more_rounded : Icons.chevron_right_rounded,
                                                          size: 14,
                                                          color: isDateSelected ? const Color(0xFF1E40AF) : Colors.grey,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                                if (isDateExpanded)
                                                  Padding(
                                                    padding: const EdgeInsets.only(left: 14.0),
                                                    child: Column(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: daySessions.map((session) {
                                                        final isSelected = _explorerViewMode == 'session' && _selectedSession?['id'] == session['id'];
                                                        final title = session['title'] ?? 'Untitled';
                                                        final slotIdx = (session['slot_index'] as num?)?.toInt() ?? 1;
                                                        final isLocked = session['is_attendance_locked'] == true;
                                                        final dur = session['duration_minutes'] ?? 60;

                                                        return InkWell(
                                                          onTap: () => _selectSession(session),
                                                          child: Container(
                                                            margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                                            decoration: BoxDecoration(
                                                              color: isSelected ? const Color(0xFFEFF6FF) : Colors.transparent,
                                                              borderRadius: BorderRadius.circular(5),
                                                              border: Border.all(
                                                                color: isSelected ? const Color(0xFF1E40AF) : Colors.transparent,
                                                              ),
                                                            ),
                                                            child: Row(
                                                              children: [
                                                                Container(
                                                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                                                  decoration: BoxDecoration(
                                                                    color: isSelected ? const Color(0xFF1E40AF) : Colors.grey.shade200,
                                                                    borderRadius: BorderRadius.circular(3),
                                                                  ),
                                                                  child: Text(
                                                                    'S$slotIdx',
                                                                    style: TextStyle(
                                                                      fontSize: 9,
                                                                      fontWeight: FontWeight.bold,
                                                                      color: isSelected ? Colors.white : Colors.blueGrey.shade800,
                                                                    ),
                                                                  ),
                                                                ),
                                                                const SizedBox(width: 6),
                                                                Icon(
                                                                  isLocked ? Icons.lock_clock_rounded : Icons.description_outlined,
                                                                  size: 13,
                                                                  color: isSelected ? const Color(0xFF1E40AF) : Colors.grey.shade600,
                                                                ),
                                                                const SizedBox(width: 5),
                                                                Expanded(
                                                                  child: Text(
                                                                    '$title (${dur}m)',
                                                                    style: TextStyle(
                                                                      fontSize: 11,
                                                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                                                      color: isSelected ? const Color(0xFF1E40AF) : Colors.black87,
                                                                    ),
                                                                    overflow: TextOverflow.ellipsis,
                                                                  ),
                                                                ),
                                                                InkWell(
                                                                  onTap: () => _confirmDeleteSession(session),
                                                                  borderRadius: BorderRadius.circular(4),
                                                                  child: Padding(
                                                                    padding: const EdgeInsets.all(2.0),
                                                                    child: Icon(Icons.delete_outline_rounded, size: 13, color: Colors.grey.shade400),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        );
                                                      }).toList(),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          );
                                        }).toList();
                                      }(),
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

  // 🎛️ TOP CARDS SELECTOR: [Take Attendance] [Add Student / Teacher] [Configure Session] [Config Register] [Payments]
  Widget _buildTopCardsSelector() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildNavPill(0, 'Take Attendance', Icons.checklist_rounded),
            const SizedBox(width: 10),
            _buildNavPill(1, 'Students & Teachers', Icons.group_add_rounded),
            const SizedBox(width: 10),
            _buildNavPill(2, 'Configure Session', Icons.tune_rounded),
            const SizedBox(width: 10),
            _buildNavPill(3, 'Config Register', Icons.app_registration_rounded),
            const SizedBox(width: 10),
            _buildNavPill(4, 'Payments', Icons.payments_rounded),
            const SizedBox(width: 10),
            _buildNavPill(5, 'Download & Reports', Icons.file_download_rounded),
          ],
        ),
      ),
    );
  }

  Widget _buildNavPill(int index, String label, IconData icon) {
    final isSelected = _activeCard == index;
    return InkWell(
      onTap: () {
        if (_activeCard == index) return;
        setState(() {
          _activeCard = index;
          _loadedTabs.add(index);
        });
      },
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

  // Zero-lag On-Demand View Switcher: builds ONLY the active tab and caches it in memory for 0ms switches
  Widget _buildActiveCardsStack() {
    switch (_activeCard) {
      case 0:
        return SingleChildScrollView(
          key: const PageStorageKey('tab_attendance'),
          padding: const EdgeInsets.all(20.0),
          child: _buildAttendanceTabBody(),
        );
      case 1:
        return SingleChildScrollView(
          key: const PageStorageKey('tab_roster'),
          padding: const EdgeInsets.all(20.0),
          child: _buildStudentsAndTeachersCard(),
        );
      case 2:
        return SingleChildScrollView(
          key: const PageStorageKey('tab_config_att'),
          padding: const EdgeInsets.all(20.0),
          child: _buildConfigureAttendanceCard(),
        );
      case 3:
        return SingleChildScrollView(
          key: const PageStorageKey('tab_config_reg'),
          padding: const EdgeInsets.all(20.0),
          child: _buildConfigureRegistrationCard(),
        );
      case 4:
        return SingleChildScrollView(
          key: const PageStorageKey('tab_payments'),
          padding: const EdgeInsets.all(20.0),
          child: _buildPaymentsCard(),
        );
      case 5:
        return SingleChildScrollView(
          key: const PageStorageKey('tab_download'),
          padding: const EdgeInsets.all(20.0),
          child: _buildDownloadAttendanceCard(),
        );
      default:
        return const SizedBox.shrink();
    }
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
