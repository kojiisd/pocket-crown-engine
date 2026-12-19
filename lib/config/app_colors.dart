import 'package:flutter/material.dart';

import 'resources.dart';

// ================================================================
//  配色の一元管理（UIテーマ）
//
//  【このファイルの目的】
//  色を役割ごとに名前を付けて集約し、1箇所の変更（または theme.json）で
//  UI全体の色味を一括で変えられるようにする。
//
//  【運用ルール】
//  - UIで色を使う時は必ずこのクラスの値を参照する。
//    Color(0x......) をウィジェット内に直接書かない。
//  - 「この画面だけ特別な色」が必要になったら、その場に書かずに
//    ここへ意味のある名前で追加する。
//  - 色の意味（役割）で名前を付ける。'blue800' のような見た目由来の
//    名前にすると、テーマ変更時に名前と実態がずれるため避ける。
//
//  【リソースによる差し替え】
//  各色は **getter** になっており、
//  `assets/data/theme.json` に同名のキーがあればそちらが優先される。
//  JSONが無い／項目が欠けている場合は、このファイルの既定値が使われる。
//
//  ※const ではないため、`const TextStyle(color: AppColors.x)` のような
//    **const式の中では使えない**。その場合は const を外すこと。
// ================================================================

/// UI全体で使う配色パレット。
/// 既定値は `_def*`（const）として保持し、getter が theme.json を優先して返す。
class AppColors {
  const AppColors._();

  // ── テキスト ──
  static const Color _defTextPrimary = Color(0xFFCCE0FF);
  static const Color _defTextDim = Color(0xFF7A9AD8);
  static const Color _defTextAccent = Color(0xFFFFDD44);
  static const Color _defTextDanger = Color(0xFFFF7777);
  static const Color _defTextDisabled = Colors.grey;

  /// 標準の本文テキスト（明るい青白）
  static Color get textPrimary => Res.color('textPrimary', _defTextPrimary);
  /// 補助・ラベル用のくすんだテキスト
  static Color get textDim => Res.color('textDim', _defTextDim);
  /// 強調テキスト（数値・選択中項目）
  static Color get textAccent => Res.color('textAccent', _defTextAccent);
  /// 危険な操作（タイトルへ戻る等）
  static Color get textDanger => Res.color('textDanger', _defTextDanger);
  /// 無効状態のテキスト
  static Color get textDisabled => Res.color('textDisabled', _defTextDisabled);

  // ── ウィンドウ・パネル ──
  static const Color _defPanelTop = Color(0xFF0E2258);
  static const Color _defPanelBottom = Color(0xFF05102A);
  static const Color _defPanelTitleMid = Color(0xFF162D6A);
  static const Color _defBorder = Color(0xFF5A8FFF);
  static const Color _defBorderFaint = Color(0x1F5A8FFF);
  static const Color _defBorderUnselected = Color(0x335A8FFF);
  static const Color _defBorderTranslucent = Color(0x995A8FFF);
  static const Color _defBattleUiBackground = Color(0xFF030C1E);

  /// ウィンドウ背景グラデーション（上→下）
  static Color get panelTop => Res.color('panelTop', _defPanelTop);
  static Color get panelBottom => Res.color('panelBottom', _defPanelBottom);
  /// メニュー見出しのグラデーション中間色
  static Color get panelTitleMid => Res.color('panelTitleMid', _defPanelTitleMid);
  /// 枠線
  static Color get border => Res.color('border', _defBorder);
  /// 弱い区切り線（項目間）
  static Color get borderFaint => Res.color('borderFaint', _defBorderFaint);
  /// 非選択項目の枠線
  static Color get borderUnselected =>
      Res.color('borderUnselected', _defBorderUnselected);
  /// 半透明の枠線（フィールドのMENUボタン等、背景が透ける場所用）
  static Color get borderTranslucent =>
      Res.color('borderTranslucent', _defBorderTranslucent);
  /// 戦闘画面下部UIの背景
  static Color get battleUiBackground =>
      Res.color('battleUiBackground', _defBattleUiBackground);

  // ── ボタン ──
  static const Color _defButtonTop = Color(0xFF1A3A7A);
  static const Color _defButtonBottom = Color(0xFF0A2050);
  static const Color _defButtonDisabledTop = Color(0xFF0A1828);
  static const Color _defButtonDisabledBottom = Color(0xFF061018);

  static Color get buttonTop => Res.color('buttonTop', _defButtonTop);
  static Color get buttonBottom => Res.color('buttonBottom', _defButtonBottom);
  static Color get buttonDisabledTop =>
      Res.color('buttonDisabledTop', _defButtonDisabledTop);
  static Color get buttonDisabledBottom =>
      Res.color('buttonDisabledBottom', _defButtonDisabledBottom);

  // ── ステータスバー ──
  static const Color _defBarBackground = Color(0xFF05101E);
  static const Color _defBarHpAlly = Color(0xFF38D838);
  static const Color _defBarMpAlly = Color(0xFF3888E0);
  static const Color _defBarHpEnemy = Colors.red;
  static const Color _defBarHpPlayer = Colors.green;
  static const Color _defBarMpPlayer = Color(0xFF4A90E2);

  /// HPバー等の下地
  static Color get barBackground => Res.color('barBackground', _defBarBackground);
  /// 味方HPバー
  static Color get barHpAlly => Res.color('barHpAlly', _defBarHpAlly);
  /// 味方MPバー
  static Color get barMpAlly => Res.color('barMpAlly', _defBarMpAlly);
  /// 戦闘画面の敵HPバー
  static Color get barHpEnemy => Res.color('barHpEnemy', _defBarHpEnemy);
  /// 戦闘画面の主人公HPバー
  static Color get barHpPlayer => Res.color('barHpPlayer', _defBarHpPlayer);
  /// 戦闘画面の主人公MPバー
  static Color get barMpPlayer => Res.color('barMpPlayer', _defBarMpPlayer);

