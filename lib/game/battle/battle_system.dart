import 'dart:math';

import '../../config/ui_text.dart';
import '../../debug/debug_overlay.dart';
import '../data/asset_registry.dart';
import '../data/models.dart';

/// 回復・固定ダメージ量を乱数込みで計算する。
/// 戦闘中（BattleSystem.applyEffects）・フィールドでの詠唱（pause_menu.dart）の
/// 両方から呼ばれる共通ロジック。片方だけ乱数を入れて挙動がズレる事故を
/// 防ぐため、必ずここを経由すること。
///
/// [variance] はゆらぎ幅（0.15 なら ±15%）。**0なら乱数なし**。
/// 「まほうは乱数あり・どうぐは固定値」という使い分けは、コードではなく
/// データ（EffectSpec.variance）で表現する。
int rollEffectAmount(int baseAmount, Random rng, double variance) {
  if (variance <= 0) return baseAmount;
  final mul = (1.0 - variance) + rng.nextDouble() * (variance * 2);
  return (baseAmount * mul).round().clamp(1, 99999);
}

enum BattleOutcome { ongoing, win, lose, fled }

/// 1つのキャラに掛かっている状態異常・強化の実体（定義＋残りターン数）。
class ActiveStatus {
  final StatusEffectDef def;
  int remainingTurns;
  ActiveStatus(this.def, this.remainingTurns);
}

/// 状態異常の継続ターン数を乱数込みで決める。
/// 「毎回きっちりNターン」だと機械的すぎるため、
/// 定義値（duration）を中心に ±durationVariance ターンの幅で揺らす。
/// 最低1ターンは保証する。
int rollStatusDuration(StatusEffectDef def, Random rng) {
  final v = def.durationVariance;
  if (v <= 0) return def.duration;
  final delta = rng.nextInt(v * 2 + 1) - v; // -v 〜 +v
  return (def.duration + delta).clamp(1, 99);
}

class Combatant {
  final String name;
  final Stats  stats;
  int hp;
  int mp;

  /// 元になったCharacterDef/EnemyDefのid。
  /// 複数体エンカウントで「同じ敵種をグループ選択する」
  /// ためのキーとして使う（resolveTargets・対象選択UIが参照する）。
  final String defId;

  /// 現在かかっている状態異常・強化。
  /// 同じ状態を重ねがけした場合は残りターン数を
  /// リセットする（addStatus参照）。効果を累積させない方針。
  final List<ActiveStatus> statuses = [];

  Combatant({required this.name, required this.stats, this.defId = ''})
      : hp = stats.maxHp,
        mp = stats.maxMp;

  bool   get isAlive => hp > 0;
  double get hpRatio => (hp / stats.maxHp).clamp(0.0, 1.0);
  double get mpRatio => stats.maxMp == 0 ? 0 : (mp / stats.maxMp).clamp(0.0, 1.0);

  /// 状態異常込みの攻撃倍率。複数のバフ/デバフが掛かっていれば掛け算で累積する。
  double get attackMultiplier => statuses
      .where((s) => s.def.kind == StatusKind.attackUp || s.def.kind == StatusKind.attackDown)
      .fold(1.0, (m, s) => m * s.def.multiplier);

  /// 状態異常込みの防御倍率。
  double get defenseMultiplier => statuses
      .where((s) => s.def.kind == StatusKind.defenseUp || s.def.kind == StatusKind.defenseDown)
      .fold(1.0, (m, s) => m * s.def.multiplier);

  /// 麻痺状態か（実際に行動不能になるかは確率判定。BattleSystem側で行う）。
  ActiveStatus? get paralysisStatus {
    for (final s in statuses) {
      if (s.def.kind == StatusKind.paralysis) return s;
    }
    return null;
  }

  /// 状態異常を付与する。継続ターン数は乱数で決まる（rollStatusDuration参照）。
  /// 既に同じものが掛かっていれば、新しく引いたターン数でリセットする
  /// （効果を累積させず、掛け直しは「延長」として扱う方針）。
  void addStatus(StatusEffectDef def, Random rng) {
    final turns = rollStatusDuration(def, rng);
    for (final s in statuses) {
      if (s.def.id == def.id) {
        s.remainingTurns = turns;
        return;
      }
    }
    statuses.add(ActiveStatus(def, turns));
  }

