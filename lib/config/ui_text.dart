import 'resources.dart';

// ================================================================
//  表示文字列の一元管理
//
//  【このファイルの目的】
//  ゲーム内メッセージ・UIラベルが各ファイルに散らばっていると、
//  文言の統一や修正に全ファイル横断の作業が必要になる。
//  ここに集約することで、文言変更をこのファイル1箇所で完結させる。
//
//  【運用ルール】
//  - UIやロジックに日本語の文字列リテラルを直接書かない。必ずここを参照する。
//  - 変数を埋め込む文言は static メソッドとして定義する
//    （呼び出し側で文字列連結を組み立てない）。
//
//  【リソースによる差し替え】
//  `assets/data/strings.json` で差し替えられる。
//
//  **メソッドの署名（引数の名前・型・数）はDart側に残している。**
//  そのため呼び出し側 `BattleStrings.attackLog(name, damage)` は
//  コンパイラに型検査される。JSONに書くのは本文だけ:
//      "battle.attackLog": "{attacker} のこうげき！  {damage} ダメージ！"
//  プレースホルダ名を間違えた場合は test/resource_template_test.dart が
//  検出する（実行時は置換されず `{typo}` がそのまま残り、赤帯に警告が出る）。
//
//  JSONが無い／キーが欠けている場合は、このファイルの既定値が使われる。
//
//  ※const ではないため、const式の中では使えない。
// ================================================================

/// アプリ全体・タイトル画面の文言。
class AppStrings {
  const AppStrings._();

  /// MaterialAppのtitle（ブラウザのタブ名等に使われる）
  static String get appTitle => Res.plain('app.appTitle', 'はじまりの草原');

  // タイトル画面
  static String get titleLogoPrefix => Res.plain('app.titleLogoPrefix', 'Pocket ');
  static String get titleLogoAccent => Res.plain('app.titleLogoAccent', 'Crown');
  static String get titleSubtitle =>
      Res.plain('app.titleSubtitle', '― A Tale Before the Scattering ―');
  static String get titleNewGame  => Res.plain('app.titleNewGame', 'ニューゲーム');
  static String get titleDemoPlay => Res.plain('app.titleDemoPlay', 'デモプレイ');
  static String get titleLoad     => Res.plain('app.titleLoad', 'ロード');
  static String get titleLoading  => Res.plain('app.titleLoading', 'ロード中…');
  static String get titleNoSaveData =>
      Res.plain('app.titleNoSaveData', 'セーブデータが ありません');

  // タイトル画面: サウンド設定
  static String get titleSettings => Res.plain('app.titleSettings', '設定');
  static String get settingsSound => Res.plain('app.settingsSound', 'サウンド');
  static String get settingsBgm   => Res.plain('app.settingsBgm', 'BGM');
  static String get settingsSe    => Res.plain('app.settingsSe', 'こうかおん');
  static String get settingsOn    => Res.plain('app.settingsOn', 'ON');
  static String get settingsOff   => Res.plain('app.settingsOff', 'OFF');
  static String get settingsClose => Res.plain('app.settingsClose', 'とじる');

  // ゲームオーバー画面
  static String get gameOverTitle  => Res.plain('app.gameOverTitle', 'GAME OVER');
  static String get gameOverPrompt =>
      Res.plain('app.gameOverPrompt', 'タップしてタイトルへ');

  /// ゲーム開始時の読み込み画面（loading_screen.dart）。末尾の「…」は画面側で動かす。
  static String get loading => Res.plain('app.loading', 'よみこみちゅう');
}

/// 戦闘関連の文言。
class BattleStrings {
  const BattleStrings._();

  // ── コマンドラベル ──
  static String get cmdAttack => Res.plain('battle.cmdAttack', '⚔ たたかう');
  static String get cmdMagic  => Res.plain('battle.cmdMagic', '✨ まほう');
  static String get cmdItem   => Res.plain('battle.cmdItem', '🎒 どうぐ');
  static String get cmdFlee   => Res.plain('battle.cmdFlee', '🏃 にげる');