  // ── 戦闘演出 ──
  static const Color _defDamageToEnemy = Color(0xFFFFEE44);
  static const Color _defDamageToPlayer = Color(0xFFFF6060);

  /// 敵に与えたダメージ数値
  static Color get damageToEnemy => Res.color('damageToEnemy', _defDamageToEnemy);
  /// 主人公が受けたダメージ数値
  static Color get damageToPlayer =>
      Res.color('damageToPlayer', _defDamageToPlayer);

  // ── 戦闘背景（空・地面）──
  static const List<Color> _defSkyGradient = [
    Color(0xFF3E7FD8),
    Color(0xFF8FD3FB),
    Color(0xFFD8ECFB),
  ];
  static const Color _defGroundDepthShade = Color(0x4D000000);
  static const Color _defGroundFallback = Color(0xFF3A8A3A);

  /// 空のグラデーション（上→地平線）
  static List<Color> get skyGradient =>
      Res.colorList('skyGradient', _defSkyGradient);
  /// グラデーションの位置。色数と対応させること。
  static const List<double> skyGradientStops = [0.0, 0.7, 1.0];
  /// 地面手前を暗くする深度グラデーションの終端色
  static Color get groundDepthShade =>
      Res.color('groundDepthShade', _defGroundDepthShade);
  /// tileset.png が読めない時の地面フォールバック色
  static Color get groundFallback =>
      Res.color('groundFallback', _defGroundFallback);

  // ── タイトル画面 ──
  static const Color _defTitleBgCenter = Color(0xFF0E1B3A);
  static const Color _defTitleBgEdge = Color(0xFF04060F);
  static const Color _defTitleLogoAccent = Color(0xFF6AB4F5);
  static const Color _defTitleGlowNear = Color(0xE65AB4FF);
  static const Color _defTitleGlowFar = Color(0x805A8FFF);
  static const Color _defTitleAccentGlowNear = Color(0xFF64B4FF);
  static const Color _defTitleAccentGlowFar = Color(0xCC5A8FFF);
  static const Color _defTitleSubtitle = Color(0xB2B4D2FF);

  static Color get titleBgCenter => Res.color('titleBgCenter', _defTitleBgCenter);
  static Color get titleBgEdge => Res.color('titleBgEdge', _defTitleBgEdge);
  /// ロゴ "Crown" 部分の文字色
  static Color get titleLogoAccent =>
      Res.color('titleLogoAccent', _defTitleLogoAccent);
  /// ロゴのグロー（近い光・遠い光）
  static Color get titleGlowNear => Res.color('titleGlowNear', _defTitleGlowNear);
  static Color get titleGlowFar => Res.color('titleGlowFar', _defTitleGlowFar);
  static Color get titleAccentGlowNear =>
      Res.color('titleAccentGlowNear', _defTitleAccentGlowNear);
  static Color get titleAccentGlowFar =>
      Res.color('titleAccentGlowFar', _defTitleAccentGlowFar);
  /// サブタイトル
  static Color get titleSubtitle => Res.color('titleSubtitle', _defTitleSubtitle);

  // ── フィールド演出 ──
  static const Color _defFieldBackground = Color(0xFF0A1008);
  static const Color _defHealGlow = Color(0xFFAFE0FF);
  static const Color _defHealText = Color(0xFF7FE0FF);

  /// フィールド画面の地の色（マップ範囲外に見える余白）
  static Color get fieldBackground =>
      Res.color('fieldBackground', _defFieldBackground);
  /// 水辺回復エフェクトの画面グロー
  static Color get healGlow => Res.color('healGlow', _defHealGlow);
  /// 水辺回復エフェクトのテキスト
  static Color get healText => Res.color('healText', _defHealText);

  // ── フォールバック・デバッグ ──
  static const Color _defSpriteFallback = Color(0xFF4F86F7);
  static const Color _defParseFallback = Color(0xFFFF00FF);
  static const Color _defDebugBannerBg = Color(0xCCB00000);
  static const Color _defDebugBannerText = Color(0xFFFFFF66);

  /// スプライトが読めない時の代替矩形
  static Color get spriteFallback =>
      Res.color('spriteFallback', _defSpriteFallback);
  /// JSONの色指定が不正だった時のフォールバック（目立つマゼンタ）
  /// ※これ自体は差し替え不可。差し替え可能にすると、
  /// 「色の設定を間違えた」ことに気づけなくなるため。
  static const Color parseFallback = _defParseFallback;
  /// デバッグ赤帯の背景・文字
  /// ※デバッグ表示も差し替え不可（リソース側の不備を表示する経路なので、
  /// リソースに依存させると原因が見えなくなる）。
  static const Color debugBannerBg = _defDebugBannerBg;
  static const Color debugBannerText = _defDebugBannerText;

  /// 完全透明（FlameGameの背景など）
  static const Color transparent = Color(0x00000000);

  // ── ゲームオーバー画面 ──
  static const Color _defGameOverText = Color(0xFFFF3B3B);
  static const Color _defGameOverGlow = Color(0xB3FF0000);

  static Color get gameOverText => Res.color('gameOverText', _defGameOverText);
  static Color get gameOverGlow => Res.color('gameOverGlow', _defGameOverGlow);
}