  /// 状態異常を解除する。statusId が null なら有害なものを全て解除。
  /// 戻り値: 実際に解除された状態異常の名前一覧。
  List<String> cureStatus(String? statusId) {
    final removed = <String>[];
    statuses.removeWhere((s) {
      final match = statusId == null ? s.def.isHarmful : s.def.id == statusId;
      if (match) removed.add(s.def.name);
      return match;
    });
    return removed;
  }
}

/// ダメージ計算結果（UIに返す）
class AttackResult {
  final int         damage;
  final List<String> logs;
  const AttackResult(this.damage, this.logs);
}

/// 複数体を巻き込む可能性のある行動（通常攻撃・攻撃/敵対象状態異常まほう）の結果。
/// 1体だけを狙った場合もhitsは要素1のリストになる。
class TargetDamage {
  final Combatant target;
  /// BattleSystem.enemies内でのインデックス（ダメージ数字の表示位置特定に使う）。
  final int index;
  final int damage;
  const TargetDamage(this.target, this.index, this.damage);
}

class MultiAttackResult {
  final List<TargetDamage> hits;
  final List<String> logs;
  const MultiAttackResult(this.hits, this.logs);
}

/// 敵1体が味方1人を攻撃した結果。
/// 「誰が殴られたか」をUI（ダメージ数字の表示位置）に伝えるため、
/// AttackResultに対象を加えている。
class EnemyAttackResult extends AttackResult {
  /// 攻撃された味方（全滅済みで対象が居ない場合のみnull）。
  final Combatant? target;
  /// BattleSystem.party内でのindex。ダメージ数字の表示位置に使う。
  final int targetIndex;
  const EnemyAttackResult(
      super.damage, super.logs, this.target, this.targetIndex);
}

/// 戦闘エンジン。
/// 「味方の行動」→「敵の反撃」を分離して呼べる。
///
/// 1ターンの流れは
///   「味方が1人ずつ順にコマンド選択＆行動」→「生存する敵が全員1体ずつ攻撃」。
/// - 行動する味方は `actingIndex` / `actor` が指す（進行はbattle_overlay.dartの責務）。
/// - 敵は生存している味方からランダムに1人を狙う（`pickTargetAlly`）。
/// - 味方が1人倒れても戦闘は続き、`allPartyDefeated` で初めて敗北になる。
/// `player`（＝party.first）は「主人公／代表1人」を指すgetterとして残してあるが、
/// **行動の実行者としては使わないこと**（必ず`actor`を使う）。
///
/// 敵側は `List<Combatant> enemies`。
/// `enemy`/`enemyDef` は「生存中の先頭1体」を指す代表用getter。
/// 実際の攻撃対象決定は `resolveTargets()` 経由で行う。
class BattleSystem {
  /// 味方パーティ（先頭が主人公）。生存者が1人ずつ順番に行動する。
  final List<Combatant> party;
  /// 敵グループ。生存している全員が敵ターンに1体ずつ攻撃する。
  final List<Combatant> enemies;
  final List<EnemyDef>  enemyDefs;
  final List<CharacterDef> partyDefs;
  final Random       _rng;

  BattleOutcome outcome = BattleOutcome.ongoing;

  /// 今コマンドを入力している（＝これから行動する）メンバーのindex。
  /// battle_overlay.dartが1人ずつ順番にコマンドを
  /// 選ばせるために進めていく。倒れているメンバーは飛ばすこと
  /// （nextAliveMemberIndex()を使う）。
  int actingIndex = 0;

  /// 現在行動中のメンバー。まほう・どうぐ・たたかうの「実行者」は
  /// 必ずこれを使う（MP消費・攻撃力の参照元）。
  Combatant get actor =>
      party[actingIndex.clamp(0, party.length - 1)];

  /// 先頭メンバー（主人公）。パーティ共有の値を参照する用途と、
  /// 「代表1人」を表示する用途のフォールバックに使う。
  /// ※行動の実行者としては使わないこと（actorを使う）。
  Combatant get player => party.first;

  /// 生存している味方。
  List<Combatant> get aliveParty => party.where((p) => p.isAlive).toList();

