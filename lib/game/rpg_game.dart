import 'dart:math';
import 'dart:ui' as ui;
import 'package:flame/game.dart';
import 'package:flame/input.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../config/app_colors.dart';
import '../config/asset_paths.dart';
import '../config/game_defaults.dart';
import '../config/tuning.dart';
import '../debug/debug_overlay.dart';
import 'audio/audio_manager.dart';
import 'battle/battle_system.dart';
import 'data/asset_registry.dart';
import 'data/game_state.dart';
import 'data/models.dart';
import 'data/sprite_spec.dart';
import 'world/player.dart';
import 'world/tile_map.dart';

enum GameMode { field, battle, pause }

class RpgGame extends FlameGame with KeyboardEvents {
  static const String overlayBattle     = 'battle';
  static const String overlayHud        = 'hud';
  static const String overlayPause      = 'pause';
  static const String overlayTransition = 'transition';
  static const String overlayGameOver   = 'gameover';
  static const String overlayNpc        = 'npc';
  static const String overlayHowToPlay  = 'howToPlay';

  /// 戦闘突入演出（渦巻きズーム）用に、フィールドの見た目をキャプチャするための
  /// RepaintBoundaryキー。main.dartでGameWidgetを囲っているものを渡してもらう。
  /// nullの場合は演出をスキップし、即座に戦闘オーバーレイへ切り替える。
  final GlobalKey? fieldBoundaryKey;
  ui.Image? transitionSnapshot;

  /// ゲームオーバー演出が終わりタイトルへ戻る時に呼ばれる。
  /// main.dart側でタイトル画面へ切り替える処理を差し込む。
  final VoidCallback? onReturnToTitle;

  RpgGame({this.fieldBoundaryKey, this.onReturnToTitle});

  final _rng = Random();

  /// パーティ全員のPlayerState（先頭が主人公）。
  /// こちらが実体で、`playerState`は「先頭メンバー」を指すゲッター。
  ///
  /// 【パーティ共有の値について】
  /// ゴールド・どうぐ(inventory)・プレイ時間は先頭メンバー(playerState)の
  /// ものをパーティ共有の値として扱う。仲間側の同フィールドは使わない
  /// （PlayerState.ally()が0/空で作る）。所持品を個人別にしたくなったら
  /// ここの方針から見直すこと。
  final List<PlayerState> party = [PlayerState()];

  /// 預かり所にいる（＝パーティ枠から外した）メンバー。
  /// 「仲間を預ける／入れ替える」機能の土台。
  /// パーティ最大4人に対し仲間が5人以上になった時のための控え。
  /// 戦闘・フィールドの処理はすべて`party`だけを見るので、ここに
  /// 入れたメンバーは戦闘に出ず、敵に狙われず、EXPも受け取らない。
  ///
  /// **現状はデータ構造とAPI(`sendToReserve`/`callFromReserve`)だけで、
  /// これを操作するUI（預かり所NPC等）は未実装。** UIを作る時は
  /// NpcRoleに預かり所ロールを足し、npc_overlay.dartに画面を追加する想定。
  final List<PlayerState> reserve = [];

  /// 先頭メンバー（主人公）。ゴールド・どうぐ・セーブ位置など
  /// 「パーティで1つ」の値はすべてこれ経由で読み書きする。
  PlayerState get playerState => party.first;

  /// パーティに指定キャラが今いるか。
  bool hasPartyMember(String charId) =>
      party.any((p) => p.charId == charId);

  /// **パーティか預かり所のどちらかに**指定キャラが居るか。
  /// 加入NPCの出現判定・再加入防止はこちらを使うこと。
  /// `hasPartyMember`だけで判定すると、預かり所に入れた仲間の加入NPCが
  /// 街に再出現し、同じキャラを二重に加入させられてしまう。
  bool hasMemberAnywhere(String charId) =>
      hasPartyMember(charId) || reserve.any((p) => p.charId == charId);

