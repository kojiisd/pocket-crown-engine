import 'dart:convert';

import '../../config/asset_paths.dart';
import '../../config/game_defaults.dart';
import '../../config/ui_text.dart';
import 'asset_registry.dart';
import 'local_storage.dart';
import 'models.dart';

/// メッセージ速度: 1=瞬間 2=超高速 3=普通(デフォルト) 4=遅め 5=最遅
/// index0は未使用（レベル番号をそのまま添字にするため）。値は1文字あたりのms。
const List<int> kMsgSpeedMs = [0, 0, 3, 6, 20, 38];

class GameSettings {
  int msgSpeed;

  /// サウンドシステムのオンオフ設定。
  bool bgmEnabled;
  bool seEnabled;

  /// あそびかた（操作説明）を一度見たか。ニューゲームの最初に出すのは、この端末で初めての時だけ。
  bool howToPlaySeen;

  GameSettings({
    this.msgSpeed = SettingsDefaults.msgSpeed,
    this.bgmEnabled = SettingsDefaults.bgmEnabled,
    this.seEnabled = SettingsDefaults.seEnabled,
    this.howToPlaySeen = false,
  });

  Map<String, dynamic> toJson() => {
        'msgSpeed': msgSpeed,
        'bgmEnabled': bgmEnabled,
        'seEnabled': seEnabled,
        'howToPlaySeen': howToPlaySeen,
      };

  factory GameSettings.fromJson(Map<String, dynamic> j) => GameSettings(
        msgSpeed: ((j['msgSpeed'] as int?) ?? SettingsDefaults.msgSpeed).clamp(1, 5),
        bgmEnabled: (j['bgmEnabled'] as bool?) ?? SettingsDefaults.bgmEnabled,
        seEnabled: (j['seEnabled'] as bool?) ?? SettingsDefaults.seEnabled,
        howToPlaySeen: (j['howToPlaySeen'] as bool?) ?? false,
      );
}

/// 設定をJSONとして保存する（実体はlocal_storage.dart、プラットフォーム自動選択）。
class SettingsManager {
  static const _filename = StorageFiles.settings;

  static Future<void> save(GameSettings s) async {
    await writeLocalFile(_filename, jsonEncode(s.toJson()));
  }

  static Future<GameSettings> load() async {
    try {
      final raw = await readLocalFile(_filename);
      if (raw == null) return GameSettings();
      return GameSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return GameSettings();
    }
  }
}

class PlayerState {
  /// このメンバーがどのCharacterDef（characters.jsonのキー）かを表す。
  /// `name`ゲッターがここから名前を解決するので、
  /// フィールド・メニュー・戦闘のどこでも同じ名前が引ける。
  String charId;

  int hp;
  int maxHp;
  int mp;
  int maxMp;
  int attack;
  int defense;
  int speed;
  int exp;
  int gold;
  int level;
  int playTimeSec;

  /// 所持どうぐ（アイテムID → 所持数）。
  /// 0個になったアイテムもキーごと消さず0のまま残す
  /// （どうぐ一覧で「持っているが0」と「そもそも入手していない」を
  /// 区別する必要が出た場合に対応しやすくするため）。
  Map<String, int> inventory;

  /// 現在装備している武器・防具のID（未装備ならnull）。
  /// 入れ替えはポーズメニューのキャラ詳細画面から行う。
  String? equippedWeaponId;
  String? equippedArmorId;

  // ※初期値は config/game_defaults.dart（PartyDefaults）に集約している。
  // ゲーム内容に属する値なので、このファイル（エンジン側）には直書きしない。
  PlayerState({
    this.charId = PartyDefaults.heroCharId,
    this.hp = PartyDefaults.heroMaxHp,
    this.maxHp = PartyDefaults.heroMaxHp,
    this.mp = PartyDefaults.heroMaxMp,
    this.maxMp = PartyDefaults.heroMaxMp,
    this.attack = PartyDefaults.heroAttack,
    this.defense = PartyDefaults.heroDefense,
    this.speed = PartyDefaults.heroSpeed,
    this.exp = 0,
    this.gold = 0,
    this.level = 1,
    this.playTimeSec = 0,
    Map<String, int>? inventory,
    this.equippedWeaponId = PartyDefaults.heroWeaponId,
    this.equippedArmorId = PartyDefaults.heroArmorId,
  }) : inventory = inventory ?? Map.of(PartyDefaults.heroInventory);