  /// 味方が全滅したか。敗北判定は必ずこれを見る
  /// （1人倒れただけではゲームオーバーにしない仕様のため）。
  bool get allPartyDefeated => party.every((p) => !p.isAlive);

  /// index より後ろで最初に見つかる「生存しているメンバー」のindex。
  /// 見つからなければ null（＝全員行動し終えた／全滅した）。
  int? nextAliveMemberIndex(int fromExclusive) {
    for (var i = fromExclusive + 1; i < party.length; i++) {
      if (party[i].isAlive) return i;
    }
    return null;
  }

  /// 最初に行動できるメンバーのindex（ターン開始時に使う）。
  int? firstAliveMemberIndex() {
    for (var i = 0; i < party.length; i++) {
      if (party[i].isAlive) return i;
    }
    return null;
  }

  /// 敵が狙う味方を1人選ぶ（生存者からランダム）。
  /// 全滅していればnull。
  Combatant? pickTargetAlly() {
    final alive = aliveParty;
    if (alive.isEmpty) return null;
    return alive[_rng.nextInt(alive.length)];
  }

  /// 生存している先頭の敵。
  /// HPバー表示など「代表して1体を表示する」用途のフォールバックとして使う。
  /// 実際の攻撃対象決定は resolveTargets() 経由で行うこと（このgetterを
  /// 攻撃対象として直接使わない）。
  Combatant get enemy =>
      enemies.firstWhere((e) => e.isAlive, orElse: () => enemies.first);
  EnemyDef get enemyDef => enemyDefs[enemies.indexOf(enemy)];

  /// 敵が全滅したか。現状は敵が1体しかいないので enemy.isAlive と同義だが、
  /// 複数体対応時にここだけ見れば正しく判定できるようにしている。
  /// 勝敗判定は必ずこのgetter経由で行うこと（enemy.isAliveを直接見ない）。
  bool get allEnemiesDefeated => enemies.every((e) => !e.isAlive);

  /// 敵グループ全体の報酬合計。現状は敵が1体なのでenemyDef.expReward等と
  /// 同値になるが、複数体対応時は自動的に合算されるようにしている。
  int get totalExpReward  => enemyDefs.fold(0, (s, d) => s + d.expReward);
  int get totalGoldReward => enemyDefs.fold(0, (s, d) => s + d.goldReward);

  /// 生存中の敵をdefId（同じ種類）ごとに1体だけ代表として並べた一覧。
  /// 対象選択UI（battle_overlay.dart）で
  /// 「ゴブリン×3」のように種類単位で選ばせるために使う。
  List<Combatant> get aliveEnemyGroups {
    final seen = <String>{};
    final result = <Combatant>[];
    for (final e in enemies) {
      if (!e.isAlive) continue;
      if (seen.add(e.defId)) result.add(e);
    }
    return result;
  }

  /// 指定defIdの敵が生存中の中で何体いるか。対象選択UIの「×N」表示に使う。
  int countInGroup(String defId) =>
      enemies.where((e) => e.isAlive && e.defId == defId).length;

  /// scope・選択された対象(chosen)から、実際にダメージ/効果を適用すべき
  /// Combatantのリストを決定する。
  ///   single: chosen（未指定なら生存中の先頭）のみ
  ///   group : chosenと同じdefIdの生存個体すべて
  ///   all   : 生存している敵すべて
  List<Combatant> resolveTargets(TargetScope scope, Combatant? chosen) {
    final alive = enemies.where((e) => e.isAlive).toList();
    if (alive.isEmpty) return const [];
    switch (scope) {
      case TargetScope.all:
        return alive;
      case TargetScope.group:
        final pivot = chosen ?? alive.first;
        return alive.where((e) => e.defId == pivot.defId).toList();
      case TargetScope.single:
        return [chosen ?? alive.first];
    }
  }

  BattleSystem({
    required this.partyDefs,
    required this.enemyDefs,
    Random? rng,
  })  : party = partyDefs
            .map((d) => Combatant(name: d.name, stats: d.stats, defId: d.id))
            .toList(),
        enemies = enemyDefs
            .map((d) => Combatant(name: d.name, stats: d.stats, defId: d.id))
            .toList(),
        _rng   = rng ?? Random();