  /// パーティから預かり所へ移す。
  /// 先頭メンバー（主人公）は外せない。パーティが1人だけの時も外せない。
  /// 戻り値: 実際に移したか。
  bool sendToReserve(String charId) {
    if (party.length <= 1) return false;
    final i = party.indexWhere((p) => p.charId == charId);
    // i==0（主人公）は対象外。playerStateは他所が参照を持ち回しているため
    // インスタンスを動かしてはいけない（_replaceParty のコメント参照）。
    if (i <= 0) return false;
    reserve.add(party.removeAt(i));
    _refreshMapNpcs();
    return true;
  }

  /// 預かり所からパーティへ戻す。パーティが満員なら失敗する。
  /// 戻り値: 実際に戻したか。
  bool callFromReserve(String charId) {
    if (party.length >= maxPartySize) return false;
    final i = reserve.indexWhere((p) => p.charId == charId);
    if (i < 0) return false;
    party.add(reserve.removeAt(i));
    _refreshMapNpcs();
    return true;
  }

  /// パーティの最大人数。
  /// 描画側（battle_scene.dartのheroSlotRectは最大4人分の座標を持つ）の
  /// 上限もあるため、増やす場合はそちらも合わせて拡張すること。
  static const int maxPartySize = 4;

  /// NPCを今マップに出すか。role=recruitのNPCは、対象キャラが既に
  /// パーティに居る（加入済み or デモプレイで最初から2人）なら消す。
  /// ※描画(tile_map.dart)と話しかけ判定(_interactIfNpcAhead)の両方が
  /// これを参照する。片方だけ見ていると「見えないNPCに話しかけられる」
  /// 「見えているのに話せない」というズレが起きるため必ず共用すること。
  bool isNpcActive(NpcDef npc) {
    if (npc.role != NpcRole.recruit) return true;
    final id = npc.recruitCharId;
    if (id == null) return true;
    // 預かり所にいる仲間の加入NPCが再出現しないよう、
    // パーティ内だけでなく預かり所も見る（hasMemberAnywhere参照）。
    return !hasMemberAnywhere(id);
  }

  /// 仲間を加入させる。既に居る/満員なら false を返す（UI側で通知する）。
  /// ※預かり所に居るキャラも「既に居る」扱い（二重加入の防止）。
  bool recruitAlly(String charId) {
    if (hasMemberAnywhere(charId)) return false;
    if (party.length >= maxPartySize) return false;
    party.add(PlayerState.ally(charId));
    _refreshMapNpcs();
    return true;
  }

  /// 加入によってNPCの表示条件が変わったので、タイルマップを描き直す。
  /// TileMapComponentはnpcVisibleを毎フレーム参照するため、実際には
  /// 再生成せずとも次の描画で消えるが、意図を明示するために切り出してある。
  void _refreshMapNpcs() => _tileMap.refreshNpcs();
  // ゲーム設定（メッセージ速度など）
  final settings = GameSettings();

  late MapDef                _mapDef;
  late TileMapComponent _tileMap;
  late PlayerComponent  _player;
  // pause_menu/save用のアクセサ
  int get playerGridX => _player.gridX;
  int get playerGridY => _player.gridY;

  /// セーブデータ読み込み時に、指定マスへプレイヤーを即座に移動させる。
  void teleportPlayer(int gx, int gy) => _player.teleportTo(gx, gy);

  /// セーブデータのマップID・座標へ復元する。
  /// 別マップならマップごと切り替え、同じマップなら座標移動だけで済ませる。
  void restorePosition(String mapId, int gx, int gy) {
    if (mapId != currentMapId) {
      changeMap(mapId, gx, gy);
    } else {
      _player.teleportTo(gx, gy);
    }
  }

  GameMode    mode   = GameMode.field;
  BattleSystem? battle;

