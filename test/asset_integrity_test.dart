// アセットの健全性テスト。
//
// 目的: 「JSONが参照している画像が実在し、スプライトシートの規格どおりの
// 寸法である」ことを自動で担保する。
//
// これが無いと、画像の差し替え時に寸法違いや置き忘れが起きても
// 実機で表示崩れを見るまで気づけない（コード側は sprite_spec.dart の
// ポリシーどおり一切補正しないため）。
//
// ※画像デコードは「実時間の非同期処理」なので、擬似時計で動く testWidgets
// ではなく素の test() で書くこと（testWidgets 内で await すると進まずタイムアウトする）。

import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// スプライトシート規格（lib/game/data/sprite_spec.dart と対応）。
const int heroCell = 256;
const int heroCols = 4; // 静止 + 歩行3コマ
const int heroRows = 4; // 下・左・右・上
const int monsterCell = 64;
const int monsterCols = 3;

Future<ui.Image> _decode(String assetPath) async {
  final data = await rootBundle.load(assetPath);
  final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
  return (await codec.getNextFrame()).image;
}

Future<Map<String, dynamic>> _json(String assetPath) async =>
    jsonDecode(await rootBundle.loadString(assetPath)) as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('characters.json が参照する全スプライトが規格どおりに存在する', () async {
    final chars = await _json('assets/data/characters.json');
    expect(chars, isNotEmpty, reason: 'characters.json が空');

    for (final entry in chars.entries) {
      final sprite = (entry.value as Map<String, dynamic>)['sprite'] as String?;
      expect(sprite, isNotNull,
          reason: '${entry.key}: sprite が未指定（フォールバックはコード側にあるが、'
              'JSONには明示しておくこと）');

      final img = await _decode('assets/images/$sprite');
      expect(img.width, heroCell * heroCols,
          reason: '${entry.key} ($sprite): 横幅が規格外');
      expect(img.height, heroCell * heroRows,
          reason: '${entry.key} ($sprite): 縦幅が規格外');
    }
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('enemies.json が参照する全スプライトが規格どおりに存在する', () async {
    final enemies = await _json('assets/data/enemies.json');
    expect(enemies, isNotEmpty, reason: 'enemies.json が空');

    for (final entry in enemies.entries) {
      // sprite 未指定なら asset_paths.dart の ImageAssets.monster と同じ規則
      final sprite = (entry.value as Map<String, dynamic>)['sprite'] as String?
          ?? '${entry.key}.png';

      final img = await _decode('assets/images/$sprite');
      expect(img.width, monsterCell * monsterCols,
          reason: '${entry.key} ($sprite): 横幅が規格外');
      expect(img.height, monsterCell,
          reason: '${entry.key} ($sprite): 縦幅が規格外');
    }
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('WebPがこの環境でデコードできる', () async {
    // 仲間スプライトはWebPなので、
    // フォーマット自体が扱えることを明示的に固定しておく。
    final img = await _decode('assets/images/ally01.webp');
    expect(img.width, greaterThan(0));
  }, timeout: const Timeout(Duration(seconds: 60)));
}
