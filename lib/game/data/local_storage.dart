// 設定・セーブデータの読み書き。プラットフォームに応じて実装を自動選択する。
//
// 【背景】Flutter Webではdart:ioのFile操作が動作しない
// （ブラウザにネイティブなファイルシステムが無いため）。
//
// 【対応方針】
// - Web: ブラウザのlocalStorage（local_storage_web.dart）
// - Android/iOS等: dart:io + path_provider（local_storage_io.dart）
// - shared_preferencesは使わない（依存を最小限にするため）
//
// 呼び出し側（game_state.dart）はこのファイルだけをimportし、
// readLocalFile/writeLocalFileを呼べばよい。プラットフォーム分岐は
// この1箇所（conditional export）に閉じ込め、他のコードに漏れ出さないこと。
export 'local_storage_io.dart'
    if (dart.library.html) 'local_storage_web.dart';
