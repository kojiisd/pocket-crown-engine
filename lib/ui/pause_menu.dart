import 'dart:math';

import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import '../config/app_colors.dart';
import '../config/ui_text.dart';
import '../debug/debug_overlay.dart';
import '../game/battle/battle_system.dart';
import '../game/data/asset_registry.dart';
import '../game/data/game_state.dart';
import '../game/data/models.dart';
import '../game/data/sprite_spec.dart';
import '../game/rpg_game.dart';
import 'common_widgets.dart';
import 'how_to_play.dart';

/// ポーズメニュー（全画面）。
///   開いた時点でパーティ一覧（1人1行、最大4人分のスペース）を表示。
///   一覧の各キャラをタップすると、そのキャラの詳細ステータスへ遷移する。
///   下段タブは パーティ／まほう／どうぐ／設定 の4つ。
class PauseMenu extends StatefulWidget {
  final RpgGame game;
  const PauseMenu({super.key, required this.game});

  @override
  State<PauseMenu> createState() => _PauseMenuState();
}

enum _PauseView { party, characterDetail, magic, items, settings }

/// 設定のカテゴリ。今後の設定項目追加時はここに値を足す。
enum _SettingsCategory { msgSpeed }

class _PauseMenuState extends State<PauseMenu> {
  _PauseView _view = _PauseView.party;
  /// パーティ一覧でタップされたキャラのインデックス（characterDetail表示用）。
  /// 今はパーティが1人のみなので常に0だが、将来の複数人対応を見込んで持たせている。
  int _selectedMember = 0;
  /// まほうタブで「誰のまほう一覧を見ているか」。
  /// キャラごとに使えるまほうが異なるため、_selectedMember（パーティ一覧→詳細画面遷移用）
  /// とは別に持つ。
  int _magicMember = 0;
  String? _dialog;
  final Random _rng = Random();
  /// 「システム」ボタンで開くセーブ/ロード/タイトルへの選択ポップアップ。
  bool _systemMenuOpen = false;
  bool _howToPlayOpen = false;
  /// 「タイトルへ」を選んだ時の確認ポップアップ。
  bool _confirmTitleReturn = false;
  /// 装備欄タップで開く選択ポップアップ（null=非表示）。
  EquipSlot? _equipPickerSlot;
  /// まほう・どうぐの対象選択ポップアップ（どちらか一方のみ非null）。
  SpellDef? _pendingSpell;
  ItemDef?  _pendingItem;
  /// 設定タブで今どのカテゴリを表示しているか（null=カテゴリ一覧）。
  _SettingsCategory? _settingsCategory;

  PlayerState get _ps => widget.game.playerState;
  /// 将来パーティが増えたら widget.game.party 側に追加していく想定
  /// （RpgGame.party参照。定義の重複を避けるためこちらでは持たない）。
  List<PlayerState> get _party => widget.game.party;

  void _showDialog(String msg) => setState(() => _dialog = msg);
  void _closeDialog()          => setState(() => _dialog = null);

  Future<void> _doSave() async {
    final ok = await SaveManager.save(SaveData(
      // パーティ全員分を保存する。
      party: _party,
      // 預かり所のメンバーも保存する。
      reserve: widget.game.reserve,
      gridX:   widget.game.playerGridX,
      gridY:   widget.game.playerGridY,
      dir:     'down',
      mapId:   widget.game.currentMapId,
      savedAt: DateTime.now().toLocal().toString().substring(0, 16),
    ));
    _showDialog(ok ? MenuStrings.saved : MenuStrings.saveFailed);
  }

  /// タイトル画面からのロードと同じ`startFromSave`を通す（先頭メンバーだけを
  /// 復元すると、仲間が現在のパーティのまま残ってしまう）。
  /// `startFromSave`→`_replaceParty`は先頭メンバーをcopyFromで中身だけ
  /// 差し替えるので、参照を持ち回している箇所にも影響しない。
  Future<void> _doLoad() async {
    final data = await SaveManager.load();
    if (data == null) { _showDialog(MenuStrings.noSaveData); return; }
    widget.game.startFromSave(data);
    setState(() {});
    _showDialog(MenuStrings.loaded);
  }

