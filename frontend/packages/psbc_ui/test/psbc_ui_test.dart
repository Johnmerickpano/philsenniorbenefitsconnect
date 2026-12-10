import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:psbc_ui/psbc_ui.dart';

void main() {
  test('translate falls back to English and fills placeholders', () {
    expect(translate(AppLanguage.ceb, 'Check my record'), 'Tan-awa ang akong rekord');
    expect(translate(AppLanguage.fil, 'Untranslated text'), 'Untranslated text');
    expect(translate(AppLanguage.en, 'Showing {n} of {total}', {'n': 7, 'total': 12}), 'Showing 7 of 12');
  });

  test('money, counts and dates are formatted for the Philippines', () {
    expect(Fmt.money('3000'), '₱3,000.00');
    expect(Fmt.money(null), '—');
    expect(Fmt.count(12486), '12,486');
    expect(Fmt.isoDate('2026-11-15'), 'Nov 15, 2026');
    expect(Fmt.timeOfDay('09:00'), '9:00 AM');
    expect(Fmt.timeOfDay('13:30'), '1:30 PM');
  });

  test('greeting follows Philippine time', () {
    expect(Fmt.greeting(DateTime.utc(2026, 11, 27, 0)), 'Good Morning'); // 08:00 PHT
    expect(Fmt.greeting(DateTime.utc(2026, 11, 27, 6)), 'Good Afternoon'); // 14:00 PHT
    expect(Fmt.greeting(DateTime.utc(2026, 11, 27, 12)), 'Good Evening'); // 20:00 PHT
  });

  testWidgets('stat figures count up and the progress bar fills', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: StatCard(label: 'Active pensioners', value: '1,200', count: 1200, progress: 0.5)),
    ));
    expect(find.text('0'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    final midway = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value!;
    expect(midway, inExclusiveRange(0, 0.5));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1,200'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0.5);
  });

  testWidgets('FadeSlideIn fades content in, and reduced motion skips it', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: FadeSlideIn(child: Text('hello'))));
    double opacity() => tester.widget<Opacity>(find.ancestor(of: find.text('hello'), matching: find.byType(Opacity))).opacity;
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 200));
    expect(opacity(), 1);

    await tester.pumpWidget(const MediaQuery(
      data: MediaQueryData(disableAnimations: true),
      child: MaterialApp(home: FadeSlideIn(key: ValueKey(2), child: Text('hello'))),
    ));
    expect(opacity(), 1);
  });
}
