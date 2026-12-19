import 'dart:ui';

import '../../config/app_colors.dart';
import '../../debug/debug_overlay.dart';

/// 16進カラー文字列 (#RRGGBB) を Color に変換するヘルパー。
Color _parseColor(String? hex, {Color fallback = AppColors.parseFallback}) {
  if (hex == null) return fallback;
  var h = hex.replaceFirst('#', '');
  if (h.length == 6) h = 'FF$h'; // アルファ補完
  final value = int.tryParse(h, radix: 16);
  return value == null ? fallback : Color(value);
}

/// 戦闘で使う基本ステータス。
class Stats {
  final int maxHp;
  final int attack;
  final int defense;
  final int speed;

  /// 最大MP。まほうを使わない敵は指定不要（0のまま）。
  final int maxMp;

  const Stats({
    required this.maxHp,
    required this.attack,
    required this.defense,
    required this.speed,
    this.maxMp = 0,
  });

  factory Stats.fromJson(Map<String, dynamic> json) => Stats(
        maxHp: json['maxHp'] as int,
        attack: json['attack'] as int,
        defense: json['defense'] as int,
        speed: json['speed'] as int,
        maxMp: (json['maxMp'] as int?) ?? 0,
      );
}

/// プレイヤー(キャラ)の定義。sprite が null なら color の矩形で描画される。
class CharacterDef {
  final String id;
  final String name;
  final String? sprite;
  final Color color;
  final double tileSize;
  final Stats stats;

  /// このキャラが使えるまほうのID一覧（spells.jsonのキー）。
  /// 空リストは「制限なし＝全まほうを使える」という意味
  /// （spellIds未設定のキャラが居ても壊れないように）。
  /// キャラごとに使えるまほうを分けたい場合はここに明示的に列挙すること。
  final List<String> spellIds;

  /// 仲間として加入した時の初期装備（equipment.jsonのキー）。
  /// 未指定(null)なら PlayerState.ally() 側の既定値
  /// （きのつえ／かわのよろい）になる。
  /// 力寄りの仲間に剣を持たせる等、キャラの役割に合った初期装備を
  /// characters.json だけで決められるようにするためのフィールド。
  final String? equipWeaponId;
  final String? equipArmorId;

  /// レベルアップ1回あたりのステータス伸び幅。
  /// characters.jsonの`"growth"`オブジェクトから読む。
  /// **未指定なら`GrowthDef.fallback`になる**ので、
  /// growthを書いていないキャラが居ても壊れない。
  /// 職業ごとに伸び方を変える（重戦士はHP/攻撃、神官はMP重視 等）ための土台。
  final GrowthDef growth;

  const CharacterDef({
    required this.id,
    required this.name,
    required this.sprite,
    required this.color,
    required this.tileSize,
    required this.stats,
    this.spellIds = const [],
    this.equipWeaponId,
    this.equipArmorId,
    this.growth = GrowthDef.fallback,
  });

  factory CharacterDef.fromJson(String id, Map<String, dynamic> json) =>
      CharacterDef(
        id: id,
        name: json['name'] as String,
        sprite: json['sprite'] as String?,
        color: _parseColor(json['color'] as String?),
        tileSize: (json['tileSize'] as num?)?.toDouble() ?? 16.0,
        stats: Stats.fromJson(json['stats'] as Map<String, dynamic>),
        spellIds: (json['spellIds'] as List<dynamic>? ?? [])
            .map((e) => e as String).toList(),
        equipWeaponId: json['equipWeapon'] as String?,
        equipArmorId:  json['equipArmor']  as String?,
        growth: GrowthDef.fromJson(json['growth'] as Map<String, dynamic>?),
      );
}

/// レベルアップ1回あたりの各ステータスの伸び幅。
/// `PlayerState.addExpAndCheckLevelUp()`が参照する。
class GrowthDef {
  final int maxHp;
  final int maxMp;
  final int attack;
  final int defense;
  final int speed;

  const GrowthDef({
    required this.maxHp,
    required this.maxMp,
    required this.attack,
    required this.defense,
    required this.speed,
  });

  /// growth未指定のキャラ用の、標準的な伸び幅。
  static const GrowthDef fallback =
      GrowthDef(maxHp: 8, maxMp: 2, attack: 2, defense: 1, speed: 1);

