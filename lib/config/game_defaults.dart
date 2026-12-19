/// ゲーム固有の「初期値」を集約する設定ファイル。
///
/// 【なぜ分けるか】
/// ゲーム固有のID（'hero' / 'bronze_sword' …）や初期ステータスは
/// 「差し替えられる側」に属するものなので、`game_state.dart` などの
/// エンジン側には書かず、config 層に置く。
///
/// 【他のconfigファイルとの役割分担】
/// tuning.dart が「見た目・操作感の調整値」、app_colors が「配色」、
/// ui_text が「文言」、asset_paths が「ファイル名」を引き受けるのに対し、
/// このファイルは **「ゲーム内容の初期値」** を引き受ける。
/// 新しい初期値をロジック側に直書きしないこと。
///
/// 【今後の方針】
/// ここの値も将来的には `assets/data/game.json` から読み込む形にし、
/// このクラスは「JSONが無い/項目が欠けている場合のフォールバック」にする想定。
/// そのため **const のまま**にしてあり、値を持つだけで振る舞いを持たない。
library;

/// 設定（メッセージ速度・BGM・効果音）の初期値。保存された設定が無い時に使う。
class SettingsDefaults {
  const SettingsDefaults._();

  /// メッセージ速度（1〜5。`kMsgSpeedMs` の添字）。
  static const int msgSpeed = 3;

  /// BGM・効果音は、遊ぶ人がタイトルの「設定」で ON にするまで鳴らさない。
  static const bool bgmEnabled = false;
  static const bool seEnabled  = false;
}

/// 主人公・仲間の初期状態。
class PartyDefaults {
  const PartyDefaults._();

  /// パーティ先頭（主人公）の characters.json でのキー。
  static const String heroCharId = 'hero';

  // ── 主人公の初期ステータス ──
  static const int heroMaxHp   = 120;
  static const int heroMaxMp   = 20;
  static const int heroAttack  = 22;
  static const int heroDefense = 8;
  static const int heroSpeed   = 12;

  /// 主人公の初期装備。
  static const String heroWeaponId = 'bronze_sword';
  static const String heroArmorId  = 'leather_armor';

  /// 主人公の初期どうぐ（id → 個数）。
  static const Map<String, int> heroInventory = {'herb': 3, 'mana_drop': 2};

  // ── 仲間の初期値 ──
  // characters.json に stats / equipWeapon / equipArmor があればそちらが優先され、
  // ここの値は定義が見つからなかった場合のフォールバックとして使われる。
  static const int allyMaxHp   = 95;
  static const int allyMaxMp   = 34;
  static const int allyAttack  = 18;
  static const int allyDefense = 7;
  static const int allySpeed   = 15;

  /// 仲間の既定装備（characters.json で未指定の場合）。
  static const String allyWeaponId = 'wooden_staff';
  static const String allyArmorId  = 'leather_armor';
}

/// デモプレイ用の初期状態。
/// 複数体エンカウント・グループ/全体攻撃などを、ゼロから育てずに
/// すぐ試せるようにするための値（RpgGame.startNewGame(demo: true)）。
class DemoDefaults {
  const DemoDefaults._();

  /// デモで最初から加入している仲間の charId。
  static const String allyCharId = 'ally';

  // ── デモの主人公 ──
  static const int heroMaxHp   = 220;
  static const int heroMaxMp   = 60;
  static const int heroAttack  = 42;
  static const int heroDefense = 22;
  static const int heroSpeed   = 20;
  static const int heroLevel   = 8;
  static const int heroGold    = 5000;

  /// グループ攻撃武器を最初から持たせて、範囲攻撃をすぐ試せるようにする。
  static const String heroWeaponId = 'battle_axe';
  static const String heroArmorId  = 'iron_armor';

  static const Map<String, int> heroInventory = {
    'herb': 5, 'mana_drop': 5, 'antidote': 3, 'cure_all': 2,
  };

  // ── デモの仲間 ──
  static const int allyMaxHp   = 160;
  static const int allyMaxMp   = 70;
  static const int allyAttack  = 30;
  static const int allyDefense = 16;
  static const int allySpeed   = 24;
  static const int allyLevel   = 8;

  /// 全体攻撃武器。グループ武器(battle_axe)との違いを比較できるようにしてある。
  static const String allyWeaponId = 'war_hammer';
  static const String allyArmorId  = 'iron_armor';
}
