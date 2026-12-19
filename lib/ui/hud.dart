import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../config/app_colors.dart';
import '../config/ui_text.dart';
import '../config/tuning.dart';
import '../game/data/sprite_spec.dart';
import '../game/rpg_game.dart';

/// フィールド操作HUD。
/// 「スワイプ→フローティングスティック」方式。
/// 画面のどこからでもドラッグを開始でき、開始地点にスティックが浮かび上がる。
class Hud extends StatefulWidget {
  final RpgGame game;
  const Hud({super.key, required this.game});

  @override
  State<Hud> createState() => _HudState();
}

class _HudState extends State<Hud> {
  Offset? _origin;
  Offset? _current;
  CharDir? _heldDir;

  // 可動範囲・遊び・ヒステリシスの調整は config/tuning.dart (FieldTuning) で行う。
  static const double _maxRadius = FieldTuning.stickMaxRadius;
  static const double _deadZone  = FieldTuning.stickDeadZone;

  void _onPanStart(DragStartDetails d) {
    setState(() {
      _origin  = d.localPosition;
      _current = d.localPosition;
    });
  }

  void _onPanUpdate(DragUpdateDetails d) {
    if (_origin == null) return;
    final newPos = d.localPosition;
    // 見た目の再描画は2px以上動いた時だけ（毎イベントsetStateすると
    // 描画負荷が増えるため）。方向判定自体は毎回行うので操作性は変わらない。
    final visiblyMoved = (newPos - _current!).distance > 2.0;
    _current = newPos;
    if (visiblyMoved) setState(() {});

    final delta = _current! - _origin!;
    if (delta.distance < _deadZone) {
      if (_heldDir != null) {
        widget.game.stopHold(_heldDir!);
        _heldDir = null;
      }
      return;
    }
    final absDx = delta.dx.abs(), absDy = delta.dy.abs();
    // 斜め付近での方向切り替えにヒステリシス（1.3倍のマージン）を持たせ、
    // 指の微妙なブレで上下左右がパタパタ切り替わって歩行アニメが
    // リセットされ続ける（カクつく）のを防ぐ。
    const hysteresis = FieldTuning.dirHysteresis;
    CharDir dir;
    if (_heldDir == CharDir.left || _heldDir == CharDir.right) {
      dir = absDy > absDx * hysteresis
          ? (delta.dy > 0 ? CharDir.down : CharDir.up)
          : (delta.dx > 0 ? CharDir.right : CharDir.left);
    } else if (_heldDir == CharDir.up || _heldDir == CharDir.down) {
      dir = absDx > absDy * hysteresis
          ? (delta.dx > 0 ? CharDir.right : CharDir.left)
          : (delta.dy > 0 ? CharDir.down : CharDir.up);
    } else {
      dir = absDx > absDy
          ? (delta.dx > 0 ? CharDir.right : CharDir.left)
          : (delta.dy > 0 ? CharDir.down : CharDir.up);
    }
    if (dir != _heldDir) {
      if (_heldDir != null) widget.game.stopHold(_heldDir!);
      widget.game.startHold(dir);
      _heldDir = dir;
    }
  }

  void _endDrag() {
    if (_heldDir != null) widget.game.stopHold(_heldDir!);
    _heldDir = null;
    // ほとんど動かさずに指を離した場合はタップとみなす
    // （水辺での回復など、フィールドタップ操作に使う）。
    final wasTap = _origin != null && _current != null
        && (_current! - _origin!).distance < _deadZone;
    if (wasTap) widget.game.onFieldTap();
    setState(() {
      _origin  = null;
      _current = null;
    });
  }

  Offset _clampedKnob() {
    final delta = _current! - _origin!;
    final dist  = delta.distance;
    if (dist <= _maxRadius) return _current!;
    return _origin! + delta * (_maxRadius / dist);
  }

