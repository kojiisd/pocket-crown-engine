import 'dart:ui' as ui;
import 'package:flame/flame.dart';

import '../../debug/debug_overlay.dart';

/// 画像を安全にロードする共通ヘルパー。
///
/// 【ポリシー】画像ロードの失敗を握りつぶさない。
/// `catch (_) {}` でエラーを捨てると、画像のロード失敗に気づかないまま
/// 単色のフォールバック表示で開発が進んでしまう。
/// 画像をロードする箇所は必ずこの関数を使い、独自のtry-catchを書かないこと。
///
/// 成功時は画像を、失敗時は showDebugError でログを残した上で null を返す。
/// 呼び出し側は null の場合のフォールバック描画（単色塗り等）を用意する。
Future<ui.Image?> loadImageOrNull(String fileName, String tag) async {
  try {
    return await Flame.images.load(fileName);
  } catch (e, st) {
    showDebugError(tag, '$fileName load failed: $e', st);
    return null;
  }
}