  // ── 進行メッセージ ──
  static String enemyAppeared(String enemyName) =>
      Res.text('battle.enemyAppeared', {'enemy': enemyName},
          '{enemy} が あらわれた！');

  static String attackLog(String attackerName, int damage) =>
      Res.text('battle.attackLog', {'attacker': attackerName, 'damage': damage},
          '{attacker} のこうげき！  {damage} ダメージ！');

  static String defeated(String enemyName) =>
      Res.text('battle.defeated', {'enemy': enemyName}, '{enemy} を たおした！');

  static String reward(int exp, int gold) =>
      Res.text('battle.reward', {'exp': exp, 'gold': gold},
          '{exp} EXP と {gold} G をてにいれた！');

  static String playerDown(String playerName) =>
      Res.text('battle.playerDown', {'name': playerName},
          '{name} は たおれてしまった…');

  static String fleeSuccess(String playerName) =>
      Res.text('battle.fleeSuccess', {'name': playerName},
          '{name} は うまく にげだした！');

  static String get fleeFailed =>
      Res.plain('battle.fleeFailed', 'しかし まわりこまれてしまった！');
  static String get tapToClose => Res.plain('battle.tapToClose', 'タップでとじる');

  /// パーティ全員がEXPを受け取るため、誰が上がったのか分かるよう名前を入れる。
  static String levelUp(String memberName, int level) =>
      Res.text('battle.levelUp', {'name': memberName, 'level': level},
          '⭐ {name} の レベルが {level} に あがった！');

  // ── 複数人パーティ ──
  /// 誰のコマンド入力待ちかを示す見出し。
  static String turnOf(String memberName) =>
      Res.text('battle.turnOf', {'name': memberName}, '{name} の こうどう');

  /// 味方1人が戦闘不能になった（まだ全滅ではない）。
  static String memberDown(String memberName) =>
      Res.text('battle.memberDown', {'name': memberName}, '{name} は たおれた！');

  /// 味方を対象にする行動で選べるメンバーのラベル。
  static String allyOption(String name, int hp, int maxHp) =>
      Res.text('battle.allyOption', {'name': name, 'hp': hp, 'maxHp': maxHp},
          '{name}  {hp}/{maxHp}');

  // ── 状態異常 ──
  static String statusInflicted(String target, String status) =>
      Res.text('battle.statusInflicted', {'target': target, 'status': status},
          '{target} は {status} に なった！');

  static String statusExpired(String target, String status) =>
      Res.text('battle.statusExpired', {'target': target, 'status': status},
          '{target} の {status} が とけた！');

  static String statusCured(String target, String status) =>
      Res.text('battle.statusCured', {'target': target, 'status': status},
          '{target} の {status} が なおった！');

  static String poisonDamage(String target, int dmg) =>
      Res.text('battle.poisonDamage', {'target': target, 'damage': dmg},
          '{target} は どくで {damage} ダメージ！');

  static String paralyzed(String target) =>
      Res.text('battle.paralyzed', {'target': target},
          '{target} は しびれて うごけない！');

  static String get nothingHappened =>
      Res.plain('battle.nothingHappened', 'しかし なにも おこらなかった！');

  // ── まほう・どうぐ サブメニュー ──
  static String get back => Res.plain('battle.back', '◀ もどる');

  static String spellOption(String name, int mpCost) =>
      Res.text('battle.spellOption', {'name': name, 'mp': mpCost},
          '{name} (MP{mp})');

  static String itemOption(String name, int count) =>
      Res.text('battle.itemOption', {'name': name, 'count': count},
          '{name} ×{count}');

  /// 対象選択ボタンのラベル。同種が複数生存していれば「×N」を付ける。
  /// ※単数・複数で文の形が変わるため、テンプレートを2本に分けている
  /// （言語によって複数形の扱いが違うので、この分岐はデータ側に寄せられない）。
  static String targetOption(String name, int count) => count > 1
      ? Res.text('battle.targetOptionMulti', {'name': name, 'count': count},
          '{name} ×{count}')
      : Res.text('battle.targetOptionSingle', {'name': name}, '{name}');

