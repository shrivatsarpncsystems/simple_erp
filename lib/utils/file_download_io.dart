import 'dart:io';

Future<String?> downloadFile(String fileName, String content) async {
  try {
    String? targetDir;
    final userProfile = Platform.environment['USERPROFILE'];
    if (userProfile != null) {
      final downloadsDir = Directory('$userProfile\\Downloads');
      if (downloadsDir.existsSync()) {
        targetDir = downloadsDir.path;
      }
    }
    targetDir ??= Directory.current.path;
    final cleanFileName = fileName.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
    final filePath = '$targetDir\\$cleanFileName';
    final file = File(filePath);
    await file.writeAsString(content);
    return filePath;
  } catch (e) {
    return 'Saved error: $e';
  }
}

Future<String?> downloadRawBytes(String fileName, List<int> bytes, String mimeType) async {
  try {
    String? targetDir;
    final userProfile = Platform.environment['USERPROFILE'];
    if (userProfile != null) {
      final downloadsDir = Directory('$userProfile\\Downloads');
      if (downloadsDir.existsSync()) {
        targetDir = downloadsDir.path;
      }
    }
    targetDir ??= Directory.current.path;
    final cleanFileName = fileName.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
    final filePath = '$targetDir\\$cleanFileName';
    final file = File(filePath);
    await file.writeAsBytes(bytes);
    return filePath;
  } catch (e) {
    return 'Saved error: $e';
  }
}