  /// デモプレイ用の初期状態。ある程度レベル・装備・所持金が揃った状態から
  /// 始められるようにする（複数体エンカウント・グループ/全体攻撃などの
  /// 確認をゼロから育てずに試せるようにする用途）。
  /// battle_axe(グループ攻撃武器)を最初から装備させ、
  /// まほうもファイア以外を試せるよう十分なゴールドを持たせている。
  factory PlayerState.demo() => PlayerState(
        maxHp: DemoDefaults.heroMaxHp, hp: DemoDefaults.heroMaxHp,
        maxMp: DemoDefaults.heroMaxMp, mp: DemoDefaults.heroMaxMp,
        attack:  DemoDefaults.heroAttack,
        defense: DemoDefaults.heroDefense,
        speed:   DemoDefaults.heroSpeed,
        level: DemoDefaults.heroLevel, exp: 0,
        gold: DemoDefaults.heroGold,
        equippedWeaponId: DemoDefaults.heroWeaponId,
        equippedArmorId:  DemoDefaults.heroArmorId,
        inventory: Map.of(DemoDefaults.heroInventory),
      );

  /// 仲間キャラの初期状態を、characters.jsonの定義から組み立てる。
  /// 街のNPC(role=recruit)から加入する時と、
  /// デモプレイで最初から2人にする時の両方がこれを使う
  /// （2箇所で初期値がズレないよう1つにまとめている）。
  /// 初期装備は characters.json の"equipWeapon"/"equipArmor"で
  /// キャラごとに指定できる（未指定ならきのつえ／かわのよろい）。
  factory PlayerState.ally(String charId) {
    final def = AssetRegistry.instance.characters[charId];
    final s = def?.stats;
    return PlayerState(
      charId: charId,
      maxHp: s?.maxHp ?? PartyDefaults.allyMaxHp,
      hp:    s?.maxHp ?? PartyDefaults.allyMaxHp,
      maxMp: s?.maxMp ?? PartyDefaults.allyMaxMp,
      mp:    s?.maxMp ?? PartyDefaults.allyMaxMp,
      attack:  s?.attack  ?? PartyDefaults.allyAttack,
      defense: s?.defense ?? PartyDefaults.allyDefense,
      speed:   s?.speed   ?? PartyDefaults.allySpeed,
      level: 1, exp: 0,
      // ゴールド・どうぐはパーティ共有（先頭メンバーのものを使う）ため、
      // 仲間側は持たせない。詳細は RpgGame.party のコメントを参照。
      gold: 0,
      inventory: {},
      equippedWeaponId: def?.equipWeaponId ?? PartyDefaults.allyWeaponId,
      equippedArmorId:  def?.equipArmorId  ?? PartyDefaults.allyArmorId,
    );
  }

  /// デモプレイ用の仲間（複数人戦闘をすぐ試せるよう強化してある）。
  factory PlayerState.demoAlly(String charId) {
    final ps = PlayerState.ally(charId);
    ps.maxHp = DemoDefaults.allyMaxHp; ps.hp = DemoDefaults.allyMaxHp;
    ps.maxMp = DemoDefaults.allyMaxMp; ps.mp = DemoDefaults.allyMaxMp;
    ps.attack  = DemoDefaults.allyAttack;
    ps.defense = DemoDefaults.allyDefense;
    ps.speed   = DemoDefaults.allySpeed;
    ps.level   = DemoDefaults.allyLevel;
    ps.equippedWeaponId = DemoDefaults.allyWeaponId;
    ps.equippedArmorId  = DemoDefaults.allyArmorId;
    return ps;
  }

  double get hpRatio => (hp / maxHp).clamp(0.0, 1.0);
  double get mpRatio => maxMp == 0 ? 0 : (mp / maxMp).clamp(0.0, 1.0);

  /// characters.jsonから引いた表示名。定義が見つからない場合だけ既定名にする。
  String get name =>
      AssetRegistry.instance.characters[charId]?.name ?? MenuStrings.defaultPlayerName;

  /// 戦闘不能かどうか。パーティは複数人なので、
  /// 「行動できるか」「敵に狙われるか」の判定はすべてこれを見る。
  bool get isAlive => hp > 0;

  /// このメンバーのCharacterDef（スプライト等の描画情報を引くのに使う）。
  CharacterDef? get charDef => AssetRegistry.instance.characters[charId];

  /// このメンバーが使えるまほうの一覧。
  /// CharacterDef.spellIdsが空（未設定）なら
  /// 全まほうを返す。まほう一覧UI（pause_menu.dart）・戦闘中の詠唱メニュー
  /// （battle_overlay.dart）の両方がこれを通すので、キャラごとの使用可否が
  /// どちらの画面でもズレない。
  List<SpellDef> get knownSpells {
    final ids = charDef?.spellIds ?? const [];
    final all = AssetRegistry.instance.spells;
    if (ids.isEmpty) return all.values.toList();
    return ids.map((id) => all[id]).whereType<SpellDef>().toList();
  }