  static String get notEnoughMp => Res.plain('battle.notEnoughMp', 'MPが たりない！');

  static String castSpell(String casterName, String spellName) =>
      Res.text('battle.castSpell', {'caster': casterName, 'spell': spellName},
          '{caster} は {spell}を となえた！');

  static String healLog(String targetName, int amount) =>
      Res.text('battle.healLog', {'target': targetName, 'amount': amount},
          '{target}のHPが {amount} かいふくした！');

  static String healMpLog(int amount) =>
      Res.text('battle.healMpLog', {'amount': amount},
          'MPが {amount} かいふくした！');

  static String useItem(String userName, String itemName) =>
      Res.text('battle.useItem', {'user': userName, 'item': itemName},
          '{user} は {item}を つかった！');

  // ── 決着表示 ──
  static String get resultLose =>
      Res.plain('battle.resultLose', 'ゲームオーバー（タップでとじる）');
  static String get resultFled =>
      Res.plain('battle.resultFled', 'にげきった（タップでとじる）');
}

/// フィールド画面の文言。
class FieldStrings {
  const FieldStrings._();

  static String get menuButton => Res.plain('field.menuButton', 'MENU');
  static String get healEffect =>
      Res.plain('field.healEffect', '✨ HP・MPかいふく！');
}

/// あそびかた（操作説明）の1項目。
class HowToPlaySection {
  final String icon;
  final String heading;
  final String body;

  const HowToPlaySection({
    required this.icon,
    required this.heading,
    required this.body,
  });
}

/// あそびかた（操作説明）の文言。ニューゲームの最初と、タイトルの「設定」・
/// メニューの「システム」から開く。
///
/// 項目は `howToPlay.sections` に `{"icon", "heading", "body"}` の配列で書く。
/// 件数は自由。配列が無い・空の時は下の既定の項目を使う。
class HowToPlayStrings {
  const HowToPlayStrings._();

  static String get title => Res.plain('howToPlay.title', '― あそびかた ―');
  /// タイトル・メニューに置く、説明を開くボタンの名前。
  static String get entry => Res.plain('howToPlay.entry', 'あそびかた');
  /// ニューゲームの最初に出した時の閉じるボタン。
  static String get start => Res.plain('howToPlay.start', 'はじめる');
  /// 見直しで開いた時の閉じるボタン。
  static String get close => Res.plain('howToPlay.close', 'とじる');

  static const List<HowToPlaySection> _defSections = [
    HowToPlaySection(
      icon: '🕹\u{FE0F}',
      heading: 'あるく',
      body: 'がめんを ドラッグ\n（PC：やじるしキー / WASD）',
    ),
    HowToPlaySection(
      icon: '💬',
      heading: 'はなす',
      body: 'ひとの ほうへ あるいて ぶつかる\nタップで つぎへ すすむ',
    ),
    HowToPlaySection(
      icon: '💧',
      heading: 'かいふく',
      body: 'みずべに むかって あるくと\nHP・MPが かいふくする',
    ),
    HowToPlaySection(
      icon: '🚪',
      heading: 'マップいどう',
      body: 'まちの いりぐちを ふむ',
    ),
    HowToPlaySection(
      icon: '⚔',
      heading: 'たたかい',
      body: 'みちの そとを あるくと てきが でる\nコマンドを タップして たたかう',
    ),
    HowToPlaySection(
      icon: '☰',
      heading: 'メニュー',
      body: 'みぎしたの MENU（PC：Esc）\nセーブは メニューの「システム」から',
    ),
  ];

  /// 説明の項目。見出しも本文も無い項目は飛ばす。
  static List<HowToPlaySection> get sections {
    final raw = Res.textMapList('howToPlay.sections');
    if (raw == null) return _defSections;
    final out = [
      for (final m in raw)
        if ((m['heading'] ?? '').isNotEmpty || (m['body'] ?? '').isNotEmpty)
          HowToPlaySection(
            icon: m['icon'] ?? '',
            heading: m['heading'] ?? '',
            body: m['body'] ?? '',
          ),
    ];
    return out.isEmpty ? _defSections : out;
  }
}

