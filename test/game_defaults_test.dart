// ゲーム固有の初期値（config/game_defaults.dart）の回帰テスト。
//
// 目的:
//   ① ゲーム固有の初期値が config/game_defaults.dart に集約された状態を保つ
//      （game_state.dart 側に数値やIDが再び直書きされたら気づけるようにする）
//   ② const マップをそのまま持ち回っていないことを保証する
//      ※ inventory は後から書き換えるため、const マップの参照を渡すと
//        「どうぐを拾った瞬間に Unsupported operation で落ちる」ことになる。
//        この罠を踏まないよう固定しておく。

import 'package:flutter_test/flutter_test.dart';

import 'package:pocket_crown/config/game_defaults.dart';
import 'package:pocket_crown/game/data/game_state.dart';

void main() {
  group('PlayerState の初期値が PartyDefaults と一致する', () {
    test('主人公', () {
      final ps = PlayerState();
      expect(ps.charId,  PartyDefaults.heroCharId);
      expect(ps.maxHp,   PartyDefaults.heroMaxHp);
      expect(ps.hp,      PartyDefaults.heroMaxHp);
      expect(ps.maxMp,   PartyDefaults.heroMaxMp);
      expect(ps.attack,  PartyDefaults.heroAttack);
      expect(ps.defense, PartyDefaults.heroDefense);
      expect(ps.speed,   PartyDefaults.heroSpeed);
      expect(ps.equippedWeaponId, PartyDefaults.heroWeaponId);
      expect(ps.equippedArmorId,  PartyDefaults.heroArmorId);
      expect(ps.inventory, PartyDefaults.heroInventory);
    });

    test('デモプレイの主人公', () {
      final ps = PlayerState.demo();
      expect(ps.maxHp,  DemoDefaults.heroMaxHp);
      expect(ps.level,  DemoDefaults.heroLevel);
      expect(ps.gold,   DemoDefaults.heroGold);
      expect(ps.equippedWeaponId, DemoDefaults.heroWeaponId);
      expect(ps.inventory, DemoDefaults.heroInventory);
    });
  });

  group('GameSettings の初期値が SettingsDefaults と一致する', () {
    test('保存された設定が無い時', () {
      final s = GameSettings();
      expect(s.msgSpeed,   SettingsDefaults.msgSpeed);
      expect(s.bgmEnabled, SettingsDefaults.bgmEnabled);
      expect(s.seEnabled,  SettingsDefaults.seEnabled);
    });

    test('保存された設定に項目が無い時', () {
      final s = GameSettings.fromJson(const {});
      expect(s.msgSpeed,   SettingsDefaults.msgSpeed);
      expect(s.bgmEnabled, SettingsDefaults.bgmEnabled);
      expect(s.seEnabled,  SettingsDefaults.seEnabled);
    });

    test('音は初期状態で OFF', () {
      expect(SettingsDefaults.bgmEnabled, isFalse);
      expect(SettingsDefaults.seEnabled,  isFalse);
    });

    test('保存された ON はそのまま読み込む', () {
      final s = GameSettings.fromJson(const {'bgmEnabled': true, 'seEnabled': true});
      expect(s.bgmEnabled, isTrue);
      expect(s.seEnabled,  isTrue);
    });
  });

  group('inventory は書き換え可能なコピーである', () {
    test('主人公の初期どうぐを増やせる', () {
      final ps = PlayerState();
      // const マップの参照をそのまま持っていると、ここで例外になる。
      expect(() => ps.inventory['herb'] = 99, returnsNormally);
      // 既定値そのものが汚染されていないこと。
      expect(PartyDefaults.heroInventory['herb'], isNot(99));
    });

    test('デモの初期どうぐを増やせる', () {
      final ps = PlayerState.demo();
      expect(() => ps.inventory['herb'] = 99, returnsNormally);
      expect(DemoDefaults.heroInventory['herb'], isNot(99));
    });

    test('2人分の PlayerState が inventory を共有しない', () {
      final a = PlayerState();
      final b = PlayerState();
      a.inventory['herb'] = 1;
      b.inventory['herb'] = 2;
      expect(a.inventory['herb'], 1);
    });
  });
}