  /// 現在いるマップのID（セーブ・ロードで復元される）。
  /// 開始マップは game.json の `maps.start` で指定できる。
  String currentMapId = DataAssets.startMapId;

  /// 話しかけ中のNPC（null なら会話・ショップ画面は出ていない）。
  NpcDef? activeNpc;

  MapDef get mapDef => _mapDef;

  @override
  Color backgroundColor() => AppColors.fieldBackground;

  @override
  Future<void> onLoad() async {
    await AssetRegistry.instance.loadAll();
    final loadedSettings = await SettingsManager.load();
    settings.msgSpeed   = loadedSettings.msgSpeed;
    settings.bgmEnabled = loadedSettings.bgmEnabled;
    settings.seEnabled  = loadedSettings.seEnabled;
    settings.howToPlaySeen = loadedSettings.howToPlaySeen;
    AudioManager.instance.applySettings(
      bgmEnabled: settings.bgmEnabled,
      seEnabled: settings.seEnabled,
    );
    _mapDef  = AssetRegistry.instance.maps[currentMapId]!;
    _tileMap = TileMapComponent(_mapDef, npcVisible: isNpcActive);
    _player  = PlayerComponent(
      tileMap:        _tileMap,
      gridX:          _mapDef.spawnX,
      gridY:          _mapDef.spawnY,
      onStepComplete: _onStep,
      // フィールドに立つのは常にパーティ先頭。スプライトもそのキャラのものを使う。
      charId:         playerState.charId,
    );
    world.add(_tileMap);
    world.add(_player);
    camera.follow(_player);
    camera.viewfinder.zoom = FieldTuning.cameraZoom;
    overlays.add(overlayHud);
    _playFieldBgm();

    _ready = true;
    if (_pendingStartChoice != null) {
      _pendingStartChoice!();
      _pendingStartChoice = null;
    }
  }

  /// 現在のマップに対応するフィールド/町BGMを再生する。
  /// マップIDごとの対応はBgmAssets.byMapIdで管理し、
  /// 未登録のマップはfieldにフォールバックする。
  void _playFieldBgm() {
    final file = BgmAssets.byMapId[currentMapId] ?? BgmAssets.fieldDefault;
    AudioManager.instance.playBgm(file);
  }

  /// フィールドの端で黒い余白が映らないよう、毎フレームカメラ位置を
  /// マップ範囲内にクランプする。Flameバージョン差の影響を受けやすい
  /// camera.setBounds()系のAPIには頼らず、position.clampだけで実現する。
  /// ※このクランプはmodeに関わらず常時実行すること。
  /// `if (mode != GameMode.field) return;` のように早期リターンすると、
  /// ポーズ中はクランプが効かず、Flame標準のcamera.follow()がキャラを
  /// 無制限に画面中央へ寄せてしまう（メニューを開くとキャラが中央に飛ぶ）。
  @override
  void update(double dt) {
    super.update(dt);

    // プレイ時間の加算。
    // dtは秒単位の小数なので、端数を_playTimeFracに溜めて1秒ごとに繰り上げる。
    _playTimeFrac += dt;
    if (_playTimeFrac >= 1.0) {
      final whole = _playTimeFrac.floor();
      playerState.playTimeSec += whole;
      _playTimeFrac -= whole;
    }

    final worldW = _mapDef.cols * _mapDef.tileSize.toDouble();
    final worldH = _mapDef.rows * _mapDef.tileSize.toDouble();
    final zoom  = camera.viewfinder.zoom;
    final viewW = size.x / zoom;
    final viewH = size.y / zoom;
    final pos   = camera.viewfinder.position;
    final cx = viewW >= worldW ? worldW / 2 : pos.x.clamp(viewW / 2, worldW - viewW / 2);
    final cy = viewH >= worldH ? worldH / 2 : pos.y.clamp(viewH / 2, worldH - viewH / 2);
    camera.viewfinder.position = Vector2(cx, cy);
  }

