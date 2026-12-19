// Web版（localStorage）のキーの組み立てと、旧キーからの読み替え。
// dart:html に依存しない純粋な処理なので、テストから直接呼べるよう分けてある。

import '../../config/asset_paths.dart';

/// [filename] に対応する localStorage のキー。
String webStorageKey(String filename, {String? prefix}) =>
    '${prefix ?? StorageFiles.webKeyPrefix}$filename';

/// 接頭辞付きのキーで読み、無ければ接頭辞なしの旧キーで読む。
/// 旧キーは接頭辞なしで保存されたセーブデータを読むためだけに見る
/// （書き込みは常に接頭辞付きのキーへ行う）。
String? readWithLegacyKey(
  String? Function(String key) read,
  String filename, {
  String? prefix,
}) {
  return read(webStorageKey(filename, prefix: prefix)) ?? read(filename);
}
