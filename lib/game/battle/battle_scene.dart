import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../../config/app_colors.dart';
import '../../debug/debug_overlay.dart';
import '../data/asset_registry.dart';
import '../data/sprite_spec.dart';

/// 1体分の敵の描画状態（種類・HP・フェード・フラッシュ）。
/// 複数体エンカウントに対応するため、敵1体ごとにスロットとして持つ。
class _EnemySlot {
  final String defId;
  double alpha = 1.0;
  int    flash = 0;
  int    hp    = 0;
  int    maxHp = 1;
  double lastCenterX = 0;
  double lastTopY    = 0;

  /// 個別撃破フェード中か。update()側で毎フレームalphaを減らす。
  bool fading = false;
  /// 直前フレームの生存状態。alive:true→falseの「瞬間」を検出するために持つ。
  bool wasAlive = true;
  _EnemySlot(this.defId);
}

/// 味方1人分の描画状態。
/// 敵と同じくスロット配列で持つ。
/// 倒れたメンバーはalpha=0にして非表示にする（専用の戦闘不能スプライトが
/// 用意できたらここを差し替える）。
class _HeroSlot {
  /// characters.jsonのキー。将来キャラごとにスプライトを変える時に使う。
  final String charId;
  double alpha = 1.0;
  bool   alive = true;
  double lastCenterX = 0;
  double lastTopY    = 0;
  _HeroSlot(this.charId);
}

/// 戦闘シーンのキャラクター描画専用コンポーネント。
/// 地面・空の描画はbattle_background.dart
/// (BattleSkyLayer/BattleGroundLayer、Flutter Widget側)が担う。
/// このコンポーネントは背景透明のまま敵・味方・ダメージ数字だけを描く。
/// 敵は最大4体、2x2グリッド配置（EncounterTuning.maxEnemyCount参照）。
/// 配置座標は enemySlotRect() に一元化してあり、対象選択UI側のタップ判定
/// （battle_overlay.dartのボタン一覧方式）はここに依存しないため、
/// 座標がずれても選択UI自体は壊れない設計にしている。
class BattleSceneComponent extends PositionComponent {
  double heroOffsetX = 0;

  /// 前進アニメーション（heroOffsetX）を適用するメンバーのindex。
  /// 「今行動している1人だけ」が動くようにする。
  int actingHeroIndex = 0;

  /// 敵の反撃アニメーション用の横オフセット。
  /// 「どのスロットが動いているか」はattackingEnemyIndexで指定する
  /// （敵は1体ずつ順番に攻撃するため、動くのは常に1スロットだけ）。
  double monsterOffsetX = 0;
  int attackingEnemyIndex = 0;

  /// 全滅（勝利確定）による一括フェード演出の最中か。
  /// battle_overlay.dartが毎ビルド、BattleSystem.outcomeを
  /// 見て最新化する。trueの間はsyncEnemy()側の個別撃破フェードを起動せず、
  /// _animMonsterDeath()側のsetAllMonsterAlpha()にalpha制御を一本化する
  /// （両方が同時にalphaを書き換えると点滅するため）。
  bool battleEnding = false;

  final List<_EnemySlot> _slots = [];
  final List<_HeroSlot>  _heroSlots = [];
  final List<DamageNumber> damageNumbers = [];

  int _btick = 0;

  BattleSceneComponent({required Vector2 size})
      : super(size: size, priority: 0);

  /// 戦闘開始時に1回だけ呼ぶ。敵の種類(EnemyDef.id / Combatant.defId)を
  /// スロット順に設定する。以後はsyncEnemy()でHP等だけ更新する。
  void setEnemies(List<String> defIds) {
    _slots
      ..clear()
      ..addAll(defIds.map((id) => _EnemySlot(id)));
    battleEnding = false;
  }

  /// 戦闘開始時に1回だけ呼ぶ。味方の並び（characters.jsonのキー）を設定する。
  /// 以後はsyncHero()で生存状態だけ更新する。
  void setHeroes(List<String> charIds) {
    _heroSlots
      ..clear()
      ..addAll(charIds.map((id) => _HeroSlot(id)));
  }

  /// 味方1人分の生存状態を反映する。倒れていれば非表示にする。
  void syncHero(int index, {required bool alive}) {
    if (index < 0 || index >= _heroSlots.length) return;
    final s = _heroSlots[index];
    s.alive = alive;
    s.alpha = alive ? 1.0 : 0.0;
  }

  int get heroCount => _heroSlots.length;

