import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../config/app_colors.dart';
import '../config/asset_paths.dart';
import '../config/ui_text.dart';
import '../game/audio/audio_manager.dart';
import '../game/data/game_state.dart';
import 'common_widgets.dart';
import 'how_to_play.dart';

/// タイトル画面。
///   - タップでイントロ演出をスキップできる
///   - ニューゲーム／デモプレイ／ロード／設定を選ぶ
///   - クリスタル演出（回転する光条・浮遊する光の粒子・ビネット）
/// 画像アセットは一切使わず、すべてCanvas(Path/Gradient)で描画している。
class TitleScreen extends StatefulWidget {
  final VoidCallback onNewGame;
  /// ある程度育った状態から始められるデモプレイ選択。
  final VoidCallback onDemoStart;
  /// セーブデータがあればロードして true、無ければ false を返す。
  final Future<bool> Function() onLoad;

  const TitleScreen({
    super.key,
    required this.onNewGame,
    required this.onDemoStart,
    required this.onLoad,
  });

  @override
  State<TitleScreen> createState() => _TitleScreenState();
}

class _TitleScreenState extends State<TitleScreen>
    with TickerProviderStateMixin {
  late final AnimationController _introCtrl;
  late final AnimationController _glowCtrl;
  bool _uiVisible = false;
  bool _loadError = false;
  bool _loading = false;

  /// BGM/SEのオンオフ設定。RpgGame.onLoad()より前に
  /// このタイトル画面が表示されるため、SettingsManagerから直接ロードする
  /// （game_state.dart参照）。
  GameSettings _settings = GameSettings();
  bool _settingsOpen = false;
  bool _howToPlayOpen = false;

  @override
  void initState() {
    super.initState();
    _introCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2300),
    );
    _introCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _revealUi();
      }
    });
    _introCtrl.forward();

    // クリスタルの明滅・光条の回転（常時ループ）
    _glowCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat(reverse: true);

    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final s = await SettingsManager.load();
    AudioManager.instance.applySettings(
      bgmEnabled: s.bgmEnabled,
      seEnabled: s.seEnabled,
    );
    if (!mounted) return;
    setState(() => _settings = s);
  }

  Future<void> _toggleBgm() async {
    setState(() => _settings.bgmEnabled = !_settings.bgmEnabled);
    await SettingsManager.save(_settings);
    AudioManager.instance.applySettings(
      bgmEnabled: _settings.bgmEnabled,
      seEnabled: _settings.seEnabled,
    );
    if (_settings.bgmEnabled) AudioManager.instance.playBgm(BgmAssets.title);
  }

  Future<void> _toggleSe() async {
    setState(() => _settings.seEnabled = !_settings.seEnabled);
    await SettingsManager.save(_settings);
    AudioManager.instance.applySettings(
      bgmEnabled: _settings.bgmEnabled,
      seEnabled: _settings.seEnabled,
    );
  }

  void _revealUi() {
    Future.delayed(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _uiVisible = true);
    });
  }

  /// イントロ中にタップされたら、待たずに演出を完了させる。
  /// ブラウザの自動再生ブロック対策として、タップ（ユーザー操作）のタイミングで
  /// タイトルBGMの再生を試みる（ブラウザはユーザー操作前の自動再生を拒否しうる）。
  void _handleBackgroundTap() {
    AudioManager.instance.playBgm(BgmAssets.title);
    if (_uiVisible || _introCtrl.status == AnimationStatus.completed) return;
    _introCtrl.stop();
    _introCtrl.value = 1.0;
    setState(() => _uiVisible = true);
  }

  Future<void> _handleLoad() async {
    if (_loading) return;
    setState(() => _loading = true);
    final ok = await widget.onLoad();
    if (!mounted) return;
    if (!ok) {
      setState(() { _loading = false; _loadError = true; });
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _loadError = false);
      });
    }
    // ok=true の場合はonLoad内で画面遷移が起きるので、ここでは何もしない。
  }

  @override
  void dispose() {
    _introCtrl.dispose();
    _glowCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _handleBackgroundTap,
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedBuilder(
              animation: Listenable.merge([_introCtrl, _glowCtrl]),
              builder: (context, _) => CustomPaint(
                painter: _TitleBgPainter(
                  introT: _introCtrl.value,
                  glowT: _glowCtrl.value,
                ),
              ),
            ),
            Center(
              child: AnimatedOpacity(
                opacity: _uiVisible ? 1 : 0,
                duration: const Duration(milliseconds: 1000),
                curve: Curves.easeOut,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RichText(
                      textAlign: TextAlign.center,
                      text: TextSpan(
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 40,
                          letterSpacing: 5,
                          color: Colors.white,
                          shadows: [
                            Shadow(color: AppColors.titleGlowNear, blurRadius: 30),
                            Shadow(color: AppColors.titleGlowFar, blurRadius: 60),
                          ],
                        ),
                        children: [
                          TextSpan(text: AppStrings.titleLogoPrefix),
                          TextSpan(
                            text: AppStrings.titleLogoAccent,
                            style: TextStyle(
                              color: AppColors.titleLogoAccent,
                              shadows: [
                                Shadow(color: AppColors.titleAccentGlowNear, blurRadius: 20),
                                Shadow(color: AppColors.titleAccentGlowFar, blurRadius: 40),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      AppStrings.titleSubtitle,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        letterSpacing: 3,
                        color: AppColors.titleSubtitle,
                      ),
                    ),
                    const SizedBox(height: 44),
                    _TitleMenuButton(
                      label: AppStrings.titleNewGame,
                      onTap: _uiVisible ? widget.onNewGame : null,
                    ),
                    const SizedBox(height: 12),
                    _TitleMenuButton(
                      label: AppStrings.titleDemoPlay,
                      onTap: _uiVisible ? widget.onDemoStart : null,
                    ),
                    const SizedBox(height: 12),
                    _TitleMenuButton(
                      label: _loading ? AppStrings.titleLoading : AppStrings.titleLoad,
                      onTap: (_uiVisible && !_loading) ? _handleLoad : null,
                    ),
                    const SizedBox(height: 10),
                    AnimatedOpacity(
                      opacity: _loadError ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Text(
                        AppStrings.titleNoSaveData,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: AppColors.textDanger,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _TitleMenuButton(
                      label: AppStrings.titleSettings,
                      onTap: _uiVisible
                          ? () => setState(() => _settingsOpen = true)
                          : null,
                    ),
                  ],
                ),
              ),
            ),
            if (_settingsOpen) _buildSettingsPopup(),
            if (_howToPlayOpen)
              HowToPlayPanel(
                closeLabel: HowToPlayStrings.close,
                onClose: () => setState(() => _howToPlayOpen = false),
              ),
          ],
        ),
      ),
    );
  }

  /// サウンド設定ポップアップ（BGM/SEのオンオフ）。
  /// GameSettingsはこの画面が独自にロード/保存する（SettingsManager経由、
  /// RpgGame.onLoad()には依存しない）。
  Widget _buildSettingsPopup() {
    return Positioned.fill(
      child: GestureDetector(
        onTap: () => setState(() => _settingsOpen = false),
        child: Container(
          color: Colors.black54,
          alignment: Alignment.center,
          child: GestureDetector(
            onTap: () {},
            child: GamePanel(
              padding: 20,
              child: SizedBox(
                width: 240,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppStrings.settingsSound,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _settingsToggleRow(
                      AppStrings.settingsBgm,
                      _settings.bgmEnabled,
                      _toggleBgm,
                    ),
                    const SizedBox(height: 10),
                    _settingsToggleRow(
                      AppStrings.settingsSe,
                      _settings.seEnabled,
                      _toggleSe,
                    ),
                    const SizedBox(height: 18),
                    GameButton(
                      label: HowToPlayStrings.entry,
                      height: 40,
                      onTap: () => setState(() {
                        _settingsOpen = false;
                        _howToPlayOpen = true;
                      }),
                    ),
                    const SizedBox(height: 10),
                    GameButton(
                      label: AppStrings.settingsClose,
                      height: 40,
                      onTap: () => setState(() => _settingsOpen = false),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _settingsToggleRow(String label, bool enabled, VoidCallback onToggle) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 14,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        SizedBox(
          width: 84,
          child: GameButton(
            label: enabled ? AppStrings.settingsOn : AppStrings.settingsOff,
            height: 36,
            fontSize: 13,
            onTap: onToggle,
          ),
        ),
      ],
    );
  }
}

/// タイトルメニューの選択肢ボタン（ニューゲーム/ロード共通）。
class _TitleMenuButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const _TitleMenuButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap != null
          ? () {
              AudioManager.instance.playSe(SeAssets.confirm);
              onTap!();
            }
          : null,
      child: Container(
        width: 220,
        padding: const EdgeInsets.symmetric(vertical: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: onTap != null
                ? [AppColors.buttonTop, AppColors.buttonBottom]
                : [AppColors.buttonDisabledTop, AppColors.buttonDisabledBottom],
          ),
          border: Border.all(color: AppColors.border, width: 2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(label,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 2,
            color: onTap != null ? AppColors.textPrimary : AppColors.textDisabled,
          ),
        ),
      ),
    );
  }
}

/// 星空・クリスタルの出現演出を描画する。
/// introT: 0→1でクリスタルが出現しきる。glowT: 0→1→0を繰り返す明滅用。
class _TitleBgPainter extends CustomPainter {
  final double introT;
  final double glowT;
  _TitleBgPainter({required this.introT, required this.glowT});

  // 固定シードの星配置（毎回同じ配置になるようにする）
  static final _stars = List.generate(70, (i) {
    final rnd = math.Random(9000 + i);
    return [
      rnd.nextDouble(),                 // x比率
      rnd.nextDouble(),                 // y比率
      1.0 + rnd.nextDouble() * 1.8,     // 大きさ(半径px)
      rnd.nextDouble(),                 // またたきの位相ずれ
    ];
  });

  // 浮遊する光の粒子（クリスタル周囲）
  static final _sparkles = List.generate(14, (i) {
    final rnd = math.Random(4200 + i);
    return [
      rnd.nextDouble() * 2 * math.pi, // 初期角度
      0.35 + rnd.nextDouble() * 0.35, // 中心からの半径比率
      rnd.nextDouble(),               // 速度・位相のずれ
      0.8 + rnd.nextDouble() * 1.6,   // 粒子サイズ
    ];
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;

    // 1. 背景（中央がわずかに明るい暗闇のグラデーション）
    final bgPaint = Paint()
      ..shader = RadialGradient(
        center: Alignment.center,
        radius: 1.0,
        colors: [AppColors.titleBgCenter, AppColors.titleBgEdge],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), bgPaint);

    // 2. 星（早い段階でフェードイン。イントロの最初25%で出揃う）
    final starsIn = (introT / 0.25).clamp(0.0, 1.0);
    if (starsIn > 0) {
      for (final s in _stars) {
        final twinkle = 0.4 + 0.6 * (0.5 + 0.5 * math.sin(
            (glowT * 2 * math.pi) + (s[3]) * 2 * math.pi));
        final paint = Paint()
          ..color = Colors.white.withValues(alpha: 0.8 * starsIn * twinkle);
        canvas.drawCircle(
          Offset(w * (s[0]), h * (s[1])),
          s[2],
          paint,
        );
      }
    }

    // 3. クリスタル（イントロの25%〜100%でせり上がるように出現）
    final crystalT = ((introT - 0.25) / 0.75).clamp(0.0, 1.0);
    if (crystalT > 0) {
      final ease = 1 - math.pow(1 - crystalT, 3).toDouble();
      final cx = w / 2;
      final cy = h * 0.42;
      final center = Offset(cx, cy);
      final baseSize = math.min(w, h) * 0.22;
      final scale = 0.4 + 0.6 * ease;
      final s = baseSize * scale;
      final glowPulse = 0.6 + 0.4 * (0.5 + 0.5 * math.sin(glowT * 2 * math.pi));
      final opacity = ease;

      _drawLightRays(canvas, center, s * 2.6, opacity * glowPulse);
      _drawCrystal(canvas, center, s, opacity: opacity, glow: glowPulse);
      _drawSparkles(canvas, center, s, opacity);
    }

    // 4. ビネット（周辺減光でロゴ・クリスタルを浮き立たせる）
    final vignette = Paint()
      ..shader = RadialGradient(
        center: Alignment.center,
        radius: 0.95,
        colors: [Colors.transparent, Colors.black.withValues(alpha: 0.45)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), vignette);
  }

  /// クリスタルの背後に、ゆっくり回転する光条を描く。
  void _drawLightRays(Canvas canvas, Offset center, double radius, double opacity) {
    if (opacity <= 0) return;
    const rayCount = 8;
    final rotation = glowT * 2 * math.pi * 0.5; // ゆっくり回転
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.10 * opacity),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    for (int i = 0; i < rayCount; i++) {
      final angle = (i / rayCount) * 2 * math.pi;
      final path = Path()
        ..moveTo(0, 0)
        ..lineTo(radius * math.cos(angle - 0.06), radius * math.sin(angle - 0.06))
        ..lineTo(radius * math.cos(angle + 0.06), radius * math.sin(angle + 0.06))
        ..close();
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  /// クリスタル周囲を浮遊する光の粒子。
  void _drawSparkles(Canvas canvas, Offset center, double s, double opacity) {
    if (opacity <= 0) return;
    for (final sp in _sparkles) {
      final baseAngle = sp[0];
      final radiusRatio = sp[1];
      final speedPhase = sp[2];
      final size = sp[3];
      final t = glowT + speedPhase;
      final angle = baseAngle + t * 2 * math.pi * 0.3;
      final bob = math.sin(t * 2 * math.pi) * s * 0.08;
      final r = s * (1.3 + radiusRatio);
      final pos = center + Offset(math.cos(angle) * r, math.sin(angle) * r + bob);
      final twinkle = 0.3 + 0.7 * (0.5 + 0.5 * math.sin(t * 2 * math.pi * 2));
      canvas.drawCircle(
        pos, size,
        Paint()..color = Colors.white.withValues(alpha: 0.5 * opacity * twinkle),
      );
    }
  }

  void _drawCrystal(Canvas canvas, Offset center, double s,
      {required double opacity, required double glow}) {
    if (opacity <= 0) return;

    // 外側のグロー（ぼかし）
    final glowPaint = Paint()
      ..color = Color.fromRGBO(120, 190, 255, 0.45 * opacity * glow)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.9);
    canvas.drawCircle(center, s * 0.9, glowPaint);

    final glowPaint2 = Paint()
      ..color = Color.fromRGBO(200, 230, 255, 0.35 * opacity * glow)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.4);
    canvas.drawCircle(center, s * 0.5, glowPaint2);

    // クリスタル本体（縦長の六角形＝カットされた宝石のシルエット）
    final path = Path();
    final top    = center + Offset(0, -s);
    final upperL = center + Offset(-s * 0.55, -s * 0.35);
    final upperR = center + Offset(s * 0.55, -s * 0.35);
    final lowerL = center + Offset(-s * 0.35, s * 0.55);
    final lowerR = center + Offset(s * 0.35, s * 0.55);
    final bottom = center + Offset(0, s * 0.95);
    path.moveTo(top.dx, top.dy);
    path.lineTo(upperR.dx, upperR.dy);
    path.lineTo(lowerR.dx, lowerR.dy);
    path.lineTo(bottom.dx, bottom.dy);
    path.lineTo(lowerL.dx, lowerL.dy);
    path.lineTo(upperL.dx, upperL.dy);
    path.close();

    final bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.fromRGBO(255, 255, 255, opacity),
          Color.fromRGBO(150, 210, 255, opacity),
          Color.fromRGBO(70, 130, 220, opacity),
        ],
      ).createShader(path.getBounds());
    canvas.drawPath(path, bodyPaint);

    // ファセット（中心の縦の光の筋、および斜めの切り込み線）でカット面の質感を出す
    final facetPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.55 * opacity)
      ..strokeWidth = math.max(1.0, s * 0.03);
    canvas.drawLine(top, bottom, facetPaint);
    canvas.drawLine(upperL, lowerR, facetPaint..color = Colors.white.withValues(alpha: 0.25 * opacity));
    canvas.drawLine(upperR, lowerL, facetPaint..color = Colors.white.withValues(alpha: 0.25 * opacity));
    canvas.drawLine(upperL, upperR, facetPaint..color = Colors.white.withValues(alpha: 0.35 * opacity));
    canvas.drawLine(lowerL, lowerR, facetPaint..color = Colors.white.withValues(alpha: 0.2 * opacity));

    // 輪郭線
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.7 * opacity),
    );
  }

  @override
  bool shouldRepaint(_TitleBgPainter old) =>
      old.introT != introT || old.glowT != glowT;
}
