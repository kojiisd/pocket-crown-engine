import 'dart:ui' as ui;

import 'package:flame/components.dart' show Sprite;
import 'package:flame/widgets.dart' show SpriteWidget;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_crown/config/tuning.dart';
import 'package:pocket_crown/config/ui_text.dart';
import 'package:pocket_crown/game/battle/battle_system.dart';
import 'package:pocket_crown/game/data/sprite_spec.dart';
import 'package:pocket_crown/ui/battle_overlay.dart';
import 'package:pocket_crown/ui/loading_screen.dart';
import 'package:pocket_crown/ui/npc_overlay.dart';

void main() {
  group('読み込み画面', () {
    test('歩きのコマは時間とともに 0→1→2→3→0 と進む', () {
      const step = Duration(milliseconds: LoadingTuning.frameMs);
      final frames = [for (var i = 0; i <= HeroSheet.walkFrames; i++) loadingWalkFrame(step * i)];
      expect(frames, [0, 1, 2, 3, 0]);
    });

    test('「…」は0〜3個で、文字数は変わらない', () {
      const step = Duration(milliseconds: LoadingTuning.dotMs);
      final dots = [for (var i = 0; i < 5; i++) loadingDots(step * i)];
      expect(dots, ['   ', '.  ', '.. ', '...', '   ']);
    });

    testWidgets('主人公の絵が読めなくても文字を出す', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: LoadingScreen(loadHero: () async => null),
      ));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining(AppStrings.loading), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('会話の枠の絵', () {
    Sprite tinySprite() {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 4, 4), Paint());
      return Sprite(rec.endRecording().toImageSync(4, 4));
    }

    testWidgets('マップと同じ絵があれば絵を出し、絵文字は出さない', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: NpcPortrait(sprite: tinySprite(), icon: '🧙'),
      ));
      expect(find.byType(SpriteWidget), findsOneWidget);
      expect(find.text('🧙'), findsNothing);
    });

    testWidgets('絵が無ければ絵文字を出す', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: NpcPortrait(sprite: null, icon: '🧙'),
      ));
      expect(find.byType(SpriteWidget), findsNothing);
      expect(find.text('🧙'), findsOneWidget);
    });
  });

  group('戦闘の決着後', () {
    test('勝っても負けても逃げても、コマンド欄の代わりの一言は空にならない', () {
      for (final o in [BattleOutcome.win, BattleOutcome.lose, BattleOutcome.fled]) {
        expect(battleResultPrompt(o), isNotEmpty, reason: '$o');
      }
      expect(battleResultPrompt(BattleOutcome.win), BattleStrings.tapToClose);
    });
  });
}
