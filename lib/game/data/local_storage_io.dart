// Android/iOS等ネイティブ環境向けの実装。dart:io + path_providerを使う。
// ※shared_preferencesは意図的に使わない（ファイルへの保存で足り、依存を増やさないため）。
import 'dart:io';
import 'package:path_provider/path_provider.dart';

Future<File> _file(String filename) async {
  final dir = await getApplicationDocumentsDirectory();
  return File('${dir.path}/$filename');
}

Future<String?> readLocalFile(String filename) async {
  try {
    final f = await _file(filename);
    if (!await f.exists()) return null;
    return await f.readAsString();
  } catch (_) {
    return null;
  }
}

Future<void> writeLocalFile(String filename, String contents) async {
  final f = await _file(filename);
  await f.writeAsString(contents);
}
