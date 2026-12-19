import 'package:flutter/material.dart';

import '../config/app_colors.dart';
import '../config/ui_text.dart';
import 'common_widgets.dart';

/// あそびかた（操作説明）の画面。
///
/// ニューゲームの最初（`RpgGame.overlayHowToPlay`）と、タイトルの「設定」・
/// メニューの「システム」から開く。項目は `HowToPlayStrings.sections`
/// （strings.json の `howToPlay.sections`）をすべて並べる。
/// 項目が多い時や画面が低い時はパネルの中だけがスクロールする。
class HowToPlayPanel extends StatelessWidget {
  /// 閉じるボタンの文言（最初は「はじめる」、見直しでは「とじる」）。
  final String closeLabel;
  final VoidCallback onClose;

  /// 外側の暗い部分をタップして閉じられるか。最初の1回は、ボタンで閉じてもらう。
  final bool dismissOnBackdropTap;

  const HowToPlayPanel({
    super.key,
    required this.closeLabel,
    required this.onClose,
    this.dismissOnBackdropTap = true,
  });

  @override
  Widget build(BuildContext context) {
    final sections = HowToPlayStrings.sections;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.8;
    // Stack の中でも Flame のオーバーレイでも全面に広がるよう SizedBox.expand にする。
    // Material は文字の既定スタイル（フォント）を受け取るため。
    return SizedBox.expand(
      child: Material(
        type: MaterialType.transparency,
        child: GestureDetector(
          onTap: dismissOnBackdropTap ? onClose : null,
          behavior: HitTestBehavior.opaque,
          child: Container(
            color: Colors.black.withValues(alpha: 0.7),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: GestureDetector(
              onTap: () {}, // パネルの中のタップでは閉じない
              child: ConstrainedBox(
                constraints:
                    BoxConstraints(maxWidth: 360, maxHeight: maxHeight),
                child: GamePanel(
                  padding: 16,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        HowToPlayStrings.title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textAccent,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: sections.length,
                          itemBuilder: (context, i) => _SectionRow(sections[i]),
                        ),
                      ),
                      const SizedBox(height: 14),
                      GameButton(label: closeLabel, height: 44, onTap: onClose),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionRow extends StatelessWidget {
  final HowToPlaySection section;
  const _SectionRow(this.section);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 30,
            // 絵文字にならない記号（☰ など）も見えるよう、文字色を付ける。
            child: Text(
              section.icon,
              style: TextStyle(fontSize: 18, color: AppColors.textPrimary),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (section.heading.isNotEmpty)
                  Text(
                    section.heading,
                    style: TextStyle(
                      color: AppColors.textAccent,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                if (section.body.isNotEmpty)
                  Text(
                    section.body,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