  factory GrowthDef.fromJson(Map<String, dynamic>? json) {
    if (json == null) return fallback;
    return GrowthDef(
      maxHp:   (json['maxHp']   as num?)?.toInt() ?? fallback.maxHp,
      maxMp:   (json['maxMp']   as num?)?.toInt() ?? fallback.maxMp,
      attack:  (json['attack']  as num?)?.toInt() ?? fallback.attack,
      defense: (json['defense'] as num?)?.toInt() ?? fallback.defense,
      speed:   (json['speed']   as num?)?.toInt() ?? fallback.speed,
    );
  }
}

/// 敵の定義。encounterWeight でエンカウント時の出現確率を調整する。
class EnemyDef {
  final String id;
  final String name;
  final String? sprite;
  final Color color;
  final double tileSize;
  final int encounterWeight;
  final Stats stats;
  final int expReward;
  final int goldReward;

  /// エンカウント時の群れ生成で消費する「サイズ」。
  /// 合計サイズが EncounterTuning.sizeBudget を超えない
  /// 範囲で複数体を組み合わせる（asset_registry.dart pickEnemyGroup参照）。
  /// 大型の敵ほど大きくして単独 or 少数構成にする。
  final int size;

  /// 属性（水・炎・土・風など）。現状は表示・データ上の分類のみで、
  /// ダメージ計算等のロジックには未接続（将来の弱点システム・
  /// マップごとの出やすさ調整の土台として先に用意している）。
  /// 未指定なら'none'。
  final String element;

  const EnemyDef({
    required this.id,
    required this.name,
    required this.sprite,
    required this.color,
    required this.tileSize,
    required this.encounterWeight,
    required this.stats,
    required this.expReward,
    required this.goldReward,
    this.size = 1,
    this.element = 'none',
  });

  factory EnemyDef.fromJson(String id, Map<String, dynamic> json) => EnemyDef(
        id: id,
        name: json['name'] as String,
        sprite: json['sprite'] as String?,
        color: _parseColor(json['color'] as String?),
        tileSize: (json['tileSize'] as num?)?.toDouble() ?? 16.0,
        encounterWeight: (json['encounterWeight'] as int?) ?? 1,
        stats: Stats.fromJson(json['stats'] as Map<String, dynamic>),
        expReward: (json['expReward'] as int?) ?? 0,
        goldReward: (json['goldReward'] as int?) ?? 0,
        size: (json['size'] as int?) ?? 1,
        element: (json['element'] as String?) ?? 'none',
      );
}

/// マップの出現テーブル1行分（マップJSON "encounterTable" の要素）。
/// マップごとに出やすい敵を変えるための仕組み。
/// 未指定のマップは asset_registry.dart 側で全敵からの抽選にフォールバックする。
class EncounterEntry {
  final String enemyId;
  final int weight;

  const EncounterEntry({required this.enemyId, required this.weight});

  factory EncounterEntry.fromJson(Map<String, dynamic> json) => EncounterEntry(
        enemyId: json['enemyId'] as String,
        weight: (json['weight'] as int?) ?? 1,
      );
}

/// 効果が誰に向かうか。
/// 対象を明示的なデータにしてあるので、UIの対象選択も
/// この1項目だけを見れば決まる。
enum EffectTarget {
  /// 敵。targetScope（単体/グループ/全体）が効く。
  enemy,
  /// 味方。誰に使うかを選べる。
  ally,
  /// 詠唱者自身。対象選択を挟まない。
  self,
}

EffectTarget _parseEffectTarget(String? s) => switch (s) {
      'ally' => EffectTarget.ally,
      'self' => EffectTarget.self,
      _      => EffectTarget.enemy,
    };