  /// battle_overlay.dartが毎ビルド、最新のHP・生存状態を反映するために呼ぶ。
  /// 生存→死亡になった瞬間、全滅による勝利確定(battleEnding)でなければ
  /// ここでこのスロットだけの個別フェード演出を開始する
  /// （update()が毎フレームalphaを減らして消す）。battleEnding中は
  /// alphaを触らずそのまま残す。_animMonsterDeath()側のsetAllMonsterAlpha()が
  /// 「まだalpha>0の（＝このターンで倒れた）敵だけ」を一括フェードするため。
  void syncEnemy(int index, {required int hp, required int maxHp, required bool alive}) {
    if (index < 0 || index >= _slots.length) return;
    final s = _slots[index];
    s.hp = hp;
    s.maxHp = maxHp;
    if (!alive && s.wasAlive && !battleEnding) {
      s.fading = true;
    } else if (alive) {
      s.alpha = 1.0;
      s.fading = false;
    }
    s.wasAlive = alive;
  }

  /// 勝利確定時の全体フェード演出用（battle_overlay.dart _animMonsterDeath）。
  /// 既に個別撃破されて非表示(alpha=0)のスロットは対象外にする
  /// （一律で上書きすると、倒れていた敵が一瞬alpha=1.0へ戻って点滅する）。
  /// このターンで倒れた敵（まだalpha>0のまま）だけが対象になる。
  /// また、個別撃破フェード(fading)の途中で勝利が確定した敵は
  /// alphaが中途半端な値（例0.5）になっている。そこへ一括フェードの開始値
  /// (a=1.0)をそのまま代入すると一瞬濃く戻って点滅するため、
  /// **alphaは下げる方向にしか動かさない**（`a < s.alpha`の時だけ代入）。
  /// 併せてfadingを降ろし、個別フェードと一括フェードがalphaを
  /// 二重に減らさないようにする（制御を一括側へ明け渡す）。
  void setAllMonsterAlpha(double a) {
    for (final s in _slots) {
      if (s.alpha <= 0.0) continue;
      s.fading = false;
      if (a < s.alpha) s.alpha = a;
    }
  }

  void setAllMonsterFlash(int f) {
    for (final s in _slots) { s.flash = f; }
  }

  /// 対象選択中、選ばれている枠に強調表示を付けるためのフック。
  /// nullなら強調表示なし。
  int? highlightIndex;

  int get enemyCount => _slots.length;
  double enemyCenterXAt(int i) => (i >= 0 && i < _slots.length) ? _slots[i].lastCenterX : 0;
  double enemyTopYAt(int i)    => (i >= 0 && i < _slots.length) ? _slots[i].lastTopY    : 0;

  @override
  void update(double dt) {
    _btick++;
    // 個別撃破フェード（約0.4秒でalpha 1→0）。全滅時の一括フェードは
    // battle_overlay.dartのAnimationController(_animMonsterDeath)が別途担う。
    for (final s in _slots) {
      if (!s.fading) continue;
      s.alpha -= dt * 2.5;
      if (s.alpha <= 0) {
        s.alpha = 0;
        s.fading = false;
      }
    }
    for (int i = damageNumbers.length - 1; i >= 0; i--) {
      damageNumbers[i].update(dt);
      if (damageNumbers[i].isDone) damageNumbers.removeAt(i);
    }
  }

  @override
  void render(Canvas canvas) {
    final w = size.x, h = size.y;
    _drawChars(canvas, w, h);
    for (final d in damageNumbers) { d.render(canvas); }
  }

  /// 敵の表示枠(x,y,w,h)を計算する。1体の時は1体用の定位置に置く。
  /// 2列(colL/colR)×2行(far=遠景・near=近景)の2x2グリッドを基本形にして、
  /// 体数に応じて使うマスを間引く（2体=近景の横並び、3体=遠景2体+
  /// 近景中央1体の三角形、4体=フル2x2）。EncounterTuning.maxEnemyCountに対応。
  /// 遠近のサイズ差は、奥の敵が小さくなりすぎない程度に抑えてある。
  /// 1体の時のサイズ80は、上記の不変条件を守るため複数体時とは別扱い。
  static const double _colL = 0.06;
  static const double _colR = 0.36;
  static const double _farY = 0.34;
  static const double _nearY = 0.62;
  static const double _farSize = 52;
  static const double _nearSize = 58;

  static Rect _rectAt(double cxFrac, double topFrac, double size, double w, double h) {
    final cx = w * cxFrac;
    return Rect.fromLTWH(cx - size / 2, h * topFrac, size, size);
  }

  static Rect enemySlotRect(int index, int total, double w, double h) {
    switch (total.clamp(1, 4)) {
      case 1:
        return _rectAt(0.25, 0.28, 80, w, h);
      case 2:
        // 近景(手前)に横並び。
        return _rectAt(index == 0 ? _colL : _colR, _nearY, _nearSize, w, h);
      case 3:
        if (index < 2) {
          return _rectAt(index == 0 ? _colL : _colR, _farY, _farSize, w, h);
        }
        return _rectAt((_colL + _colR) / 2, _nearY, _nearSize, w, h);
      default: // 4体: フル2x2
        final row = index ~/ 2;
        final col = index % 2;
        final cx = col == 0 ? _colL : _colR;
        final cy = row == 0 ? _farY : _nearY;
        final sz = row == 0 ? _farSize : _nearSize;
        return _rectAt(cx, cy, sz, w, h);
    }
  }