/// NPCとの会話・ショップ・宿屋・仲間加入・蘇生の文言。
class NpcStrings {
  const NpcStrings._();

  static String get next   => Res.plain('npc.next', 'つぎへ ▶');
  static String get close  => Res.plain('npc.close', 'とじる');
  static String get buy    => Res.plain('npc.buy', 'かう');
  static String get cancel => Res.plain('npc.cancel', 'やめる');

  // ── ショップ ──
  static String get shopTitle => Res.plain('npc.shopTitle', '― どうぐや ―');

  static String priceLabel(int price) =>
      Res.text('npc.priceLabel', {'price': price}, '{price} G');

  static String ownedLabel(int count) =>
      Res.text('npc.ownedLabel', {'count': count}, 'しょじ {count}');

  static String get equipped => Res.plain('npc.equipped', 'そうび可');

  static String boughtMsg(String itemName) =>
      Res.text('npc.boughtMsg', {'item': itemName}, '{item} を てにいれた！');

  static String get notEnoughGold =>
      Res.plain('npc.notEnoughGold', 'おかねが たりない！');

  // ── 購入確認 ──
  static String buyConfirm(String itemName, int price) =>
      Res.text('npc.buyConfirm', {'item': itemName, 'price': price},
          '{item} を {price} G で かいますか？');

  /// 装備は「購入＝即座に装備」という設計のため、今つけているものと
  /// 入れ替わることを購入前に知らせる。
  static String get buyEquipNote => Res.plain(
      'npc.buyEquipNote', '※いま そうびしている ものと いれかわります');

  // ── 宿屋 ──
  static String get innTitle => Res.plain('npc.innTitle', '― やどや ―');

  static String innPrompt(int cost) =>
      Res.text('npc.innPrompt', {'cost': cost},
          '{cost} G で やすんでいきますか？');

  static String get innYes => Res.plain('npc.innYes', 'とまる');
  static String get innRested =>
      Res.plain('npc.innRested', 'HPとMPが すっかり かいふくした！');

  // ── 仲間加入 ──
  static String get recruitTitle => Res.plain('npc.recruitTitle', '― なかま ―');

  static String recruitPrompt(String name) =>
      Res.text('npc.recruitPrompt', {'name': name},
          '{name} を なかまに しますか？');

  static String get recruitYes => Res.plain('npc.recruitYes', 'なかまに する');

  static String recruitJoined(String name) =>
      Res.text('npc.recruitJoined', {'name': name}, '{name} が なかまに なった！');

  static String get recruitPartyFull =>
      Res.plain('npc.recruitPartyFull', 'これいじょう なかまは ふやせない！');

  /// 既に仲間になっているキャラに再度「なかまにする」を試みた時。
  static String recruitAlready(String name) =>
      Res.text('npc.recruitAlready', {'name': name}, '{name} は すでに なかまだ。');

  // ── 蘇生 ──
  static String get reviveTitle =>
      Res.plain('npc.reviveTitle', '― いのりの ほこら ―');
  static String get revivePrompt => Res.plain('npc.revivePrompt',
      'たおれた なかまを いのりの ちからで\nよみがえらせますか？');
  static String get reviveYes => Res.plain('npc.reviveYes', 'いのる');
  static String get reviveDone =>
      Res.plain('npc.reviveDone', 'たおれていた なかまが めをさました！');
  static String get reviveNobody =>
      Res.plain('npc.reviveNobody', 'だれも たおれていないようだ。');
}

/// ポーズメニュー・ステータス・設定画面の文言。
class MenuStrings {
  const MenuStrings._();

  // ── 見出し ──
  static String get statusTitle   => Res.plain('menu.statusTitle', '― ステータス ―');
  static String get settingsTitle => Res.plain('menu.settingsTitle', '― 設定 ―');

