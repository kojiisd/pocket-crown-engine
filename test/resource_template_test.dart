// リソース（theme.json / strings.json）の検証。
//
// 文言は「Dart側にメソッド署名、JSON側に本文」という形にしたため、
// 呼び出し側の型安全性は保たれている。**唯一の穴はテンプレート内の
// プレースホルダ名の誤り**（`{name}` を `{naem}` と書く等）で、
// これは実行時にしか分からない。そこをこのテストで塞ぐ。

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pocket_crown/config/app_colors.dart';
import 'package:pocket_crown/config/asset_paths.dart';
import 'package:pocket_crown/config/resources.dart';
import 'package:pocket_crown/config/ui_text.dart';

/// 文字列に残っているプレースホルダを拾う（＝置換されなかったもの）。
List<String> leftovers(String s) =>
    Res.placeholder.allMatches(s).map((m) => m.group(1)!).toList();

Future<Map<String, dynamic>> _json(String path) async =>
    jsonDecode(await rootBundle.loadString(path)) as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    Res.resetForTest();
    await Res.load();
  });

  group('strings.json のテンプレートが全て正しく埋まる', () {
    // 変数を取る文言を全て1回ずつ呼び、プレースホルダが残らないことを確認する。
    // 新しく変数付きの文言を足したら、ここにも1行足すこと。
    test('全ての可変文言でプレースホルダが残らない', () {
      final samples = <String, String>{
        'enemyAppeared':   BattleStrings.enemyAppeared('ゴブリン'),
        'attackLog':       BattleStrings.attackLog('シグマ', 12),
        'defeated':        BattleStrings.defeated('ゴブリン'),
        'reward':          BattleStrings.reward(10, 20),
        'playerDown':      BattleStrings.playerDown('シグマ'),
        'fleeSuccess':     BattleStrings.fleeSuccess('シグマ'),
        'levelUp':         BattleStrings.levelUp('リナ', 5),
        'turnOf':          BattleStrings.turnOf('アレス'),
        'memberDown':      BattleStrings.memberDown('ルナ'),
        'allyOption':      BattleStrings.allyOption('リナ', 10, 20),
        'statusInflicted': BattleStrings.statusInflicted('ゴブリン', 'どく'),
        'statusExpired':   BattleStrings.statusExpired('ゴブリン', 'どく'),
        'statusCured':     BattleStrings.statusCured('シグマ', 'どく'),
        'poisonDamage':    BattleStrings.poisonDamage('シグマ', 6),
        'paralyzed':       BattleStrings.paralyzed('シグマ'),
        'spellOption':     BattleStrings.spellOption('ファイア', 5),
        'itemOption':      BattleStrings.itemOption('やくそう', 3),
        'targetOption1':   BattleStrings.targetOption('ゴブリン', 1),
        'targetOptionN':   BattleStrings.targetOption('ゴブリン', 3),
        'castSpell':       BattleStrings.castSpell('シグマ', 'ファイア'),
        'healLog':         BattleStrings.healLog('リナ', 30),
        'healMpLog':       BattleStrings.healMpLog(15),
        'useItem':         BattleStrings.useItem('シグマ', 'やくそう'),
        'priceLabel':      NpcStrings.priceLabel(100),
        'ownedLabel':      NpcStrings.ownedLabel(2),
        'boughtMsg':       NpcStrings.boughtMsg('やくそう'),
        'buyConfirm':      NpcStrings.buyConfirm('やくそう', 24),
        'innPrompt':       NpcStrings.innPrompt(10),
        'recruitPrompt':   NpcStrings.recruitPrompt('リナ'),
        'recruitJoined':   NpcStrings.recruitJoined('リナ'),
        'recruitAlready':  NpcStrings.recruitAlready('リナ'),
        'mpCostLabel':     MenuStrings.mpCostLabel(5),
        'itemCountLabel':  MenuStrings.itemCountLabel(3),
        'levelLabel':      MenuStrings.levelLabel(7),
        'goldLabel':       MenuStrings.goldLabel(500),
        'timeLabel':       MenuStrings.timeLabel('01:23'),
        'goldValue':       MenuStrings.goldValue(500),
        'equipBonusAtk':   MenuStrings.equipBonusAtk(3),
        'equipBonusDef':   MenuStrings.equipBonusDef(2),
        'msgSpeedOption':  MenuStrings.msgSpeedOption(3, '普通'),
      };

      final broken = <String, List<String>>{};
      samples.forEach((name, text) {
        final rest = leftovers(text);
        if (rest.isNotEmpty) broken[name] = rest;
      });

      expect(broken, isEmpty,
          reason: 'strings.json のプレースホルダ名が合っていない: $broken');
    });

    test('実際に値が埋まっている（テンプレートのまま出ていない）', () {
      expect(BattleStrings.attackLog('シグマ', 12), contains('シグマ'));
      expect(BattleStrings.attackLog('シグマ', 12), contains('12'));
      expect(BattleStrings.reward(10, 20), contains('10'));
      expect(BattleStrings.reward(10, 20), contains('20'));
    });

    test('引数なしの文言も読めている', () {
      expect(BattleStrings.cmdAttack, isNotEmpty);
      expect(MenuStrings.itemParty, isNotEmpty);
      expect(AppStrings.titleLogoAccent, isNotEmpty);
    });

    test('メッセージ速度の表示名が全段そろっている', () {
      expect(MenuStrings.msgSpeedLevels, isNotEmpty);
      for (final lv in MenuStrings.msgSpeedLevels) {
        expect(MenuStrings.msgSpeedName(lv), isNotEmpty);
        // キーが引けずレベル番号がそのまま出ていないこと。
        expect(MenuStrings.msgSpeedName(lv), isNot('$lv'));
      }
    });
  });

  group('theme.json が色として読める', () {
    test('全ての色指定が解釈できる形式である', () async {
      final raw = await _json('assets/data/theme.json');
      final bad = <String>[];
      raw.forEach((key, value) {
        if (key.startsWith('_')) return; // コメント欄
        if (value is String) {
          if (Res.parseColor(value) == null) bad.add('$key=$value');
        } else if (value is List) {
          for (final v in value) {
            if (v is! String || Res.parseColor(v) == null) bad.add('$key=$v');
          }
        }
      });
      expect(bad, isEmpty, reason: 'theme.json に不正な色指定: $bad');
    });

    test('AppColors がエラーなく引ける', () {
      expect(AppColors.textPrimary, isNotNull);
      expect(AppColors.panelTop, isNotNull);
      expect(AppColors.skyGradient.length, greaterThan(1));
    });
  });

  group('差し替えが実際に効く（プラットフォームとしての要件）', () {
    test('theme.json の色でエンジンの既定値を上書きできる', () {
      final before = AppColors.textPrimary;
      Res.overrideForTest(colors: {'textPrimary': '#FF0000'});
      expect(AppColors.textPrimary.toARGB32(), 0xFFFF0000);
      expect(AppColors.textPrimary, isNot(before));
    });

    test('strings.json の文言でエンジンの既定値を上書きできる', () {
      Res.overrideForTest(texts: {
        'battle.attackLog': '{attacker} が {damage} の いちげき！',
      });
      expect(BattleStrings.attackLog('リナ', 99), 'リナ が 99 の いちげき！');
    });

    test('書かなかった項目は既定値のまま残る（部分的な差し替えができる）', () {
      Res.overrideForTest(colors: {'textPrimary': '#FF0000'}, texts: {});
      // 上書きしていない色は既定値。
      expect(AppColors.panelTop.toARGB32(), isNot(0xFFFF0000));
      // 上書きしていない文言も既定値で出る。
      expect(BattleStrings.cmdAttack, isNotEmpty);
    });

    test('リソースが全く無くても既定値で動く（JSONが無い利用者でも壊れない）', () {
      Res.resetForTest();
      expect(AppColors.textPrimary, isNotNull);
      expect(BattleStrings.enemyAppeared('X'), contains('X'));
      expect(leftovers(BattleStrings.attackLog('A', 1)), isEmpty);
      // ゲーム構成も既定値で成立していること。
      expect(DataAssets.mapIds, isNotEmpty);
      expect(DataAssets.startMapId, isNotEmpty);
    });
  });

  group('game.json でゲーム構成を差し替えられる', () {
    test('マップ一覧と開始マップが読める', () async {
      final raw = await _json('assets/data/game.json');
      final maps = raw['maps'] as Map<String, dynamic>;
      expect(DataAssets.mapIds, equals(List<String>.from(maps['ids'] as List)));
      expect(DataAssets.startMapId, maps['start']);
    });

    test('宣言された全マップのJSONが実在する', () async {
      // マップIDを足したのにファイルを置き忘れる事故を防ぐ。
      for (final id in DataAssets.mapIds) {
        final path = DataAssets.mapPath(id);
        final raw = await rootBundle.loadString(path);
        expect(raw, isNotEmpty, reason: '$path が空');
      }
    });

    test('開始マップは読み込み対象に含まれている', () {
      expect(DataAssets.mapIds, contains(DataAssets.startMapId));
    });

    test('BGMの対応表が読め、未登録マップは既定にフォールバックする', () {
      expect(BgmAssets.byMapId, isNotEmpty);
      expect(BgmAssets.fieldDefault, isNotEmpty);
      expect(BgmAssets.byMapId['存在しないマップ'], isNull);
    });

    test('game.json でマップ構成を差し替えられる', () {
      Res.overrideForTest(game: {
        'maps': {'ids': ['alpha', 'beta'], 'start': 'beta'},
        'bgm': {'default': 'audio/bgm/x.mp3'},
      });
      expect(DataAssets.mapIds, ['alpha', 'beta']);
      expect(DataAssets.startMapId, 'beta');
      expect(BgmAssets.fieldDefault, 'audio/bgm/x.mp3');
    });
  });
}