  /// プレイ時間加算の端数（1秒未満の蓄積）。
  double _playTimeFrac = 0;

  void move(CharDir dir) {
    if (mode != GameMode.field) return;
    if (_interactIfNpcAhead(dir)) return;
    _player.tryMove(dir);
  }

  void startHold(CharDir dir) {
    if (mode != GameMode.field) return;
    if (_interactIfNpcAhead(dir)) return;
    _player.heldDir = dir;
    _player.tryMove(dir);
  }

  /// 進行方向にNPCが居たら、移動せずに会話・ショップを開く。
  /// ※定番RPGの「NPCにぶつかると話しかける」挙動。
  /// 戻り値 true なら移動をキャンセルすること。
  bool _interactIfNpcAhead(CharDir dir) {
    var nx = _player.gridX, ny = _player.gridY;
    switch (dir) {
      case CharDir.up:    ny -= 1;
      case CharDir.down:  ny += 1;
      case CharDir.left:  nx -= 1;
      case CharDir.right: nx += 1;
    }
    // 非表示のNPC（加入済みの仲間など）には話しかけられないよう、
    // 描画と同じ判定を通したactiveNpcAtを使う（isNpcActive参照）。
    final npc = _tileMap.activeNpcAt(nx, ny);
    if (npc == null) return false;
    _player.heldDir = null; // 連続移動を止めてから会話に入る
    openNpc(npc);
    return true;
  }

  void openNpc(NpcDef npc) {
    if (mode != GameMode.field) return;
    activeNpc = npc;
    mode = GameMode.pause; // 会話中はフィールド操作・エンカウントを止める
    overlays.add(overlayNpc);
  }

  void closeNpc() {
    overlays.remove(overlayNpc);
    activeNpc = null;
    mode = GameMode.field;
  }

  /// 宿屋に泊まる。所持金が足りていれば支払ってHP/MPを全回復する。
  /// 戻り値: 実際に泊まれたか。
  bool restAtInn(int cost) {
    if (playerState.gold < cost) return false;
    playerState.gold -= cost;
    // パーティ全員が回復する（倒れた仲間もここで復帰する）。
    for (final p in party) {
      p.hp = p.maxHp;
      p.mp = p.maxMp;
    }
    return true;
  }

  /// 蘇生専用NPC(role=revive)から呼ばれる。倒れている（hp<=0）メンバーだけを
  /// HP全快で復帰させる。宿屋と違い無料・生存メンバーのHP/MPには触れない。
  /// 戻り値: 実際に1人でも蘇生したか（誰も倒れていない時はfalse。
  /// UI側で「だれも たおれていない」という専用メッセージを出す判定に使う）。
  bool reviveFallenParty() {
    var revived = false;
    for (final p in party) {
      if (!p.isAlive) {
        p.hp = p.maxHp;
        revived = true;
      }
    }
    return revived;
  }

  /// マップを切り替える。ワープ地点を踏んだ時に呼ばれる。
  /// TileMapComponentは作り直し、プレイヤーは指定座標へ即座に移動させる。
  void changeMap(String mapId, int x, int y) {
    final next = AssetRegistry.instance.maps[mapId];
    if (next == null) {
      showDebugError('RpgGame', 'マップ $mapId が読み込まれていない');
      return;
    }
    currentMapId = mapId;
    _mapDef = next;

    // 旧タイルマップを取り除いて新しいマップを敷き直す
    _tileMap.removeFromParent();
    _tileMap = TileMapComponent(_mapDef, npcVisible: isNpcActive);
    world.add(_tileMap);

    // プレイヤーは新しいタイルマップを参照し直す必要があるため作り直す
    _player.removeFromParent();
    _player = PlayerComponent(
      tileMap:        _tileMap,
      gridX:          x,
      gridY:          y,
      onStepComplete: _onStep,
      charId:         playerState.charId,
    );
    world.add(_player);
    camera.follow(_player);
    _playFieldBgm();
  }

