import 'package:flutter/material.dart';

import '../config/app_colors.dart';
import '../config/asset_paths.dart';
import '../game/audio/audio_manager.dart';

/// 画面をまたいで共通で使う「枠」「ボタン」のウィジェット。
///
/// 配色・枠線・グラデーションの定義を画面ごとに複製すると、
/// 見た目を変えたい時に直し忘れが起きるため、ここに集約している。
///
/// 【方針】config/app_colors.dart の配色を使うのはここだけにする（各画面は
/// このウィジェットを組み立てるだけ）。**新しい画面を作る時も、枠・ボタンを
/// 自前で書かずにここのウィジェットを使うこと。** 画面ごとに違うのは
/// padding や角丸の大きさ程度なので、それらは引数で受ける。
class GamePanel extends StatelessWidget {
  final Widget child;

  /// 内側の余白。画面ごとに詰め具合が違うため引数化している
  /// （戦闘=8 / メニュー=10 / NPC会話=12 が既存の値）。
  final double padding;

  /// 角丸の半径（戦闘=4 / メニュー・NPC=6 が既存の値）。
  final double radius;

  const GamePanel({
    super.key,
    required this.child,
    this.padding = 10,
    this.radius = 6,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.panelTop, AppColors.panelBottom],
        ),
        border: Border.all(color: AppColors.border, width: 2),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child,
    );
  }
}

/// 共通のボタン。`onTap`がnullなら無効色（押せない状態）で描く。
/// ※戦闘コマンド(_cmdBtn)とNPC会話の選択肢(_button)を統合したもの。
class GameButton extends StatelessWidget {
  final String label;

  /// nullなら無効表示（グレー＋タップ無効）。
  final VoidCallback? onTap;

  final double height;
  final double fontSize;

  /// 長いラベルを1行に収めて「…」で省略するか。
  /// 戦闘のまほう・どうぐ一覧のように名前が長くなりうる場所でtrueにする。
  final bool ellipsis;

  const GameButton({
    super.key,
    required this.label,
    required this.onTap,
    this.height = 48,
    this.fontSize = 14,
    this.ellipsis = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return GestureDetector(
      // ゲーム内の決定音はここ1箇所に集約する。
      // battle_overlay(_cmdBtn)・npc_overlay(_button)はここを経由するため
      // 個別に鳴らす必要が無い。ただしpause_menu.dartは独自のGestureDetectorを
      // 多用しており、タブ切替・装備選択等には決定音が鳴らない（未対応）。
      onTap: enabled
          ? () {
              AudioManager.instance.playSe(SeAssets.confirm);
              onTap!();
            }
          : null,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: height,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: enabled
                ? [AppColors.buttonTop, AppColors.buttonBottom]
                : [AppColors.buttonDisabledTop, AppColors.buttonDisabledBottom],
          ),
          border: Border.all(color: AppColors.border, width: 2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: ellipsis ? 1 : null,
          overflow: ellipsis ? TextOverflow.ellipsis : null,
          style: TextStyle(
            color: enabled ? AppColors.textPrimary : AppColors.textDisabled,
            fontSize: fontSize,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
