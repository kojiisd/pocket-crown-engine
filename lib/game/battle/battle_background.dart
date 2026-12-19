import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

import '../../config/app_colors.dart';
import '../../config/asset_paths.dart';
import '../../config/tuning.dart';
import '../data/asset_loader.dart';
import '../data/models.dart';
import '../data/tileset_spec.dart';

// ================================================================
//  戦闘背景の空レイヤー・地面レイヤー
//
//  傾き変換や比率は lib/config/tuning.dart (BattleTilt/BattleSkyTuning) を参照。
//  3層の重ね方は lib/ui/battle_stage.dart (BattleStage) が担う。
//  このファイルは「各レイヤーを1枚のオフスクリーン画像として合成する」責務のみ。
// ================================================================

/// オフスクリーンに1回だけ描画してキャッシュする汎用レイヤー。
/// 毎フレーム再描画しないことで負荷を抑える。
///
/// 新しい背景レイヤー（例: ダンジョン用地面）を追加する時はこれを再利用し、
/// キャッシュ機構を再実装しないこと。
///   - paintOffscreen: Canvasへの描画処理（asyncで画像ロード可）
///   - cacheKey: width/height以外でキャッシュ無効化に使う値（不要ならnull）
///   - fallback: キャッシュ生成完了までの間に表示するウィジェット
class OffscreenCachedLayer extends StatefulWidget {
  final double width;
  final double height;
  final Object? cacheKey;
  final Future<void> Function(Canvas canvas, double w, double h) paintOffscreen;
  final Widget fallback;

  const OffscreenCachedLayer({
    super.key,
    required this.width,
    required this.height,
    required this.paintOffscreen,
    required this.fallback,
    this.cacheKey,
  });

  @override
  State<OffscreenCachedLayer> createState() => _OffscreenCachedLayerState();
}

class _OffscreenCachedLayerState extends State<OffscreenCachedLayer> {
  ui.Image? _cache;
  bool _building = false;

  @override
  void didUpdateWidget(covariant OffscreenCachedLayer old) {
    super.didUpdateWidget(old);
    if (old.width != widget.width ||
        old.height != widget.height ||
        old.cacheKey != widget.cacheKey) {
      _cache = null;
    }
  }

  Future<void> _build() async {
    if (_building) return;
    _building = true;
    final w = widget.width, h = widget.height;
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    await widget.paintOffscreen(c, w, h);
    final picture = recorder.endRecording();
    final img = await picture.toImage(
      w.round().clamp(1, 8192),
      h.round().clamp(1, 8192),
    );
    _building = false;
    if (mounted) setState(() => _cache = img);
  }

  @override
  Widget build(BuildContext context) {
    if (_cache == null && !_building) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _build());
    }
    final img = _cache;
    if (img == null) return widget.fallback;
    return CustomPaint(
      painter: _CachedImagePainter(img),
      size: Size(widget.width, widget.height),
    );
  }
}

/// キャッシュ済み画像をウィジェットサイズいっぱいに引き伸ばして描くだけのPainter。
class _CachedImagePainter extends CustomPainter {
  final ui.Image img;
  _CachedImagePainter(this.img);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_CachedImagePainter old) => old.img != img;
}

/// 空のグラデーション。
/// AppColors は theme.json で差し替え可能で const ではないため、**getter** にしてある
/// （トップレベルのfinalにすると、リソース読み込み前の値を掴んだまま固定されてしまう）。
LinearGradient get _skyGradient => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: AppColors.skyGradient,
      stops: AppColors.skyGradientStops,
    );

