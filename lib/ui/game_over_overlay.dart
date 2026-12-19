import 'package:flutter/material.dart';

import '../config/app_colors.dart';
import '../config/ui_text.dart';
import '../game/rpg_game.dart';

/// HPが0になった時のゲームオーバー演出。
/// 暗転→赤い"GAME OVER"文字がフェードイン→点滅する案内→
/// タップでタイトルへ戻る（RpgGame.reviveAndReturnToTitle()を呼ぶ）。
class GameOverOverlay extends StatefulWidget {
  final RpgGame game;
  const GameOverOverlay({super.key, required this.game});

  @override
  State<GameOverOverlay> createState() => _GameOverOverlayState();
}

class _GameOverOverlayState extends State<GameOverOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _fadeCtrl;
  late final AnimationController _blinkCtrl;
  bool _promptVisible = false;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _fadeCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) setState(() => _promptVisible = true);
        });
      }
    });
    _fadeCtrl.forward();

    _blinkCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _blinkCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _promptVisible ? widget.game.reviveAndReturnToTitle : null,
      child: ColoredBox(
        color: Colors.black,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _fadeCtrl,
                builder: (context, _) => Opacity(
                  opacity: _fadeCtrl.value,
                  child: Text(
                    AppStrings.gameOverTitle,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 36,
                      letterSpacing: 6,
                      color: AppColors.gameOverText,
                      shadows: [
                        Shadow(color: AppColors.gameOverGlow, blurRadius: 30),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 40),
              AnimatedBuilder(
                animation: _blinkCtrl,
                builder: (context, _) => Opacity(
                  opacity: _promptVisible ? (1 - 0.85 * _blinkCtrl.value) : 0,
                  child: Text(
                    AppStrings.gameOverPrompt,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 15,
                      letterSpacing: 2,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