/// 原子的な効果の種類。
///
/// **リソース（JSON）側で組み合わせは自由に作れるが、ここに無い種類を
/// 作るにはエンジン側の実装が必要**という線引きにしている。
/// 新しい種類を足す時は、この enum と
/// `battle_system.dart` の `applyEffects()` の両方に実装を足すこと。
enum EffectType {
  /// 攻撃力に依存するダメージ（power = 倍率）
  damage,
  /// ステータスに依存しない固定ダメージ（amount）
  fixedDamage,
  /// HP回復（amount。実際の量は乱数で±15%変動する）
  heal,
  /// MP回復（amount。乱数なし）
  healMp,
  /// 状態異常・強化の付与（statusId）
  applyStatus,
  /// 状態異常の治療（statusId。未指定なら有害なものを全て）
  cureStatus,
  /// 与えたダメージのうち ratio を詠唱者が吸収する。
  /// ※同じ effects 配列内で先に damage / fixedDamage が居ることが前提。
  drainHp,
}

EffectType? _parseEffectType(String? s) => switch (s) {
      'damage'      => EffectType.damage,
      'fixedDamage' => EffectType.fixedDamage,
      'heal'        => EffectType.heal,
      'healMp'      => EffectType.healMp,
      'applyStatus' => EffectType.applyStatus,
      'cureStatus'  => EffectType.cureStatus,
      'drainHp'     => EffectType.drainHp,
      _             => null,
    };

/// 1つの効果。まほう・どうぐが共通で持つ。
class EffectSpec {
  final EffectType type;

  /// type=damage のときの攻撃力倍率。
  final double power;

  /// type=heal / healMp / fixedDamage のときの基準量。
  final int amount;

  /// type=drainHp のときの吸収割合（0.5なら与ダメージの半分）。
  final double ratio;

  /// 量のゆらぎ幅（0.15なら±15%）。0なら乱数なしで amount ちょうど。
  /// ※まほうの回復は乱数あり・どうぐは固定値、という使い分けを
  /// コードではなくデータ側で表現するための項目。
  final double variance;

  /// type=applyStatus / cureStatus のときの対象ID（status_effects.jsonのキー）。
  /// cureStatus で未指定なら「有害な状態異常を全て」を意味する。
  final String? statusId;

  const EffectSpec({
    required this.type,
    this.power = 1.0,
    this.amount = 0,
    this.ratio = 0.0,
    this.variance = 0.0,
    this.statusId,
  });

  /// 未知の type は null を返す（呼び出し側で読み飛ばし＋ログを出す）。
  /// 落とさないのは、リソース側のtypoでゲーム全体が起動不能になるのを
  /// 避けるため（ただし握りつぶさず、ログには必ず残す）。
  static EffectSpec? fromJson(Map<String, dynamic> json) {
    final type = _parseEffectType(json['type'] as String?);
    if (type == null) return null;
    return EffectSpec(
      type: type,
      power:  (json['power'] as num?)?.toDouble() ?? 1.0,
      amount: (json['amount'] as int?) ?? 0,
      ratio:  (json['ratio'] as num?)?.toDouble() ?? 0.0,
      variance: (json['variance'] as num?)?.toDouble() ?? 0.0,
      statusId: json['statusId'] as String?,
    );
  }

  /// JSONの effects 配列を読む。未知のtypeは読み飛ばしつつ警告する。
  static List<EffectSpec> listFromJson(Object? raw, String ownerId) {
    if (raw is! List) return const [];
    final out = <EffectSpec>[];
    for (final e in raw) {
      if (e is! Map<String, dynamic>) continue;
      final spec = EffectSpec.fromJson(e);
      if (spec == null) {
        showDebugError('EffectSpec',
            '$ownerId: 未知の効果 type="${e['type']}" を読み飛ばした');
        continue;
      }
      out.add(spec);
    }
    return out;
  }

  /// この効果がダメージを与えるものか（UIの演出分岐に使う）。
  bool get isDamaging =>
      type == EffectType.damage || type == EffectType.fixedDamage;

  /// この効果が回復するものか。
  bool get isHealing =>
      type == EffectType.heal || type == EffectType.healMp;
}

/// まほう・武器の攻撃が及ぶ範囲。
/// single=選んだ1体のみ／group=選んだ敵と同種の生存個体
/// 全員／all=生存している敵全員。SpellDef(まほう)とEquipmentDef(武器)の
/// 両方で使う共通の型（battle_system.dart resolveTargets参照）。
enum TargetScope { single, group, all }

TargetScope _parseTargetScope(String? s) => switch (s) {
      'group' => TargetScope.group,
      'all'   => TargetScope.all,
      _       => TargetScope.single,
    };