  // ── メニュー項目（ラベルとアイコンは対で使う）──
  static String get itemContinue => Res.plain('menu.itemContinue', 'つづける');
  static String get itemParty    => Res.plain('menu.itemParty', 'パーティ');
  static String get itemMagic    => Res.plain('menu.itemMagic', 'まほう');
  static String get itemItems    => Res.plain('menu.itemItems', 'どうぐ');
  static String get itemSave     => Res.plain('menu.itemSave', 'セーブ');
  static String get itemLoad     => Res.plain('menu.itemLoad', 'ロード');
  static String get itemSettings => Res.plain('menu.itemSettings', '設定');
  static String get itemTitle    => Res.plain('menu.itemTitle', 'タイトルへ');
  static String get itemSystem   => Res.plain('menu.itemSystem', 'システム');
  static String get itemBack     => Res.plain('menu.itemBack', 'もどる');
  static String get ok           => Res.plain('menu.ok', 'OK');
  static String get cancel       => Res.plain('menu.cancel', 'キャンセル');

  static String get iconContinue => Res.plain('menu.iconContinue', '▶');
  static String get iconParty    => Res.plain('menu.iconParty', '👥');
  static String get iconMagic    => Res.plain('menu.iconMagic', '✨');
  static String get iconItems    => Res.plain('menu.iconItems', '🎒');
  static String get iconSave     => Res.plain('menu.iconSave', '💾');
  static String get iconLoad     => Res.plain('menu.iconLoad', '📂');
  static String get iconSettings => Res.plain('menu.iconSettings', '⚙');
  static String get iconTitle    => Res.plain('menu.iconTitle', '🏠');
  static String get iconSystem   => Res.plain('menu.iconSystem', '☰');
  static String get iconBack     => Res.plain('menu.iconBack', '◀');

  // ── システムメニュー ──
  static String get systemMenuTitle =>
      Res.plain('menu.systemMenuTitle', '― システム ―');
  static String get confirmTitleReturn => Res.plain('menu.confirmTitleReturn',
      'タイトルにもどりますか？\nセーブしていない\nすすみ具合は失われます');

  // ── まほう・どうぐ一覧 ──
  static String get partyTitle => Res.plain('menu.partyTitle', '― パーティ ―');
  static String get magicTitle => Res.plain('menu.magicTitle', '― まほう ―');
  static String get itemsTitle => Res.plain('menu.itemsTitle', '― どうぐ ―');
  static String get noMagicOwned =>
      Res.plain('menu.noMagicOwned', 'つかえる まほうが ありません');
  static String get noItemsOwned =>
      Res.plain('menu.noItemsOwned', 'どうぐを もっていません');

  static String mpCostLabel(int mp) =>
      Res.text('menu.mpCostLabel', {'mp': mp}, 'MP {mp}');
  static String itemCountLabel(int count) =>
      Res.text('menu.itemCountLabel', {'count': count}, '×{count}');

  // ── ダイアログ ──
  static String get saved      => Res.plain('menu.saved', 'セーブしました！');
  static String get saveFailed =>
      Res.plain('menu.saveFailed', 'セーブに しっぱいしました…');
  static String get loaded     => Res.plain('menu.loaded', 'ロードしました！');
  static String get noSaveData =>
      Res.plain('menu.noSaveData', 'セーブデータが\nありません');

  // ── キャラクターパネル ──
  static String get defaultPlayerName =>
      Res.plain('menu.defaultPlayerName', '主人公');

  static String levelLabel(int lv) =>
      Res.text('menu.levelLabel', {'level': lv}, 'LV {level}');
  static String goldLabel(int gold) =>
      Res.text('menu.goldLabel', {'gold': gold}, '💰 {gold} G');
  static String timeLabel(String time) =>
      Res.text('menu.timeLabel', {'time': time}, 'TIME {time}');

  // ── ステータス略称（キャラパネル）──
  static String get statHp  => Res.plain('menu.statHp', 'HP');
  static String get statMp  => Res.plain('menu.statMp', 'MP');
  static String get statAtk => Res.plain('menu.statAtk', 'ATK');
  static String get statDef => Res.plain('menu.statDef', 'DEF');
  static String get statSpd => Res.plain('menu.statSpd', 'SPD');
  static String get statExp => Res.plain('menu.statExp', 'EXP');

