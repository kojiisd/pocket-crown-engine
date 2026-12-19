import 'package:flutter/material.dart';

// ================================================================
//  チューニング値の集約ファイル
//
//  【このファイルの目的】
//  「雲をもう少し上に」「メッセージ枠を小さく」といった見た目・操作感の
//  調整依頼を、ロジックファイルを一切触らずにここの1行変更で完結させる。
//  ロジックとチューニングを分離することで、調整作業が他の挙動を壊す
//  リスクをゼロにする。
//
//  【運用ルール】
//  - 見た目・操作感の調整依頼が来たら、まずこのファイルに該当定数がないか探す。
//  - 新しい調整可能値をロジックに埋め込みそうになったら、必ずここに定数を
//    切り出してから参照する（マジックナンバーをロジックに書かない）。
//  - トップレベル/静的定数のため、変更後は flutter run の再起動が必須。
//  - メッセージ速度テーブル(kMsgSpeedMs)だけは設定機能(GameSettings)と
//    密結合のため game_state.dart にある。速度の調整はそちら。
// ================================================================

/// 戦闘背景の傾き構図。空・地面・キャラクターの3層すべてで共有する。
/// CSSの transform:perspective(1200px) rotateX(14deg) 相当。
class BattleTilt {
  const BattleTilt._();

  /// 傾き変換。3層が必ずこの1つを参照するので、値の変更は自動的に全層へ波及する。
  /// ※rotateX(-0.5)まで強めると山の描画が崩れる。
  ///   強める場合は -0.38 から小刻みに試すこと。
  static final Matrix4 matrix = Matrix4.identity()
    ..setEntry(3, 2, 0.0013)
    ..rotateX(-0.38);

  static const Alignment origin = Alignment.bottomCenter;

  /// 傾けた際に左右端へ隙間が見えないよう、表示幅より広く敷く倍率。
  static const double oversizeX = 1.8;

  /// 縦方向のオーバーサイズ倍率。rotateXで上端が持ち上がる分の余白。
  /// 不足すると画面上部に黒い隙間が見える。傾きを強めたらこれも増やす。
  static const double oversizeY = 1.4;
}

/// 戦闘背景（空・山・雲・地面）の見た目。
class BattleSkyTuning {
  const BattleSkyTuning._();

  /// 山の配置位置（空レイヤー全高に対する上端・下端の割合）。
  /// 傾き変換の圧縮は地平線付近で非常に強く、「空レイヤーの40〜45%の高さ」が
  /// 画面上ではほぼ地平線の位置まで潰れる（テスト用の矩形で実測）。
  /// そのため地平線からの相対計算ではなく、実測に基づく絶対位置（画面上で
  /// 明確に地平線より上に見える範囲）を直接指定している。
  /// 傾き(BattleTilt.matrix)を変更した場合はこの値も再調整が必要。
  static const double mountainTopFrac    = 0.10;
  /// 山と地面の間に空だけの隙間ができないよう、地平線の位置
  /// （実測で40〜45%）にわずかに重なるまで下端を伸ばしてある。
  static const double mountainBottomFrac = 0.47;

  /// 雲の個数
  static const int cloudCount = 7;

  /// 雲の縦配置範囲（空レイヤー全高に対する上端からの比率）。
  /// 「空レイヤーの一番上」基準なので、山の高さを変えても雲は動かない（意図的な設計）。
  static const double cloudTopRangeFactor = 0.06;

  /// 雲の幅（画面幅比の最小値とゆらぎ幅）
  static const double cloudMinWidthFactor = 0.12;
  static const double cloudWidthJitter    = 0.08;

  /// 戦闘地面のタイル1枚の大きさ（地面レイヤー高に対する比率）
  static const double groundTileSizeFactor = 0.20;
}

/// 戦闘画面のレイアウト比率・寸法。
/// ※変更後に画面へ黄黒縞の「BOTTOM OVERFLOWED BY N PIXELS」が出たら
///   Flutter標準のはみ出し警告。stageHeightRatio か msgBoxHeight を削って収める。
class BattleLayout {
  const BattleLayout._();