/// まほうを使える場面。
/// battleOnly=戦闘中のみ／fieldOnly=フィールドのみ／both=どちらでも。
enum SpellUsable { battleOnly, fieldOnly, both }

/// まほう・どうぐが共通で持つ「効果を運ぶもの」としての振る舞い。
/// まほうとどうぐは「MPを使うか」「所持数があるか」が
/// 違うだけで、効果の表現は同じでよいため共通化している。
mixin EffectCarrier {
  String get id;
  String get name;
  EffectTarget get target;
  List<EffectSpec> get effects;

  /// 敵を対象にするか。UIの対象選択はこれ1つで分岐できる。
  bool get targetsEnemy => target == EffectTarget.enemy;

  /// 味方を選ばせるか（self は選択を挟まない）。
  bool get targetsAlly  => target == EffectTarget.ally;

  /// ダメージを与える効果を含むか（攻撃演出・SEの分岐に使う）。
  bool get hasDamage  => effects.any((e) => e.isDamaging);

  /// 回復する効果を含むか（回復演出・SEの分岐に使う）。
  bool get hasHealing => effects.any((e) => e.isHealing);
}

/// まほうの定義（assets/data/spells.json）。
class SpellDef with EffectCarrier {
  @override final String id;
  @override final String name;
  @override final EffectTarget target;
  @override final List<EffectSpec> effects;

  final int mpCost;
  final SpellUsable usable;

  /// 効果が及ぶ範囲。target=enemy の時だけ意味を持つ。
  final TargetScope targetScope;

  final String description;

  const SpellDef({
    required this.id,
    required this.name,
    required this.mpCost,
    required this.target,
    required this.effects,
    this.usable = SpellUsable.battleOnly,
    this.targetScope = TargetScope.single,
    this.description = '',
  });

  bool get usableInField  => usable != SpellUsable.battleOnly;
  bool get usableInBattle => usable != SpellUsable.fieldOnly;

  factory SpellDef.fromJson(String id, Map<String, dynamic> json) => SpellDef(
        id: id,
        name: json['name'] as String,
        mpCost: json['mpCost'] as int,
        target: _parseEffectTarget(json['target'] as String?),
        effects: EffectSpec.listFromJson(json['effects'], id),
        usable: switch (json['usable'] as String? ?? 'battle') {
          'field' => SpellUsable.fieldOnly,
          'both'  => SpellUsable.both,
          _       => SpellUsable.battleOnly,
        },
        targetScope: _parseTargetScope(json['targetScope'] as String?),
        description: json['description'] as String? ?? '',
      );
}

/// どうぐの定義（assets/data/items.json）。
/// まほうと同じ target + effects の形で効果を表す。
class ItemDef with EffectCarrier {
  @override final String id;
  @override final String name;
  @override final EffectTarget target;
  @override final List<EffectSpec> effects;

  final String description;

  const ItemDef({
    required this.id,
    required this.name,
    required this.target,
    required this.effects,
    this.description = '',
  });

  factory ItemDef.fromJson(String id, Map<String, dynamic> json) => ItemDef(
        id: id,
        name: json['name'] as String,
        // どうぐは味方に使うのが既定（まほうと違い enemy を既定にしない）。
        target: _parseEffectTarget(json['target'] as String? ?? 'ally'),
        effects: EffectSpec.listFromJson(json['effects'], id),
        description: json['description'] as String? ?? '',
      );
}

/// 装備の部位。
enum EquipSlot { weapon, armor }

/// 装備の定義（assets/data/equipment.json）。
/// 効果（atkBonus/defBonus）自体は PlayerState.effectiveAttack/effectiveDefense
/// 経由で戦闘に反映される。
class EquipmentDef {
  final String id;
  final String name;
  final EquipSlot slot;
  final int atkBonus;
  final int defBonus;

  /// 通常攻撃(たたかう)が及ぶ範囲。slot=weaponの時のみ意味を持つ
  /// （armorは無視される）。
  final TargetScope attackScope;

  final String description;

  const EquipmentDef({
    required this.id,
    required this.name,
    required this.slot,
    this.atkBonus = 0,
    this.defBonus = 0,
    this.attackScope = TargetScope.single,
    this.description = '',
  });

