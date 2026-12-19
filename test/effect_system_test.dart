// 効果システム（EffectSpec / applyEffects）のテスト。
// 「効果の配列」が、
// 意図どおりデータだけで組み合わせられることを実証・固定する。

import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pocket_crown/game/battle/battle_system.dart';
import 'package:pocket_crown/game/data/models.dart';

CharacterDef _char(String id, {int maxHp = 100, int attack = 20, int maxMp = 30}) =>
    CharacterDef(
      id: id, name: id, sprite: null, color: const Color(0xFFFFFFFF),
      tileSize: 16,
      stats: Stats(maxHp: maxHp, attack: attack, defense: 5, speed: 10, maxMp: maxMp),
    );

EnemyDef _enemy(String id, {int maxHp = 100, int defense = 0}) => EnemyDef(
      id: id, name: id, sprite: null, color: const Color(0xFFFFFFFF),
      tileSize: 16, encounterWeight: 1,
      stats: Stats(maxHp: maxHp, attack: 10, defense: defense, speed: 5),
      expReward: 1, goldReward: 1,
    );

/// 乱数を固定したBattleSystemを作る（結果が毎回同じになるように）。
BattleSystem _sys({int allies = 1, int enemies = 1, int enemyHp = 100}) =>
    BattleSystem(
      partyDefs: [for (var i = 0; i < allies; i++) _char('c$i')],
      enemyDefs: [for (var i = 0; i < enemies; i++) _enemy('e$i', maxHp: enemyHp)],
      rng: Random(1234),
    );

