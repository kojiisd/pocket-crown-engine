import 'package:flame/components.dart' show Anchor, Sprite;
import 'package:flame/widgets.dart' show SpriteWidget;
import 'package:flutter/material.dart';

import '../config/app_colors.dart';
import '../config/tuning.dart';
import '../config/ui_text.dart';
import '../game/data/asset_registry.dart';
import '../game/data/models.dart';
import '../game/rpg_game.dart';
import 'common_widgets.dart';

/// NPCに話しかけた時のオーバーレイ。
/// 役割（NpcRole）に応じて 会話のみ／ショップ／宿屋／仲間加入／蘇生 の
/// 画面を出す。
///
/// 【流れ】
///   1. まず dialogue のセリフを順番に表示（タップで次へ）
///   2. セリフを出し切ったら、role に応じて
///      - talk    : そのまま閉じる
///      - shop    : 商品一覧を表示
///      - inn     : 宿泊するかの確認を表示
///      - recruit : 仲間にするかの確認を表示
///      - revive  : 倒れたメンバーを蘇生するかの確認を表示
///
/// 【商品の解決について】
/// shopItemIds は items.json と equipment.json の両方のキーを受け付ける。
/// どちらに属するかはIDで自動判別する（_resolveShopEntry参照）。
class NpcOverlay extends StatefulWidget {
  final RpgGame game;
  const NpcOverlay({super.key, required this.game});

  @override
  State<NpcOverlay> createState() => _NpcOverlayState();
}

class _NpcOverlayState extends State<NpcOverlay> {
  int _dialogueIndex = 0;
  /// セリフを出し切ったか（ショップ・宿屋の本体を出す条件）
  bool _dialogueDone = false;
  /// 一時的に表示する通知メッセージ（購入結果など）
  String? _notice;

  /// 実行が確定して「閉じ待ち」に入った状態。
  /// 加入・宿泊・蘇生はいずれも「実行 → 通知を1.6秒表示 → closeNpc」という
  /// 流れで、その1.6秒の間に確認ボタンが生きていると二度押しできてしまう
  /// （加入済みの相手に再度「なかまにする」が押せる／宿代が二重に引かれる）。
  /// ハンドラ側のガードと確認UIの非表示の両方をこのフラグ1つで賄う。
  bool _closing = false;

  /// 購入確認中の商品（null = 確認していない）。
  /// 商品をタップしただけでは購入せず、確認を挟む。
  _ShopEntry? _pendingBuy;

  NpcDef get _npc => widget.game.activeNpc!;