  /// 味方の表示枠(x,y,w,h)。1人の時は1人用の定位置・大きさに置く。
  /// 複数人の時は、先頭メンバー(index0)の位置(`_heroTopX`/`_heroTopY`)を基準に、
  /// 以降のメンバーを右下へ`_heroStepX`/`_heroStepY`ずつずらした斜めの1列に並べる。
  /// Xのステップは Y の約半分にして、横に広がりすぎないようにしてある。
  /// Yのステップはキャラの高さ(`_heroSize`)の約1/3の隙間が空く値。
  static const double _heroTopX = 0.69;
  static const double _heroTopY = 0.26;
  static const double _heroStepX = 0.07;
  static const double _heroStepY = 0.17;
  static const double _heroSize = 68;

  static Rect heroSlotRect(int index, int total, double w, double h) {
    const heroH = 80.0;
    if (total <= 1) {
      return Rect.fromLTWH(w * 3 / 4 - heroH / 2, h * 0.46, heroH, heroH);
    }
    // 先頭メンバー(index0)を基準に、1人下がる(indexが1増える)ごとに右下へ
    // X/Yそれぞれ_heroStepX/_heroStepY分ずつ動かす。
    final i = index.clamp(0, 3);
    final cx = _heroTopX + _heroStepX * i;
    final cy = _heroTopY + _heroStepY * i;
    return _rectAt(cx, cy, _heroSize, w, h);
  }

  /// コマンド入力待ちのメンバーを目立たせる固定オフセット。
  /// 左方向にずらして、列の中で1人だけ前に出て見えるようにする。
  static const double _actingNudgeX = -13;
  static const double _actingNudgeY = 0;

