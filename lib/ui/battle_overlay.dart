import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../config/app_colors.dart';
import '../config/asset_paths.dart';
import '../config/ui_text.dart';
import '../config/tuning.dart';
import '../game/audio/audio_manager.dart';
import '../game/battle/battle_scene.dart';
import '../game/battle/battle_system.dart';
import '../game/data/asset_registry.dart';
import '../game/data/game_state.dart';
import '../game/data/models.dart';
import '../game/rpg_game.dart';
import 'battle_stage.dart';
import 'common_widgets.dart';
import 'typewriter_log.dart';

/// コマンド欄が今どの画面を表示しているか。
/// allyTarget: 回復まほう・どうぐを「誰に使うか」選ぶ画面。
/// 決着後、コマンド欄の代わりに出す一言。どの決着でも空にしない
/// （空だと何をすればよいか分からない枠だけが残る）。
String battleResultPrompt(BattleOutcome outcome) => switch (outcome) {
      BattleOutcome.lose => BattleStrings.resultLose,
      BattleOutcome.win  => BattleStrings.tapToClose,
      _                  => BattleStrings.resultFled,
    };

enum _CmdView { main, magic, item, target, allyTarget }

/// 戦闘レイヤーの統括。
///
/// 【責務分担】（分割済み。ここに再統合しないこと）
///   - 背景3層の傾きStack構成   → battle_stage.dart (BattleStage)
///   - 空・地面の描画           → game/battle/battle_background.dart
///   - キャラクター描画         → game/battle/battle_scene.dart (透明背景のFlame)
///   - タイプライターメッセージ → typewriter_log.dart (TypewriterLog)
///   - ダメージ計算・勝敗       → game/battle/battle_system.dart
///   - レイアウト調整値         → config/tuning.dart (BattleLayout)
/// このファイルが持つのは「戦闘の進行制御（コマンド→アニメ→結果表示）」と
/// 下部UI（HPバー・メッセージ枠・コマンドグリッド）の構築のみ。
class BattleOverlay extends StatefulWidget {
  final RpgGame game;
  const BattleOverlay({super.key, required this.game});

  @override
  State<BattleOverlay> createState() => _BattleOverlayState();
}

