import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../config/app_colors.dart';
import '../config/asset_paths.dart';
import '../config/tuning.dart';
import '../config/ui_text.dart';
import '../game/data/asset_loader.dart';
import '../game/data/sprite_spec.dart';

/// 歩きのコマ番号（HeroSheet の列）。経過時間から決まる。
int loadingWalkFrame(Duration elapsed) =>
    (elapsed.inMilliseconds ~/ LoadingTuning.frameMs) % HeroSheet.walkFrames;

/// 「よみこみちゅう」の後ろに付ける点（0〜3個）。
/// 文字幅が変わって文字列が揺れないよう、足りない分は空白で埋める。
String loadingDots(Duration elapsed) {
  final n = (elapsed.inMilliseconds ~/ LoadingTuning.dotMs) % 4;
  return '.' * n + ' ' * (3 - n);
}

/// ゲームの読み込み中（RpgGame.onLoad の間）に出す画面。
/// 画面の右下で、主人公が右向きに歩き、足元の地面が左へ流れる。
///
/// 主人公の絵は RpgGame の読み込みとは別にここで読む。読めるまでの間や
/// 読めなかった時は、文字と地面だけを出す。
class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key, this.loadHero = _loadHero});

  /// 主人公のシートを読む処理。テストで差し替えられるようにしてある。
  final Future<ui.Image?> Function() loadHero;

  static Future<ui.Image?> _loadHero() =>
      loadImageOrNull(ImageAssets.hero, 'LoadingScreen');

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _elapsed = Duration.zero;
  ui.Image? _hero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((t) => setState(() => _elapsed = t))..start();
    widget.loadHero().then((img) {
      if (mounted && img != null) setState(() => _hero = img);
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 画面の右下に「よみこみちゅう…」と歩く主人公を小さく出す。
    return ColoredBox(
      color: AppColors.fieldBackground,
      child: SafeArea(
        child: Align(
          alignment: Alignment.bottomRight,
          child: Padding(
            padding: const EdgeInsets.all(LoadingTuning.margin),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  AppStrings.loading + loadingDots(_elapsed),
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(width: 8),
                CustomPaint(
                  size: const Size(LoadingTuning.heroSize * 1.5, LoadingTuning.heroSize + 6),
                  painter: _WalkPainter(
                    hero: _hero,
                    frame: loadingWalkFrame(_elapsed),
                    groundOffset:
                        _elapsed.inMilliseconds / 1000 * LoadingTuning.groundSpeed,
                    groundColor: AppColors.textDim,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WalkPainter extends CustomPainter {
  _WalkPainter({
    required this.hero,
    required this.frame,
    required this.groundOffset,
    required this.groundColor,
  });

  final ui.Image? hero;
  final int frame;
  final double groundOffset;
  final Color groundColor;

  @override
  void paint(Canvas canvas, Size size) {
    const s = LoadingTuning.heroSize;
    final groundY = size.height - 2;

    // 地面: 短い線を並べて左へ流す。
    final dash = Paint()
      ..color = groundColor
      ..strokeWidth = 2;
    const gap = LoadingTuning.groundDashGap;
    for (var x = -(groundOffset % gap); x < size.width; x += gap) {
      canvas.drawLine(Offset(x, groundY), Offset(x + gap / 2, groundY), dash);
    }

    final img = hero;
    if (img == null) return;
    const cell = HeroSheet.cellSize;
    final src = Rect.fromLTWH(
      (frame * cell).toDouble(),
      (CharDir.right.row * cell).toDouble(),
      cell.toDouble(),
      cell.toDouble(),
    );
    final dst = Rect.fromLTWH((size.width - s) / 2, groundY - s, s, s);
    canvas.drawImageRect(img, src, dst, Paint()..filterQuality = FilterQuality.none);
  }

  @override
  bool shouldRepaint(_WalkPainter old) =>
      old.hero != hero || old.frame != frame || old.groundOffset != groundOffset ||
      old.groundColor != groundColor;
}