/// 空レイヤー: 青空グラデーション + mountain.png(遠景の山) + sky_chip.pngの雲。
///
/// 【座標基準の設計】
///   - 山・雲ともに「空レイヤー全高に対する絶対位置」で配置する
///     (BattleSkyTuning.mountainTopFrac/mountainBottomFrac、cloudTopRangeFactor)。
///   - 「地平線(groundHの境界)からの相対位置」にしないこと。傾き変換
///     (BattleTilt.matrix)の圧縮は地平線に近づくほど非常に強く、相対計算だと
///     山が地平線の下（地面の裏）に潰れ込んで見えなくなる。
///     BattleTilt.matrixを変更した場合はmountainTopFrac/mountainBottomFracの
///     再調整が必要になる。
class BattleSkyLayer extends StatelessWidget {
  final double width;
  final double height;

  /// 地面レイヤーの高さ（＝地平線の位置を決める）
  final double groundH;

  /// マップごとの戦闘背景種別（MapDef.battleBg）。
  /// 分岐の土台のみ。dungeon用の空色・山素材が無いため、
  /// 現状はgrassと同じ描画になる（_paintでのswitch箇所を参照）。
  final BattleBgType bgType;

  const BattleSkyLayer({
    super.key,
    required this.width,
    required this.height,
    required this.groundH,
    this.bgType = BattleBgType.grass,
  });

  Future<void> _paint(Canvas c, double w, double h) async {
    switch (bgType) {
      case BattleBgType.dungeon:
        // TODO: ダンジョン専用の空色・山素材ができたら差し替える。
        await _paintSky(c, w, h);
      case BattleBgType.grass:
        await _paintSky(c, w, h);
    }
  }

