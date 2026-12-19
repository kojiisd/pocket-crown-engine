import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 開始位置に移動地点や NPC があると、その絵が主人公の下に隠れて見えない。
void main() {
  final maps = Directory('assets/data')
      .listSync()
      .whereType<File>()
      .where((f) => RegExp(r'map_.*\.json$').hasMatch(f.path))
      .toList();

  test('マップのデータが見つかる', () => expect(maps, isNotEmpty));

  for (final file in maps) {
    test('${file.path} の開始位置は移動地点・NPC と重ならない', () {
      final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final spawn = json['spawn'] as Map<String, dynamic>;
      bool at(Object? e) {
        final m = e as Map<String, dynamic>;
        return m['x'] == spawn['x'] && m['y'] == spawn['y'];
      }

      expect((json['warps'] as List? ?? const []).where(at), isEmpty);
      expect((json['npcs'] as List? ?? const []).where(at), isEmpty);
    });
  }
}