Future<Map<String, dynamic>> _json(String path) async =>
    jsonDecode(await rootBundle.loadString(path)) as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('リソース（JSON）が効果システムとして正しく読める', () {
    test('spells.json の全まほうが効果を持ち、未知のtypeが無い', () async {
      final raw = await _json('assets/data/spells.json');
      expect(raw, isNotEmpty);
      for (final e in raw.entries) {
        final spell = SpellDef.fromJson(e.key, e.value as Map<String, dynamic>);
        final declared = (e.value as Map<String, dynamic>)['effects'] as List;
        expect(spell.effects, isNotEmpty, reason: '${e.key}: effects が空');
        // 読み飛ばし（未知type）が起きていたら件数が合わなくなる。
        expect(spell.effects.length, declared.length,
            reason: '${e.key}: 未知の効果typeが混ざっている');
      }
    });

    test('items.json の全どうぐが効果を持ち、未知のtypeが無い', () async {
      final raw = await _json('assets/data/items.json');
      expect(raw, isNotEmpty);
      for (final e in raw.entries) {
        final item = ItemDef.fromJson(e.key, e.value as Map<String, dynamic>);
        final declared = (e.value as Map<String, dynamic>)['effects'] as List;
        expect(item.effects, isNotEmpty, reason: '${e.key}: effects が空');
        expect(item.effects.length, declared.length,
            reason: '${e.key}: 未知の効果typeが混ざっている');
      }
    });

    test('補助まほうは味方対象になっている', () async {
      // 詠唱者自身に固定されると「自分にしかバフをかけられない」状態になる。
      final raw = await _json('assets/data/spells.json');
      for (final id in ['protect', 'power_up', 'heal']) {
        final spell = SpellDef.fromJson(id, raw[id] as Map<String, dynamic>);
        expect(spell.target, EffectTarget.ally, reason: '$id が味方対象でない');
        expect(spell.targetsAlly, isTrue);
      }
      // 攻撃・敵対象の状態異常は敵対象のまま。
      for (final id in ['fire', 'blizzard', 'meteor', 'poison_touch']) {
        final spell = SpellDef.fromJson(id, raw[id] as Map<String, dynamic>);
        expect(spell.target, EffectTarget.enemy, reason: '$id が敵対象でない');
      }
    });
  });

  group('効果の適用', () {
    test('damage: 敵にダメージが入る', () {
      final b = _sys();
      final target = b.enemies.first;
      final logs = <String>[];
      final hits = b.applyEffects(
          [const EffectSpec(type: EffectType.damage, power: 1.5)], [target], logs);
      expect(target.hp, lessThan(target.stats.maxHp));
      expect(hits.single.damage, greaterThan(0));
    });

    test('fixedDamage: variance=0 ならステータスに依らず固定値', () {
      final b = _sys();
      final target = b.enemies.first;
      b.applyEffects(
          [const EffectSpec(type: EffectType.fixedDamage, amount: 30)],
          [target], <String>[]);
      expect(target.stats.maxHp - target.hp, 30);
    });

    test('heal: variance=0 なら固定値、変動しない', () {
      final b = _sys();
      final ally = b.party.first;
      ally.hp = 10;
      b.applyEffects(
          [const EffectSpec(type: EffectType.heal, amount: 25)],
          [ally], <String>[]);
      expect(ally.hp, 35);
    });

    test('heal: variance>0 なら量がぶれる', () {
      // 同じ基準値で何度も回し、少なくとも2種類の結果が出ることを確認する。
      final results = <int>{};
      for (var seed = 0; seed < 30; seed++) {
        final b = BattleSystem(
          partyDefs: [_char('c')], enemyDefs: [_enemy('e')], rng: Random(seed),
        );
        final ally = b.party.first..hp = 1;
        b.applyEffects(
            [const EffectSpec(type: EffectType.heal, amount: 50, variance: 0.15)],
            [ally], <String>[]);
        results.add(ally.hp);
      }
      expect(results.length, greaterThan(1), reason: '乱数が効いていない');
    });

    test('healMp: MPが回復し、最大値を超えない', () {
      final b = _sys();
      final ally = b.party.first;
      ally.mp = 0;
      b.applyEffects(
          [const EffectSpec(type: EffectType.healMp, amount: 999)],
          [ally], <String>[]);
      expect(ally.mp, ally.stats.maxMp);
    });

    test('cureStatus: 何も掛かっていなければ「なにも おこらなかった」', () {
      final b = _sys();
      final logs = <String>[];
      b.applyEffects(
          [const EffectSpec(type: EffectType.cureStatus)], [b.party.first], logs);
      expect(logs, isNotEmpty);
    });
  });

  group('効果の組み合わせ', () {
    test('damage + drainHp: 与えたダメージの割合を詠唱者が吸収する', () {
      final b = _sys(enemyHp: 500);
      final caster = b.party.first;
      final target = b.enemies.first;
      caster.hp = 10; // 吸収が分かるように減らしておく

      final logs = <String>[];
      final hits = b.applyEffects(const [
        EffectSpec(type: EffectType.damage, power: 2.0),
        EffectSpec(type: EffectType.drainHp, ratio: 0.5),
      ], [target], logs);

      final dealt = hits.single.damage;
      expect(dealt, greaterThan(0));
      // 与ダメージの半分（四捨五入）が回復しているはず。
      expect(caster.hp, 10 + (dealt * 0.5).round());
    });

    test('drainHp が damage より前にあると吸収できない（適用順が意味を持つ）', () {
      final b = _sys(enemyHp: 500);
      final caster = b.party.first..hp = 10;
      b.applyEffects(const [
        EffectSpec(type: EffectType.drainHp, ratio: 0.5),
        EffectSpec(type: EffectType.damage, power: 2.0),
      ], [b.enemies.first], <String>[]);
      expect(caster.hp, 10, reason: '順序に関係なく吸収してしまっている');
    });

    test('複数の効果を全体攻撃に適用できる（damage + fixedDamage）', () {
      final b = _sys(enemies: 3, enemyHp: 500);
      final logs = <String>[];
      final hits = b.applyEffects(const [
        EffectSpec(type: EffectType.damage, power: 1.0),
        EffectSpec(type: EffectType.fixedDamage, amount: 10),
      ], b.enemies, logs);
      // 3体 × 2種類の効果 = 6ヒット
      expect(hits.length, 6);
      for (final e in b.enemies) {
        expect(e.hp, lessThan(e.stats.maxHp));
      }
    });
  });
}