  factory EquipmentDef.fromJson(String id, Map<String, dynamic> json) => EquipmentDef(
        id: id,
        name: json['name'] as String,
        slot: (json['slot'] as String) == 'armor' ? EquipSlot.armor : EquipSlot.weapon,
        atkBonus: (json['atkBonus'] as int?) ?? 0,
        defBonus: (json['defBonus'] as int?) ?? 0,
        attackScope: _parseTargetScope(json['attackScope'] as String?),
        description: json['description'] as String? ?? '',
      );
}

/// 状態異常・強化の種類。
/// 新しい種類を足す時はここに値を追加し、
/// battle_system.dart の効果適用箇所（_dmg のバフ反映・tickStatuses の
/// ターン経過処理）にも対応する分岐を必ず入れること。
enum StatusKind {
  /// 毎ターン一定ダメージ
  poison,
  /// 一定確率で行動不能
  paralysis,
  /// 攻撃力アップ／ダウン
  attackUp, attackDown,
  /// 防御力アップ／ダウン
  defenseUp, defenseDown,
}

/// 状態異常・強化の定義（assets/data/status_effects.json）。
class StatusEffectDef {
  final String id;
  final String name;
  final StatusKind kind;

  /// 継続ターン数の基準値。実際の継続ターン数はこの値を中心に
  /// ±durationVariance の範囲で乱数決定される（rollStatusDuration参照）。
  final int duration;

  /// 継続ターン数のゆらぎ幅（0なら乱数なしでdurationちょうど）。
  final int durationVariance;

  /// poison: 1ターンあたりのダメージ量／paralysis: 行動不能になる確率(%)。
  final int potency;

  /// attackUp/Down・defenseUp/Down 時の倍率（1.5なら1.5倍）。
  final double multiplier;

  final String icon;
  final String description;

  const StatusEffectDef({
    required this.id,
    required this.name,
    required this.kind,
    required this.duration,
    this.durationVariance = 0,
    this.potency = 0,
    this.multiplier = 1.0,
    this.icon = '',
    this.description = '',
  });

  /// 有害な状態異常か（どくけしそう等の「治療」対象になるか）。
  bool get isHarmful =>
      kind == StatusKind.poison ||
      kind == StatusKind.paralysis ||
      kind == StatusKind.attackDown ||
      kind == StatusKind.defenseDown;

  factory StatusEffectDef.fromJson(String id, Map<String, dynamic> json) =>
      StatusEffectDef(
        id: id,
        name: json['name'] as String,
        kind: switch (json['kind'] as String) {
          'paralysis'   => StatusKind.paralysis,
          'attackUp'    => StatusKind.attackUp,
          'attackDown'  => StatusKind.attackDown,
          'defenseUp'   => StatusKind.defenseUp,
          'defenseDown' => StatusKind.defenseDown,
          _             => StatusKind.poison,
        },
        duration: json['duration'] as int,
        durationVariance: (json['durationVariance'] as int?) ?? 0,
        potency: (json['potency'] as int?) ?? 0,
        multiplier: (json['multiplier'] as num?)?.toDouble() ?? 1.0,
        icon: json['icon'] as String? ?? '',
        description: json['description'] as String? ?? '',
      );
}

/// タイル1種類の定義。
class TileType {
  final String name;
  final Color color;
  final bool walkable;
  final bool encounter;

  /// 隣接してタップするとHPが全回復する地形か（水辺など）。
  /// ※タイルの「振る舞い」は本来こうしたフラグで持つべきで、
  /// タイル名の文字列比較で判定すべきではない。
  final bool heal;

  const TileType({
    required this.name,
    required this.color,
    required this.walkable,
    required this.encounter,
    this.heal = false,
  });

  factory TileType.fromJson(Map<String, dynamic> json) => TileType(
        name: json['name'] as String,
        color: _parseColor(json['color'] as String?),
        walkable: json['walkable'] as bool? ?? true,
        encounter: json['encounter'] as bool? ?? false,
        heal: json['heal'] as bool? ?? false,
      );
}