  /// ダメージ計算。攻撃側・防御側の状態異常（攻撃/防御バフ・デバフ）を反映する。
  /// powerMul: 攻撃力への倍率（通常攻撃は1.0、攻撃魔法はspell.power）。
  /// defCut  : 防御力をどれだけ差し引くかの係数（通常攻撃0.5、攻撃魔法0.2）。
  /// 通常攻撃・攻撃魔法の両方がこの1つの計算式を使う。
  int _dmgWithParams(Combatant attacker, Combatant defender,
      {required double powerMul, required double defCut}) {
    final atk = attacker.stats.attack * attacker.attackMultiplier;
    final def = defender.stats.defense * defender.defenseMultiplier;
    final base     = (atk * powerMul - def * defCut).clamp(1, 9999);
    final variance = 0.85 + _rng.nextDouble() * 0.30;
    return ((base * variance).round()).clamp(1, 9999);
  }

  /// 通常攻撃・敵反撃用の簡易版（powerMul=1.0, defCut=0.5固定）。
  int _dmg(Combatant attacker, Combatant defender) =>
      _dmgWithParams(attacker, defender, powerMul: 1.0, defCut: 0.5);

  /// 状態異常を付与する。付与できたらログを返す。
  List<String> _applyStatus(Combatant target, String statusId) {
    final def = AssetRegistry.instance.statusEffects[statusId];
    if (def == null) {
      showDebugError('BattleSystem', 'status_effects.json に $statusId が無い');
      return [];
    }
    target.addStatus(def, _rng);
    return [BattleStrings.statusInflicted(target.name, def.name)];
  }

  /// ターン終了時の状態異常処理（毒ダメージ・残りターン数の減算）。
  /// battle_overlay.dart が「敵の反撃が終わった後」に呼ぶ。
  /// 毒で倒れた場合は outcome も更新する。
  List<String> tickStatuses(Combatant c) {
    final logs = <String>[];
    for (final s in List<ActiveStatus>.from(c.statuses)) {
      if (s.def.kind == StatusKind.poison) {
        final dmg = s.def.potency;
        c.hp = (c.hp - dmg).clamp(0, c.stats.maxHp);
        logs.add(BattleStrings.poisonDamage(c.name, dmg));
      }
      s.remainingTurns--;
      if (s.remainingTurns <= 0) {
        c.statuses.remove(s);
        logs.add(BattleStrings.statusExpired(c.name, s.def.name));
      }
    }
    // 毒によるHP0も戦闘結果に反映する
    if (!c.isAlive) {
      if (party.contains(c)) {
        // 味方が倒れた。全滅して初めて敗北。
        if (allPartyDefeated) {
          outcome = BattleOutcome.lose;
          logs.add(BattleStrings.playerDown(c.name));
        } else {
          logs.add(BattleStrings.memberDown(c.name));
        }
      } else if (allEnemiesDefeated) {
        outcome = BattleOutcome.win;
        logs.add(BattleStrings.defeated(c.name));
        logs.add(BattleStrings.reward(totalExpReward, totalGoldReward));
      }
    }
    return logs;
  }

  /// 麻痺による行動不能判定。行動できない場合 true。
  bool checkParalyzed(Combatant c) {
    final p = c.paralysisStatus;
    if (p == null) return false;
    return _rng.nextInt(100) < p.def.potency;
  }

  /// ① 主人公の攻撃（敵への）。武器のattackScopeに応じて単体/グループ/全体を狙う。
  ///    scope・chosenTargetの決定はUI側（battle_overlay.dart）の責務。
  ///    outcome は win / ongoing を返す（lose にはならない）。
  MultiAttackResult playerAttack({required TargetScope scope, Combatant? chosenTarget}) {
    final targets = resolveTargets(scope, chosenTarget);
    final hits = <TargetDamage>[];
    for (final t in targets) {
      final d = _dmg(actor, t);
      t.hp = (t.hp - d).clamp(0, t.stats.maxHp);
      hits.add(TargetDamage(t, enemies.indexOf(t), d));
    }
    final logs = [
      BattleStrings.attackLog(actor.name, hits.isEmpty ? 0 : hits.first.damage),
    ];
    for (final h in hits) {
      if (!h.target.isAlive) logs.add(BattleStrings.defeated(h.target.name));
    }
    if (allEnemiesDefeated) {
      outcome = BattleOutcome.win;
      logs.add(BattleStrings.reward(totalExpReward, totalGoldReward));
    }
    return MultiAttackResult(hits, logs);
  }

