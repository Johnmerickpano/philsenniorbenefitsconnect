import 'package:flutter_test/flutter_test.dart';
import 'package:psbc_dashboard/quarters.dart';

void main() {
  test('recentQuarters walks back across years', () {
    expect(recentQuarters('2026-Q2', count: 4), ['2026-Q2', '2026-Q1', '2025-Q4', '2025-Q3']);
  });

  test('nextQuarter rolls over the year', () {
    expect(nextQuarter('2026-Q4'), '2027-Q1');
    expect(nextQuarter('2026-Q1'), '2026-Q2');
  });
}
