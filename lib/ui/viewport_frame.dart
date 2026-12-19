import 'package:flutter/material.dart';

import '../config/tuning.dart';

/// 画面の大きさ [screen] から、縦横比（幅 / 高さ）が [minAspect] 以上
/// [maxAspect] 以下に収まる最大の枠の大きさを返す。
///
/// 範囲内ならそのまま。横長すぎれば幅を、縦長すぎれば高さを削る。
Size clampAspect(Size screen,
    {required double minAspect, required double maxAspect}) {
  assert(minAspect > 0 && minAspect <= maxAspect);
  if (screen.width <= 0 || screen.height <= 0) return screen;
  final aspect = screen.width / screen.height;
  if (aspect > maxAspect) return Size(screen.height * maxAspect, screen.height);
  if (aspect < minAspect) return Size(screen.width, screen.width / minAspect);
  return screen;
}

/// ゲーム全体を、縦横比を [ViewportTuning] の範囲に収めた枠の中に描く。
/// 枠の外は黒。枠の中の [MediaQuery] の大きさも枠に合わせるので、
/// 画面の大きさから配置を決めている箇所（戦闘画面など）も枠を基準に動く。
class ViewportFrame extends StatelessWidget {
  const ViewportFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = clampAspect(
            constraints.biggest,
            minAspect: ViewportTuning.minAspect,
            maxAspect: ViewportTuning.maxAspect,
          );
          final media = MediaQuery.of(context);
          return Center(
            child: SizedBox.fromSize(
              size: size,
              child: ClipRect(
                child: MediaQuery(
                  data: media.copyWith(size: size),
                  child: child,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