  void stopHold(CharDir dir) {
    if (_player.heldDir == dir) _player.heldDir = null;
  }

  /// 水辺タップでの回復が起きるたびにインクリメントされる。
  /// HUD側がこれを監視して回復エフェクトを再生する。
  final ValueNotifier<int> healPulse = ValueNotifier(0);

  /// フィールドをタップ（ドラッグせず）した時の処理。
  /// プレイヤーが**向いている方向**に回復地形（水辺）があれば、
  /// HP/MPを全回復する。
  ///
  /// 判定は TileType.heal フラグのみで行う（地形の振る舞いはデータで持つ）。
  /// 見るのは向いている1マスだけ（隣接4方向すべてを見ると、背中側・横の泉でも
  /// 回復してしまう）。NPCの話しかけ判定（`_interactIfNpcAhead`）と同じく、
  /// フィールドのアクションは向いている方向で判定すること。
  void onFieldTap() {
    if (mode != GameMode.field) return;
    final (fx, fy) = _player.facingTile;
    final tile = _mapDef.tileAt(fx, fy);
    if (tile == null || !tile.heal) return;
    // パーティ全員を回復する。
    final healed = party.any((p) => p.hp < p.maxHp || p.mp < p.maxMp);
    for (final p in party) {
      p.hp = p.maxHp;
      p.mp = p.maxMp;
    }
    if (healed) healPulse.value++;
  }

  void _onStep(int x, int y) {
    // ワープ地点を踏んだらマップ移動（エンカウント判定より先に処理する）
    final warp = _mapDef.warpAt(x, y);
    if (warp != null) {
      changeMap(warp.toMapId, warp.toX, warp.toY);
      return;
    }
    final tile = _mapDef.tileAt(x, y);
    if (tile == null || !tile.encounter) return;
    if (_rng.nextDouble() < _mapDef.encounterRate) _startBattle();
  }

  void _startBattle() {
    final enemyDefs = AssetRegistry.instance.pickEnemyGroup(_mapDef, _rng);
    // パーティ全員を、現在の装備込みステータスで戦闘に渡す。
    // ステータス変換は PlayerState.toBattleStats() に集約している
    // （変換式の重複を避けるため）。
    final partyDefs = party.map((ps) {
      final def = ps.charDef;
      return CharacterDef(
        id: ps.charId,
        name: def?.name ?? ps.name,
        sprite: def?.sprite,
        color: def?.color ?? const Color(0xFF4A7FD4),
        tileSize: def?.tileSize ?? 16,
        stats: ps.toBattleStats(),
      );
    }).toList();

    // 複数体すべてを実戦闘に渡す（描画・対象選択は
    // battle_overlay.dart/battle_scene.dartが担う）。
    battle = BattleSystem(
      partyDefs: partyDefs, enemyDefs: enemyDefs, rng: _rng,
    );
    // 現在HP/MPを引き継ぐ（maxではなく今の値で戦い始める）。
    for (var i = 0; i < party.length && i < battle!.party.length; i++) {
      battle!.party[i].hp = party[i].hp;
      battle!.party[i].mp = party[i].mp;
    }
    mode = GameMode.battle;
    AudioManager.instance.playSe(SeAssets.encounter);
    AudioManager.instance.playBgm(BgmAssets.battle);

    // 戦闘突入演出（渦巻きズーム）。
    // スナップショットが取れなければ演出をスキップして即座に戦闘へ。
    _captureFieldSnapshot().then((img) {
      transitionSnapshot = img;
      overlays.add(img != null ? overlayTransition : overlayBattle);
    });
  }

