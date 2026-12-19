import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_crown/config/tuning.dart';
import 'package:pocket_crown/ui/viewport_frame.dart';

void main() {
  const min = ViewportTuning.minAspect;
  const max = ViewportTuning.maxAspect;
  Size clamp(Size s) => clampAspect(s, minAspect: min, maxAspect: max);

  group('clampAspect', () {
    test('縦持ちのスマホの画面はそのまま', () {
      const phone = Size(390, 844);
      expect(clamp(phone), phone);
    });

    test('横長のブラウザの窓は、高さいっぱいで最も横長の比率まで幅を削る', () {
      final frame = clamp(const Size(1920, 1080));
      expect(frame.height, 1080);
      expect(frame.width, closeTo(1080 * max, 1e-9));
    });

    test('最も縦長の比率より細長い画面は、幅いっぱいで高さを削る', () {
      final frame = clamp(const Size(300, 1000));
      expect(frame.width, 300);
      expect(frame.height, closeTo(300 / min, 1e-9));
    });

    test('枠は必ず画面の内側にあり、比率は範囲に収まる', () {
      for (final s in const [
        Size(2560, 1080),
        Size(844, 390),
        Size(1024, 768),
        Size(768, 1024),
        Size(200, 2000),
        Size(1, 1),
      ]) {
        final f = clamp(s);
        expect(f.width, lessThanOrEqualTo(s.width + 1e-9));
        expect(f.height, lessThanOrEqualTo(s.height + 1e-9));
        final a = f.width / f.height;
        expect(a, greaterThanOrEqualTo(min - 1e-9));
        expect(a, lessThanOrEqualTo(max + 1e-9));
      }
    });
  });

  testWidgets('ViewportFrame の中の MediaQuery の大きさは枠の大きさになる', (tester) async {
    tester.view.physicalSize = const Size(1600, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Size? seen;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => ViewportFrame(child: child!),
        home: Builder(builder: (context) {
          seen = MediaQuery.of(context).size;
          return const SizedBox.expand();
        }),
      ),
    );
    expect(seen, const Size(800 * max, 800));
    expect(
        tester.getSize(find.byType(SizedBox).last), const Size(800 * max, 800));
  });
}