  String _timeStr() {
    final h = _ps.playTimeSec ~/ 3600;
    final m = (_ps.playTimeSec % 3600) ~/ 60;
    final s = _ps.playTimeSec % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    // SizedBox.expandが無いと、内側のStackがコンテンツサイズに縮んでしまい
    // 画面の一部にしか広がらない（実際に起きたバグ）。
    return SizedBox.expand(
      child: Material(
        color: AppColors.panelBottom,
        child: SafeArea(
          child: Stack(
            children: [
              _buildLayout(),
              if (_pendingSpell != null || _pendingItem != null) _buildTargetPicker(),
              if (_equipPickerSlot != null) _buildEquipPicker(),
              if (_systemMenuOpen) _buildSystemMenu(),
              if (_confirmTitleReturn) _buildTitleConfirm(),
              if (_dialog != null) _buildDialog(),
              if (_howToPlayOpen)
                HowToPlayPanel(
                  closeLabel: HowToPlayStrings.close,
                  onClose: () => setState(() => _howToPlayOpen = false),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLayout() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── メインエリア: 選択中セクションの内容（残りの高さをすべて使う） ──
          Expanded(child: _buildContentPanel()),
          const SizedBox(height: 8),
          // ── 下段: セクション切替・操作ボタン（グルーピング済み） ──
          _buildBottomNav(),
          const SizedBox(height: 6),
          _win(Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(MenuStrings.goldLabel(_ps.gold),
                style: TextStyle(color: AppColors.textAccent,
                                       fontSize: 12, fontWeight: FontWeight.bold)),
              Text(MenuStrings.timeLabel(_timeStr()),
                style: TextStyle(color: AppColors.textDim, fontSize: 12)),
            ],
          )),
        ],
      ),
    );
  }

  // ================================================================
  //  メインエリア: 選択中セクションの内容
  // ================================================================

  Widget _buildContentPanel() {
    return switch (_view) {
      _PauseView.party           => _buildPartyListPanel(),
      _PauseView.characterDetail => _buildCharacterDetailPanel(),
      _PauseView.magic           => _buildMagicPanel(),
      _PauseView.items           => _buildItemsPanel(),
      _PauseView.settings        => _buildSettingsPanel(),
    };
  }

  /// パーティ一覧（開いた時のデフォルト画面）。1人1行、最大4人分のスペース。
  /// 各行をタップするとそのキャラの詳細ステータスへ遷移する。
  Widget _buildPartyListPanel() {
    return _contentFrame(MenuStrings.partyTitle, [
      for (int i = 0; i < _party.length; i++) _partyListRow(i, _party[i]),
    ]);
  }

  Widget _partyListRow(int index, PlayerState ps) {
    return GestureDetector(
      onTap: () => setState(() {
        _selectedMember = index;
        _view = _PauseView.characterDetail;
      }),
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.panelTop,
          border: Border.all(color: AppColors.borderUnselected, width: 2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 48, height: 48,
              child: CustomPaint(painter: _SpritePainter(ps.charId)),
            ),
            const SizedBox(width: 10),
            // 名前・HP・MP（左半分。戦闘画面のバー幅に合わせて半幅に）
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        ps.name,
                        style: TextStyle(color: AppColors.textAccent,
                                               fontSize: 14, fontWeight: FontWeight.bold)),
                      const SizedBox(width: 8),
                      Text(MenuStrings.levelLabel(ps.level),
                        style: TextStyle(color: AppColors.textDim, fontSize: 11)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _statRow(MenuStrings.statHp, ps.hp, ps.maxHp),
                  const SizedBox(height: 3),
                  _statRow(MenuStrings.statMp, ps.mp, ps.maxMp),
                ],
              ),
            ),
            const SizedBox(width: 10),
            // 装備（右半分）
            Expanded(child: _equipmentMini(ps)),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, color: AppColors.textDim, size: 22),
          ],
        ),
      ),
    );
  }

  /// 装備の簡易表示（武器・防具アイコン＋名前）。パーティ一覧の右半分に使う。
  Widget _equipmentMini(PlayerState ps) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _equipMiniRow(MenuStrings.iconWeapon, ps.equippedWeapon?.name),
        const SizedBox(height: 3),
        _equipMiniRow(MenuStrings.iconArmor, ps.equippedArmor?.name),
      ],
    );
  }

  Widget _equipMiniRow(String icon, String? name) {
    return Row(
      children: [
        Text(icon, style: const TextStyle(fontSize: 12)),
        const SizedBox(width: 4),
        Expanded(
          child: Text(name ?? MenuStrings.equipNone,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: name != null ? AppColors.textPrimary : AppColors.textDim,
              fontSize: 11)),
        ),
      ],
    );
  }

  /// パーティ一覧のHP/MP表示。
  /// 数値のみ（バーは出さない）。戦闘中と違いメニューでは残量を一目で測る
  /// 必要が薄く、バーは情報量に対して場所を取りすぎるため。
  Widget _statRow(String label, int cur, int max) {
    return Row(
      children: [
        SizedBox(width: 24,
          child: Text(label,
            style: TextStyle(color: AppColors.textDim, fontSize: 10))),
        Text('$cur/$max',
          style: TextStyle(color: AppColors.textPrimary,
                                 fontSize: 12, fontWeight: FontWeight.bold)),
      ],
    );
  }

  /// パーティ一覧でタップされたキャラの詳細ステータス。
  Widget _buildCharacterDetailPanel() {
    final ps = _party[_selectedMember.clamp(0, _party.length - 1)];
    return _contentFrame(MenuStrings.statusTitle, [
      _detailRow(MenuStrings.detailMaxHp,   '${ps.maxHp}'),
      _detailRow(MenuStrings.detailMaxMp,   '${ps.maxMp}'),
      _detailRow(MenuStrings.detailAttack,  '${ps.effectiveAttack}'),
      _detailRow(MenuStrings.detailDefense, '${ps.effectiveDefense}'),
      _detailRow(MenuStrings.detailSpeed,   '${ps.speed}'),
      _detailRow(MenuStrings.detailExp,     '${ps.exp}'),
      _detailRow(MenuStrings.detailGold,    MenuStrings.goldValue(ps.gold)),
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: Text(MenuStrings.equipTitle,
          style: TextStyle(color: AppColors.textAccent,
                           fontSize: 12, fontWeight: FontWeight.bold)),
      ),
      _equipDetailRow(MenuStrings.iconWeapon, ps.equippedWeapon,
          bonusText: ps.equippedWeapon != null
              ? MenuStrings.equipBonusAtk(ps.equippedWeapon!.atkBonus) : null,
          onTap: () => setState(() => _equipPickerSlot = EquipSlot.weapon)),
      _equipDetailRow(MenuStrings.iconArmor, ps.equippedArmor,
          bonusText: ps.equippedArmor != null
              ? MenuStrings.equipBonusDef(ps.equippedArmor!.defBonus) : null,
          onTap: () => setState(() => _equipPickerSlot = EquipSlot.armor)),
    ]);
  }

  Widget _equipDetailRow(String icon, EquipmentDef? equip,
      {String? bonusText, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.panelTop,
        border: Border.all(color: AppColors.borderUnselected, width: 2),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Text(icon, style: const TextStyle(fontSize: 15)),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(equip?.name ?? MenuStrings.equipNone,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: equip != null ? AppColors.textPrimary : AppColors.textDim,
                      fontSize: 13, fontWeight: FontWeight.bold)),
                ),
                if (_equipMultiTargetMark(equip) != null) ...[
                  const SizedBox(width: 6),
                  Text(_equipMultiTargetMark(equip)!,
                    style: const TextStyle(fontSize: 12)),
                ],
              ],
            ),
          ),
          if (bonusText != null)
            Text(bonusText,
              style: TextStyle(color: AppColors.textAccent, fontSize: 12)),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right, color: AppColors.textDim, size: 18),
        ],
      ),
      ),
    );
  }

  /// 対象範囲(TargetScope)に対応するマーク。single＝マーク無し(null)。
  /// まほう・武器の両方がこの1箇所を通すので、表記がズレることはない。
  /// （config層は他レイヤーをimportしない依存ルールのため、
  ///   TargetScopeとの対応付けはUI側のここに置く）
  static String? _targetScopeMark(TargetScope scope) => switch (scope) {
        TargetScope.single => null,
        TargetScope.group  => MenuStrings.groupTargetMark,
        TargetScope.all    => MenuStrings.allTargetMark,
      };

  /// 武器の通常攻撃がgroup/all(複数体対象)の時にまほうと同じマークを返す。
  /// armorはattackScopeが意味を持たない（models.dart参照）
  /// ため対象外。
  String? _equipMultiTargetMark(EquipmentDef? equip) {
    if (equip == null || equip.slot != EquipSlot.weapon) return null;
    return _targetScopeMark(equip.attackScope);
  }

  /// まほう一覧の詠唱者（=今このタブで見ているメンバー）。
  /// キャラごとに使えるまほうが異なるため、
  /// パーティ一覧の_selectedMemberとは独立に持つ（_magicMember参照）。
  PlayerState get _caster => _party[_magicMember.clamp(0, _party.length - 1)];

  /// まほう一覧。行全体がタップ可能（使えないものは薄く表示、タップ無効）。
  /// フィールドでも使えるまほうにはタグを付ける。
  /// 表示するのは _caster.knownSpells（キャラごとに異なる習得まほう）。
  Widget _buildMagicPanel() {
    final spells = _caster.knownSpells;
    return _win(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(MenuStrings.magicTitle),
        // パーティが2人以上いる時だけ「誰のまほうを見るか」の選択を出す
        // （1人パーティでは選択UIを挟まない）。
        if (_party.length > 1) ...[
          _magicMemberSelector(),
          const SizedBox(height: 6),
        ],
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (spells.isEmpty)
                  _emptyNotice(MenuStrings.noMagicOwned)
                else
                  for (final s in spells)
                    _actionListRow(
                      title: s.name,
                      subtitle: s.description,
                      trailing: MenuStrings.mpCostLabel(s.mpCost),
                      enabled: s.usableInField && _caster.mp >= s.mpCost,
                      tag: _spellTag(s),
                      onTap: () => setState(() => _pendingSpell = s),
                    ),
              ],
            ),
          ),
        ),
      ],
    ));
  }

  /// 「誰のまほうを見るか」を切り替えるタブ行。パーティ人数分を均等幅で並べる。
  Widget _magicMemberSelector() {
    return Row(
      children: [
        for (int i = 0; i < _party.length; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _magicMember = i),
              behavior: HitTestBehavior.opaque,
              child: Container(
                margin: EdgeInsets.only(right: i == _party.length - 1 ? 0 : 6),
                padding: const EdgeInsets.symmetric(vertical: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: i == _magicMember ? AppColors.buttonTop : Colors.transparent,
                  border: Border.all(
                    color: i == _magicMember ? AppColors.border : AppColors.borderUnselected,
                    width: 2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(_party[i].name,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: i == _magicMember ? AppColors.textAccent : AppColors.textPrimary,
                    fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            ),
          ),
      ],
    );
  }

  /// まほう一覧行に付けるマークを組み立てる（フィールド使用可＋対象範囲）。
  /// 敵を対象にするまほうだけが対象範囲マークを持つ
  /// （回復・自己強化は範囲の概念が無いため付けない）。
  String? _spellTag(SpellDef s) {
    final scopeMark = s.targetsEnemy ? _targetScopeMark(s.targetScope) : null;
    final marks = [
      if (s.usableInField) MenuStrings.fieldUsableMark,
      if (scopeMark != null) scopeMark,
    ];
    return marks.isEmpty ? null : marks.join(' ');
  }

  /// どうぐ一覧。行全体がタップ可能。所持数0のものは薄く表示。
  Widget _buildItemsPanel() {
    final items = AssetRegistry.instance.items.values.toList();
    return _contentFrame(MenuStrings.itemsTitle, [
      if (items.isEmpty)
        _emptyNotice(MenuStrings.noItemsOwned)
      else
        for (final ItemDef i in items)
          _actionListRow(
            title: i.name,
            subtitle: i.description,
            trailing: MenuStrings.itemCountLabel(_ps.itemCount(i.id)),
            enabled: _ps.itemCount(i.id) > 0,
            tag: null, // どうぐは全てフィールドで使える前提のため専用タグは無し
            onTap: () => setState(() => _pendingItem = i),
          ),
    ]);
  }

  /// まほう・どうぐ共通の一覧行。タップで対象選択ポップアップを開く。
  Widget _actionListRow({
    required String title,
    required String subtitle,
    required String trailing,
    required bool enabled,
    required String? tag,
    required VoidCallback onTap,
  }) {
    final titleColor = enabled ? AppColors.textPrimary : AppColors.textDisabled;
    return GestureDetector(
      onTap: enabled ? onTap : null,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: enabled ? AppColors.panelTop : AppColors.panelTop.withValues(alpha: 0.5),
          border: Border.all(color: AppColors.borderUnselected, width: 2),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(children: [
                    Text(title,
                      style: TextStyle(color: titleColor,
                                       fontSize: 14, fontWeight: FontWeight.bold)),
                    if (tag != null) ...[
                      const SizedBox(width: 6),
                      // フィールドでも使えることを示すマーク（枠は付けず記号のみ）
                      Text(tag, style: const TextStyle(fontSize: 12)),
                    ],
                  ]),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(subtitle,
                      style: TextStyle(
                        color: enabled ? AppColors.textDim : AppColors.textDisabled,
                        fontSize: 11)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(trailing,
              style: TextStyle(
                color: enabled ? AppColors.textAccent : AppColors.textDisabled,
                fontSize: 13, fontWeight: FontWeight.bold)),
            if (enabled) ...[
              const SizedBox(width: 6),
              Icon(Icons.chevron_right, color: AppColors.textDim, size: 18),
            ],
          ],
        ),
      ),
    );
  }

  /// 設定は2階層構成にしている。
  /// 「設定」タブを押したらまず設定一覧（カテゴリのリスト）を見せ、
  /// 選んだカテゴリの中身を表示する。新しい設定項目を追加する時は
  /// _SettingsCategory に値を足し、_buildSettingsPanel() に一覧行を追加、
  /// 中身は _buildSettingsCategoryBody() に分岐を足す。
  Widget _buildSettingsPanel() {
    if (_settingsCategory == null) {
      return _contentFrame(MenuStrings.settingsTitle, [
        _settingsCategoryRow(MenuStrings.msgSpeedLabel,
            () => setState(() => _settingsCategory = _SettingsCategory.msgSpeed)),
        // 今後の設定項目はここに追加していく。
      ]);
    }
    return _contentFrame(MenuStrings.msgSpeedLabel, [
      GestureDetector(
        onTap: () => setState(() => _settingsCategory = null),
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(MenuStrings.backToSettingsList,
            style: TextStyle(color: AppColors.textDim, fontSize: 12)),
        ),
      ),
      ..._buildSettingsCategoryBody(),
    ]);
  }

  List<Widget> _buildSettingsCategoryBody() {
    switch (_settingsCategory!) {
      case _SettingsCategory.msgSpeed:
        // 速度の段数・表示名はリソース側で差し替え可能なため、
        // 件数を決め打ちせず MenuStrings から取る。
        return [
          for (final spd in MenuStrings.msgSpeedLevels)
            _speedOption(spd, MenuStrings.msgSpeedName(spd)),
        ];
    }
  }

  Widget _settingsCategoryRow(String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [AppColors.buttonTop, AppColors.buttonBottom],
          ),
          border: Border.all(color: AppColors.border, width: 2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(children: [
          Expanded(
            child: Text(label,
              style: TextStyle(color: AppColors.textPrimary,
                                     fontSize: 14, fontWeight: FontWeight.bold)),
          ),
          Icon(Icons.chevron_right, color: AppColors.textDim, size: 20),
        ]),
      ),
    );
  }

  /// メインエリアの共通枠。見出し＋スクロール可能な本体。
  Widget _contentFrame(String title, List<Widget> children) {
    return _win(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(title),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    ));
  }

  Widget _emptyNotice(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Text(text, textAlign: TextAlign.center,
      style: TextStyle(color: AppColors.textDim, fontSize: 13)),
  );

  Widget _speedOption(int spd, String label) {
    final selected = widget.game.settings.msgSpeed == spd;
    return GestureDetector(
      onTap: () async {
        setState(() => widget.game.settings.msgSpeed = spd);
        await SettingsManager.save(widget.game.settings);
      },
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? AppColors.buttonTop : Colors.transparent,
          border: Border.all(
            color: selected ? AppColors.border : AppColors.borderUnselected,
            width: 2,
          ),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(children: [
          Text(selected ? MenuStrings.radioSelected : MenuStrings.radioUnselected,
            style: TextStyle(color: AppColors.textAccent, fontSize: 15)),
          Text(MenuStrings.msgSpeedOption(spd, label),
            style: TextStyle(
              color: selected ? AppColors.textAccent : AppColors.textPrimary,
              fontSize: 14, fontWeight: FontWeight.bold)),
        ]),
      ),
    );
  }

  Widget _detailRow(String label, String value) => Container(
    margin: const EdgeInsets.symmetric(vertical: 3),
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: AppColors.borderFaint)),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: AppColors.textPrimary, fontSize: 14)),
        Text(value,  style: TextStyle(color: AppColors.textAccent, fontSize: 15,
                                             fontWeight: FontWeight.bold)),
      ],
    ),
  );

  Widget _sectionTitle(String t) => Container(
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(vertical: 10),
    margin: const EdgeInsets.only(bottom: 6),
    decoration: BoxDecoration(
      gradient: LinearGradient(colors: [AppColors.panelTop, AppColors.panelTitleMid, AppColors.panelTop]),
      border: Border(bottom: BorderSide(color: AppColors.border)),
    ),
    child: Text(t, style: TextStyle(color: AppColors.textAccent,
                                           fontSize: 13, letterSpacing: 2,
                                           fontWeight: FontWeight.bold)),
  );

  // ================================================================
  //  下段: セクション切替・操作ボタン
  // ================================================================

  /// 2グループに分けたタブ/操作バー。
  ///   1行目＝メインエリアの表示内容を切り替えるタブ（パーティ/まほう/どうぐ/設定）
  ///   2行目＝即座に実行される操作（つづける/セーブ/ロード/タイトルへ）
  /// ※「ステータス」は独立タブではなく、パーティ一覧の各キャラをタップして開く形にした。
  Widget _buildBottomNav() {
    return Column(
      children: [
        Row(children: [
          Expanded(child: _tabBtn(MenuStrings.iconParty, MenuStrings.itemParty, _PauseView.party)),
          const SizedBox(width: 6),
          Expanded(child: _tabBtn(MenuStrings.iconMagic, MenuStrings.itemMagic, _PauseView.magic)),
          const SizedBox(width: 6),
          Expanded(child: _tabBtn(MenuStrings.iconItems, MenuStrings.itemItems, _PauseView.items)),
          const SizedBox(width: 6),
          Expanded(child: _tabBtn(MenuStrings.iconSettings, MenuStrings.itemSettings, _PauseView.settings)),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: _actionBtn(MenuStrings.iconContinue, MenuStrings.itemContinue,
              () => widget.game.closePause())),
          const SizedBox(width: 6),
          // 右下は文脈で切り替わる: パーティ一覧＝システム(セーブ/ロード/タイトルへ)、
          // それ以外(まほう/どうぐ/設定/キャラ詳細)＝パーティ一覧へ「もどる」。
          Expanded(child: _view == _PauseView.party
              ? _actionBtn(MenuStrings.iconSystem, MenuStrings.itemSystem,
                  () => setState(() => _systemMenuOpen = true))
              : _actionBtn(MenuStrings.iconBack, MenuStrings.itemBack,
                  () => setState(() => _view = _PauseView.party))),
        ]),
      ],
    );
  }

  /// メインエリアの表示を切り替えるタブボタン（選択中はハイライト）。
  /// パーティタブは、characterDetail表示中でもハイライトされる
  /// （キャラ詳細もパーティの一部という位置づけのため）。
  Widget _tabBtn(String icon, String label, _PauseView view) {
    final selected = _view == view ||
        (view == _PauseView.party && _view == _PauseView.characterDetail);
    return GestureDetector(
      onTap: () => setState(() => _view = view),
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: selected
                ? [AppColors.buttonTop, AppColors.buttonBottom]
                : [AppColors.buttonDisabledTop, AppColors.buttonDisabledBottom],
          ),
          border: Border.all(
            color: selected ? AppColors.border : AppColors.borderUnselected, width: 2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(icon, style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 2),
            Text(label,
              style: TextStyle(
                color: selected ? AppColors.textPrimary : AppColors.textDim,
                fontSize: 10, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  /// 即座に実行される操作ボタン。
  Widget _actionBtn(String icon, String label, VoidCallback onTap,
      {bool danger = false}) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [AppColors.buttonTop, AppColors.buttonBottom],
          ),
          border: Border.all(
            color: danger ? AppColors.textDanger : AppColors.border, width: 2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(icon, style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 2),
            Text(label,
              style: TextStyle(
                color: danger ? AppColors.textDanger : AppColors.textPrimary,
                fontSize: 10, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Widget _bigButton(String label, VoidCallback onTap, {bool danger = false}) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [AppColors.buttonTop, AppColors.buttonBottom],
          ),
          border: Border.all(
            color: danger ? AppColors.textDanger : AppColors.border, width: 2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(label,
          style: TextStyle(
            color: danger ? AppColors.textDanger : AppColors.textPrimary,
            fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 1)),
      ),
    );
  }

  /// まほう・どうぐ使用時の対象選択ポップアップ。
  /// 1人しかいなくても選択肢は1つ出す（操作の流れを人数によらず揃えるため）。
  Widget _buildTargetPicker() {
    final isSpell = _pendingSpell != null;
    final title = isSpell ? _pendingSpell!.name : _pendingItem!.name;
    return GestureDetector(
      onTap: () => setState(() { _pendingSpell = null; _pendingItem = null; }),
      child: Container(
        color: Colors.black.withValues(alpha: 0.7),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: GestureDetector(
          onTap: () {},
          child: _win(Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('$title\n${MenuStrings.pickTargetTitle}',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textAccent,
                                       fontSize: 13, fontWeight: FontWeight.bold, height: 1.6)),
              const SizedBox(height: 12),
              for (final member in _party)
                GestureDetector(
                  onTap: () => isSpell
                      ? _applySpellTo(member, _pendingSpell!)
                      : _applyItemTo(member, _pendingItem!),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.buttonTop,
                      border: Border.all(color: AppColors.border, width: 2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            member.name,
                            style: TextStyle(color: AppColors.textPrimary,
                                                   fontSize: 14, fontWeight: FontWeight.bold)),
                        ),
                        Text('HP ${member.hp}/${member.maxHp}',
                          style: TextStyle(color: AppColors.textDim, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
            ],
          )),
        ),
      ),
    );
  }

  /// フィールドでまほうを対象に詠唱する（今のところ回復系のみ想定）。
  /// 効果量の乱数計算は戦闘中の詠唱と同じ rollEffectAmount を使う
  /// （片方だけ乱数の入れ忘れが起きないよう、計算式を1箇所に集約している）。
  /// MPは詠唱者（まほうタブで選択中のメンバー＝_caster）から消費する。
  void _applySpellTo(PlayerState target, SpellDef spell) {
    final caster = _caster;
    if (caster.mp < spell.mpCost) {
      setState(() { _pendingSpell = null; _pendingItem = null; });
      _showDialog(BattleStrings.notEnoughMp);
      return;
    }
    final logs = <String>[];
    setState(() {
      caster.mp = (caster.mp - spell.mpCost).clamp(0, caster.maxMp);
      _applyFieldEffects(spell, target, logs);
      _pendingSpell = null;
    });
    if (logs.isNotEmpty) _showDialog(logs.join('\n'));
  }

  /// フィールドで効果を適用する。
  ///
  /// ※戦闘中は `BattleSystem.applyEffects` が `Combatant` に対して行うが、
  /// フィールドには `Combatant` が存在せず `PlayerState` を直接触るため、
  /// ここだけ別実装になっている（将来的には1つにまとめたい）。
  ///
  /// フィールドで意味を持つのは回復系だけ。攻撃・状態異常の効果は
  /// そもそも `usableInField` が false のまほうにしか無いので、
  /// ここに来たら**握りつぶさずログに残す**。
  void _applyFieldEffects(
      EffectCarrier carrier, PlayerState target, List<String> logs) {
    for (final e in carrier.effects) {
      switch (e.type) {
        case EffectType.heal:
          final amount = rollEffectAmount(e.amount, _rng, e.variance);
          final before = target.hp;
          target.hp = (target.hp + amount).clamp(0, target.maxHp);
          logs.add(BattleStrings.healLog(target.name, target.hp - before));

        case EffectType.healMp:
          final amount = rollEffectAmount(e.amount, _rng, e.variance);
          target.mp = (target.mp + amount).clamp(0, target.maxMp);
          logs.add(BattleStrings.healMpLog(amount));

        case EffectType.cureStatus:
          // 状態異常は戦闘中のみ保持する設計（フィールドには持ち越さない）ため、
          // フィールドでの治療は現状「効果なし」。
          // 状態異常をフィールドへ持ち越す仕様にするなら、
          // PlayerState側にも状態異常リストを持たせる改修が必要。
          logs.add(BattleStrings.nothingHappened);

        case EffectType.damage:
        case EffectType.fixedDamage:
        case EffectType.applyStatus:
        case EffectType.drainHp:
          showDebugError('PauseMenu',
              '${carrier.id}: フィールドでは扱えない効果 ${e.type} を読み飛ばした');
      }
    }
  }

  /// どうぐを対象に使用する。所持数は共有インベントリ（_ps側）から減らす。
  void _applyItemTo(PlayerState target, ItemDef item) {
    if (_ps.itemCount(item.id) <= 0) {
      setState(() { _pendingSpell = null; _pendingItem = null; });
      return;
    }
    final logs = <String>[BattleStrings.useItem(_ps.name, item.name)];
    setState(() {
      _ps.consumeItem(item.id);
      _applyFieldEffects(item, target, logs);
      _pendingItem = null;
    });
    _showDialog(logs.join('\n'));
  }

  /// 装備欄タップから開く、その部位で選べる装備の一覧ポップアップ。
  /// 装備の所持リストを持たない設計のため、equipment.json内の該当部位の
  /// 装備を全て選択可能にしている。所持品として管理するようにしたら、
  /// 「所持している装備だけを表示する」形に絞り込む必要がある。
  Widget _buildEquipPicker() {
    final slot = _equipPickerSlot!;
    final options = AssetRegistry.instance.equipment.values
        .where((e) => e.slot == slot)
        .toList();
    final currentId = slot == EquipSlot.weapon ? _ps.equippedWeaponId : _ps.equippedArmorId;

    return GestureDetector(
      onTap: () => setState(() => _equipPickerSlot = null),
      child: Container(
        color: Colors.black.withValues(alpha: 0.7),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: GestureDetector(
          onTap: () {},
          child: _win(Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                slot == EquipSlot.weapon ? MenuStrings.pickWeaponTitle : MenuStrings.pickArmorTitle,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textAccent,
                                       fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 2)),
              const SizedBox(height: 12),
              for (final eq in options) _equipPickOption(eq, eq.id == currentId, slot),
            ],
          )),
        ),
      ),
    );
  }

  Widget _equipPickOption(EquipmentDef eq, bool selected, EquipSlot slot) {
    return GestureDetector(
      onTap: () {
        setState(() {
          if (slot == EquipSlot.weapon) {
            _ps.equippedWeaponId = eq.id;
          } else {
            _ps.equippedArmorId = eq.id;
          }
          _equipPickerSlot = null;
        });
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.buttonTop : Colors.transparent,
          border: Border.all(
            color: selected ? AppColors.border : AppColors.borderUnselected, width: 2),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Text(selected ? MenuStrings.radioSelected : MenuStrings.radioUnselected,
              style: TextStyle(color: AppColors.textAccent, fontSize: 13)),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(eq.name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? AppColors.textAccent : AppColors.textPrimary,
                        fontSize: 13, fontWeight: FontWeight.bold)),
                  ),
                  if (_equipMultiTargetMark(eq) != null) ...[
                    const SizedBox(width: 6),
                    Text(_equipMultiTargetMark(eq)!,
                      style: const TextStyle(fontSize: 12)),
                  ],
                ],
              ),
            ),
            Text(
              slot == EquipSlot.weapon
                  ? MenuStrings.equipBonusAtk(eq.atkBonus)
                  : MenuStrings.equipBonusDef(eq.defBonus),
              style: TextStyle(color: AppColors.textDim, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  /// 「システム」ボタンから開く、セーブ/ロード/タイトルへの選択ポップアップ。
  Widget _buildSystemMenu() {
    return GestureDetector(
      onTap: () => setState(() => _systemMenuOpen = false), // 外側タップで閉じる
      child: Container(
        color: Colors.black.withValues(alpha: 0.7),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: GestureDetector(
          onTap: () {}, // 中身タップでは閉じないよう伝播を止める
          child: _win(Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(MenuStrings.systemMenuTitle, textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textAccent,
                                 fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 2)),
              const SizedBox(height: 14),
              _bigButton(MenuStrings.itemSave, () {
                setState(() => _systemMenuOpen = false);
                _doSave();
              }),
              const SizedBox(height: 8),
              _bigButton(MenuStrings.itemLoad, () {
                setState(() => _systemMenuOpen = false);
                _doLoad();
              }),
              const SizedBox(height: 8),
              _bigButton(HowToPlayStrings.entry, () {
                setState(() { _systemMenuOpen = false; _howToPlayOpen = true; });
              }),
              const SizedBox(height: 8),
              _bigButton(MenuStrings.itemTitle, () {
                setState(() { _systemMenuOpen = false; _confirmTitleReturn = true; });
              }, danger: true),
            ],
          )),
        ),
      ),
    );
  }

  /// 「タイトルへ」確認ポップアップ。セーブしていない進行状況が失われる旨を警告する。
  Widget _buildTitleConfirm() {
    return GestureDetector(
      onTap: () => setState(() => _confirmTitleReturn = false),
      child: Container(
        color: Colors.black.withValues(alpha: 0.7),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: GestureDetector(
          onTap: () {},
          child: _win(Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(MenuStrings.confirmTitleReturn,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textPrimary,
                                 fontSize: 14, fontWeight: FontWeight.bold, height: 1.5)),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(child: _bigButton(MenuStrings.cancel,
                    () => setState(() => _confirmTitleReturn = false))),
                const SizedBox(width: 10),
                Expanded(child: _bigButton(MenuStrings.itemTitle,
                    () => widget.game.returnToTitleDirectly(), danger: true)),
              ]),
            ],
          )),
        ),
      ),
    );
  }

  Widget _buildDialog() {
    return GestureDetector(
      onTap: _closeDialog,
      child: Container(
        color: Colors.black.withValues(alpha: 0.7),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: _win(Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_dialog!,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textPrimary,
                                     fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 18),
            SizedBox(width: 140, child: _bigButton(MenuStrings.ok, _closeDialog)),
          ],
        )),
      ),
    );
  }

  /// 見た目の実装は`common_widgets.dart`の`GamePanel`に集約している。
  Widget _win(Widget child) => GamePanel(child: child);
}

/// メニュー画面でメンバーのスプライトを描画するPainter。
/// 該当キャラの絵が無ければ主人公の絵にフォールバックする。
class _SpritePainter extends CustomPainter {
  final String? charId;
  const _SpritePainter(this.charId);

  @override
  void paint(Canvas canvas, Size size) {
    final sprites = AssetRegistry.instance.heroSpritesFor(charId)[CharDir.down];
    if (sprites == null || sprites.isEmpty) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, size.height),
        Paint()..color = AppColors.spriteFallback,
      );
      return;
    }
    sprites[0].render(canvas,
      position: Vector2.zero(),
      size: Vector2(size.width, size.height),
    );
  }

  @override
  bool shouldRepaint(_SpritePainter old) => old.charId != charId;
}
