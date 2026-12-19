import 'package:flutter/material.dart';

import '../config/tuning.dart';
import '../game/battle/battle_background.dart';
import '../game/data/models.dart';

/// 戦闘フィールド（空・地面・キャラクター）の3層を、同一の傾き変換で重ねる
/// ステージウィジェット。
///
/// 【構成】（z順・奥→手前）
///   z0: BattleSkyLayer     空+山+雲。全面をオーバーサイズで敷く
///   z1: BattleGroundLayer  地面タイル。下部 BattleLayout.groundRatio のみ！
///                          全面にすると不透明な地面が空を覆い隠す（実際に起きたバグ）
///   z2: characterLayer     キャラクター描画（透明背景のGameWidgetを渡す）
///
/// 【不変条件】3層は必ず同じ BattleTilt.matrix / BattleTilt.origin で傾ける。
/// この不変条件は _tilted() を全層で共用することでコード上強制されている。
/// 個別の層だけ変換を変えたくなっても、この構造を崩さないこと。
class BattleStage extends StatelessWidget {
  final double screenWidth;
  final double stageHeight;
  final Widget characterLayer;
  /// マップごとの戦闘背景種別（MapDef.battleBg）。
  final BattleBgType bgType;

  const BattleStage({
    super.key,
    required this.screenWidth,
    required this.stageHeight,
    required this.characterLayer,
    this.bgType = BattleBgType.grass,
  });

  Widget _tilted(Widget child) => Transform(
        alignment: BattleTilt.origin,
        transform: BattleTilt.matrix,
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final overW = screenWidth * BattleTilt.oversizeX;
    final overH = stageHeight * BattleTilt.oversizeY;
    final groundH = stageHeight * BattleLayout.groundRatio;
    final groundOverH = groundH * BattleTilt.oversizeY;

    return SizedBox(
      width: double.infinity,
      height: stageHeight,
      child: ClipRect(
        child: Stack(
          children: [
            // z0: 空（全面・オーバーサイズ）
            Positioned.fill(
              child: _tilted(
                OverflowBox(
                  maxWidth: overW, minWidth: overW,
                  maxHeight: overH, minHeight: overH,
                  alignment: Alignment.bottomCenter,
                  child: BattleSkyLayer(
                    width: overW, height: overH, groundH: groundH, bgType: bgType),
                ),
              ),
            ),
            // z1: 地面（下部のみ・オーバーサイズ）
            // ※ClipRectで自分のPositioned範囲(groundH)に厳密に切り取る。
            //   これが無いと、傾けたOverflowBoxの描画がgroundHの範囲を超えて
            //   上（山のある領域）まではみ出し、山を覆い隠してしまう
            //   （実際に起きたバグ）。
            Positioned(
              left: 0, right: 0, bottom: 0,
              height: groundH,
              child: ClipRect(
                child: _tilted(
                  OverflowBox(
                    maxWidth: overW, minWidth: overW,
                    maxHeight: groundOverH, minHeight: groundOverH,
                    alignment: Alignment.bottomCenter,
                    child: BattleGroundLayer(width: overW, height: groundOverH, bgType: bgType),
                  ),
                ),
              ),
            ),
            // z2: キャラクター（オーバーサイズなし、傾きのみ）
            Positioned.fill(
              child: _tilted(characterLayer),
            ),
          ],
        ),
      ),
    );
  }
}