/// マップ間の移動地点（ワープポイント）。
/// マップJSONの "warps" 配列から読む。
class WarpPoint {
  /// このマップ上の座標（ここに乗ると発動）
  final int x;
  final int y;
  /// 移動先のマップID（DataAssets.mapPath でJSONパスに変換される）
  final String toMapId;
  /// 移動先での出現座標
  final int toX;
  final int toY;
  /// このマスに描く目印の画像（例: フィールド上の町）。assets/images/ からの
  /// ファイル名。省略すると何も描かない。1枚の絵をマスいっぱいに描く。
  final String? image;

  const WarpPoint({
    required this.x, required this.y,
    required this.toMapId, required this.toX, required this.toY,
    this.image,
  });

  factory WarpPoint.fromJson(Map<String, dynamic> j) => WarpPoint(
        x: j['x'] as int,
        y: j['y'] as int,
        toMapId: j['toMapId'] as String,
        toX: j['toX'] as int,
        toY: j['toY'] as int,
        image: j['image'] as String?,
      );
}

/// NPCの役割。
/// talk=会話のみ／shop=ショップを開く／inn=宿屋（HP/MP全回復。倒れた
/// メンバーもここで復帰する）。
/// recruit: 話しかけると仲間に加わる。
/// 加入済み・デモプレイで最初から居る場合はマップから消える
/// （RpgGame.isNpcActive()が判定する）。
/// revive: 倒れたメンバーだけを無料でHP全快にして復帰させる
/// 宿屋と違い生存メンバーのHP/MPには触れない、
/// フィールドに単体で置ける軽量な蘇生手段という位置づけ。
enum NpcRole { talk, shop, inn, recruit, revive }

/// マップ上に配置されるNPC。
/// マップJSONの "npcs" 配列から読む。
class NpcDef {
  final String id;
  final String name;
  final int x;
  final int y;
  final NpcRole role;
  /// 話しかけた時に順番に表示するセリフ。
  final List<String> dialogue;
  /// role=shop の時、売っている商品のID一覧（equipment.json / items.json のキー）。
  final List<String> shopItemIds;
  /// role=inn の時の宿泊料金。
  final int innCost;
  /// 絵が無い時に表示する絵文字。
  final String icon;

  /// 人物の絵。主人公と同じ形のシート（sprite_spec.dart の HeroSheet）の
  /// ファイル名で、下向きの静止のコマを描く。省略時、role=recruit なら
  /// 仲間になるキャラ（characters.json）の `sprite` を使う。
  final String? sprite;

  /// 物の絵（例: ほこら）。1枚の絵をマスいっぱいに描く。
  /// sprite も image も無い（読めない）時は icon の絵文字で描く。
  final String? image;

  /// role=recruit の時、仲間になるキャラのID（characters.jsonのキー）。
  /// このIDが既にパーティ（または預かり所）に居ればNPCは出現しない。
  final String? recruitCharId;

  const NpcDef({
    required this.id,
    required this.name,
    required this.x,
    required this.y,
    required this.role,
    this.dialogue = const [],
    this.shopItemIds = const [],
    this.innCost = 0,
    this.icon = '👤',
    this.recruitCharId,
    this.sprite,
    this.image,
  });

  factory NpcDef.fromJson(Map<String, dynamic> j) => NpcDef(
        id: j['id'] as String,
        name: j['name'] as String,
        x: j['x'] as int,
        y: j['y'] as int,
        role: switch (j['role'] as String? ?? 'talk') {
          'shop'    => NpcRole.shop,
          'inn'     => NpcRole.inn,
          'recruit' => NpcRole.recruit,
          'revive'  => NpcRole.revive,
          _         => NpcRole.talk,
        },
        dialogue: (j['dialogue'] as List<dynamic>? ?? [])
            .map((e) => e as String).toList(),
        shopItemIds: (j['shopItemIds'] as List<dynamic>? ?? [])
            .map((e) => e as String).toList(),
        innCost: (j['innCost'] as int?) ?? 0,
        icon: j['icon'] as String? ?? '👤',
        recruitCharId: j['recruitCharId'] as String?,
        sprite: j['sprite'] as String?,
        image: j['image'] as String?,
      );

