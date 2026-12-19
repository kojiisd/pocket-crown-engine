import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'config/resources.dart';
import 'config/ui_text.dart';
import 'debug/debug_overlay.dart';
import 'game/data/game_state.dart';
import 'game/rpg_game.dart';
import 'ui/battle_overlay.dart';
import 'ui/battle_transition_overlay.dart';
import 'ui/game_over_overlay.dart';
import 'ui/how_to_play.dart';
import 'ui/hud.dart';
import 'ui/loading_screen.dart';
import 'ui/npc_overlay.dart';
import 'ui/pause_menu.dart';
import 'ui/title_screen.dart';
import 'ui/viewport_frame.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // グローバルエラー捕捉（?debug=1 の時は画面上部に赤帯表示）。
  // 常時有効（クラッシュ防止のログ収集自体は常に行う）。
  // 画面表示は?debug=1の時のみ（debug_overlay.dart参照、重複実装しないこと）。
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    showDebugError('FlutterError', details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    showDebugError('Uncaught', error, stack);
    return true;
  };

  // 配色・文言のリソースを読み込む。
  // **RpgGame.onLoad() ではなくここで読む。** タイトル画面は onLoad() より前に
  // 表示されるため、onLoad()に置くとタイトルだけ既定配色のままになる。
  // 読み込みに失敗しても既定値で動作は続く（Res.load の実装参照）。
  await Res.load();

  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  // immersiveSticky ではなく manual(top) を使う。
  // immersiveSticky はステータスバーを隠すため、上端から下スワイプしても
  // Androidが「バーの一時復帰」として消費してしまい、通知シェードが開かない
  // （2回スワイプが必要になる）。そこで
  // ステータスバーだけを常時表示して通知シェードをOS標準の1スワイプで
  // 開けるようにする。下のナビゲーションバーは隠したままなので全画面感は保つ。
  SystemChrome.setEnabledSystemUIMode(
    SystemUiMode.manual,
    overlays: [SystemUiOverlay.top],
  );
  runApp(const GameApp());
}

class GameApp extends StatefulWidget {
  const GameApp({super.key});

  @override
  State<GameApp> createState() => _GameAppState();
}

class _GameAppState extends State<GameApp> {
  // ゲーム本体とキャプチャ用キーはタイトル→ゲーム切り替えで作り直さないよう
  // Stateのフィールドとして一度だけ生成する。
  final GlobalKey _fieldKey = GlobalKey();
  late final RpgGame _game = RpgGame(
    fieldBoundaryKey: _fieldKey,
    onReturnToTitle: () => setState(() => _started = false),
  );

  bool _started = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppStrings.appTitle,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'monospace'),
      // Web版はブラウザの窓が横長になりがちなので、縦横比を収めた枠の中に
      // 描く（ViewportTuning）。アプリ版は縦向きに固定しているので枠は要らない。
      builder: kIsWeb ? (context, child) => ViewportFrame(child: child!) : null,
      home: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            if (!_started)
              TitleScreen(
                onNewGame: () {
                  _game.startNewGame();
                  setState(() => _started = true);
                },
                onDemoStart: () {
                  _game.startNewGame(demo: true);
                  setState(() => _started = true);
                },
                onLoad: () async {
                  final data = await SaveManager.load();
                  if (data == null) return false;
                  _game.startFromSave(data);
                  setState(() => _started = true);
                  return true;
                },
              )
            else
              RepaintBoundary(
                key: _fieldKey,
                child: GameWidget(
                  game: _game,
                  // 初回は onLoad() で全素材を読むので数秒かかる。その間に出す画面。
                  loadingBuilder: (ctx) => const LoadingScreen(),
                  overlayBuilderMap: {
                    RpgGame.overlayHud:        (ctx, g) => Hud(game: g as RpgGame),
                    RpgGame.overlayTransition: (ctx, g) => BattleTransitionOverlay(game: g as RpgGame),
                    RpgGame.overlayBattle:     (ctx, g) => BattleOverlay(game: g as RpgGame),
                    RpgGame.overlayPause:      (ctx, g) => PauseMenu(game: g as RpgGame),
                    RpgGame.overlayGameOver:   (ctx, g) => GameOverOverlay(game: g as RpgGame),
                    RpgGame.overlayNpc:        (ctx, g) => NpcOverlay(game: g as RpgGame),
                    RpgGame.overlayHowToPlay:  (ctx, g) => HowToPlayPanel(
                          closeLabel: HowToPlayStrings.start,
                          onClose: (g as RpgGame).closeHowToPlay,
                          dismissOnBackdropTap: false,
                        ),
                  },
                ),
              ),
            const DebugOverlayBanner(),
          ],
        ),
      ),
    );
  }
}
