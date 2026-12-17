import 'dart:ui' show Offset, Rect;

/// One line of text found on the camera image, with where it is.
class OcrLine {
  const OcrLine(this.text, this.box);
  final String text;
  final Rect box;
}

/// What the app needs from an Oroquieta OSCA ID card to open the record.
class CardReading {
  const CardReading({required this.controlNo, required this.birthDate});

  /// The card's "Control No." (registered as the OSCA ID).
  final String controlNo;
  final DateTime birthDate;

  @override
  bool operator ==(Object other) =>
      other is CardReading && other.controlNo == controlNo && other.birthDate == birthDate;

  @override
  int get hashCode => Object.hash(controlNo, birthDate);

  @override
  String toString() => 'CardReading($controlNo, ${birthDate.toIso8601String().substring(0, 10)})';
}

const _months = {
  'JAN': 1,
  'FEB': 2,
  'MAR': 3,
  'APR': 4,
  'MAY': 5,
  'JUN': 6,
  'JUL': 7,
  'AUG': 8,
  'SEP': 9,
  'OCT': 10,
  'NOV': 11,
  'DEC': 12,
};

// No word boundary before the month: a watermark (e.g. "SPECIMEN") can run into it ("SPEJANUARY").
final _monthDate = RegExp(r'(JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)[A-Z]*\.?\s+(\d{1,2})\s*,?\s*(\d{4})\b');
final _numericDate = RegExp(r'\b(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{4})\b');
final _controlInline = RegExp(r'C[O0]NTR[O0A][L1I]\s*N[O0]\.?\s*[:.\-]?\s*([A-Z0-9][A-Z0-9\-]{2,19})');

/// Reads the Control No. and the date of birth from the text on an OSCA ID card.
///
/// The card also shows the age and the date issued, so values are chosen by
/// their position next to the printed labels ("Control No.", "Date of Birth"),
/// not just by shape. Returns null unless both are found.
CardReading? readOscaCard(List<OcrLine> lines, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final upper = [for (final l in lines) OcrLine(l.text.toUpperCase().trim(), l.box)];
  final controlNo = _controlNumber(upper);
  final birthDate = _birthDate(upper, today);
  if (controlNo == null || birthDate == null) return null;
  return CardReading(controlNo: controlNo, birthDate: birthDate);
}

String? _controlNumber(List<OcrLine> lines) {
  final labels = lines.where((l) => _isControlLabel(l.text)).toList();
  if (labels.isEmpty) return null; // never guess without the label
  for (final label in labels) {
    final inline = _controlInline.firstMatch(label.text);
    if (inline != null) {
      final value = _cleanNumber(inline.group(1)!);
      if (value != null) return value;
    }
  }
  // The number is usually its own line, beside or just above the label.
  final label = labels.first;
  String? best;
  var bestDistance = double.infinity;
  for (final line in lines) {
    if (_isControlLabel(line.text) || _hasDate(line.text)) continue;
    final value = _cleanNumber(line.text.replaceAll(' ', ''));
    if (value == null) continue;
    final distance = (line.box.center - label.box.center).distance;
    if (distance < bestDistance) {
      best = value;
      bestDistance = distance;
    }
  }
  return best;
}

/// A plausible control number: 3–20 characters, mostly digits. Common OCR mix-ups
/// in numbers (O for 0, I or L for 1) are corrected. Years and ages are rejected.
String? _cleanNumber(String raw) {
  if (!RegExp(r'^[A-Z0-9][A-Z0-9\-]{2,19}$').hasMatch(raw)) return null;
  final digits = RegExp(r'\d').allMatches(raw).length;
  if (digits < 3) return null;
  final fixed = raw.replaceAll('O', '0').replaceAll(RegExp('[IL]'), '1');
  if (RegExp(r'^(19|20)\d\d$').hasMatch(fixed)) return null; // a year, not a control number
  return fixed;
}

bool _hasDate(String text) => _monthDate.hasMatch(text) || _numericDate.hasMatch(text);

class _FoundDate {
  _FoundDate(this.date, this.where);
  final DateTime date;
  final Offset where;
}

DateTime? _birthDate(List<OcrLine> lines, DateTime today) {
  final dates = <_FoundDate>[];
  for (final line in lines) {
    for (final m in _monthDate.allMatches(line.text)) {
      final date = _valid(int.parse(m.group(3)!), _months[m.group(1)!]!, int.parse(m.group(2)!));
      if (date != null) dates.add(_FoundDate(date, line.box.center));
    }
    for (final m in _numericDate.allMatches(line.text)) {
      // Philippine cards write numeric dates month first (07/12/1964).
      final date = _valid(int.parse(m.group(3)!), int.parse(m.group(1)!), int.parse(m.group(2)!));
      if (date != null) dates.add(_FoundDate(date, line.box.center));
    }
  }
  // A senior's birth date: at least 50 and at most 120 years ago.
  final candidates = dates.where((d) {
    final years = today.year - d.date.year;
    return years >= 50 && years <= 120;
  }).toList();
  if (candidates.isEmpty) return null;

  final birthLabel = lines.where((l) => RegExp(r'B[I1L]RT').hasMatch(l.text)).firstOrNull;
  final issuedLabel = lines.where((l) => l.text.contains('ISSUED')).firstOrNull;
  if (birthLabel != null) {
    // Nearest to "Date of Birth", and closer to it than to "Date Issued".
    final near =
        candidates.where((d) {
          if (issuedLabel == null) return true;
          return (d.where - birthLabel.box.center).distance <= (d.where - issuedLabel.box.center).distance;
        }).toList()..sort(
          (a, b) => (a.where - birthLabel.box.center).distance.compareTo((b.where - birthLabel.box.center).distance),
        );
    if (near.isNotEmpty) return near.first.date;
  }
  // No label read: the earliest date on the card is the birth date.
  candidates.sort((a, b) => a.date.compareTo(b.date));
  return candidates.first.date;
}

DateTime? _valid(int year, int month, int day) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final date = DateTime(year, month, day);
  return date.month == month && date.day == day ? date : null; // rejects Feb 30 etc.
}

/// "CONTROL", allowing common misreads ("CONTRO1", "C0NTROL", "CONTRAL").
bool _isControlLabel(String text) => RegExp(r'C[O0]NTR[O0A][L1I]').hasMatch(text);