  /// 人物の絵に使うシートのファイル名。[sprite] が無ければ、仲間になる
  /// キャラの絵（[characters] の `sprite`）。どちらも無ければ null。
  String? sheetFile(Map<String, CharacterDef> characters) =>
      sprite ?? (recruitCharId == null ? null : characters[recruitCharId]?.sprite);
}

/// 戦闘背景の種別。マップJSON "battleBg" から読む。
/// 現状はdungeon用のタイル素材が無いため、BattleSkyLayer/BattleGroundLayer側の
/// 分岐はあってもgrassと同じ見た目を描く（土台のみ）。素材ができたら
/// battle_background.dartのTODOコメント箇所を差し替える。
enum BattleBgType { grass, dungeon }

class MapDef {
  final String id;
  final String name;
  final double tileSize;
  final Map<int, TileType> tileTypes;
  final double encounterRate;
  final int spawnX;
  final int spawnY;
  final List<List<int>> grid;

  /// マップ間移動地点。
  final List<WarpPoint> warps;
  /// このマップに居るNPC。
  final List<NpcDef> npcs;
  /// このマップで出現しうる敵と重み。空ならグローバル（enemies.json全体）
  /// からの抽選にフォールバックする（asset_registry.dart pickEnemyGroup参照）。
  final List<EncounterEntry> encounterTable;
  /// このマップで戦闘に入った時の背景種別。
  /// マップJSON未指定ならgrass。実際の描画分岐はbattle_background.dartを参照
  /// （現状dungeonタイル素材が無いため、見た目はgrassと同じまま）。
  final BattleBgType battleBg;

  const MapDef({
    required this.id,
    required this.name,
    required this.tileSize,
    required this.tileTypes,
    required this.encounterRate,
    required this.spawnX,
    required this.spawnY,
    required this.grid,
    this.warps = const [],
    this.npcs = const [],
    this.encounterTable = const [],
    this.battleBg = BattleBgType.grass,
  });

  /// 指定座標にあるワープ地点（無ければnull）。
  WarpPoint? warpAt(int x, int y) {
    for (final w in warps) {
      if (w.x == x && w.y == y) return w;
    }
    return null;
  }

  /// 指定座標に居るNPC（無ければnull）。
  NpcDef? npcAt(int x, int y) {
    for (final n in npcs) {
      if (n.x == x && n.y == y) return n;
    }
    return null;
  }

  int get rows => grid.length;
  int get cols => grid.isEmpty ? 0 : grid[0].length;

  TileType? tileAt(int x, int y) {
    if (y < 0 || y >= rows || x < 0 || x >= cols) return null;
    return tileTypes[grid[y][x]];
  }

  factory MapDef.fromJson(Map<String, dynamic> json) {
    final types = <int, TileType>{};
    (json['tileTypes'] as Map<String, dynamic>).forEach((key, value) {
      types[int.parse(key)] =
          TileType.fromJson(value as Map<String, dynamic>);
    });
    final rawGrid = json['grid'] as List<dynamic>;
    final grid = rawGrid
        .map((row) => (row as List<dynamic>).map((e) => e as int).toList())
        .toList();
    final spawn = json['spawn'] as Map<String, dynamic>;
    return MapDef(
      id: json['id'] as String,
      name: json['name'] as String,
      tileSize: (json['tileSize'] as num?)?.toDouble() ?? 16.0,
      tileTypes: types,
      encounterRate: (json['encounterRate'] as num?)?.toDouble() ?? 0.1,
      spawnX: spawn['x'] as int,
      spawnY: spawn['y'] as int,
      grid: grid,
      warps: (json['warps'] as List<dynamic>? ?? [])
          .map((e) => WarpPoint.fromJson(e as Map<String, dynamic>)).toList(),
      npcs: (json['npcs'] as List<dynamic>? ?? [])
          .map((e) => NpcDef.fromJson(e as Map<String, dynamic>)).toList(),
      encounterTable: (json['encounterTable'] as List<dynamic>? ?? [])
          .map((e) => EncounterEntry.fromJson(e as Map<String, dynamic>)).toList(),
      battleBg: switch (json['battleBg'] as String? ?? 'grass') {
        'dungeon' => BattleBgType.dungeon,
        _         => BattleBgType.grass,
      },
    );
  }
}