  Future<void> _paintSky(Canvas c, double w, double h) async {
    // 1. 青空グラデーション
    c.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..shader = _skyGradient.createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // 2. 遠景の山
    // ※mountain.png(実測1456x720)は縦202〜359px(全体の約28%〜50%の位置)にしか
    //   山が描かれておらず、それ以外（特に下半分）は透明。画像全体をそのまま
    //   使うと、山の下の透明な余白ごと引き伸ばされてしまうため、実際に山が
    //   ある範囲だけを切り出して使う。
    //   ※絶対ピクセル値ではなく画像実寸に対する比率で計算する
    //   （画像の解像度が変わっても追従できるようにするため）。
    //
    //   配置位置は「地平線からの相対位置」ではなく、BattleSkyTuningの
    //   絶対位置(mountainTopFrac/mountainBottomFrac)を直接使う。
    //   理由: 実測診断の結果、傾き変換(BattleTilt.matrix)による圧縮が
    //   地平線に近づくほど非常に強く、地平線からの相対計算では山が
    //   意図せず地平線の下（地面の裏）に潰れ込んでしまうことが判明したため。
    final mtn = await loadImageOrNull(ImageAssets.mountain, 'BattleSkyLayer');
    if (mtn != null) {
      const mtnSrcYFrac = 0.27; // 実測(202/720≒0.28)に少し余裕を持たせた開始位置
      const mtnSrcHFrac = 0.24; // 実測範囲(157/720≒0.22)に少し余裕
      final mtnSrcY = mtn.height * mtnSrcYFrac;
      final mtnSrcH = mtn.height * mtnSrcHFrac;
      final mtnTop = h * BattleSkyTuning.mountainTopFrac;
      final mtnBottom = h * BattleSkyTuning.mountainBottomFrac;
      c.drawImageRect(
        mtn,
        Rect.fromLTWH(0, mtnSrcY, mtn.width.toDouble(), mtnSrcH),
        Rect.fromLTWH(0, mtnTop, w, mtnBottom - mtnTop),
        Paint()..filterQuality = FilterQuality.medium,
      );
    }

    // 3. 雲（空の最上部に固定シードでランダム配置。シード固定=毎回同じ配置）
    // ※乱数の呼び出し順を変えると配置が変わってしまうので、順序を維持すること。
    final chip = await loadImageOrNull(ImageAssets.skyChip, 'BattleSkyLayer');
    if (chip != null) {
      final cw = chip.width / 4;
      final ch = chip.height.toDouble();
      final rnd = math.Random(12345);
      for (int i = 0; i < BattleSkyTuning.cloudCount; i++) {
        final idx = rnd.nextInt(4);
        final cloudW = w *
            (BattleSkyTuning.cloudMinWidthFactor +
                rnd.nextDouble() * BattleSkyTuning.cloudWidthJitter);
        final cloudH = cloudW * (ch / cw);
        final cx = rnd.nextDouble() * w;
        final cy = h * rnd.nextDouble() * BattleSkyTuning.cloudTopRangeFactor;
        c.drawImageRect(
          chip,
          Rect.fromLTWH(idx * cw, 0, cw, ch),
          Rect.fromLTWH(cx, cy, cloudW, cloudH),
          Paint()..filterQuality = FilterQuality.medium,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return OffscreenCachedLayer(
      width: width,
      height: height,
      cacheKey: (groundH, bgType),
      paintOffscreen: _paint,
      fallback:
          Container(decoration: BoxDecoration(gradient: _skyGradient)),
    );
  }
}

/// 地面レイヤー: tileset.png id=0(草原)をバリエーション付きで敷き詰め。
/// タイル仕様は TilesetSpec に一元化（定数を複製しないこと）。
class BattleGroundLayer extends StatelessWidget {
  final double width;
  final double height;

  /// マップごとの戦闘背景種別（MapDef.battleBg）。
  /// 分岐の土台のみ。dungeon用の地面タイル素材が無いため、
  /// 現状はgrassと同じtileset.png(草原id=0)を描く（_paintでのswitch箇所を参照）。
  final BattleBgType bgType;

  const BattleGroundLayer({
    super.key,
    required this.width,
    required this.height,
    this.bgType = BattleBgType.grass,
  });

  /// tileset.png が読めない時の地面フォールバック色。
  /// theme.json で差し替え可能なため、参照のたびに現在値を引く
  /// getter にしてある（static final にすると
  /// リソース読み込み前の既定値を掴んだまま固定されてしまう）。
  static Color get _fallbackColor => AppColors.groundFallback;

  Future<void> _paint(Canvas c, double w, double h) async {
    switch (bgType) {
      case BattleBgType.dungeon:
        // TODO: ダンジョン専用の地面タイル素材ができたら差し替える。
        await _paintGrassGround(c, w, h);
      case BattleBgType.grass:
        await _paintGrassGround(c, w, h);
    }
  }

  Future<void> _paintGrassGround(Canvas c, double w, double h) async {
    final ts = await loadImageOrNull(ImageAssets.tileset, 'BattleGroundLayer');
    if (ts == null) {
      c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = _fallbackColor);
      return;
    }

    final tileW = TilesetSpec.tileWidth(ts.width);
    final tileH = TilesetSpec.tileHeight(ts.height);
    final tileD = (h * BattleSkyTuning.groundTileSizeFactor).roundToDouble();

    int gj = 0;
    for (double ty = 0; ty < h; ty += tileD, gj++) {
      int gi = 0;
      for (double tx = 0; tx < w; tx += tileD, gi++) {
        final v = TilesetSpec.variant(gi, gj);
        final vCol = v % TilesetSpec.cols;
        final srcX = vCol * tileW;
        const srcY = 0.0; // id=0(草原)固定
        c.drawImageRect(
          ts,
          Rect.fromLTWH(srcX, srcY, tileW, tileH),
          Rect.fromLTWH(
            tx, ty,
            math.min(tileD, w - tx), math.min(tileD, h - ty),
          ),
          Paint()..filterQuality = FilterQuality.none,
        );
      }
    }

    // 手前ほど暗くする軽い深度グラデ
    final depthPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [Colors.transparent, AppColors.groundDepthShade],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    c.drawRect(Rect.fromLTWH(0, 0, w, h), depthPaint);
  }

  @override
  Widget build(BuildContext context) {
    return OffscreenCachedLayer(
      width: width,
      height: height,
      cacheKey: bgType,
      paintOffscreen: _paint,
      fallback: Container(color: _fallbackColor),
    );
  }
}
