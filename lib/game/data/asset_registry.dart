import 'dart:convert';
import 'dart:math';
import 'package:flame/components.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../config/asset_paths.dart';
import '../../config/tuning.dart';
import '../../debug/debug_overlay.dart';
import 'asset_loader.dart';
import 'models.dart';
import 'sprite_spec.dart';

/// 起動時に全アセット（JSON・画像）をロードして保持するシングルトン。
///
/// 【ロード順序の意図】
/// JSONを先に読み、そこからモンスタースプライトのファイル名を決める。
/// 敵の追加をJSON編集だけで完結させるため、この順序を維持すること
/// （敵のリストをコードに直書きすると、追加した敵のスプライトが読まれない）。
class AssetRegistry {
  AssetRegistry._();
  static final AssetRegistry instance = AssetRegistry._();

  final Map<String, CharacterDef> characters = {};
  final Map<String, EnemyDef>     enemies    = {};
  final Map<String, MapDef>       maps       = {};
  final Map<String, SpellDef>     spells     = {};
  final Map<String, ItemDef>      items      = {};
  final Map<String, EquipmentDef> equipment  = {};
  final Map<String, StatusEffectDef> statusEffects = {};

  /// キャラクタースプライトシート: 画像ファイル名 → 方向 → 歩行4フレーム。
  /// characters.json の各キャラの`sprite`を全て読み込む。
  /// ファイル名をキーにしているので、複数キャラが同じ画像を共有しても
  /// 読み込みは1回で済む。規格は sprite_spec.dart の HeroSheet 参照。
  final Map<String, Map<CharDir, List<Sprite>>> _charSheets = {};

  /// 1枚の絵（NPC の image、移動地点の image）: ファイル名 → 絵全体。
  final Map<String, Sprite> _objectSprites = {};

  /// monster: id → アニメ3フレーム
  final Map<String, List<Sprite>>  monsterSprites = {};

  /// 主人公(hero.png)のシート。読み込めていなければ空。
  /// キャラを問わない既定のスプライトとしても使う（下記フォールバック）。
  Map<CharDir, List<Sprite>> get heroSprites =>
      _charSheets[ImageAssets.hero] ?? const {};

  /// charId に対応するスプライトシートを返す。
  ///
  /// characters.json の `"sprite"` で指定されたファイルを使う。
  /// **未指定・ファイルが読めなかった場合は主人公のシートにフォールバックする**
  /// ので、仲間の絵がまだ用意できていなくても主人公の見た目で動く。
  /// 仲間ごとの絵を用意したら、characters.json の `"sprite"` を
  /// そのファイル名に書き換えるだけで反映される（コード変更不要）。
  /// マップ上の NPC の絵。人物はシートの下向き・静止のコマ、物は1枚の絵。
  /// 用意されていない・読めなかった時は null（呼び出し側が絵文字で描く）。
  /// heroSpritesFor と違い、主人公の絵にはフォールバックしない。
  Sprite? npcSprite(NpcDef npc) {
    final file = npc.sheetFile(characters);
    if (file != null) {
      final frames = _charSheets[file]?[CharDir.down];
      if (frames != null && frames.isNotEmpty) return frames.first;
    }
    return npc.image == null ? null : _objectSprites[npc.image];
  }

  /// 移動地点の目印の絵。無ければ null（何も描かない）。
  Sprite? warpSprite(WarpPoint warp) =>
      warp.image == null ? null : _objectSprites[warp.image];

  Map<CharDir, List<Sprite>> heroSpritesFor(String? charId) {
    final file = charId == null ? null : characters[charId]?.sprite;
    if (file != null) {
      final sheet = _charSheets[file];
      if (sheet != null) return sheet;
    }
    return heroSprites;
  }

  bool _loaded = false;

