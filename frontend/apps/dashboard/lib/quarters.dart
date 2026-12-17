/// Current and previous quarters for report pickers ("2026-Q4").
List<String> recentQuarters(String current, {int count = 6}) {
  final m = RegExp(r'^(\d{4})-Q([1-4])$').firstMatch(current);
  if (m == null) return [current];
  var year = int.parse(m.group(1)!), q = int.parse(m.group(2)!);
  final out = <String>[];
  for (var i = 0; i < count; i++) {
    out.add('$year-Q$q');
    q--;
    if (q == 0) {
      q = 4;
      year--;
    }
  }
  return out;
}

/// The quarter after [current] ("2026-Q4" -> "2027-Q1").
String nextQuarter(String current) {
  final m = RegExp(r'^(\d{4})-Q([1-4])$').firstMatch(current);
  if (m == null) return current;
  final y = int.parse(m.group(1)!), q = int.parse(m.group(2)!);
  return q == 4 ? '${y + 1}-Q1' : '$y-Q${q + 1}';
}
