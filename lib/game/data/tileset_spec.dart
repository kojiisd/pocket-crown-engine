/// tileset.png のレイアウト仕様
///
/// 4列×4行、1タイル256×256px。
///   行 = 地形ID（0=草原 1=壁 2=砂道 3=水）
///   列 = バリエーション（同じ地形の別絵柄）
///
/// 【重要】この仕様を参照する描画は3箇所ある:
///   1. フィールドマップ      lib/game/world/tile_map.dart
///   2. 戦闘背景の地面        lib/game/battle/battle_background.dart (BattleGroundLayer)
///   3. タイトル画面の草原    lib/ui/title_screen.dart (_TitleBgPainter)
/// 定数を各所にコピーすると、仕様変更時に一部だけ直し漏れて表示が壊れる。
/// tileset.png の構成を変える場合は、このファイルの定数だけを変更すること。
/// 新しい描画箇所を追加する場合も、必ずこのクラスを参照し、定数を複製しないこと。
class TilesetSpec {
  const TilesetSpec._();

  /// 列数（1地形あたりのバリエーション数）
  static const int cols = 4;

  /// 1地形あたりの行数
  static const int rowsPerType = 1;

  /// 地形の種類数（=行数 / rowsPerType）
  static const int typeCount = 4;

  /// 1地形あたりの総バリエーション数
  static const int variantCount = cols * rowsPerType;

  /// マップ座標(gx,gy)から決定的にバリエーション(0〜variantCount-1)を選ぶハッシュ。
  /// 同じマス目は常に同じ絵になり、隣接タイルと被りにくい（格子模様防止）。
  /// 変更するとマップ全体のタイルの見た目が変わる点に注意。
  static int variant(int gx, int gy) {
    int h = (gx * 374761393 + gy * 668265263) ^ (gx * 0x9E3779B1);
    h = (h ^ (h >> 13)) * 1274126177;
    h = h ^ (h >> 16);
    return h.abs() % variantCount;
  }

  /// 画像の実寸から1タイルあたりの幅を求める
  static double tileWidth(int imageWidth) => imageWidth / cols;

  /// 画像の実寸から1タイルあたりの高さを求める
  static double tileHeight(int imageHeight) =>
      imageHeight / (rowsPerType * typeCount);
}