  /// 現在のステータス（装備込み）を戦闘用のStatsに変換する。
  /// RpgGame._startBattle()がパーティ全員分をここで作る。
  Stats toBattleStats() => Stats(
        maxHp:   maxHp,
        attack:  effectiveAttack,
        defense: effectiveDefense,
        speed:   speed,
        maxMp:   maxMp,
      );

  EquipmentDef? get equippedWeapon =>
      equippedWeaponId != null ? AssetRegistry.instance.equipment[equippedWeaponId] : null;
  EquipmentDef? get equippedArmor =>
      equippedArmorId != null ? AssetRegistry.instance.equipment[equippedArmorId] : null;

  /// 装備の攻撃力ボーナスを加味した実際の攻撃力。戦闘に使うのはこちら。
  int get effectiveAttack  => attack  + (equippedWeapon?.atkBonus ?? 0);
  /// 装備の防御力ボーナスを加味した実際の防御力。戦闘に使うのはこちら。
  int get effectiveDefense => defense + (equippedArmor?.defBonus ?? 0);

  /// 次のレベルに必要な累計経験値。
  /// シンプルな一次関数（20×レベル）。ちゃんとした
  /// 成長カーブが欲しくなったら、ここだけ差し替えれば済むようにしてある。
  int expToNextLevel() => 20 * level;

  /// EXPを加算し、必要な分だけレベルアップさせる（一度に複数レベル上がる
  /// ケースも考慮してwhileで回す）。
  /// 戻り値: 上がったレベル数（0ならレベルアップ無し）。呼び出し側は
  /// これを見て「レベルが上がった」演出を出すかどうかを判断する。
  int addExpAndCheckLevelUp(int amount) {
    exp += amount;
    int levelsGained = 0;
    // ステータス成長値はキャラごと（characters.jsonの"growth"）。
    // growth未指定のキャラは GrowthDef.fallback の値で成長する。
    final g = charDef?.growth ?? GrowthDef.fallback;
    while (exp >= expToNextLevel()) {
      exp -= expToNextLevel();
      level++;
      levelsGained++;
      maxHp += g.maxHp;
      maxMp += g.maxMp;
      attack += g.attack;
      defense += g.defense;
      speed += g.speed;
    }
    if (levelsGained > 0) {
      // レベルアップ時はHP/MPを全回復する（定番のRPG仕様）。
      hp = maxHp;
      mp = maxMp;
    }
    return levelsGained;
  }

  /// 所持数を取得（未所持なら0）。
  int itemCount(String itemId) => inventory[itemId] ?? 0;

  /// 所持数を1減らす（0未満にはしない）。
  void consumeItem(String itemId) {
    final cur = inventory[itemId] ?? 0;
    if (cur > 0) inventory[itemId] = cur - 1;
  }

  /// セーブデータのロード時に使う。既存のPlayerStateインスタンス（RpgGame等が
  /// 参照を持ち回している）はそのままに、中身だけ丸ごと差し替える。
  /// フィールドを個別に代入する形にしているのは、他所が保持している
  /// このインスタンスへの参照を壊さずに更新するため（参照を差し替えると
  /// 更新が反映されない箇所が出るリスクがある）。
  void copyFrom(PlayerState other) {
    charId = other.charId;
    hp = other.hp;
    maxHp = other.maxHp;
    mp = other.mp;
    maxMp = other.maxMp;
    attack = other.attack;
    defense = other.defense;
    speed = other.speed;
    exp = other.exp;
    gold = other.gold;
    level = other.level;
    playTimeSec = other.playTimeSec;
    inventory = Map<String, int>.from(other.inventory);
    equippedWeaponId = other.equippedWeaponId;
    equippedArmorId = other.equippedArmorId;
  }

  Map<String, dynamic> toJson() => {
        'charId': charId,
        'hp': hp, 'maxHp': maxHp, 'mp': mp, 'maxMp': maxMp, 'attack': attack,
        'defense': defense, 'speed': speed,
        'exp': exp, 'gold': gold, 'level': level,
        'playTimeSec': playTimeSec,
        'inventory': inventory,
        'equippedWeaponId': equippedWeaponId,
        'equippedArmorId': equippedArmorId,
      };

