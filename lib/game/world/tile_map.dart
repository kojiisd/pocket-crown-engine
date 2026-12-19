// ※dart:ui を非prefixでimportしないこと。
// material.dart が Canvas/Rect/Paint/FilterQuality/Offset を再exportしており、
// 両方を非prefixでimportすると TextStyle が曖昧になりコンパイルエラーになる。
// ui.Image のためのprefix付きimportのみ残す。
import 'dart:ui' as ui;
import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../../config/asset_paths.dart';
import '../data/asset_loader.dart';
import '../data/asset_registry.dart';
import '../data/models.dart';
import '../data/tileset_spec.dart';

/// フィールドマップの描画。
/// タイルセットのレイアウト仕様・バリエーション選択は TilesetSpec に一元化されている
/// （tileset.pngの構成変更時は tileset_spec.dart のみ変更する）。
class TileMapComponent extends PositionComponent {
  final MapDef map;
  ui.Image? _tilesetImg;

  /// そのNPCを今マップに出すかを判定する述語（RpgGame.isNpcActiveを渡す）。
  /// 仲間になった後の加入NPCを消すために使う。
  /// 描画・通行判定の両方がこれを通すので、「見えないNPCに引っかかる」
  /// ようなズレが起きない。未指定なら全NPCを出す。
  final bool Function(NpcDef)? npcVisible;

  TileMapComponent(this.map, {this.npcVisible}) {
    size = Vector2(map.cols * map.tileSize, map.rows * map.tileSize);
  }

  /// 表示・当たり判定の対象になるNPCだけを返す。
  Iterable<NpcDef> get _activeNpcs =>
      npcVisible == null ? map.npcs : map.npcs.where(npcVisible!);

  /// 指定マスに居る「今出ている」NPC。話しかけ判定はこれを使う
  /// （MapDef.npcAtは非表示のNPCも返すため直接使わないこと）。
  NpcDef? activeNpcAt(int x, int y) {
    for (final n in _activeNpcs) {
      if (n.x == x && n.y == y) return n;
    }
    return null;
  }

  /// 仲間加入などでNPCの表示条件が変わった時に呼ばれる。
  /// 描画は毎フレーム_activeNpcsを引き直すため、実際にはフラグ操作は
  /// 不要（呼び出し側の意図を明示するためのフック）。
  void refreshNpcs() {}

  @override
  Future<void> onLoad() async {
    // 失敗時はnull（単色フォールバック描画）。エラーログはloadImageOrNull内で記録される。
    _tilesetImg = await loadImageOrNull(ImageAssets.tileset, 'TileMapComponent');
  }

  @override
  void render(Canvas canvas) {
    final img = _tilesetImg;
    if (img == null) {
      // フォールバック: 単色塗り
      for (var y = 0; y < map.rows; y++) {
        for (var x = 0; x < map.cols; x++) {
          final type = map.tileAt(x, y);
          if (type == null) continue;
          canvas.drawRect(
            Rect.fromLTWH(
              x * map.tileSize.toDouble(),
              y * map.tileSize.toDouble(),
              map.tileSize.toDouble(),
              map.tileSize.toDouble(),
            ),
            Paint()..color = type.color,
          );
        }
      }
      return;
    }

    final tileW = TilesetSpec.tileWidth(img.width);
    final tileH = TilesetSpec.tileHeight(img.height);

    for (var y = 0; y < map.rows; y++) {
      for (var x = 0; x < map.cols; x++) {
        final type = map.tileAt(x, y);
        if (type == null) continue;
        final id = map.grid[y][x];

        final v    = TilesetSpec.variant(x, y);
        final vCol = v % TilesetSpec.cols;
        final vRow = v ~/ TilesetSpec.cols;
        final srcX = vCol * tileW;
        final srcY = (id * TilesetSpec.rowsPerType + vRow) * tileH;

        final dst = Rect.fromLTWH(
          x * map.tileSize.toDouble(),
          y * map.tileSize.toDouble(),
          map.tileSize.toDouble(),
          map.tileSize.toDouble(),
        );
        canvas.drawImageRect(
          img,
          Rect.fromLTWH(srcX, srcY, tileW, tileH),
          dst,
          Paint()..filterQuality = FilterQuality.none,
        );
      }
    }
    _renderNpcs(canvas);
  }

  /// 移動地点の目印（例: フィールド上の町）と NPC を描く。
  /// NPC は絵（AssetRegistry.npcSprite）があればマスいっぱいに描き、
  /// 無ければ NpcDef.icon の絵文字をマスの中央に描く。
  void _renderNpcs(Canvas canvas) {
    final t = map.tileSize;
    final reg = AssetRegistry.instance;
    for (final warp in map.warps) {
      reg.warpSprite(warp)?.render(canvas,
          position: Vector2(warp.x * t, warp.y * t),
          size: Vector2.all(t));
    }
    for (final npc in _activeNpcs) {
      final sprite = reg.npcSprite(npc);
      if (sprite != null) {
        sprite.render(canvas,
            position: Vector2(npc.x * t, npc.y * t),
            size: Vector2.all(t));
        continue;
      }
      final tp = TextPainter(
        text: TextSpan(text: npc.icon, style: TextStyle(fontSize: t * 0.8)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(
        npc.x * t + (t - tp.width) / 2,
        npc.y * t + (t - tp.height) / 2,
      ));
    }
  }

  /// 歩けるか。NPCが立っているマスは通行不可として扱う
  /// （NPCへの話しかけはrpg_game._interactIfNpcAheadが先に処理する）。
  bool isWalkable(int x, int y) {
    if (activeNpcAt(x, y) != null) return false;
    return map.tileAt(x, y)?.walkable ?? false;
  }
  bool canEncounter(int x, int y) => map.tileAt(x, y)?.encounter ?? false;
}