  /// フィールドの見た目をキャプチャする（戦闘突入演出用）。
  Future<ui.Image?> _captureFieldSnapshot() async {
    try {
      final ctx = fieldBoundaryKey?.currentContext;
      final ro  = ctx?.findRenderObject();
      if (ro is! RenderRepaintBoundary) {
        showDebugError('BattleTransition',
            'RepaintBoundaryが見つからない（fieldBoundaryKey未設定 or 未マウント）');
        return null;
      }
      return await ro.toImage(pixelRatio: 1.0);
    } catch (e, st) {
      showDebugError('BattleTransition', 'snapshot capture failed: $e', st);
      return null;
    }
  }

  /// BattleTransitionOverlayから、演出完了時に呼ばれる。
  void onTransitionDone() {
    overlays.remove(overlayTransition);
    overlays.add(overlayBattle);
  }

  void endBattle() {
    // 戦闘結果をplayerStateに反映
    // EXP付与・レベルアップ判定はbattle_overlay.dartの
    // _handleWin()（勝利確定の瞬間、戦闘画面がまだ開いている間）で行う。
    // ここで再度EXPを付与すると二重加算になるので行わないこと。
    final outcome = battle?.outcome;
    if (battle != null) {
      // パーティ全員分のHP/MPを持ち帰る。
      for (var i = 0; i < party.length && i < battle!.party.length; i++) {
        party[i].hp = battle!.party[i].hp.clamp(0, party[i].maxHp);
        party[i].mp = battle!.party[i].mp.clamp(0, party[i].maxMp);
      }
    }
    overlays.remove(overlayBattle);
    battle = null;
    transitionSnapshot = null;

    if (outcome == BattleOutcome.lose) {
      // フィールドには戻さず、ゲームオーバー演出へ。
      // mode は battle のままにして、演出中にフィールドの更新が
      // 走らないようにする（reviveAndReturnToTitle()で復帰させる）。
      AudioManager.instance.stopBgm();
      overlays.add(overlayGameOver);
      return;
    }
    mode = GameMode.field;
    // 勝利ジングルはbattle_overlay.dartの_handleWin()で既に鳴らしているため、
    // ここではフィールド/町BGMへ戻すだけでよい。
    _playFieldBgm();
  }

  /// ゲームオーバー演出の終わりに呼ばれる。HP/MPを全回復してスポーン地点へ
  /// 戻し、タイトル画面へ遷移する（onReturnToTitle経由）。
  /// EXP・ゴールド・所持品はそのまま維持する（ペナルティは今のところ無し）。
  void reviveAndReturnToTitle() {
    // 全滅からの復帰なのでパーティ全員を回復させる（倒れた仲間も戻る）。
    for (final p in party) {
      p.hp = p.maxHp;
      p.mp = p.maxMp;
    }
    _player.teleportTo(_mapDef.spawnX, _mapDef.spawnY);
    overlays.remove(overlayGameOver);
    mode = GameMode.field;
    onReturnToTitle?.call();
  }

  // ── タイトル画面のニューゲーム/ロード選択 ──
  // onLoad()の完了前（_ready=false）に選択された場合は保留し、
  // onLoad()完了時に自動的に適用する。onLoad()は一度きりしか走らないFlameの
  // 仕様のため、2回目以降のタイトル表示時（_ready=true）はここで直接適用する。
  bool _ready = false;
  void Function()? _pendingStartChoice;

  /// パーティ構成を丸ごと差し替える。
  /// 先頭メンバーだけは`copyFrom`で中身を差し替える（他所が
  /// `playerState`への参照を持ち回しているため、インスタンスを
  /// 入れ替えると更新が反映されなくなる。game_state.dartのcopyFromコメント参照）。
  /// 2人目以降はインスタンスごと入れ替えてよい。
  /// 預かり所(reserve)もここで一緒に差し替える。
  /// ニューゲーム・デモ開始時は空に、ロード時はセーブデータの内容に
  /// なるようにして、前のプレイの預かり所が残らないようにする。
  void _replaceParty(List<PlayerState> members,
      {List<PlayerState> reserveMembers = const []}) {
    playerState.copyFrom(members.first);
    party.removeRange(1, party.length);
    for (final m in members.skip(1)) {
      party.add(m);
    }
    reserve
      ..clear()
      ..addAll(reserveMembers);
  }

