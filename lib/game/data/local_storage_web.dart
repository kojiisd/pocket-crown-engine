// Flutter Web用の実装。dart:ioのFileはWebで動作しないため、
// ブラウザのlocalStorageを使う。
//
// ※このファイルの2件のlint警告（deprecated dart:html /
// avoid_web_libraries_in_flutter）は**意図的に残している**。
// package:web + dart:js_interop への移行は、セーブ機能という
// データ損失に直結する箇所のため見送っている。移行する時は必ず実機でセーブ/ロードの往復を確認すること。
// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;

import 'storage_keys.dart';

Future<String?> readLocalFile(String filename) async {
  return readWithLegacyKey((k) => html.window.localStorage[k], filename);
}

Future<void> writeLocalFile(String filename, String contents) async {
  html.window.localStorage[webStorageKey(filename)] = contents;
}