  /// ② 敵の反撃。指定した1体だけが攻撃する。
  ///    敵ターンでは生存全員が順番に攻撃するので、どの敵が攻撃するかは
  ///    UI側（battle_overlay.dart _enemyTurn）が1体ずつ渡す。
  ///    ① の後に、allEnemiesDefeated を確認してから呼ぶこと。
  /// 対象は生存している味方からランダムに1人選ぶ。
  /// 誰が狙われたかは戻り値のtargetで返す（ダメージ数字の表示位置に使う）。
  EnemyAttackResult enemyAttackFrom(Combatant attacker) {
    final target = pickTargetAlly();
    if (target == null) {
      // 既に全滅している（通常ここには来ない。呼び出し側が打ち切るため）。
      outcome = BattleOutcome.lose;
      return const EnemyAttackResult(0, [], null, -1);
    }
    final dh = _dmg(attacker, target);
    target.hp = (target.hp - dh).clamp(0, target.stats.maxHp);
    final logs = [BattleStrings.attackLog(attacker.name, dh)];
    if (!target.isAlive) {
      // 1人倒れただけでは負けにしない。全滅して初めてゲームオーバー。
      if (allPartyDefeated) {
        outcome = BattleOutcome.lose;
        logs.add(BattleStrings.playerDown(target.name));
      } else {
        logs.add(BattleStrings.memberDown(target.name));
      }
    }
    return EnemyAttackResult(dh, logs, target, party.indexOf(target));
  }

  /// にげる（成功 or 失敗）。失敗時の敵の反撃は呼び出し側（battle_overlay.dart
  /// _enemyTurn）が他の行動と同じ「生存中の敵全員が順番に攻撃する」処理に乗せる。
  AttackResult playerFlee() {
    final chance = (0.5 + (actor.stats.speed - enemy.stats.speed) * 0.05)
        .clamp(0.1, 0.95);
    if (_rng.nextDouble() < chance) {
      outcome = BattleOutcome.fled;
      return AttackResult(0, [BattleStrings.fleeSuccess(actor.name)]);
    }
    return AttackResult(0, [BattleStrings.fleeFailed]);
  }

  // ── 効果（EffectSpec）の実行 ──
  // まほうとどうぐの違いは「MPを消費するか」だけで、
  // 効果の中身は全てJSONの effects 配列が決める。
  //
  // 【新しい効果の種類を足す時】
  //   1. models.dart の EffectType に値を足す（_parseEffectType にも）
  //   2. applyEffects の switch に処理を足す
  //   3. テストを足す（test/effect_system_test.dart）
  // この3点セットが「エンジン側の作業」であり、これ以外の
  // 「効果の組み合わせ」はJSONだけで作れる。

  /// まほうを唱える。
  /// 呼び出し前に actor.mp >= spell.mpCost を確認すること
  /// （UI側でボタンの活性・非活性を出し分けるため、ここではclampするだけで
  /// 呼び出し自体は止めない）。
  MultiAttackResult castSpell(SpellDef spell,
      {Combatant? chosenTarget, Combatant? ally}) {
    actor.mp = (actor.mp - spell.mpCost).clamp(0, actor.stats.maxMp);
    return _perform(spell, spell.targetScope,
        chosenTarget: chosenTarget,
        ally: ally,
        openingLog: BattleStrings.castSpell(actor.name, spell.name));
  }

  /// どうぐを使う。所持数の管理は呼び出し側（PlayerState）の責務。
  /// どうぐには targetScope の概念が無いので常に単体。
  MultiAttackResult useItem(ItemDef item,
      {Combatant? chosenTarget, Combatant? ally}) {
    return _perform(item, TargetScope.single,
        chosenTarget: chosenTarget,
        ally: ally,
        openingLog: BattleStrings.useItem(actor.name, item.name));
  }