  /// コマンド入力待ちのメンバーの頭上に出す「行動中」マーク。
  /// HPパネル側の`MenuStrings.iconContinue`('▶')と同系統だが、フィールド上では
  /// 頭上から指し示す向きのほうが分かりやすいため▼にしている。軽く上下に
  /// バウンドさせて目立たせる。
  void _drawActingMarker(Canvas canvas, double centerX, double topY, double alpha) {
    final bob = math.sin(_btick / 12) * 3;
    final tp = TextPainter(
      text: TextSpan(
        text: '▼',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: AppColors.textAccent.withValues(alpha: alpha),
          shadows: [
            Shadow(color: Colors.black.withValues(alpha: alpha),
                   offset: const Offset(1, 1), blurRadius: 2),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(centerX - tp.width / 2, topY - tp.height - 4 + bob));
  }

  void _drawChars(Canvas canvas, double w, double h) {
    final reg = AssetRegistry.instance;
    final n = _slots.length;

    for (int i = 0; i < n; i++) {
      final slot = _slots[i];
      var rect = enemySlotRect(i, n, w, h);
      if (i == attackingEnemyIndex && monsterOffsetX != 0) {
        rect = rect.shift(Offset(monsterOffsetX, 0));
      }
      final frames = reg.monsterSprites[slot.defId];
      final fr = (_btick ~/ 36) % MonsterSheet.animFrames;

      if (slot.alpha > 0 && frames != null) {
        final alphaPaint = Paint()
          ..color = Color.fromRGBO(255, 255, 255, slot.alpha);
        canvas.saveLayer(rect.inflate(2), alphaPaint);
        frames[fr].render(canvas,
            position: Vector2(rect.left, rect.top),
            size:     Vector2(rect.width, rect.height));
        if (slot.flash > 0 && (slot.flash ~/ 4) % 2 == 1) {
          canvas.drawRect(
            rect,
            Paint()..color = Colors.white.withValues(alpha: slot.alpha)
                   ..blendMode = BlendMode.srcATop,
          );
        }
        canvas.restore();

        // デバッグ時のみ、敵の頭上にHPバーを重ねる（通常プレイでは非表示）。
        if (kDebugOverlayEnabled) {
          _drawDebugHpBar(canvas, rect.left, rect.top - 10, rect.width, slot.hp, slot.maxHp);
        }
        if (highlightIndex == i) {
          canvas.drawRect(
            rect.inflate(3),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = Colors.white.withValues(alpha: 0.8 * slot.alpha),
          );
        }

        _drawShadow(canvas, rect.left + rect.width / 2, rect.top + rect.height,
            rect.width * 0.55, slot.alpha);
      }

      slot.lastCenterX = rect.left + rect.width / 2;
      slot.lastTopY    = rect.top;
    }

    // 味方（右・手前）。
    // 奥に描くメンバーが手前のメンバーに隠れないよう、index降順
    // （奥＝indexが大きい方）から先に描く。
    final hn = _heroSlots.isEmpty ? 1 : _heroSlots.length;
    for (int i = hn - 1; i >= 0; i--) {
      final slot = i < _heroSlots.length ? _heroSlots[i] : null;
      // メンバーごとにスプライトを引く。
      // characters.jsonのspriteが未指定・未用意なら主人公の絵に落ちる。
      final hFrames = reg.heroSpritesFor(slot?.charId)[CharDir.left];
      final alpha = slot?.alpha ?? 1.0;
      var rect = heroSlotRect(i, hn, w, h);
      final isActing = i == actingHeroIndex;
      if (isActing) {
        // コマンド入力待ちのメンバーを常に少し前(左)へ出す。
        // 攻撃演出中のheroOffsetXとは独立の、待機中も出続ける固定オフセット。
        rect = rect.shift(const Offset(_actingNudgeX, _actingNudgeY));
        if (heroOffsetX != 0) rect = rect.shift(Offset(heroOffsetX, 0));
      }

      if (alpha > 0 && hFrames != null) {
        final paint = Paint()..color = Color.fromRGBO(255, 255, 255, alpha);
        canvas.saveLayer(rect.inflate(2), paint);
        hFrames[0].render(canvas,
            position: Vector2(rect.left, rect.top),
            size:     Vector2(rect.width, rect.height));
        canvas.restore();
        _drawShadow(canvas, rect.left + rect.width / 2,
            rect.top + rect.height, rect.width * 0.50, alpha);
        if (isActing) {
          _drawActingMarker(canvas, rect.left + rect.width / 2, rect.top, alpha);
        }
      }

      if (slot != null) {
        slot.lastCenterX = rect.left + rect.width / 2;
        slot.lastTopY    = rect.top;
      }
      if (i == 0) {
        _lastHX = rect.left + rect.width / 2;
        _lastHY = rect.top;
      }
    }
  }

  double _lastHX = 0, _lastHY = 0;
  /// 先頭メンバーの位置（1人パーティ時の位置と同じ）。
  double get heroCenterX => _lastHX;
  double get heroTopY    => _lastHY;

  /// 指定した味方の位置（ダメージ数字を誰の上に出すかの決定に使う）。
  double heroCenterXAt(int i) =>
      (i >= 0 && i < _heroSlots.length) ? _heroSlots[i].lastCenterX : _lastHX;
  double heroTopYAt(int i) =>
      (i >= 0 && i < _heroSlots.length) ? _heroSlots[i].lastTopY : _lastHY;

  void _drawShadow(Canvas canvas, double cx, double cy, double r, double alphaMul) {
    // 影は単色半透明の楕円（グラデーションより軽い）
    // alphaMul: 本体のフェード(monsterAlpha等)に追従させ、消滅時に影だけ
    // 残らないようにする（実際に起きたバグ）。
    if (alphaMul <= 0) return;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy), width: r * 2, height: r * 0.7),
      Paint()..color = Color.fromRGBO(0, 0, 0, 0.28 * alphaMul),
    );
  }

  /// デバッグ専用：敵の頭上に小さなHPバーを描く（?debug=1の時だけ呼ばれる）。
  void _drawDebugHpBar(Canvas canvas, double x, double y, double width, int hp, int maxHp) {
    const barH = 5.0;
    final ratio = maxHp <= 0 ? 0.0 : (hp / maxHp).clamp(0.0, 1.0);
    canvas.drawRect(
      Rect.fromLTWH(x, y, width, barH),
      Paint()..color = Colors.black.withValues(alpha: 0.55),
    );
    canvas.drawRect(
      Rect.fromLTWH(x, y, width * ratio, barH),
      Paint()..color = AppColors.barHpEnemy,
    );
  }
}

class DamageNumber {
  double x, y;
  final String text;
  final Color  color;
  double alpha = 1.0;
  double vy    = -80.0;
  bool isDone  = false;

  DamageNumber({required this.x, required this.y,
                required this.text, required this.color});

  void update(double dt) {
    y     += vy * dt;
    vy    *= 0.94;
    alpha -= dt * 1.5;
    if (alpha <= 0) { alpha = 0; isDone = true; }
  }

  void render(Canvas canvas) {
    if (isDone) return;
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize:   28,
          fontWeight: FontWeight.bold,
          color: color.withValues(alpha: alpha),
          shadows: [
            Shadow(color: Colors.black.withValues(alpha: alpha),
                   offset: const Offset(2, 2), blurRadius: 2),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(x - tp.width / 2, y - tp.height / 2));
  }
}