  factory PlayerState.fromJson(Map<String, dynamic> j) => PlayerState(
        // 1人分の形式（'ps'）のセーブデータには無いキーなので主人公扱いにする。
        charId:      j['charId']      as String? ?? PartyDefaults.heroCharId,
        hp:          j['hp']          as int? ?? PartyDefaults.heroMaxHp,
        maxHp:       j['maxHp']       as int? ?? PartyDefaults.heroMaxHp,
        mp:          j['mp']          as int? ?? PartyDefaults.heroMaxMp,
        maxMp:       j['maxMp']       as int? ?? PartyDefaults.heroMaxMp,
        attack:      j['attack']      as int? ?? PartyDefaults.heroAttack,
        defense:     j['defense']     as int? ?? PartyDefaults.heroDefense,
        speed:       j['speed']       as int? ?? PartyDefaults.heroSpeed,
        exp:         j['exp']         as int? ?? 0,
        gold:        j['gold']        as int? ?? 0,
        level:       j['level']       as int? ?? 1,
        playTimeSec: j['playTimeSec'] as int? ?? 0,
        inventory: (j['inventory'] as Map<String, dynamic>?)
            ?.map((k, v) => MapEntry(k, v as int)),
        // 装備のキーが無いセーブデータもあるので、
        // 無ければ初期装備にフォールバックする。
        // ※将来「装備を外す」操作を実装したら、そちらは明示的にnullを
        // 保存する形になるはずなので、この??フォールバックは見直しが必要。
        equippedWeaponId: (j['equippedWeaponId'] as String?) ?? PartyDefaults.heroWeaponId,
        equippedArmorId:  (j['equippedArmorId']  as String?) ?? PartyDefaults.heroArmorId,
      );
}

class SaveData {
  /// パーティ全員分の状態（先頭が主人公）。
  /// 旧形式のセーブデータ（'ps'キー1人分）も読めるようfromJsonで吸収している。
  final List<PlayerState> party;

  /// 預かり所のメンバー（`RpgGame.reserve`）。
  /// 旧形式のセーブデータには無いので、読み込み時は空にする。
  final List<PlayerState> reserve;

  /// 先頭メンバー（主人公）。ゴールド・どうぐなどパーティ共有の値は
  /// ここから読む。
  PlayerState get playerState => party.first;

  final int    gridX;
  final int    gridY;
  final String dir;
  final String savedAt;

  /// セーブ時にいたマップのID。
  /// 旧形式のセーブデータには無いので、
  /// 読み込み時は最初のマップ（field_01）にフォールバックする。
  final String mapId;

  const SaveData({
    required this.party,
    required this.gridX,
    required this.gridY,
    required this.dir,
    required this.savedAt,
    this.mapId = 'field_01',
    this.reserve = const [],
  });

  Map<String, dynamic> toJson() => {
        // 'ps'(1人分)は旧形式。読み込み側の後方互換のために残しつつ、
        // 実際の復元には'party'を使う。
        'ps': playerState.toJson(),
        'party': party.map((p) => p.toJson()).toList(),
        'reserve': reserve.map((p) => p.toJson()).toList(),
        'gx': gridX, 'gy': gridY, 'dir': dir,
        'mapId': mapId,
        'savedAt': savedAt,
      };

  factory SaveData.fromJson(Map<String, dynamic> j) {
    final rawParty = j['party'] as List<dynamic>?;
    final party = rawParty != null && rawParty.isNotEmpty
        ? rawParty
            .map((e) => PlayerState.fromJson(e as Map<String, dynamic>))
            .toList()
        // 'party' の無い、1人分の形式（'ps'）のセーブデータ。
        : [PlayerState.fromJson(j['ps'] as Map<String, dynamic>)];
    // 預かり所。旧形式のセーブデータにはキーが無いので空になる。
    final reserve = (j['reserve'] as List<dynamic>? ?? [])
        .map((e) => PlayerState.fromJson(e as Map<String, dynamic>))
        .toList();
    return SaveData(
      party:   party,
      reserve: reserve,
      gridX:   j['gx']      as int,
      gridY:   j['gy']      as int,
      dir:     j['dir']     as String? ?? 'down',
      mapId:   j['mapId']   as String? ?? 'field_01',
      savedAt: j['savedAt'] as String? ?? '',
    );
  }
}

/// セーブデータをJSONとして保存する（実体はlocal_storage.dart、プラットフォーム自動選択）。
/// shared_preferences 不使用（Android SDK 34 対応）。
class SaveManager {
  static const _filename = StorageFiles.save;

  /// 保存に失敗した場合はfalseを返す（呼び出し側でユーザーに通知できるように）。
  /// 例外をそのまま伝播させると、ボタンを押しても無反応に見えてしまう。
  static Future<bool> save(SaveData data) async {
    try {
      await writeLocalFile(_filename, jsonEncode(data.toJson()));
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<SaveData?> load() async {
    try {
      final raw = await readLocalFile(_filename);
      if (raw == null) return null;
      return SaveData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}