  /// 画面高さに対する戦闘フィールド（空+地面+キャラ）の割合
  /// まほう・どうぐメニュー（2列グリッド）が通常時のコマンド欄と同程度の
  /// 高さに収まる前提の値。下げすぎると、何も操作していない時の下部の
  /// 余白が目立つ。
  static const double stageHeightRatio = 0.59;

  /// パーティが largePartyThreshold 人以上の時に使うフィールド割合。
  /// HP表示(_buildHpBars)は
  /// 2列のWrapなので3人以上で2行になり、下部UIが1行ぶん（約50px）縦に伸びる。
  /// stageHeightRatio=0.59のままだと下部がはみ出す計算になるため、
  /// 3人以上の時だけフィールドを削って下部に高さを譲る。
  /// 1〜2人の時は stageHeightRatio を使う。
  static const double stageHeightRatioLargeParty = 0.52;

  /// stageHeightRatioLargeParty に切り替えるパーティ人数のしきい値。
  static const int largePartyThreshold = 3;

  /// 戦闘フィールド高に対する地面レイヤーの割合（残りが空）。
  /// 0.62 なら「上38%=空 / 下62%=地面」。
  static const double groundRatio = 0.62;

  /// メッセージ枠の固定高さ(px)
  /// 4行表示してもオーバーフローしない高さにしてある。
  static const double msgBoxHeight = 108;

  /// コマンドボタンの高さ(px)。スマホの親指タップを想定した大きさ。
  static const double cmdBtnHeight = 56;

  /// 決着後にコマンド欄の代わりに出す「タップでとじる」の枠の高さ(px)。
  static const double resultPromptHeight = 44;

  /// まほう・どうぐ・対象選択メニューの2列グリッド表示エリアの高さ(px)。
  /// ボタン2行分(mainAxisExtent40×2+spacing6=86)がちょうど収まる高さに
  /// 若干の余白を足した値（3行目以降はグリッド内スクロールで見る）。
  /// これより小さいと2行目の下端が見切れる。通常時のコマンド欄(120px)より広くなるため、
  /// 画面が小さい端末でオーバーフローが出たらこの値を削って調整すること。
  static const double subMenuGridHeight = 88;
}

/// フィールドの操作感・カメラ。
class FieldTuning {
  const FieldTuning._();

  /// フィールドカメラのズーム倍率
  static const double cameraZoom = 3.0;

  /// フローティングスティックの可動範囲(px)。見た目の円の半径にも使う。
  static const double stickMaxRadius = 44;

  /// これ未満のドラッグ距離は入力とみなさない(px)。
  /// タップ（水辺回復）とスワイプ（移動）の判別閾値も兼ねる。
  static const double stickDeadZone = 12;

  /// 斜め入力付近での方向切り替えの粘り（倍率）。
  /// 1.0=粘りなし。大きいほど現在の軸を維持しやすい＝カクつき防止。
  static const double dirHysteresis = 1.3;

  /// 1マス移動の所要時間(秒)。
  static const double moveDurationSec = 0.14;

  // --- OSのジェスチャーに譲る画面端の幅 ---
  // フィールドのスワイプ検出は「画面のどこからでも開始できる」設計だが、
  // 全画面を当たり判定にすると通知シェードの引き下ろし・戻るジェスチャー・
  // ホームスワイプまで奪ってしまい、端末の基本操作ができなくなる。
  // 実際の除外幅は MediaQuery.systemGestureInsets（OSの申告値）と
  // 以下の最低値のうち大きい方を使う（hud.dart 参照）。
  // OSが0を返す端末・モードでも最低限の余白を確保するための下限値。

  /// 上端（通知シェードの引き下ろし）に譲る最低幅(px)。
  static const double gestureEdgeTop = 48;

  /// 左右端（戻るジェスチャー）に譲る最低幅(px)。
  static const double gestureEdgeSide = 24;

  /// 下端（ホームスワイプ）に譲る最低幅(px)。
  static const double gestureEdgeBottom = 24;
}

