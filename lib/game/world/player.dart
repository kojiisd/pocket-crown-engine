import 'dart:ui';
import 'package:flame/components.dart';
import '../../config/app_colors.dart';
import '../../config/tuning.dart';
import '../data/asset_registry.dart';
import '../data/sprite_spec.dart';
import 'tile_map.dart';

class PlayerComponent extends PositionComponent {
  final TileMapComponent tileMap;
  final double moveDuration;
  final void Function(int gx, int gy) onStepComplete;

  int gridX, gridY;
  CharDir _dir     = CharDir.down;
  int     _frame   = 0;
  bool    _moving  = false;
  late Vector2 _from, _to;
  double _t        = 0;

  // 押しっぱなし用
  CharDir? heldDir;

  /// フィールドに立っているメンバー（＝パーティ先頭）のcharId。
  /// スプライトをキャラごとに引くために使う。
  /// nullや未対応のIDなら主人公の絵にフォールバックする
  /// （AssetRegistry.heroSpritesFor 参照）。
  String? charId;

  PlayerComponent({
    required this.tileMap,
    required this.gridX,
    required this.gridY,
    required this.onStepComplete,
    this.charId,
    this.moveDuration = FieldTuning.moveDurationSec,
  }) {
    size     = Vector2.all(tileMap.map.tileSize.toDouble());
    position = _g2p(gridX, gridY);
    priority = 10;
  }

  bool get isMoving => _moving;

  /// 今向いている方向。壁際でのアクション（水辺回復など）を
  /// 「向いている方向のマスだけ」で判定するために外から参照する
  /// （rpg_game.dartの`onFieldTap()`参照）。
  CharDir get facing => _dir;

  /// 向いている方向の隣接マス座標。壁に阻まれて移動できない時も
  /// `tryMove()`が`_dir`だけは更新するので、「壁の向こうを向く」動作が成立する。
  (int, int) get facingTile {
    switch (_dir) {
      case CharDir.up:    return (gridX, gridY - 1);
      case CharDir.down:  return (gridX, gridY + 1);
      case CharDir.left:  return (gridX - 1, gridY);
      case CharDir.right: return (gridX + 1, gridY);
    }
  }

  Vector2 _g2p(int x, int y) =>
      Vector2(x * tileMap.map.tileSize.toDouble(),
              y * tileMap.map.tileSize.toDouble());

  /// アニメーションを介さず、即座に指定マスへ移動させる。
  /// セーブデータ読み込み・ゲームオーバー復帰後のスポーン地点移動で使う。
  void teleportTo(int gx, int gy) {
    gridX = gx; gridY = gy;
    position = _g2p(gx, gy);
    _moving = false;
    heldDir = null;
  }

  bool tryMove(CharDir dir) {
    if (_moving) return false;
    _dir = dir;
    int nx = gridX, ny = gridY;
    switch (dir) {
      case CharDir.up:    ny -= 1;
      case CharDir.down:  ny += 1;
      case CharDir.left:  nx -= 1;
      case CharDir.right: nx += 1;
    }
    if (!tileMap.isWalkable(nx, ny)) return false;
    gridX = nx; gridY = ny;
    _from = position.clone();
    _to   = _g2p(nx, ny);
    _t = 0; _moving = true;
    return true;
  }

  // 歩行コマの送り方:
  // マス移動が完了するたびに単純にコマを1つ進めるだけで、
  // 別タイマーでのコマ送りやリセットは一切行わない。
  @override
  void update(double dt) {
    super.update(dt);
    if (!_moving) return;
    _t += dt / moveDuration;
    if (_t >= 1.0) {
      _t = 1.0; _moving = false;
      position = _to.clone();
      _frame = (_frame + 1) % HeroSheet.walkFrames;
      onStepComplete(gridX, gridY);
      // 押しっぱなし継続
      if (heldDir != null) tryMove(heldDir!);
    } else {
      position = _from + (_to - _from) * _t;
    }
  }

  @override
  void render(Canvas canvas) {
    final sprites = AssetRegistry.instance.heroSpritesFor(charId)[_dir];
    if (sprites != null && sprites.isNotEmpty) {
      final fr = _moving ? _frame : _idleFr();
      sprites[fr].render(canvas, size: size);
    } else {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.x, size.y),
        Paint()..color = AppColors.spriteFallback,
      );
    }
  }

  int _idleFr() {
    // アイドルアニメ: 0.8秒周期でコマ0↔1
    final tick = (DateTime.now().millisecondsSinceEpoch ~/ 800) % 2;
    return tick == 0 ? 0 : 1;
  }
}
