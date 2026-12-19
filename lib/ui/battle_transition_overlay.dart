import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

import '../game/rpg_game.dart';

/// 戦闘突入演出（渦巻きズーム）。
///   フィールドのスナップショットを中心から回転させながら縮小・フェードアウトさせ、
///   完了したら戦闘オーバーレイに切り替える。
/// 1フレームごとの変化量(angle+=0.11, scale*=0.94, alpha-=0.028、
/// 60fps換算で約35フレーム=約580ms)を、時間ベースのアニメーションに変換している。
class BattleTransitionOverlay extends StatefulWidget {
  final RpgGame game;
  const BattleTransitionOverlay({super.key, required this.game});

  @override
  State<BattleTransitionOverlay> createState() => _BattleTransitionOverlayState();
}

class _BattleTransitionOverlayState extends State<BattleTransitionOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 580),
    );
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.game.onTransitionDone();
      }
    });
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t     = _ctrl.value;
          final angle = t * 6.4;                       // 0.11rad × 約58フレーム相当の回転量
          final scale = math.pow(0.94, t * 35).toDouble();
          final alpha = (1.0 - t).clamp(0.0, 1.0);
          return CustomPaint(
            painter: _SpiralPainter(
              image: widget.game.transitionSnapshot,
              angle: angle, scale: scale, alpha: alpha,
            ),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

class _SpiralPainter extends CustomPainter {
  final ui.Image? image;
  final double angle, scale, alpha;
  _SpiralPainter({
    required this.image,
    required this.angle,
    required this.scale,
    required this.alpha,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.black);
    final img = image;
    if (img == null || alpha <= 0) return;

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(angle);
    canvas.scale(scale);
    final paint = Paint()..color = Color.fromRGBO(255, 255, 255, alpha);
    final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    final dst = Rect.fromCenter(center: Offset.zero, width: size.width, height: size.height);
    canvas.drawImageRect(img, src, dst, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpiralPainter old) =>
      old.angle != angle || old.scale != scale || old.alpha != alpha || old.image != image;
}
