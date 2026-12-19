// エラーを画面上部の赤帯に表示するデバッグ機構。
//
// 運用方針:
//   - try-catch自体は常時有効（DEBUG_MODEに関係なくクラッシュ防止のため）
//   - showDebugError(tag, err) にログを送ると常にconsoleへ出力
//   - 画面上部の赤帯表示は ?debug=1 の時のみ
//   - 今後try-catchを追加する際はこのAPIを再利用すること（重複実装しない）

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../config/app_colors.dart';

/// Flutter Webでは `?debug=1` をURLクエリから判定する。
/// Web以外（Android実機等）ではURLという概念がないため常にfalseにフォールバックする。
final bool kDebugOverlayEnabled = _resolveDebugFlag();

bool _resolveDebugFlag() {
  if (!kIsWeb) return false;
  try {
    return Uri.base.queryParameters['debug'] == '1';
  } catch (_) {
    return false;
  }
}

/// エラーログの保持・通知。DebugOverlayBannerがこれを購読して再描画する。
class DebugLog extends ValueNotifier<List<String>> {
  DebugLog._() : super(const []);
  static final DebugLog instance = DebugLog._();

  static const int _maxLines = 8;

  void add(String tag, Object err, [StackTrace? st]) {
    final line = '[$tag] $err';
    // consoleには常時出力（赤帯表示の有無に関係なく記録は残す）
    debugPrint('DebugLog: $line');
    if (st != null) debugPrint(st.toString());
    if (!kDebugOverlayEnabled) return;
    final next = [...value, line];
    if (next.length > _maxLines) next.removeAt(0);
    value = next;
  }

  void clear() => value = const [];
}

/// 共通関数。
/// try-catchのcatchブロックから呼ぶことを想定。
void showDebugError(String tag, Object err, [StackTrace? st]) {
  DebugLog.instance.add(tag, err, st);
}

/// 画面上部に赤帯でエラーを表示するオーバーレイ。
/// kDebugOverlayEnabled が false の場合は常に何も描画しない
/// （クエリなし＝通常起動ではconsole出力のみ）。
class DebugOverlayBanner extends StatelessWidget {
  const DebugOverlayBanner({super.key});

  @override
  Widget build(BuildContext context) {
    if (!kDebugOverlayEnabled) return const SizedBox.shrink();
    return ValueListenableBuilder<List<String>>(
      valueListenable: DebugLog.instance,
      builder: (context, lines, _) {
        if (lines.isEmpty) return const SizedBox.shrink();
        return Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Container(
              width: double.infinity,
              color: AppColors.debugBannerBg,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: lines
                    .map((l) => Text(
                          l,
                          style: const TextStyle(
                            color: AppColors.debugBannerText,
                            fontSize: 11,
                            fontFamily: 'monospace',
                          ),
                        ))
                    .toList(),
              ),
            ),
          ),
        );
      },
    );
  }
}
