import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_crown/game/data/models.dart';

void main() {
  const stats = {'maxHp': 1, 'attack': 1, 'defense': 1, 'speed': 1};
  Map<String, CharacterDef> characters() => {
        'ally': CharacterDef.fromJson('ally', {'name': 'A', 'sprite': 'ally01.webp', 'stats': stats}),
        'plain': CharacterDef.fromJson('plain', {'name': 'P', 'stats': stats}),
      };

  NpcDef npc(Map<String, dynamic> extra) => NpcDef.fromJson({
        'id': 'n',
        'name': 'N',
        'x': 1,
        'y': 2,
        ...extra,
      });

  group('NpcDef の絵', () {
    test('sprite と image を読む（無ければ null、icon は既定の絵文字）', () {
      final a = npc({'sprite': 'shop.png', 'image': 'shrine.png'});
      expect(a.sprite, 'shop.png');
      expect(a.image, 'shrine.png');
      final b = npc({});
      expect(b.sprite, isNull);
      expect(b.image, isNull);
      expect(b.icon, '👤');
    });

    test('人物の絵は sprite を優先し、無ければ仲間になるキャラの絵を使う', () {
      final c = characters();
      expect(npc({'sprite': 'shop.png', 'role': 'recruit', 'recruitCharId': 'ally'}).sheetFile(c),
          'shop.png');
      expect(npc({'role': 'recruit', 'recruitCharId': 'ally'}).sheetFile(c), 'ally01.webp');
    });

    test('絵の無いキャラ・知らないキャラ・物だけの NPC は人物の絵を持たない', () {
      final c = characters();
      expect(npc({'role': 'recruit', 'recruitCharId': 'plain'}).sheetFile(c), isNull);
      expect(npc({'role': 'recruit', 'recruitCharId': 'nobody'}).sheetFile(c), isNull);
      expect(npc({'image': 'shrine.png'}).sheetFile(c), isNull);
    });
  });

  test('WarpPoint は目印の image を読む（無ければ null）', () {
    final w = WarpPoint.fromJson(
        {'x': 1, 'y': 2, 'toMapId': 'm', 'toX': 3, 'toY': 4, 'image': 'town.png'});
    expect(w.image, 'town.png');
    expect(WarpPoint.fromJson({'x': 1, 'y': 2, 'toMapId': 'm', 'toX': 3, 'toY': 4}).image, isNull);
  });
}
