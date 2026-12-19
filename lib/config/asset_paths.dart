import 'resources.dart';

// ================================================================
//  アセットのファイル名・パスの一元管理
//
//  【このファイルの目的】
//  画像やJSONのファイル名がコード各所に文字列で散らばると、
//  ファイル名やディレクトリ構成を変えた時に修正漏れが起きる
//  （定数が複数ファイルにあると、片方だけ直して表示が壊れる）。
//
//  【運用ルール】
//  - 画像・JSONを読む時は必ずこのクラスの定数を使う。
//    コード中に 'xxx.png' のような文字列リテラルを直接書かない。
//  - 新しいアセットを追加する時は、まずここに定数を足してから参照する。
//  - Flameの画像ロードは pubspec.yaml の assets: に登録された
//    assets/images/ を基準にするため、imageディレクトリのprefixは付けない
//    （Flame.images.load('hero.png') が assets/images/hero.png を読む）。
//    一方 rootBundle で読むJSONはフルパスが必要なので data 側は
//    'assets/data/...' を含める。この非対称は Flame の仕様によるもの。
// ================================================================

/// 画像アセットのファイル名（Flame.images.load 用。assets/images/ からの相対）。
class ImageAssets {
  const ImageAssets._();

  /// 主人公スプライトシート（規格は sprite_spec.dart の HeroSheet 参照）
  static const String hero = 'hero.png';

  /// フィールド・戦闘地面のタイルセット（規格は tileset_spec.dart 参照）
  static const String tileset = 'tileset.png';

  /// 戦闘背景の雲チップ（4コマ横並び）
  static const String skyChip = 'sky_chip.png';

  /// 戦闘背景の遠景の山
  static const String mountain = 'mountain.png';

  /// モンスタースプライトのファイル名を組み立てる。
  /// 通常は enemies.json の sprite フィールドをそのまま使うため、
  /// このメソッドは sprite 未指定時のフォールバック用。
  static String monster(String key) => '$key.png';

  /// 起動時にプリロードする画像（モンスターはJSONから動的に決まるため含まない）。
  static const List<String> preload = [hero, tileset, skyChip, mountain];
}

/// JSONデータのパス（rootBundle 用。フルパスで指定する）。
class DataAssets {
  const DataAssets._();

  static const String characters = 'assets/data/characters.json';
  static const String enemies    = 'assets/data/enemies.json';
  static const String mapField01 = 'assets/data/map_field_01.json';

  /// 読み込む全マップのID一覧。
  /// マップは起動時に全て読み込む（マップ数が増えて重くなったら、
  /// 遷移時に都度読む方式へ変更する）。
  /// `assets/data/game.json` の `maps.ids` で差し替え可能。
  /// 新しいマップを追加する時は、assets/data/ に map_<id>.json を置き、
  /// game.json の `maps.ids` に id を足す（pubspec.yamlのassets:は
  /// ディレクトリ指定なので変更不要）。
  static const List<String> _defMapIds = ['field_01', 'town_01'];
  static List<String> get mapIds => Res.gameStringList('maps.ids', _defMapIds);

  /// ニューゲーム時の開始マップ。未指定なら mapIds の先頭。
  static String get startMapId =>
      Res.gameString('maps.start', mapIds.first);

  /// マップIDからJSONパスを組み立てる。
  static String mapPath(String mapId) => 'assets/data/map_$mapId.json';
  static const String spells     = 'assets/data/spells.json';
  static const String items      = 'assets/data/items.json';
  static const String equipment  = 'assets/data/equipment.json';
  static const String statusEffects = 'assets/data/status_effects.json';
}

/// BGM（ループ再生）のファイル名。audioplayers の AssetSource は
/// デフォルトで 'assets/' を自動で前置するため、ImageAssets同様
/// 'assets/'を含めないパスにする（audio_manager.dart参照）。
/// 同梱の素材は仮音（ffmpeg生成のサイン波）。同名ファイルを
/// 差し替えるだけで本番素材に置き換えられる。
class BgmAssets {
  const BgmAssets._();

  static const String title   = 'audio/bgm/bgm_title.mp3';
  static const String field   = 'audio/bgm/bgm_field.mp3';
  static const String town    = 'audio/bgm/bgm_town.mp3';
  static const String battle  = 'audio/bgm/bgm_battle.mp3';
  static const String victory = 'audio/bgm/jingle_victory.mp3';

  /// マップIDごとのフィールドBGM対応。未登録のマップは [fieldDefault] に
  /// フォールバックする（rpg_game.dart の _playFieldBgm 参照）。
  /// `assets/data/game.json` の `bgm.byMapId` で差し替え可能。
  static const Map<String, String> _defByMapId = {
    'field_01': field,
    'town_01': town,
  };
  static Map<String, String> get byMapId =>
      Res.gameStringMap('bgm.byMapId', _defByMapId);

  /// byMapId に無いマップで鳴らすBGM。
  static String get fieldDefault => Res.gameString('bgm.default', field);
}

/// SE（単発再生）のファイル名。同梱の素材は仮音。
/// BGMはmp3・SEはwavで統一しているため、拡張子がBgmAssetsと異なる点に注意。
class SeAssets {
  const SeAssets._();

  /// メニュー・選択肢決定音。GameButton(common_widgets.dart)から
  /// 一元的に鳴らすため、個別の画面からは直接参照しなくてよい。
  static const String confirm   = 'audio/se/se_confirm.wav';
  static const String attack    = 'audio/se/se_attack.wav';
  static const String heal      = 'audio/se/se_heal.wav';
  static const String levelUp   = 'audio/se/se_levelup.wav';
  static const String encounter = 'audio/se/se_encounter.wav';
}

/// セーブ・設定ファイルの名前（path_provider のドキュメントディレクトリ配下）。
class StorageFiles {
  const StorageFiles._();

  static const String save     = 'rpg_save.json';
  static const String settings = 'rpg_settings.json';

  /// Web版（localStorage）のキーに付ける接頭辞。
  /// 同じドメインに複数のゲームを置くとlocalStorageを共有するため、
  /// ゲームごとに名前空間を分ける。`assets/data/game.json` の
  /// `storage.webKeyPrefix` で差し替えられる（別のゲームを作る時は変えること）。
  static String get webKeyPrefix =>
      Res.gameString('storage.webKeyPrefix', _defWebKeyPrefix);
  static const String _defWebKeyPrefix = 'pocket-crown/';
}