/// Web版の表示枠の縦横比（幅 / 高さ）の範囲。
///
/// ゲームは縦持ちのスマホを前提に作っている（アプリ版は縦向きに固定）。
/// ブラウザの横長のウィンドウでは画面いっぱいに広がり、ボタンが画面の端に
/// 離れたり、戦闘の配置が横に間延びしたりするため、Web版ではこの範囲に
/// 収まる枠の中にゲーム全体を描き、余りは黒で埋める（viewport_frame.dart）。
/// 縦持ちのスマホはふつうこの範囲に入るので、枠は画面いっぱいのまま。
class ViewportTuning {
  const ViewportTuning._();

  /// 最も縦長の比率。これより細長い画面では上下に黒帯が出る。
  /// 縦長のスマホ（9:21 ≒ 0.43）まで画面いっぱいに使う。
  static const double minAspect = 9 / 21;

  /// 最も横長の比率。これより横長の画面（PCのブラウザ、横向きのスマホ）では
  /// 左右に黒帯が出る。
  static const double maxAspect = 3 / 4;
}

/// エンカウント時の敵グループ生成に関する調整値。
/// 「敵のサイズ合計が予算を超えない範囲でランダムに
/// 群れを組む」方式（asset_registry.dart の pickEnemyGroup 参照）のための
/// 上限値。ここを変えるだけでバランス調整できるようにしている。
class EncounterTuning {
  const EncounterTuning._();

  /// 1回のエンカウントで消費できる敵サイズ(EnemyDef.size)の合計上限。
  /// 例: goblin/wolf(size1)なら最大4体、golem(size4)なら単独。
  /// 敵の表示枠（2x2グリッド）に合わせて4にしてある。
  static const int sizeBudget = 4;

  /// 画面に同時に出す敵の最大数（サイズに関わらずこれ以上は出さない）。
  /// 敵の表示枠（2x2グリッド）の数に合わせてある。
  static const int maxEnemyCount = 4;

  /// 1体加えるごとに「もう1体加えるか」を判定する継続確率。
  /// sizeBudget/maxEnemyCountがどちらも4なので、size1の敵（goblin/wolf）が
  /// 続く限りbudget/slotsがちょうど同時に0になり、早期に打ち切る仕組みが
  /// 無いと「毎回4体ぴったり（またはgolemだけ1体）」にしかならない。
  /// そこで1体追加するたびにこの確率でコイン投げし、
  /// 外れたらそこで群れを打ち切ることで1〜4体にばらけさせる
  /// （pickEnemyGroup参照）。値を上げるほど大きい群れが出やすくなる。
  static const double groupContinueChance = 0.55;
}

/// ゲーム開始時の読み込み画面（loading_screen.dart）。
class LoadingTuning {
  const LoadingTuning._();

  /// 歩く主人公の表示サイズ(px)。画面右下に小さく出す。
  static const double heroSize = 56;

  /// 画面の右下の角からの余白(px)。
  static const double margin = 16;

  /// 歩きのコマを1つ進める間隔(ミリ秒)。
  static const int frameMs = 160;

  /// 足元の地面の模様が流れる速さ(px/秒)。主人公が右へ歩いて見えるよう左へ流す。
  static const double groundSpeed = 40;

  /// 地面の模様の間隔(px)。
  static const double groundDashGap = 16;

  /// 「よみこみちゅう」の後ろの「…」を1つ増やす間隔(ミリ秒)。
  static const int dotMs = 400;
}

/// NPC に話しかけた時の会話の枠（npc_overlay.dart）。
class NpcDialogTuning {
  const NpcDialogTuning._();

  /// 左に出す話し相手の絵の大きさ(px)。
  static const double portraitSize = 96;

  /// 絵が無い NPC の絵文字の大きさ。
  static const double iconFontSize = 48;

  /// セリフの欄の高さ(px)。3〜4行が収まる。
  static const double textHeight = 120;

  /// セリフの文字の大きさ。
  static const double textFontSize = 16;
}