  /// スワイプ検出から除外する画面端の幅。
  /// OSが申告するジェスチャー領域(systemGestureInsets)と、tuning.dart の
  /// 最低値のうち大きい方を採用する。OSが0を返す端末・表示モードでも
  /// 最低限の余白を確保するための二段構え。
  EdgeInsets _gestureExclusion(BuildContext context) {
    // Web版では除外しない。
    // 画面端を空ける目的は「通知シェード・戻る・ホームというOSのジェスチャーを
    // 奪わないこと」であり、ブラウザ上にはそれが無い（ブラウザ自身のスクロールや
    // 履歴スワイプは web/index.html の touch-action / overscroll-behavior で
    // 止めてある）。Webで端を空けると、ただ操作できない帯が増えるだけになる。
    if (kIsWeb) return EdgeInsets.zero;
    final g = MediaQuery.of(context).systemGestureInsets;
    return EdgeInsets.only(
      top:    math.max(g.top,    FieldTuning.gestureEdgeTop),
      left:   math.max(g.left,   FieldTuning.gestureEdgeSide),
      right:  math.max(g.right,  FieldTuning.gestureEdgeSide),
      bottom: math.max(g.bottom, FieldTuning.gestureEdgeBottom),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 入力レイヤだけを画面端から内側に寄せる。スワイプ検出を画面全体に
    // 敷くと、通知シェードの引き下ろし・戻るジェスチャーをアプリが奪ってしまう
    // （SafeArea だけでは、インセットが報告されない表示モードで無効になる）。
    // SafeArea は表示位置が必要な MENU ボタンにだけ掛ける。
    final exclusion = _gestureExclusion(context);

    return Stack(
      children: [
        // スワイプ検出エリア（画面端のOSジェスチャー領域を除く）＋
        // フローティングスティック表示。
        // ※スティックの描画は GestureDetector の子のままにしてある。
        // 別レイヤに分けると座標系（localPosition の原点）がずれるため。
        Positioned(
          top:    exclusion.top,
          left:   exclusion.left,
          right:  exclusion.right,
          bottom: exclusion.bottom,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onPanStart:  _onPanStart,
            onPanUpdate: _onPanUpdate,
            onPanEnd:    (_) => _endDrag(),
            onPanCancel: _endDrag,
            child: _origin == null
                ? const SizedBox.expand()
                : CustomPaint(
                    painter: _StickPainter(origin: _origin!, knob: _clampedKnob()),
                    size: Size.infinite,
                  ),
          ),
        ),
        // MENUボタン（右下、固定・タップ専用）
        SafeArea(
          child: Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 16, bottom: 28),
              child: GestureDetector(
                onTap: widget.game.openPause,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    border: Border.all(color: AppColors.borderTranslucent, width: 2),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(FieldStrings.menuButton,
                    style: TextStyle(color: AppColors.textPrimary,
                                     fontSize: 13, fontWeight: FontWeight.bold,
                                     fontFamily: 'monospace')),
                ),
              ),
            ),
          ),
        ),
        // 水辺タップ回復エフェクト（widget.game.healPulseの変化を監視）
        Positioned.fill(
          child: _PulseEffect(
            trigger: widget.game.healPulse,
            text: FieldStrings.healEffect,
            glowColor: AppColors.healGlow,
            textColor: AppColors.healText,
          ),
        ),
      ],
    );
  }
}

/// 水辺タップ回復・レベルアップ等のフィードバック演出（共通化）。
/// 画面が淡く光る＋テキストが浮かぶ演出を、trigger（ValueNotifier）が
/// 変化するたびに再生する。文言・色を差し替えて複数の用途で使い回す。
class _PulseEffect extends StatefulWidget {
  final ValueNotifier<int> trigger;
  final String text;
  final Color glowColor;
  final Color textColor;
  const _PulseEffect({
    required this.trigger,
    required this.text,
    required this.glowColor,
    required this.textColor,
  });

  @override
  State<_PulseEffect> createState() => _PulseEffectState();
}

class _PulseEffectState extends State<_PulseEffect>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    widget.trigger.addListener(_onTrigger);
  }

  void _onTrigger() => _ctrl.forward(from: 0);

  @override
  void dispose() {
    widget.trigger.removeListener(_onTrigger);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = _ctrl.value;
          if (t <= 0 || t >= 1) return const SizedBox.shrink();
          final fadeIn  = (t / 0.25).clamp(0.0, 1.0);
          final fadeOut = t > 0.6 ? 1 - ((t - 0.6) / 0.4).clamp(0.0, 1.0) : 1.0;
          final opacity = fadeIn * fadeOut;
          final riseY = -30.0 * t;
          return Stack(
            children: [
              // 画面全体を淡く光らせる
              Positioned.fill(
                child: Opacity(
                  opacity: 0.25 * opacity,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: [widget.glowColor, Colors.transparent],
                      ),
                    ),
                  ),
                ),
              ),
              Center(
                child: Transform.translate(
                  offset: Offset(0, riseY),
                  child: Opacity(
                    opacity: opacity,
                    child: Text(
                      widget.text,
                      style: TextStyle(
                        color: widget.textColor,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                        shadows: const [Shadow(color: Colors.black, blurRadius: 6)],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StickPainter extends CustomPainter {
  final Offset origin, knob;
  _StickPainter({required this.origin, required this.knob});

  @override
  void paint(Canvas canvas, Size size) {
    final basePaint = Paint()..color = Colors.black.withValues(alpha: 0.35);
    final ringPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final knobPaint = Paint()..color = Colors.white.withValues(alpha: 0.55);

    canvas.drawCircle(origin, FieldTuning.stickMaxRadius, basePaint);
    canvas.drawCircle(origin, FieldTuning.stickMaxRadius, ringPaint);
    canvas.drawCircle(knob, FieldTuning.stickMaxRadius / 2, knobPaint);
  }

  @override
  bool shouldRepaint(_StickPainter old) => old.origin != origin || old.knob != knob;
}