  Future<Map<String, dynamic>> _json(String path) async {
    final raw = await rootBundle.loadString(path);
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> loadAll() async {
    if (_loaded) return;

    // ── ① JSONデータ（画像より先に読む。理由はクラスコメント参照）──
    final cj = await _json(DataAssets.characters);
    for (final e in cj.entries) {
      final d = CharacterDef.fromJson(e.key, e.value as Map<String, dynamic>);
      characters[d.id] = d;
    }
    final ej = await _json(DataAssets.enemies);
    for (final e in ej.entries) {
      final d = EnemyDef.fromJson(e.key, e.value as Map<String, dynamic>);
      enemies[d.id] = d;
    }
    // 全マップを起動時に読み込む（DataAssets.mapIds に列挙されたもの）。
    for (final mapId in DataAssets.mapIds) {
      final md = MapDef.fromJson(await _json(DataAssets.mapPath(mapId)));
      maps[md.id] = md;
    }

    final sj = await _json(DataAssets.spells);
    for (final e in sj.entries) {
      final d = SpellDef.fromJson(e.key, e.value as Map<String, dynamic>);
      spells[d.id] = d;
    }
    final ij = await _json(DataAssets.items);
    for (final e in ij.entries) {
      final d = ItemDef.fromJson(e.key, e.value as Map<String, dynamic>);
      items[d.id] = d;
    }
    final eqj = await _json(DataAssets.equipment);
    for (final e in eqj.entries) {
      final d = EquipmentDef.fromJson(e.key, e.value as Map<String, dynamic>);
      equipment[d.id] = d;
    }
    final stj = await _json(DataAssets.statusEffects);
    for (final e in stj.entries) {
      final d = StatusEffectDef.fromJson(e.key, e.value as Map<String, dynamic>);
      statusEffects[d.id] = d;
    }

    // ── ② キャラクタースプライトシート ──
    // characters.json に出てくる sprite を全て読む（重複はSetで1回に畳む）。
    // hero.png はフォールバック先として必ず読む。
    // 1枚でも失敗した場合はそのファイルだけ欠落させ、全体のロードは続行する
    // （該当キャラは heroSpritesFor のフォールバックで主人公の絵になる）。
    // NPC の人物の絵（maps の npcs の `sprite`）も同じ規格なのでここで読む。
    final charSpriteFiles = <String>{
      ImageAssets.hero,
      ...characters.values.map((c) => c.sprite).whereType<String>(),
      ...maps.values.expand((m) => m.npcs).map((n) => n.sprite).whereType<String>(),
    };
    for (final file in charSpriteFiles) {
      final img = await loadImageOrNull(file, 'AssetRegistry');
      if (img == null) continue;
      final byDir = <CharDir, List<Sprite>>{};
      for (final dir in CharDir.values) {
        byDir[dir] = List.generate(HeroSheet.walkFrames, (col) {
          return Sprite(
            img,
            srcPosition: Vector2(
              (col * HeroSheet.cellSize).toDouble(),
              (dir.row * HeroSheet.cellSize).toDouble(),
            ),
            srcSize: Vector2.all(HeroSheet.cellSize.toDouble()),
          );
        });
      }
      _charSheets[file] = byDir;
    }

    // ── ②' NPC・移動地点の1枚の絵 ──
    // 失敗したファイルは欠落させ、その NPC は絵文字で描く（ロードは続行）。
    final objectFiles = <String>{
      ...maps.values.expand((m) => m.npcs).map((n) => n.image).whereType<String>(),
      ...maps.values.expand((m) => m.warps).map((w) => w.image).whereType<String>(),
    };
    for (final file in objectFiles) {
      final img = await loadImageOrNull(file, 'AssetRegistry');
      if (img == null) continue;
      _objectSprites[file] = Sprite(img);
    }

    // ── ③ 背景系画像のプリロード ──
    // TileMap/BattleBackgroundが個別にloadImageOrNullするが、
    // Flameのキャッシュに先に載せておくことで初回表示のもたつきを防ぐ。
    for (final file in ImageAssets.preload) {
      if (file == ImageAssets.hero) continue; // ②で処理済み
      await loadImageOrNull(file, 'AssetRegistry');
    }

    // ── ④ モンスタースプライト（enemies.jsonの内容から決まる）──
    // 3コマ×1行/64x64pxの正規化済みシート前提（sprite_spec.dart参照）。
    // 1体でも失敗した場合はそのモンスターだけ欠落させ、全体のロードは続行する。
    for (final def in enemies.values) {
      final file = def.sprite ?? ImageAssets.monster(def.id);
      final img = await loadImageOrNull(file, 'AssetRegistry');
      if (img == null) continue;
      monsterSprites[def.id] = List.generate(MonsterSheet.animFrames, (col) {
        return Sprite(
          img,
          srcPosition: Vector2((col * MonsterSheet.cellSize).toDouble(), 0),
          srcSize: Vector2.all(MonsterSheet.cellSize.toDouble()),
        );
      });
    }

    _loaded = true;
  }

  /// 出現重み(encounterWeight)に応じて敵を1体抽選する。
  /// pickEnemyGroupが「候補が1体も選べなかった」場合の最終フォールバックとしても使う。
  EnemyDef pickEnemy([Random? rng]) {
    final r     = rng ?? Random();
    final list  = enemies.values.toList();
    if (list.isEmpty) {
      // enemies.jsonが空、または読み込みに失敗している。
      // 呼び出し側で戦闘が組み立てられないため、原因が追えるようログを残す。
      showDebugError('AssetRegistry', 'enemies が空のため敵を抽選できない');
      throw StateError('No enemies loaded');
    }
    final total = list.fold<int>(0, (s, e) => s + e.encounterWeight);
    var roll    = r.nextInt(total);
    for (final e in list) {
      roll -= e.encounterWeight;
      if (roll < 0) return e;
    }
    return list.first;
  }

  /// マップの出現テーブル(MapDef.encounterTable)とEncounterTuningの
  /// サイズ予算に基づいて、1回のエンカウントで出す敵グループを生成する。
  ///
  /// アルゴリズム: 残り予算(sizeBudget)・残り枠(maxEnemyCount)がともに
  /// 残っている間、「サイズが残り予算以下の敵」だけを候補に重み付き抽選し、
  /// 追加する。候補が尽きたら終了。
  ///
  /// mapDef.encounterTable が空のマップ（未設定）は、全敵(enemies.json全体)
  /// からの抽選にフォールバックする（enemyの重みはencounterWeightを使う）。
  List<EnemyDef> pickEnemyGroup(MapDef mapDef, [Random? rng]) {
    final r = rng ?? Random();

    // 候補プール（enemyDef, weight）を作る。マップ専用テーブル優先。
    final pool = <(EnemyDef, int)>[];
    if (mapDef.encounterTable.isNotEmpty) {
      for (final entry in mapDef.encounterTable) {
        final def = enemies[entry.enemyId];
        if (def == null) {
          showDebugError('AssetRegistry',
              'encounterTableに未知のenemyId: ${entry.enemyId} (map=${mapDef.id})');
          continue;
        }
        pool.add((def, entry.weight));
      }
    } else {
      for (final def in enemies.values) {
        pool.add((def, def.encounterWeight));
      }
    }

    final result = <EnemyDef>[];
    int remaining = EncounterTuning.sizeBudget;
    int slots     = EncounterTuning.maxEnemyCount;

    while (slots > 0 && remaining > 0) {
      final candidates = pool.where((c) => c.$1.size <= remaining).toList();
      if (candidates.isEmpty) break;
      final total = candidates.fold<int>(0, (s, c) => s + c.$2);
      var roll = r.nextInt(total);
      EnemyDef? picked;
      for (final c in candidates) {
        roll -= c.$2;
        if (roll < 0) {
          picked = c.$1;
          break;
        }
      }
      picked ??= candidates.last.$1;
      result.add(picked);
      remaining -= picked.size;
      slots -= 1;

      // まだ枠・予算に余裕があっても、確率で群れをここで打ち切る。
      // これが無いとsize1の敵が続く限りbudget/slotsが必ず同時に0になり、
      // 「毎回ぴったり上限体数（か、golemだけ1体）」にしかならない
      // （EncounterTuning.groupContinueChance参照）。
      if (slots > 0 && remaining > 0 &&
          r.nextDouble() >= EncounterTuning.groupContinueChance) {
        break;
      }
    }

    if (result.isEmpty) {
      // 予算(sizeBudget)が全候補のsizeより小さい等、想定外の設定でも
      // 戦闘自体は必ず成立させるための保険。
      showDebugError('AssetRegistry',
          'pickEnemyGroupで1体も選べなかった(map=${mapDef.id})。pickEnemyにフォールバック');
      result.add(pickEnemy(r));
    }
    return _groupAdjacent(result);
  }

  /// 同じ種族(id)を隣接させて並べ直す。
  /// 抽選は候補プールから独立に行われるため、そのままだと
  /// goblin, wolf, goblin のように同種が離れて並ぶことがある。表示・対象選択が
  /// 「グループ」に見えるよう、生成直後（Combatant化する前）にまとめ直す。
  /// 敵の並び=表示スロット順という前提が他の複数箇所（battle_scene.dart等）に
  /// あるため、並び替えは必ずCombatant生成より前のこの時点で行うこと。
  List<EnemyDef> _groupAdjacent(List<EnemyDef> list) {
    final grouped = <EnemyDef>[];
    final seen = <String>{};
    for (final e in list) {
      if (!seen.add(e.id)) continue;
      grouped.addAll(list.where((x) => x.id == e.id));
    }
    return grouped;
  }
}