  /// デモプレイは最初から2人パーティで始める（複数人戦闘をすぐ試せるように）。
  /// この時、街の加入NPCはisNpcActive()の判定で自動的に消える。
  void startNewGame({bool demo = false}) {
    void apply() {
      _replaceParty(demo
          ? [PlayerState.demo(), PlayerState.demoAlly(DemoDefaults.allyCharId)]
          : [PlayerState()]);
      _player.teleportTo(_mapDef.spawnX, _mapDef.spawnY);
      if (!demo && !settings.howToPlaySeen) openHowToPlay();
    }
    if (_ready) {
      apply();
    } else {
      _pendingStartChoice = apply;
    }
  }

  void startFromSave(SaveData data) {
    void apply() {
      _replaceParty(data.party, reserveMembers: data.reserve);
      restorePosition(data.mapId, data.gridX, data.gridY);
    }
    if (_ready) {
      apply();
    } else {
      _pendingStartChoice = apply;
    }
  }

  /// ニューゲームの最初に、あそびかた（操作説明）を出す。閉じるまでフィールド操作を止める。
  void openHowToPlay() {
    if (mode != GameMode.field) return;
    mode = GameMode.pause;
    overlays.add(overlayHowToPlay);
  }

  /// あそびかたを閉じ、この端末では次のニューゲームから出さないよう保存する。
  Future<void> closeHowToPlay() async {
    if (!overlays.isActive(overlayHowToPlay)) return;
    overlays.remove(overlayHowToPlay);
    mode = GameMode.field;
    settings.howToPlaySeen = true;
    await SettingsManager.save(settings);
  }

  void openPause() {
    if (mode != GameMode.field) return;
    mode = GameMode.pause;
    overlays.add(overlayPause);
  }

  void closePause() {
    overlays.remove(overlayPause);
    mode = GameMode.field;
  }

  /// ポーズメニューの「タイトルへ」から呼ばれる。
  /// ゲームオーバー復帰(reviveAndReturnToTitle)と違い、HP/MP回復や
  /// スポーン地点への移動はしない。タイトルに戻った後はニューゲーム/ロードを
  /// 選び直す前提のため、その場のプレイヤー状態をいじる必要が無いため。
  void returnToTitleDirectly() {
    overlays.remove(overlayPause);
    mode = GameMode.field;
    AudioManager.instance.stopBgm();
    onReturnToTitle?.call();
  }

  @override
  KeyEventResult onKeyEvent(KeyEvent event, Set<LogicalKeyboardKey> keysPressed) {
    if (event is KeyDownEvent) {
      final k = event.logicalKey;
      if (k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.keyP) {
        // メニュー以外（会話・あそびかた）でも mode は pause になるため、
        // 開いているのがメニューの時だけ閉じる。
        overlays.isActive(overlayPause) ? closePause() : openPause();
        return KeyEventResult.handled;
      }
      final dir = _keyToDir(k);
      if (dir != null) { startHold(dir); return KeyEventResult.handled; }
    }
    if (event is KeyUpEvent) {
      final dir = _keyToDir(event.logicalKey);
      if (dir != null) { stopHold(dir); return KeyEventResult.handled; }
    }
    return KeyEventResult.ignored;
  }

  CharDir? _keyToDir(LogicalKeyboardKey k) {
    if (k == LogicalKeyboardKey.arrowUp    || k == LogicalKeyboardKey.keyW) return CharDir.up;
    if (k == LogicalKeyboardKey.arrowDown  || k == LogicalKeyboardKey.keyS) return CharDir.down;
    if (k == LogicalKeyboardKey.arrowLeft  || k == LogicalKeyboardKey.keyA) return CharDir.left;
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.keyD) return CharDir.right;
    return null;
  }
}
