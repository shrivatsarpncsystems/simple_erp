const List<String> kBatchMonths = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

const List<String> kBatchMonthsShort = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String formatBatchDate(DateTime? dt) {
  if (dt == null) return 'Not set';
  return '${dt.day} ${kBatchMonthsShort[dt.month - 1]} ${dt.year}';
}

String formatBatchDateWithDay(DateTime? dt) {
  if (dt == null) return 'Not set';
  const weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final wd = weekdayNames[dt.weekday - 1];
  return '$wd, ${dt.day} ${kBatchMonthsShort[dt.month - 1]} ${dt.year}';
}