  // ── ステータス詳細（ステータス画面）──
  static String get detailMaxHp   => Res.plain('menu.detailMaxHp', 'さいだいHP');
  static String get detailMaxMp   => Res.plain('menu.detailMaxMp', 'さいだいMP');
  static String get detailAttack  => Res.plain('menu.detailAttack', 'こうげき');
  static String get detailDefense => Res.plain('menu.detailDefense', 'ぼうぎょ');
  static String get detailSpeed   => Res.plain('menu.detailSpeed', 'すばやさ');
  static String get detailExp     => Res.plain('menu.detailExp', 'けいけん');
  static String get detailGold    => Res.plain('menu.detailGold', 'おかね');

  static String goldValue(int gold) =>
      Res.text('menu.goldValue', {'gold': gold}, '{gold} G');

  // ── 装備 ──
  static String get equipTitle => Res.plain('menu.equipTitle', '― そうび ―');
  static String get equipNone  => Res.plain('menu.equipNone', 'なし');
  static String get iconWeapon => Res.plain('menu.iconWeapon', '⚔');
  static String get iconArmor  => Res.plain('menu.iconArmor', '🛡');

  static String equipBonusAtk(int v) =>
      Res.text('menu.equipBonusAtk', {'value': v}, '+{value} こうげき');
  static String equipBonusDef(int v) =>
      Res.text('menu.equipBonusDef', {'value': v}, '+{value} ぼうぎょ');

  static String get pickWeaponTitle =>
      Res.plain('menu.pickWeaponTitle', '― ぶきを えらぶ ―');
  static String get pickArmorTitle =>
      Res.plain('menu.pickArmorTitle', '― ぼうぐを えらぶ ―');

  // ── まほうのフィールド使用 ──
  /// フィールドでも使えるまほうに付けるマーク。
  static String get fieldUsableMark => Res.plain('menu.fieldUsableMark', '🚩');
  static String get pickTargetTitle =>
      Res.plain('menu.pickTargetTitle', '― たいしょうを えらぶ ―');

  // ── まほう・武器の対象範囲 ──
  /// targetScope/attackScopeがgroup（同じ種類の敵をまとめて狙う）のマーク。
  static String get groupTargetMark => Res.plain('menu.groupTargetMark', '👥');
  /// targetScope/attackScopeがall（敵全体を巻き込む）のマーク。
  static String get allTargetMark => Res.plain('menu.allTargetMark', '💥');

  // ※scope→マークの対応付けはui/pause_menu.dartの_targetScopeMark()で行う。
  // config層はgame/data/models.dart(TargetScope)をimportできないため
  // （依存ルール: config は他レイヤーをimportしない）。

  // ── 設定画面 ──
  static String get msgSpeedLabel => Res.plain('menu.msgSpeedLabel', 'メッセージ速度');
  static String get backToSettingsList =>
      Res.plain('menu.backToSettingsList', '◀ 設定一覧へ');

  /// メッセージ速度1〜5の表示名（kMsgSpeedMsのindexと対応）。
  static const Map<int, String> _defMsgSpeedNames = {
    1: '瞬間',
    2: '超速',
    3: '普通',
    4: '遅め',
    5: '最遅',
  };

  /// 速度レベルの表示名。`menu.msgSpeedName.3` のようなキーで個別に差し替えられる。
  static String msgSpeedName(int level) =>
      Res.plain('menu.msgSpeedName.$level', _defMsgSpeedNames[level] ?? '$level');

  /// 選択肢に出せる速度レベルの一覧。
  static List<int> get msgSpeedLevels => _defMsgSpeedNames.keys.toList();

  static String msgSpeedOption(int level, String name) =>
      Res.text('menu.msgSpeedOption', {'level': level, 'name': name},
          '{level}. {name}');

  static String get radioSelected   => Res.plain('menu.radioSelected', '● ');
  static String get radioUnselected => Res.plain('menu.radioUnselected', '○ ');
}
