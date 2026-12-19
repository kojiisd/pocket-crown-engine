// あそびかた（操作説明）の検証。
//
// - 項目は strings.json の配列から全件出る（件数を決め打ちしない）
// - 配列が無い・壊れている時は既定の項目で動く
// - 「一度見た」は設定として保存され、無い時は未読扱い
// - ニューゲームの最初の1回は、ボタンでしか閉じない

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pocket_crown/config/resources.dart';
import 'package:pocket_crown/config/ui_text.dart';
import 'package:pocket_crown/game/data/game_state.dart';
import 'package:pocket_crown/ui/how_to_play.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(Res.resetForTest);

  group('HowToPlayStrings.sections', () {
    test('strings.json の項目を全件、順番どおりに読む', () async {
      Res.resetForTest();
      await Res.load();
      final json =
          jsonDecode(await rootBundle.loadString('assets/data/strings.json'))
              as Map<String, dynamic>;
      final raw =
          (json['howToPlay'] as Map<String, dynamic>)['sections'] as List;

      final sections = HowToPlayStrings.sections;
      expect(sections.length, raw.length);
      for (var i = 0; i < raw.length; i++) {
        expect(sections[i].heading, (raw[i] as Map)['heading']);
        expect(sections[i].body, (raw[i] as Map)['body']);
      }
    });

    test('JSON に無い時は既定の項目を使う', () {
      Res.resetForTest();
      expect(HowToPlayStrings.sections, isNotEmpty);
    });

    test('見出しも本文も無い項目と、オブジェクト以外の要素は飛ばす', () {
      Res.overrideForTest(texts: {
        'howToPlay': {
          'sections': [
            {'icon': '🕹', 'heading': 'あるく', 'body': 'ドラッグ'},
            {'icon': '❓'},
            'ただの文字列',
            {'heading': 'メニュー'},
          ],
        },
      });
      final sections = HowToPlayStrings.sections;
      expect(sections.map((s) => s.heading), ['あるく', 'メニュー']);
      expect(sections[1].body, '');
    });

    test('配列が空なら既定の項目を使う', () {
      Res.overrideForTest(texts: {
        'howToPlay': {'sections': <Object>[]}
      });
      expect(HowToPlayStrings.sections, isNotEmpty);
    });
  });

  group('GameSettings.howToPlaySeen', () {
    test('初期値は未読', () {
      expect(GameSettings().howToPlaySeen, isFalse);
      expect(GameSettings.fromJson(const {}).howToPlaySeen, isFalse);
    });

    test('保存して読み直しても残る', () {
      final s = GameSettings()..howToPlaySeen = true;
      final restored = GameSettings.fromJson(
          jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>);
      expect(restored.howToPlaySeen, isTrue);
    });
  });

  group('HowToPlayPanel', () {
    Future<void> pumpPanel(WidgetTester tester,
        {required VoidCallback onClose,
        bool dismissOnBackdropTap = true}) async {
      // 全項目が一度に組み立てられる高さにする（ListView は見えている分しか作らないため）。
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Stack(children: [
          HowToPlayPanel(
            closeLabel: 'はじめる',
            onClose: onClose,
            dismissOnBackdropTap: dismissOnBackdropTap,
          ),
        ]),
      ));
    }

    testWidgets('全項目の見出しと閉じるボタンを出す', (tester) async {
      Res.resetForTest();
      await pumpPanel(tester, onClose: () {});
      for (final s in HowToPlayStrings.sections) {
        expect(find.text(s.heading), findsOneWidget);
      }
      expect(find.text('はじめる'), findsOneWidget);
    });

    testWidgets('最初の1回は外側をタップしても閉じず、ボタンで閉じる', (tester) async {
      Res.resetForTest();
      var closed = 0;
      await pumpPanel(tester,
          onClose: () => closed++, dismissOnBackdropTap: false);

      await tester.tapAt(const Offset(5, 5));
      expect(closed, 0);

      await tester.tap(find.text('はじめる'));
      expect(closed, 1);
    });

    testWidgets('見直しの時は外側のタップでも閉じる', (tester) async {
      Res.resetForTest();
      var closed = 0;
      await pumpPanel(tester, onClose: () => closed++);
      await tester.tapAt(const Offset(5, 5));
      expect(closed, 1);
    });
  });
}