class _BattleOverlayState extends State<BattleOverlay>
    with TickerProviderStateMixin {
  late final BattleSceneComponent _scene;
  late final _BattleSceneGame _flameGame;
  late final TypewriterLog _log;

  // 攻撃アクション用
  late final AnimationController _heroCtrl;
  late final AnimationController _monCtrl;

  bool _locked = false;
  _CmdView _cmdView = _CmdView.main;

  /// 対象選択待ちの実行本体。_withTarget()経由で設定され、
  /// ターゲット選択ボタンがタップされた瞬間に呼ばれる。
  void Function(Combatant chosen)? _pendingAction;

  /// 味方対象（回復まほう・どうぐ）の選択待ちの実行本体。
  /// _withAllyTarget()経由で設定される。
  void Function(Combatant? ally)? _pendingAllyAction;

  BattleSystem get _b => widget.game.battle!;
  bool get _isDone => _b.outcome != BattleOutcome.ongoing;

  @override
  void initState() {
    super.initState();

    _log = TypewriterLog(
      speedMsGetter: () =>
          kMsgSpeedMs[widget.game.settings.msgSpeed.clamp(1, 5)],
      onChanged: () {
        if (mounted) setState(() {});
      },
    );

    // 主人公の前進後退
    _heroCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )..addListener(() {
        final t = _heroCtrl.value;
        final dist = -(MediaQuery.of(context).size.width / 7);
        // 前半: 前進, 後半: 後退
        _scene.heroOffsetX = t < 0.5
            ? dist * (t / 0.5)
            : dist * (1 - (t - 0.5) / 0.5);
      });

    // 敵の前進後退（逆方向）
    _monCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )..addListener(() {
        final t   = _monCtrl.value;
        final dist = MediaQuery.of(context).size.width / 7;
        _scene.monsterOffsetX = t < 0.5
            ? dist * (t / 0.5)
            : dist * (1 - (t - 0.5) / 0.5);
      });

    // GameWidget/FlameGameはここで1回だけ生成する。
    // build()内で生成するとsetStateのたびに再生成されキャラが点滅する。
    _scene = BattleSceneComponent(size: Vector2.zero())
      ..setEnemies(_b.enemies.map((e) => e.defId).toList())
      ..setHeroes(_b.party.map((p) => p.defId).toList());
    _flameGame = _BattleSceneGame(_scene);

    // 先頭の生存メンバーからコマンド入力を始める。
    _b.actingIndex = _b.firstAliveMemberIndex() ?? 0;
    _log.add(BattleStrings.enemyAppeared(_encounterSummary()));
  }

  /// 出現時のメッセージ用に「ゴブリン×3」のように種類ごとにまとめた文字列を作る。
  /// 1体の時は単純に名前だけ。
  String _encounterSummary() {
    final groups = _b.aliveEnemyGroups;
    return groups.map((g) {
      final n = _b.countInGroup(g.defId);
      return n > 1 ? '${g.name}×$n' : g.name;
    }).join('、');
  }

  @override
  void dispose() {
    _heroCtrl.dispose();
    _monCtrl.dispose();
    _log.dispose();
    super.dispose();
  }

  void _lock(bool v) => setState(() => _locked = v);

  // ── 対象選択 ──
  /// scopeが単体/グループの時、生存中の敵種が2種類以上いれば選択UIを出す。
  /// 1種類しかいなければ即座にactionを実行する（敵が1体だけのエンカウントで
  /// 余計な選択UIを挟まないため）。
  /// scope=allなら選択不要でそのままactionを実行する。
  void _withTarget(TargetScope scope, void Function(Combatant? chosen) action) {
    if (scope == TargetScope.all) {
      action(null);
      return;
    }
    final groups = _b.aliveEnemyGroups;
    if (groups.length <= 1) {
      action(groups.isEmpty ? null : groups.first);
      return;
    }
    setState(() {
      _cmdView = _CmdView.target;
      _pendingAction = action;
    });
  }

  void _confirmTarget(Combatant chosen) {
    final action = _pendingAction;
    setState(() {
      _cmdView = _CmdView.main;
      _pendingAction = null;
    });
    action?.call(chosen);
  }

  // ── 味方（回復・補助の対象）の選択 ──
  /// 味方を対象にする行動（回復まほう・補助まほう・どうぐ）に選べる味方。
  /// 生存者のみ。倒れた仲間への使用（蘇生）は現状未対応のため候補に出さない。
  List<Combatant> get _aliveAllyTargets => _b.aliveParty;

  /// 生存している味方が2人以上いる時だけ選択UIを出す。
  /// 1人なら選択を挟まず即実行する。
  void _withAllyTarget(void Function(Combatant? ally) action) {
    final allies = _aliveAllyTargets;
    if (allies.length <= 1) {
      action(allies.isEmpty ? null : allies.first);
      return;
    }
    setState(() {
      _cmdView = _CmdView.allyTarget;
      _pendingAllyAction = action;
    });
  }

  void _confirmAllyTarget(Combatant chosen) {
    final action = _pendingAllyAction;
    setState(() {
      _cmdView = _CmdView.main;
      _pendingAllyAction = null;
    });
    action?.call(chosen);
  }

  /// 今行動しているメンバーが装備している武器の攻撃範囲（未装備ならsingle扱い）。
  /// BattleSystem.party と RpgGame.party は同じ並び順なのでindexで対応付く。
  TargetScope get _weaponScope {
    final members = widget.game.party;
    final i = _b.actingIndex;
    if (i < 0 || i >= members.length) return TargetScope.single;
    return members[i].equippedWeapon?.attackScope ?? TargetScope.single;
  }

  // ── たたかう ──
  void _onAttack() {
    if (_locked || _isDone) return;
    _withTarget(_weaponScope, (target) => _doAttack(target));
  }

  void _doAttack(Combatant? target) {
    _lock(true);
    if (_skipTurnIfParalyzed()) return;

    // ① 行動中のメンバーが前進
    _scene.actingHeroIndex = _b.actingIndex;
    _heroCtrl.forward(from: 0).then((_) {
      // ② ダメージ計算
      final res = _b.playerAttack(scope: _weaponScope, chosenTarget: target);
      AudioManager.instance.playSe(SeAssets.attack);
      // res.logs[0]は「こうげき！Nダメージ！」の説明文。画面に浮くダメージ数字と
      // 重複するため表示しない。撃破・報酬などの結果メッセージのみ表示する。
      for (final l in res.logs.skip(1)) { _log.add(l); }
      for (final h in res.hits) { _spawnDmg(h.damage, onEnemy: true, enemyIndex: h.index); }
      _heroCtrl.value = 0; // リセット
      // HPバーは_b.enemy.hpを直接参照しているため、ログ追加が無いケース
      // （通常攻撃で撃破に至らない場合）でも即座に反映されるようsetStateする。
      // これが無いとターン終了時（_lock(false)）まで表示が更新されず遅く感じる。
      setState(() {});

      if (_finishIfWon()) return;
      _advanceActor();
    });
  }

  // ── ターン進行の共通処理（たたかう/まほう/どうぐで共有） ──

  /// 麻痺で行動できない場合、メッセージを出して次のメンバー（or 敵ターン）へ進める。
  /// 戻り値 true なら、呼び出し側は自分の行動処理を中断すること。
  bool _skipTurnIfParalyzed() {
    if (!_b.checkParalyzed(_b.actor)) return false;
    _log.add(BattleStrings.paralyzed(_b.actor.name));
    _advanceActor();
    return true;
  }

  /// 味方1人の行動が終わった後に呼ぶ。
  /// 次に行動できるメンバーが居ればそのコマンド入力へ、
  /// 全員行動し終えていれば敵ターンへ移る。
  /// 「1人ずつ順番にコマンド選択→即実行」方式にしている
  /// （全員分のコマンドを溜めてから一斉に実行する方式ではない）。
  void _advanceActor() {
    final next = _b.nextAliveMemberIndex(_b.actingIndex);
    if (next == null) {
      _enemyTurn();
      return;
    }
    setState(() {
      _b.actingIndex = next;
      _scene.actingHeroIndex = next;
      _cmdView = _CmdView.main;
      _locked = false; // 次のメンバーのコマンド入力を受け付ける
    });
  }

  /// 勝利していたら消滅アニメ＋勝利処理を行う。
  /// 戻り値 true なら、呼び出し側は以降の処理を中断すること。
  bool _finishIfWon() {
    if (_b.outcome != BattleOutcome.win) return false;
    _animMonsterDeath(() {
      _handleWin();
      setState(() => _locked = false);
    });
    return true;
  }

  /// 敵のターン。生存している敵**全員**が1体ずつ順番に攻撃する。
  /// 演出込みで1体ずつ順番に処理する。
  /// 各敵は生存している味方からランダムに1人を狙う
  /// （BattleSystem.pickTargetAlly）。味方が全滅した時点で残りの敵の攻撃は
  /// 打ち切る（_stepEnemyAttackの先頭でallPartyDefeatedを確認している）。
  /// 敵ターンの処理を変える時はここ1箇所だけを直せばよい。
  void _enemyTurn() {
    final attackers = _b.enemies.where((e) => e.isAlive).toList();
    _stepEnemyAttack(attackers, 0);
  }

  /// _enemyTurnの1体分。attackers[i]が攻撃し終わったら次のインデックスへ再帰する。
  void _stepEnemyAttack(List<Combatant> attackers, int i) {
    if (i >= attackers.length || _b.allPartyDefeated) {
      _endOfTurnStatuses();
      setState(() {});
      // 毒などで敵が倒れた場合もここで勝利処理に入る
      if (_finishIfWon()) return;
      // 次のラウンドへ。先頭の生存メンバーからコマンド入力を再開する。
      final first = _b.firstAliveMemberIndex();
      if (first == null) return; // 全滅（outcome=loseが立っている）
      setState(() {
        _b.actingIndex = first;
        _scene.actingHeroIndex = first;
        _cmdView = _CmdView.main;
        _locked = false;
      });
      return;
    }
    Future.delayed(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      final attacker = attackers[i];
      _scene.attackingEnemyIndex = _b.enemies.indexOf(attacker);
      _monCtrl.forward(from: 0).then((_) {
        final res = _b.enemyAttackFrom(attacker);
        for (final l in res.logs.skip(1)) { _log.add(l); }
        // 誰が殴られたかに応じてダメージ数字の位置を変える。
        _spawnDmg(res.damage, onEnemy: false, allyIndex: res.targetIndex);
        _monCtrl.value = 0;
        setState(() {});
        _stepEnemyAttack(attackers, i + 1);
      });
    });
  }

  /// ターン終了時の状態異常処理（毒ダメージ・効果時間の経過）を
  /// 味方・敵の双方に適用する。
  void _endOfTurnStatuses() {
    for (final p in _b.party) {
      for (final l in _b.tickStatuses(p)) {
        _log.add(l);
      }
    }
    for (final e in _b.enemies) {
      for (final l in _b.tickStatuses(e)) {
        _log.add(l);
      }
    }
  }

  // ── にげる ──
  void _onFlee() {
    if (_locked || _isDone) return;
    _lock(true);

    final res = _b.playerFlee();
    for (final l in res.logs) { _log.add(l); }

    if (_b.outcome == BattleOutcome.fled) {
      setState(() => _locked = false);
      return;
    }
    // 逃走失敗 → 敵ターン。にげるはパーティ全体の行動なので、
    // 他メンバーのコマンド入力は挟まずそのまま敵ターンへ移る。
    setState(() {});
    _enemyTurn();
  }

  // ── まほう ──
  void _onMagic() {
    if (_locked || _isDone) return;
    setState(() => _cmdView = _CmdView.magic);
  }

  void _castSpell(SpellDef spell) {
    if (_locked || _isDone) return;
    if (_b.actor.mp < spell.mpCost) {
      _log.add(BattleStrings.notEnoughMp);
      return;
    }
    // 対象が敵か味方かで選択UIの種類を分ける。
    // spell.target（データ側の明示的な項目）1つで決まる。
    if (spell.target == EffectTarget.self) {
      // 自分専用のまほうは対象選択を挟まない。
      setState(() => _cmdView = _CmdView.main);
      _doCastSpell(spell, null);
      return;
    }
    if (spell.targetsAlly) {
      // 味方を対象にするまほう（回復・補助）は「誰に使うか」を選ぶ。
      // 生存者が2人以上いる時だけUIが出る（1人なら選択を挟まない）。
      _withAllyTarget((ally) {
        setState(() => _cmdView = _CmdView.main);
        _doCastSpell(spell, null, ally: ally);
      });
      return;
    }
    _withTarget(spell.targetScope, (target) {
      setState(() => _cmdView = _CmdView.main);
      _doCastSpell(spell, target);
    });
  }

  void _doCastSpell(SpellDef spell, Combatant? target, {Combatant? ally}) {
    _lock(true);
    if (_skipTurnIfParalyzed()) return;

    _scene.actingHeroIndex = _b.actingIndex;
    _heroCtrl.forward(from: 0).then((_) {
      final res = _b.castSpell(spell, chosenTarget: target, ally: ally);
      // 演出は「効果に何が含まれるか」で決める（hasDamage/hasHealing）。
      // 攻撃と回復の両方を持つまほう（ドレイン等）は両方鳴る。
      _playEffectFeedback(spell, res);
      for (final l in res.logs) { _log.add(l); }
      _heroCtrl.value = 0;
      setState(() {});

      if (_finishIfWon()) return;
      _advanceActor();
    });
  }

  /// 効果に応じたSE・ダメージ数値の演出。まほう・どうぐで共通。
  void _playEffectFeedback(EffectCarrier carrier, MultiAttackResult res) {
    if (carrier.hasDamage) {
      AudioManager.instance.playSe(SeAssets.attack);
      for (final h in res.hits) {
        if (h.damage > 0) {
          _spawnDmg(h.damage, onEnemy: true, enemyIndex: h.index);
        }
      }
    }
    if (carrier.hasHealing) {
      AudioManager.instance.playSe(SeAssets.heal);
    }
  }

  // ── どうぐ ──
  void _onItem() {
    if (_locked || _isDone) return;
    setState(() => _cmdView = _CmdView.item);
  }

  void _useItem(ItemDef item) {
    if (_locked || _isDone) return;
    // どうぐはパーティ共有（先頭メンバーの所持品）から消費する。
    if (widget.game.playerState.itemCount(item.id) <= 0) return;
    // どうぐも target を持つので、まほうと同じ分岐にしている
    // （敵に投げるどうぐをJSONだけで作れるようにするため）。
    if (item.target == EffectTarget.self) {
      _doUseItem(item, null);
      return;
    }
    if (item.targetsAlly) {
      // 「誰に使うか」を選ぶ（生存者が2人以上いる時だけUIが出る）。
      _withAllyTarget((ally) => _doUseItem(item, ally));
      return;
    }
    _withTarget(TargetScope.single, (target) => _doUseItem(item, null, enemy: target));
  }

  void _doUseItem(ItemDef item, Combatant? ally, {Combatant? enemy}) {
    setState(() => _cmdView = _CmdView.main);
    _lock(true);
    widget.game.playerState.consumeItem(item.id);

    _scene.actingHeroIndex = _b.actingIndex;
    _heroCtrl.forward(from: 0).then((_) {
      final res = _b.useItem(item, ally: ally, chosenTarget: enemy);
      _playEffectFeedback(item, res);
      for (final l in res.logs) { _log.add(l); }
      _heroCtrl.value = 0;
      setState(() {});

      // どうぐ使用もターンを消費する（次のメンバー or 敵ターンへ）。
      if (_finishIfWon()) return;
      _advanceActor();
    });
  }

  // ── 消滅エフェクト ──
  /// 勝利確定時の処理。
  /// EXP付与・レベルアップ判定は、レベルアップのメッセージを戦闘画面の中で
  /// 見せるため、画面を閉じた後(rpg_game.dartのendBattle())ではなくここで行う。
  /// endBattle()側で同じ処理を二重に行わないこと（rpg_game.dart参照）。
  /// EXPは**生存メンバーで頭割り**して全員に配る（戦闘不能メンバーは
  /// 対象外＝分母にも入らない）。ゴールドはパーティ共有なので
  /// 先頭メンバーにまとめて加算する。
  ///
  /// 【生死の判定に`_b.party`を使う理由】PlayerStateのhp/mpは戦闘中は
  /// 更新されず、`rpg_game.dart`の`endBattle()`が終了時にまとめて書き戻す。
  /// つまりこの時点のPlayerState.hpは戦闘前の値なので、
  /// `PlayerState.isAlive`で判定すると「この戦闘で倒れたメンバー」を
  /// 生存扱いしてしまう。生きた状態は必ず`_b.party[i]`(Combatant)を見ること。
  /// indexはendBattle()の書き戻しと同じくPlayerStateと1:1で対応している。
  void _handleWin() {
    // 勝利ジングル。以降フィールド/町BGMへ戻るのは
    // endBattle()（rpg_game.dart、この画面を閉じるタイミング）で行う。
    AudioManager.instance.stopBgm();
    AudioManager.instance.playSe(BgmAssets.victory);

    final party = widget.game.party;
    final n = math.min(party.length, _b.party.length);
    final earnerIndexes = [
      for (int i = 0; i < n; i++)
        if (_b.party[i].isAlive) i,
    ];
    // 全滅していたらそもそも勝利していないのでearnerIndexesは空にならないが、
    // 0除算だけは避けておく。
    final share = earnerIndexes.isEmpty
        ? 0
        : (_b.totalExpReward / earnerIndexes.length).floor();
    var anyLevelUp = false;
    for (final i in earnerIndexes) {
      final p = party[i];
      final levelsGained = p.addExpAndCheckLevelUp(share);
      if (levelsGained == 0) continue;
      anyLevelUp = true;
      _log.add(BattleStrings.levelUp(p.name, p.level));
      // レベルアップでのHP/MP全回復（addExpAndCheckLevelUp内）を、戦闘側の
      // Combatantにも反映する。これをしないと直後のendBattle()が戦闘中の
      // HP/MPをPlayerStateへ書き戻し、全回復が無かったことになる。
      _b.party[i].hp = p.hp;
      _b.party[i].mp = p.mp;
    }
    if (anyLevelUp) AudioManager.instance.playSe(SeAssets.levelUp);
    widget.game.playerState.gold += _b.totalGoldReward;
  }

  void _animMonsterDeath(VoidCallback onDone) {
    const total = Duration(milliseconds: 900);
    final ctrl  = AnimationController(vsync: this, duration: total);
    ctrl.addListener(() {
      final t = ctrl.value;
      _scene.setAllMonsterAlpha((1.0 - t).clamp(0.0, 1.0));
      _scene.setAllMonsterFlash((t * 55).round());
    });
    ctrl.forward().then((_) {
      _scene.setAllMonsterAlpha(0);
      ctrl.dispose();
      onDone();
    });
  }

  // ── ダメージ数字 ──
  /// ダメージ数字を出す。
  /// onEnemy=true なら enemyIndex 番目の敵、false なら allyIndex 番目の味方の
  /// 頭上に出す。
  void _spawnDmg(int value,
      {required bool onEnemy, int enemyIndex = 0, int allyIndex = 0}) {
    if (value <= 0) return;
    final x = onEnemy
        ? _scene.enemyCenterXAt(enemyIndex)
        : _scene.heroCenterXAt(allyIndex);
    final y = onEnemy
        ? _scene.enemyTopYAt(enemyIndex)
        : _scene.heroTopYAt(allyIndex);
    _scene.damageNumbers.add(DamageNumber(
      x: x, y: y,
      text:  value.toString(),
      color: onEnemy ? AppColors.damageToEnemy : AppColors.damageToPlayer,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    // パーティが3人以上だとHP表示が2行になり下部UIが縦に伸びるため、
    // その分フィールドを削る（1〜2人の時は通常の比率）。
    final stageH = size.height *
        (_b.party.length >= BattleLayout.largePartyThreshold
            ? BattleLayout.stageHeightRatioLargeParty
            : BattleLayout.stageHeightRatio);
    _scene.size = Vector2(size.width, stageH);
    // 個別撃破フェードと全滅時の一括フェードが同時にalphaを奪い合わないよう、
    // BattleSystem.outcomeを都度読んで最新化する。
    _scene.battleEnding = _b.outcome == BattleOutcome.win;
    // 敵HPは通常プレイでは非表示（?debug=1の時だけ敵の頭上に表示）。
    // 値そのものは毎ビルド最新化しておく（複数体ぶんすべて同期する）。
    for (int i = 0; i < _b.enemies.length; i++) {
      final e = _b.enemies[i];
      _scene.syncEnemy(i, hp: e.hp, maxHp: e.stats.maxHp, alive: e.isAlive);
    }
    // 味方も同様に生存状態を反映する（倒れたメンバーは非表示になる）。
    for (int i = 0; i < _b.party.length; i++) {
      _scene.syncHero(i, alive: _b.party[i].isAlive);
    }

    return GestureDetector(
      onTap: () {
        if (_log.isTyping) { _log.skip(); return; }
        if (_isDone) widget.game.endBattle();
      },
      child: Material(
        color: Colors.black,
        child: Column(
          children: [
            BattleStage(
              screenWidth: size.width,
              stageHeight: stageH,
              characterLayer: GameWidget(game: _flameGame),
              bgType: widget.game.mapDef.battleBg,
            ),
            Expanded(child: _buildUI()),
          ],
        ),
      ),
    );
  }

  Widget _buildUI() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.battleUiBackground,
        border: Border(top: BorderSide(color: AppColors.border, width: 2)),
      ),
      padding: const EdgeInsets.all(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHpBars(),
          const SizedBox(height: 4),
          // Flexibleで包み、msgBoxHeightを「固定の高さ」ではなく「上限」として扱う。
          // 画面が小さい端末＋4人パーティでも、メッセージ枠が縮んで
          // 下部のはみ出し（黄黒縞）を防ぐ安全弁になる。余裕がある時は
          // msgBoxHeightちょうどで表示される。
          // 決着後はコマンドが要らないので、メッセージ枠を下まで広げて
          // 報酬・レベルアップの行を見切れずに読めるようにする。
          if (_isDone)
            Expanded(child: _buildMsgBox())
          else
            Flexible(
              child: SizedBox(height: BattleLayout.msgBoxHeight, child: _buildMsgBox()),
            ),
          const SizedBox(height: 6),
          _buildCmds(),
        ],
      ),
    );
  }

  /// パーティメンバーの状態表示。
  /// 1人あたりの表示幅を画面の半分に固定（2列×2行で最大4人収まる）。
  Widget _buildHpBars() {
    final members = _b.party;
    return _win(LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final halfWidth = (constraints.maxWidth - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: 6,
          children: [
            for (int i = 0; i < members.length; i++)
              SizedBox(
                width: halfWidth,
                // コマンド入力待ちのメンバーが誰かを分かるようにする。
                // 決着後(_isDone)や敵ターン中(_locked)は誰の番でもないので出さない。
                child: _memberCard(members[i],
                    isActing: !_isDone && !_locked && i == _b.actingIndex),
              ),
          ],
        );
      },
    ));
  }

  /// 1人分の状態表示（名前＋HP＋MP）。半幅での表示を想定したコンパクトな作り。
  /// isActing: 今コマンド入力待ちのメンバーなら true（名前の左に▶を出す）。
  Widget _memberCard(Combatant m, {bool isActing = false}) {
    // 倒れているメンバーは薄く表示して見分けられるようにする。
    final nameColor =
        m.isAlive ? AppColors.textPrimary : AppColors.textDisabled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: [
          if (isActing)
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: Text(MenuStrings.iconContinue,
                  style: TextStyle(color: AppColors.textAccent, fontSize: 11)),
            ),
          Expanded(
            child: Text(m.name, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: nameColor,
                               fontSize: 11, fontWeight: FontWeight.bold)),
          ),
          // かかっている状態異常・強化のアイコンを名前の右に並べる
          for (final st in m.statuses)
            Padding(
              padding: const EdgeInsets.only(left: 2),
              child: Text(st.def.icon, style: const TextStyle(fontSize: 11)),
            ),
        ]),
        const SizedBox(height: 2),
        _miniGauge(MenuStrings.statHp, m.hp, m.stats.maxHp, AppColors.barHpPlayer),
        if (m.stats.maxMp > 0) ...[
          const SizedBox(height: 2),
          _miniGauge(MenuStrings.statMp, m.mp, m.stats.maxMp, AppColors.barMpPlayer),
        ],
      ],
    );
  }

  Widget _miniGauge(String label, int cur, int max, Color color) {
    return Row(children: [
      SizedBox(width: 20,
        child: Text(label,
          style: TextStyle(color: AppColors.textDim, fontSize: 9))),
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: max == 0 ? 0 : (cur / max).clamp(0.0, 1.0), minHeight: 7,
            backgroundColor: AppColors.barBackground,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ),
      const SizedBox(width: 4),
      SizedBox(width: 52,
        child: Text('$cur/$max', textAlign: TextAlign.right,
          style: TextStyle(color: AppColors.textDim, fontSize: 9))),
    ]);
  }

  /// メッセージ枠。枠が縮められた時（_buildUIのFlexible参照）に
  /// 行がはみ出してRenderFlexエラーにならないよう、スクロールビューで包む。
  /// reverse:true は「常に最新行が下端に見える」ようにするため。
  Widget _buildMsgBox() {
    return _win(SingleChildScrollView(
      reverse: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: _log.lines.map((l) => Text(l,
          style: TextStyle(color: AppColors.textPrimary,
                                 fontSize: 13, fontWeight: FontWeight.bold))).toList(),
      ),
    ));
  }

  Widget _buildCmds() {
    if (_isDone) {
      // タップで閉じる操作は build() 側の GestureDetector が受け付けている。
      return _win(SizedBox(
        height: BattleLayout.resultPromptHeight,
        child: Center(
          child: Text(
            battleResultPrompt(_b.outcome),
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textPrimary,
                                   fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ),
      ));
    }
    return switch (_cmdView) {
      _CmdView.main       => _buildMainCmds(),
      _CmdView.magic      => _buildMagicMenu(),
      _CmdView.item       => _buildItemMenu(),
      _CmdView.target     => _buildTargetMenu(),
      _CmdView.allyTarget => _buildAllyTargetMenu(),
    };
  }

  /// 味方を対象にする行動（回復まほう・補助まほう・どうぐ）の対象を選ぶメニュー。
  /// 生存者が2人以上いる時だけ表示される
  /// （_withAllyTarget参照。1人なら選択を挟まない）。
  Widget _buildAllyTargetMenu() {
    final allies = _aliveAllyTargets;
    return Column(
      children: [
        SizedBox(
          height: BattleLayout.subMenuGridHeight,
          child: GridView.builder(
            padding: EdgeInsets.zero,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 6,
              crossAxisSpacing: 8,
              mainAxisExtent: 40,
            ),
            itemCount: allies.length,
            itemBuilder: (_, i) {
              final a = allies[i];
              return _cmdBtn(
                BattleStrings.allyOption(a.name, a.hp, a.stats.maxHp),
                () => _confirmAllyTarget(a),
                fontSize: 12,
                height: 40,
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        _cmdBtn(BattleStrings.back, () {
          setState(() {
            _cmdView = _CmdView.main;
            _pendingAllyAction = null;
          });
        }, height: 40),
      ],
    );
  }

  Widget _buildMainCmds() {
    // 誰のコマンド入力待ちかを明示する（パーティが2人以上の時だけ）。
    final showTurnLabel = _b.party.length > 1;
    return Column(
      children: [
        if (showTurnLabel) ...[
          Text(BattleStrings.turnOf(_b.actor.name),
            style: TextStyle(color: AppColors.textAccent,
                                   fontSize: 11, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
        ],
        Row(children: [
          Expanded(child: _cmdBtn(BattleStrings.cmdAttack, _locked ? null : _onAttack)),
          const SizedBox(width: 8),
          Expanded(child: _cmdBtn(BattleStrings.cmdMagic, _locked ? null : _onMagic)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _cmdBtn(BattleStrings.cmdItem, _locked ? null : _onItem)),
          const SizedBox(width: 8),
          Expanded(child: _cmdBtn(BattleStrings.cmdFlee, _locked ? null : _onFlee)),
        ]),
      ],
    );
  }

  /// 対象選択メニュー。生存中の敵種を1種類ずつボタンで並べる
  /// （同種は「ゴブリン×3」のようにまとめて1つのボタンにする）。
  /// scope=single/groupのどちらでも候補一覧は同じ（同種は見た目もHPも
  /// 区別できないため、単体狙いでも代表1体を選ぶ形になる）。
  Widget _buildTargetMenu() {
    final groups = _b.aliveEnemyGroups;
    return Column(
      children: [
        SizedBox(
          height: BattleLayout.subMenuGridHeight,
          child: GridView.builder(
            padding: EdgeInsets.zero,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 6,
              crossAxisSpacing: 8,
              mainAxisExtent: 40,
            ),
            itemCount: groups.length,
            itemBuilder: (_, i) {
              final g = groups[i];
              final count = _b.countInGroup(g.defId);
              return _cmdBtn(
                BattleStrings.targetOption(g.name, count),
                () => _confirmTarget(g),
                fontSize: 12,
                height: 40,
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        _cmdBtn(BattleStrings.back, () {
          setState(() {
            _cmdView = _CmdView.main;
            _pendingAction = null;
          });
        }, height: 40),
      ],
    );
  }

  /// 今行動中のメンバーが使えるまほう一覧。
  /// PlayerState.knownSpells を通して絞り込む（pause_menu.dartのまほう一覧と
  /// 挙動を揃えるため）。
  List<SpellDef> get _actorKnownSpells {
    final members = widget.game.party;
    final i = _b.actingIndex;
    if (i < 0 || i >= members.length) return const [];
    return members[i].knownSpells;
  }

  /// まほう選択メニュー。2列グリッド＋縦スクロール（件数上限なし）。
  /// 1列の横長ボタンだと間延びするため2列にしている。
  Widget _buildMagicMenu() {
    final spells = _actorKnownSpells;
    return Column(
      children: [
        SizedBox(
          height: BattleLayout.subMenuGridHeight,
          child: spells.isEmpty
              ? Center(
                  child: Text('…', style: TextStyle(color: AppColors.textDim)))
              : GridView.builder(
                  padding: EdgeInsets.zero,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 8,
                    mainAxisExtent: 40,
                  ),
                  itemCount: spells.length,
                  itemBuilder: (_, i) => _spellBtn(spells[i]),
                ),
        ),
        const SizedBox(height: 8),
        _cmdBtn(BattleStrings.back,
            () => setState(() => _cmdView = _CmdView.main), height: 40),
      ],
    );
  }

  Widget _spellBtn(SpellDef spell) {
    final affordable = _b.actor.mp >= spell.mpCost;
    return _cmdBtn(
      BattleStrings.spellOption(spell.name, spell.mpCost),
      (_locked || !affordable) ? null : () => _castSpell(spell),
      fontSize: 12,
      height: 40,
    );
  }

  /// どうぐ選択メニュー。まほうメニューと同じく2列グリッド＋縦スクロール。
  Widget _buildItemMenu() {
    final items = AssetRegistry.instance.items.values.toList();
    return Column(
      children: [
        SizedBox(
          height: BattleLayout.subMenuGridHeight,
          child: items.isEmpty
              ? Center(
                  child: Text('…', style: TextStyle(color: AppColors.textDim)))
              : GridView.builder(
                  padding: EdgeInsets.zero,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 8,
                    mainAxisExtent: 40,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) => _itemBtn(items[i]),
                ),
        ),
        const SizedBox(height: 8),
        _cmdBtn(BattleStrings.back,
            () => setState(() => _cmdView = _CmdView.main), height: 40),
      ],
    );
  }

  Widget _itemBtn(ItemDef item) {
    final count = widget.game.playerState.itemCount(item.id);
    return _cmdBtn(
      BattleStrings.itemOption(item.name, count),
      (_locked || count <= 0) ? null : () => _useItem(item),
      fontSize: 12,
      height: 40,
    );
  }

  /// 見た目の実装は`common_widgets.dart`の`GameButton`に集約している
  /// （npc_overlay等と共通化）。ここは戦闘画面用の既定値を与える薄いラッパー。
  Widget _cmdBtn(String label, VoidCallback? onTap, {double fontSize = 16, double? height}) {
    return GameButton(
      label: label,
      onTap: onTap,
      height: height ?? BattleLayout.cmdBtnHeight,
      fontSize: fontSize,
      ellipsis: true,
    );
  }

  /// 見た目の実装は`common_widgets.dart`の`GamePanel`に集約している。
  Widget _win(Widget child) =>
      GamePanel(padding: 8, radius: 4, child: child);
}

/// BattleSceneComponentを動かすための最小FlameGame。
class _BattleSceneGame extends FlameGame {
  final BattleSceneComponent scene;
  _BattleSceneGame(this.scene);

  @override
  Color backgroundColor() => AppColors.transparent; // 透明（背景はBattleStage側の各レイヤーが担当）

  @override
  Future<void> onLoad() async {
    scene.size = size;
    await add(scene);
  }
}
