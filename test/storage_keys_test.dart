// Web版のセーブキー（localStorage）の名前空間と、旧キーからの引き継ぎのテスト。

import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_crown/config/asset_paths.dart';
import 'package:pocket_crown/game/data/storage_keys.dart';

void main() {
  group('webStorageKey', () {
    test('既定ではゲーム名の接頭辞が付く', () {
      expect(webStorageKey(StorageFiles.save), 'pocket-crown/rpg_save.json');
    });

    test('接頭辞を差し替えられる', () {
      expect(webStorageKey('rpg_save.json', prefix: 'my-rpg/'),
          'my-rpg/rpg_save.json');
    });
  });

  group('readWithLegacyKey', () {
    test('新しいキーがあればそれを読む', () {
      final store = {
        'pocket-crown/rpg_save.json': 'new',
        'rpg_save.json': 'old',
      };
      expect(readWithLegacyKey((k) => store[k], 'rpg_save.json'), 'new');
    });

    test('新しいキーが無ければ接頭辞なしの旧キーを読む', () {
      final store = {'rpg_save.json': 'old'};
      expect(readWithLegacyKey((k) => store[k], 'rpg_save.json'), 'old');
    });

    test('どちらも無ければ null', () {
      expect(readWithLegacyKey((k) => null, 'rpg_save.json'), isNull);
    });
  });
}