  /// 実行結果を通知したうえで、少し待ってから閉じる共通処理。
  /// `_closing` を立てるので、待っている間に確認ボタンを押し直せない。
  void _finishWithNotice(String msg) {
    setState(() => _closing = true);
    _showNotice(msg);
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) widget.game.closeNpc();
    });
  }

  void _advanceDialogue() {
    if (_dialogueIndex < _npc.dialogue.length - 1) {
      setState(() => _dialogueIndex++);
      return;
    }
    // セリフ終了。talkならそのまま閉じる、それ以外は本体画面へ。
    if (_npc.role == NpcRole.talk) {
      widget.game.closeNpc();
    } else {
      setState(() => _dialogueDone = true);
    }
  }

  void _showNotice(String msg) {
    setState(() => _notice = msg);
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: Material(
        color: Colors.black.withValues(alpha: 0.75),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (_notice != null) ...[
                  _win(Text(_notice!, textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textAccent,
                                           fontSize: 14, fontWeight: FontWeight.bold))),
                  const SizedBox(height: 8),
                ],
                if (!_dialogueDone)
                  _buildDialogue()
                else if (_npc.role == NpcRole.shop)
                  Expanded(child: _buildShop())
                else if (_npc.role == NpcRole.recruit)
                  _buildRecruit()
                else if (_npc.role == NpcRole.revive)
                  _buildRevive()
                else
                  _buildInn(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── 会話 ──
  Widget _buildDialogue() {
    final line = _npc.dialogue.isEmpty ? '…' : _npc.dialogue[_dialogueIndex];
    final isLast = _dialogueIndex >= _npc.dialogue.length - 1;
    return GestureDetector(
      onTap: _advanceDialogue,
      behavior: HitTestBehavior.opaque,
      child: _win(Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NpcPortrait(
            sprite: AssetRegistry.instance.npcSprite(_npc),
            icon: _npc.icon,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_npc.name,
                  style: TextStyle(color: AppColors.textAccent,
                                         fontSize: 13, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SizedBox(
                  height: NpcDialogTuning.textHeight,
                  child: SingleChildScrollView(
                    child: Text(line,
                      style: TextStyle(color: AppColors.textPrimary,
                                             fontSize: NpcDialogTuning.textFontSize,
                                             height: 1.5)),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    isLast && _npc.role == NpcRole.talk
                        ? NpcStrings.close : NpcStrings.next,
                    style: TextStyle(color: AppColors.textDim, fontSize: 12)),
                ),
              ],
            ),
          ),
        ],
      )),
    );
  }

  // ── ショップ ──
  Widget _buildShop() {
    return _win(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(NpcStrings.shopTitle,
              style: TextStyle(color: AppColors.textAccent,
                               fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 2)),
            Text(MenuStrings.goldValue(widget.game.playerState.gold),
              style: TextStyle(color: AppColors.textAccent,
                                     fontSize: 13, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: _npc.shopItemIds.length,
            itemBuilder: (_, i) => _shopRow(_npc.shopItemIds[i]),
          ),
        ),
        const SizedBox(height: 8),
        // 購入前に確認を挟む。枠の下端を「とじる」と「購入確認」で入れ替える方式にしてあるので、
        // 商品一覧は見えたまま（何を選んだか確認しながら決められる）。
        if (_pendingBuy != null)
          _buyConfirm(_pendingBuy!)
        else
          _button(NpcStrings.close, widget.game.closeNpc),
      ],
    ));
  }

  /// 購入確認。商品一覧の下端に出す。
  Widget _buyConfirm(_ShopEntry entry) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(NpcStrings.buyConfirm(entry.name, entry.price),
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textPrimary,
                                 fontSize: 14, fontWeight: FontWeight.bold)),
        if (entry.isEquipment) ...[
          const SizedBox(height: 4),
          Text(NpcStrings.buyEquipNote, textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textDim, fontSize: 11)),
        ],
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _button(NpcStrings.buy, () => _buy(entry))),
          const SizedBox(width: 10),
          Expanded(child: _button(NpcStrings.cancel,
              () => setState(() => _pendingBuy = null))),
        ]),
      ],
    );
  }

  Widget _shopRow(String id) {
    final entry = _resolveShopEntry(id);
    if (entry == null) return const SizedBox.shrink();
    final gold = widget.game.playerState.gold;
    final affordable = gold >= entry.price;
    // 購入確認中の商品はどれを選んだか分かるように枠を強調する。
    final selected = _pendingBuy?.id == entry.id;
    return GestureDetector(
      // タップは「選択」までで、購入は確認を経てから（_buyConfirm参照）。
      onTap: affordable ? () => setState(() => _pendingBuy = entry) : null,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: affordable ? AppColors.panelTop : AppColors.panelTop.withValues(alpha: 0.5),
          border: Border.all(
            color: selected ? AppColors.border : AppColors.borderUnselected,
            width: 2),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Text(entry.name,
                    style: TextStyle(
                      color: affordable ? AppColors.textPrimary : AppColors.textDisabled,
                      fontSize: 14, fontWeight: FontWeight.bold)),
                  if (entry.isEquipment) ...[
                    const SizedBox(width: 6),
                    const Text('⚔', style: TextStyle(fontSize: 11)),
                  ],
                ]),
                if (entry.description.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(entry.description,
                    style: TextStyle(
                      color: affordable ? AppColors.textDim : AppColors.textDisabled,
                      fontSize: 11)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(NpcStrings.priceLabel(entry.price),
                style: TextStyle(
                  color: affordable ? AppColors.textAccent : AppColors.textDisabled,
                  fontSize: 13, fontWeight: FontWeight.bold)),
              if (!entry.isEquipment)
                Text(NpcStrings.ownedLabel(
                    widget.game.playerState.itemCount(entry.id)),
                  style: TextStyle(color: AppColors.textDim, fontSize: 10)),
            ],
          ),
        ]),
      ),
    );
  }

  void _buy(_ShopEntry entry) {
    final ps = widget.game.playerState;
    if (ps.gold < entry.price) {
      setState(() => _pendingBuy = null);
      _showNotice(NpcStrings.notEnoughGold);
      return;
    }
    setState(() {
      _pendingBuy = null;
      ps.gold -= entry.price;
      if (entry.isEquipment) {
        // 装備は所持リストを持たない設計のため、購入＝即座に装備するものとして扱う。
        // （所持装備の一覧を持つ設計に変える場合はここも合わせて変更が必要）
        final eq = AssetRegistry.instance.equipment[entry.id]!;
        if (eq.slot == EquipSlot.weapon) {
          ps.equippedWeaponId = eq.id;
        } else {
          ps.equippedArmorId = eq.id;
        }
      } else {
        ps.inventory[entry.id] = ps.itemCount(entry.id) + 1;
      }
    });
    _showNotice(NpcStrings.boughtMsg(entry.name));
  }

  /// shopItemIds のIDが items.json / equipment.json のどちらのものかを判別して
  /// 表示に必要な情報にまとめる。
  _ShopEntry? _resolveShopEntry(String id) {
    final item = AssetRegistry.instance.items[id];
    if (item != null) {
      return _ShopEntry(
        id: id, name: item.name, description: item.description,
        price: _priceForItem(item), isEquipment: false,
      );
    }
    final eq = AssetRegistry.instance.equipment[id];
    if (eq != null) {
      return _ShopEntry(
        id: id, name: eq.name, description: eq.description,
        price: _priceForEquipment(eq), isEquipment: true,
      );
    }
    return null;
  }

  /// 価格はJSONに持たせず、効果量から機械的に算出している。
  /// ※価格を個別に調整したくなったら items.json / equipment.json に
  /// "price" を追加して、そちらを優先的に使う形に変更すること。
  /// どうぐは効果(effects)ごとの値段を合算する。
  /// 複数の効果を持つどうぐも自動で値付けされる。
  int _priceForItem(ItemDef item) {
    var price = 0;
    for (final e in item.effects) {
      price += switch (e.type) {
        EffectType.heal        => (e.amount * 0.6).round(),
        EffectType.healMp      => (e.amount * 1.4).round(),
        // 個別治療は安く、全体治療（statusId未指定）は高く。
        EffectType.cureStatus  => e.statusId == null ? 60 : 25,
        EffectType.damage      => (e.power * 40).round(),
        EffectType.fixedDamage => (e.amount * 0.8).round(),
        EffectType.applyStatus => 40,
        EffectType.drainHp     => (e.ratio * 50).round(),
      };
    }
    return price <= 0 ? 10 : price;
  }

  int _priceForEquipment(EquipmentDef eq) =>
      (eq.atkBonus * 18) + (eq.defBonus * 20) + 20;

  // ── 宿屋 ──
  Widget _buildInn() {
    if (_closing) return const SizedBox.shrink();
    return _win(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(NpcStrings.innTitle, textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textAccent,
                           fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 2)),
        const SizedBox(height: 12),
        Text(NpcStrings.innPrompt(_npc.innCost), textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textPrimary, fontSize: 14)),
        const SizedBox(height: 6),
        Text(MenuStrings.goldValue(widget.game.playerState.gold),
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textDim, fontSize: 12)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _button(NpcStrings.innYes, _rest)),
          const SizedBox(width: 10),
          Expanded(child: _button(NpcStrings.cancel, widget.game.closeNpc)),
        ]),
      ],
    ));
  }

  void _rest() {
    // ※二重押しガード。これが無いと待機中にもう一度押せて宿代が二重に引かれる。
    if (_closing) return;
    final ok = widget.game.restAtInn(_npc.innCost);
    if (!ok) {
      _showNotice(NpcStrings.notEnoughGold);
      return;
    }
    _finishWithNotice(NpcStrings.innRested);
  }

  // ── 仲間加入 ──
  /// role=recruit のNPCで、セリフを出し切った後に出る確認画面。
  /// 加入するとRpgGame.isNpcActive()の判定によりこのNPCはマップから消える。
  Widget _buildRecruit() {
    // 閉じ待ち中は確認UIごと消す（通知だけが残る）。
    if (_closing) return const SizedBox.shrink();
    final charId = _npc.recruitCharId;
    final name = charId != null
        ? (AssetRegistry.instance.characters[charId]?.name ?? _npc.name)
        : _npc.name;
    return _win(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(NpcStrings.recruitTitle, textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textAccent,
                           fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 2)),
        const SizedBox(height: 12),
        Text(NpcStrings.recruitPrompt(name), textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textPrimary, fontSize: 14)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _button(NpcStrings.recruitYes, () => _recruit(charId, name))),
          const SizedBox(width: 10),
          Expanded(child: _button(NpcStrings.cancel, widget.game.closeNpc)),
        ]),
      ],
    ));
  }

  void _recruit(String? charId, String name) {
    if (_closing) return;
    if (charId == null) {
      widget.game.closeNpc();
      return;
    }
    // 失敗理由（加入済み／満員）を区別して伝える。
    if (widget.game.hasMemberAnywhere(charId)) {
      _showNotice(NpcStrings.recruitAlready(name));
      return;
    }
    if (!widget.game.recruitAlly(charId)) {
      _showNotice(NpcStrings.recruitPartyFull);
      return;
    }
    _finishWithNotice(NpcStrings.recruitJoined(name));
  }

  // ── 蘇生 ──
  /// role=revive のNPCで、セリフを出し切った後に出る確認画面。
  /// 宿屋と違い無料・生存メンバーには影響しないため、金額表示は無い。
  Widget _buildRevive() {
    if (_closing) return const SizedBox.shrink();
    return _win(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(NpcStrings.reviveTitle, textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textAccent,
                           fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 2)),
        const SizedBox(height: 12),
        Text(NpcStrings.revivePrompt, textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textPrimary, fontSize: 14, height: 1.5)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _button(NpcStrings.reviveYes, _revive)),
          const SizedBox(width: 10),
          Expanded(child: _button(NpcStrings.cancel, widget.game.closeNpc)),
        ]),
      ],
    ));
  }

  void _revive() {
    if (_closing) return;
    final revived = widget.game.reviveFallenParty();
    _finishWithNotice(revived ? NpcStrings.reviveDone : NpcStrings.reviveNobody);
  }

  // ── 共通パーツ ──
  /// 見た目の実装は`common_widgets.dart`の`GameButton`に集約している。
  Widget _button(String label, VoidCallback onTap) =>
      GameButton(label: label, onTap: onTap);

  /// 見た目の実装は`common_widgets.dart`の`GamePanel`に集約している。
  Widget _win(Widget child) => GamePanel(padding: 12, child: child);
}

/// 会話の枠の左に出す話し相手の絵。マップに描いているのと同じ絵
/// （AssetRegistry.npcSprite）を使い、無ければ絵文字を出す。
class NpcPortrait extends StatelessWidget {
  const NpcPortrait({super.key, required this.sprite, required this.icon});

  final Sprite? sprite;
  final String icon;

  @override
  Widget build(BuildContext context) {
    final sp = sprite;
    return SizedBox.square(
      dimension: NpcDialogTuning.portraitSize,
      child: sp != null
          ? SpriteWidget(sprite: sp, anchor: Anchor.bottomCenter)
          : Center(
              child: Text(icon,
                  style: const TextStyle(fontSize: NpcDialogTuning.iconFontSize)),
            ),
    );
  }
}

/// ショップ1行分の表示情報（items/equipmentの差異を吸収した内部表現）。
class _ShopEntry {
  final String id;
  final String name;
  final String description;
  final int price;
  final bool isEquipment;
  const _ShopEntry({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.isEquipment,
  });
}
