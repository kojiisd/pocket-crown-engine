/// スプライトシート規格
///
/// ■ heroシート (1024×1024px, 4列×4行, 1セル256×256px)
///   行: 0=下  1=左  2=右  3=上
///   列: 0=静止 1=歩A 2=歩B 3=歩C
///
/// ■ モンスターシート (192×64px, 3列×1行, 1セル64×64px)
///   列: 0=静止 1=動きA 2=動きB
///
/// ポリシー: 画像側がこの順で提供される前提。コードで補正しない。
library;

enum CharDir {
  down(row: 0),
  left(row: 1),
  right(row: 2),
  up(row: 3);

  const CharDir({required this.row});
  final int row;
}

class HeroSheet {
  const HeroSheet._();
  static const int cellSize   = 256;
  static const int walkFrames = 4;
}

class MonsterSheet {
  const MonsterSheet._();
  static const int cellSize   = 64;
  static const int animFrames = 3;
}
