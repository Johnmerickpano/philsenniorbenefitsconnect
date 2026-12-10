import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:psbc_mobile/card_reader.dart';

/// Text lines laid out like the Oroquieta OSCA ID card (fictional person):
/// header, name, address, birth date + age + sex, date issued, control no.
List<OcrLine> sampleCard({
  String control = '31415',
  bool controlInline = false,
  String controlLabel = 'Control No.',
  String birth = 'March 5, 1958',
  String issued = 'January 9, 2025',
  bool labels = true,
}) => [
  OcrLine('Republic of the Philippines', Rect.fromLTWH(320, 20, 360, 30)),
  OcrLine('Office of the Senior Citizens Affairs (OSCA)', Rect.fromLTWH(220, 55, 560, 30)),
  OcrLine('CITY OF OROQUIETA', Rect.fromLTWH(360, 90, 260, 28)),
  if (labels) OcrLine('Name:', Rect.fromLTWH(20, 200, 90, 30)),
  OcrLine('JUAN DELA CRUZ', Rect.fromLTWH(190, 175, 620, 45)),
  OcrLine('P2 POBLACION, OROQUIETA CITY', Rect.fromLTWH(160, 255, 560, 40)),
  if (labels) OcrLine('Address:', Rect.fromLTWH(20, 300, 120, 30)),
  OcrLine(birth, Rect.fromLTWH(60, 375, 260, 35)),
  OcrLine('66', Rect.fromLTWH(355, 380, 40, 32)),
  OcrLine('Male', Rect.fromLTWH(430, 370, 120, 35)),
  if (labels) OcrLine('Date of Birth', Rect.fromLTWH(80, 425, 180, 30)),
  if (labels) OcrLine('Sex', Rect.fromLTWH(460, 415, 50, 28)),
  OcrLine(issued, Rect.fromLTWH(710, 420, 200, 32)),
  if (labels) OcrLine('Date Issued', Rect.fromLTWH(710, 465, 160, 30)),
  if (labels) OcrLine(controlInline ? 'Control No. $control' : 'Control No.', Rect.fromLTWH(550, 510, 150, 30)),
  if (!controlInline) OcrLine(control, Rect.fromLTWH(780, 500, 90, 32)),
  OcrLine('This Card is non-transferrable', Rect.fromLTWH(240, 575, 470, 30)),
];

void main() {
  final now = DateTime(2026, 12, 2);

  test('reads the control number and birth date, not the age or date issued', () {
    expect(readOscaCard(sampleCard(), now: now), CardReading(controlNo: '31415', birthDate: DateTime(1958, 3, 5)));
  });

  test('control number on the same line as its label', () {
    expect(readOscaCard(sampleCard(controlInline: true), now: now)?.controlNo, '31415');
  });

  test('fixes common OCR mix-ups in the number (O for 0, l for 1)', () {
    expect(readOscaCard(sampleCard(control: '3O4l5'), now: now)?.controlNo, '30415');
    expect(
      readOscaCard(
        sampleCard(control: '27182', controlLabel: 'Control N0.', controlInline: true),
        now: now,
      )?.controlNo,
      '27182',
    );
  });

  test('accepts numeric and abbreviated dates', () {
    expect(readOscaCard(sampleCard(birth: '03/05/1958'), now: now)?.birthDate, DateTime(1958, 3, 5));
    expect(readOscaCard(sampleCard(birth: 'Mar. 5, 1958'), now: now)?.birthDate, DateTime(1958, 3, 5));
    expect(readOscaCard(sampleCard(birth: 'JULY 12 1960'), now: now)?.birthDate, DateTime(1960, 7, 12));
  });

  test('without the Control No. label nothing is guessed', () {
    expect(readOscaCard(sampleCard(labels: false), now: now), isNull);
  });

  test('an unreadable or impossible birth date gives no result', () {
    expect(readOscaCard(sampleCard(birth: 'Feb 30, 1958'), now: now), isNull);
    expect(readOscaCard(sampleCard(birth: 'smudged'), now: now), isNull);
  });

  test('a card read upside down in position order still picks the right values', () {
    final shuffled = sampleCard().reversed.toList();
    expect(readOscaCard(shuffled, now: now), CardReading(controlNo: '31415', birthDate: DateTime(1958, 3, 5)));
  });

  test('demo/specimen card: watermark on the date, no "Date Issued", misread label', () {
    final lines = [
      OcrLine('SAMPLE SENIOR CITIZEN ID', Rect.fromLTWH(270, 35, 470, 35)),
      OcrLine('Office of Senior Citizens Affairs (Demo)', Rect.fromLTWH(240, 80, 530, 30)),
      OcrLine('Name:', Rect.fromLTWH(60, 205, 80, 25)),
      OcrLine('JUAN DELA CRUZ', Rect.fromLTWH(300, 175, 510, 50)),
      OcrLine('Address: Sample Address, Sample City', Rect.fromLTWH(60, 270, 540, 35)),
      OcrLine('SPEJanuary 15, 1963', Rect.fromLTWH(55, 355, 270, 40)), // watermark glued on
      OcrLine('63', Rect.fromLTWH(435, 358, 40, 32)),
      OcrLine('Date of Birth Age Sex', Rect.fromLTWH(145, 402, 495, 28)),
      OcrLine('12345', Rect.fromLTWH(780, 485, 100, 34)),
      OcrLine('Contro1 No.', Rect.fromLTWH(560, 507, 150, 28)),
      OcrLine('SPECIMEN - FOR DEMO PURPOSES ONLY - NOT A VALID ID', Rect.fromLTWH(85, 585, 845, 32)),
    ];
    expect(readOscaCard(lines, now: now), CardReading(controlNo: '12345', birthDate: DateTime(1963, 1, 15)));
  });
}