  /// まほう・どうぐ共通の実行本体。対象を決めて効果を順に適用する。
  MultiAttackResult _perform(EffectCarrier carrier, TargetScope scope,
      {Combatant? chosenTarget,
      Combatant? ally,
      required String openingLog}) {
    final logs = [openingLog];
    final targets = switch (carrier.target) {
      // 敵対象のみ targetScope（単体/グループ/全体）が効く。
      EffectTarget.enemy => resolveTargets(scope, chosenTarget),
      // 味方対象。省略時は行動者自身。
      EffectTarget.ally  => [ally ?? actor],
      // 自分専用。対象選択を挟まない。
      EffectTarget.self  => [actor],
    };
    final hits = applyEffects(carrier.effects, targets, logs);

    for (final h in hits) {
      if (!h.target.isAlive) logs.add(BattleStrings.defeated(h.target.name));
    }
    if (allEnemiesDefeated) {
      outcome = BattleOutcome.win;
      logs.add(BattleStrings.reward(totalExpReward, totalGoldReward));
    }
    return MultiAttackResult(hits, logs);
  }

  /// 効果を順番に適用する。ログは [logs] に追記し、
  /// 敵に当たったダメージは戻り値（UIの数値演出用）で返す。
  ///
  /// 効果は**書かれた順に適用される**。drainHp が damage より前にあると
  /// 吸収量が0になるのはそのため（データ側の書き順が意味を持つ）。
  List<TargetDamage> applyEffects(
      List<EffectSpec> effects, List<Combatant> targets, List<String> logs) {
    final hits = <TargetDamage>[];
    var damageDealt = 0; // drainHp が参照する、この行動で与えた総ダメージ

    for (final e in effects) {
      switch (e.type) {
        case EffectType.damage:
          for (final t in targets) {
            // 攻撃バフ・相手の防御バフを反映する（通常攻撃と同じ扱い）。
            final d = _dmgWithParams(actor, t, powerMul: e.power, defCut: 0.2);
            t.hp = (t.hp - d).clamp(0, t.stats.maxHp);
            damageDealt += d;
            hits.add(TargetDamage(t, enemies.indexOf(t), d));
          }

        case EffectType.fixedDamage:
          for (final t in targets) {
            final d = rollEffectAmount(e.amount, _rng, e.variance);
            t.hp = (t.hp - d).clamp(0, t.stats.maxHp);
            damageDealt += d;
            hits.add(TargetDamage(t, enemies.indexOf(t), d));
          }

        case EffectType.heal:
          for (final t in targets) {
            final amount = rollEffectAmount(e.amount, _rng, e.variance);
            final before = t.hp;
            t.hp = (t.hp + amount).clamp(0, t.stats.maxHp);
            logs.add(BattleStrings.healLog(t.name, t.hp - before));
          }

        case EffectType.healMp:
          for (final t in targets) {
            final amount = rollEffectAmount(e.amount, _rng, e.variance);
            t.mp = (t.mp + amount).clamp(0, t.stats.maxMp);
            logs.add(BattleStrings.healMpLog(amount));
          }

        case EffectType.applyStatus:
          final id = e.statusId;
          if (id == null) {
            showDebugError('applyEffects', 'applyStatus に statusId が無い');
            break;
          }
          for (final t in targets) {
            // 倒した相手に状態異常を付けても意味が無いので生存者のみ。
            if (t.isAlive) logs.addAll(_applyStatus(t, id));
            // 敵対象なら、ダメージ0でもUIが「当たった」と分かるよう記録する。
            if (enemies.contains(t)) {
              hits.add(TargetDamage(t, enemies.indexOf(t), 0));
            }
          }

        case EffectType.cureStatus:
          for (final t in targets) {
            final removed = t.cureStatus(e.statusId);
            if (removed.isEmpty) {
              logs.add(BattleStrings.nothingHappened);
            } else {
              for (final name in removed) {
                logs.add(BattleStrings.statusCured(t.name, name));
              }
            }
          }

        case EffectType.drainHp:
          if (damageDealt <= 0) break;
          final drained = (damageDealt * e.ratio).round();
          if (drained <= 0) break;
          final before = actor.hp;
          actor.hp = (actor.hp + drained).clamp(0, actor.stats.maxHp);
          logs.add(BattleStrings.healLog(actor.name, actor.hp - before));
      }
    }
    return hits;
  }
}
