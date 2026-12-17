import 'dart:convert';

import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import 'proxy_panel.dart' show proxyDocuments;

/// Display labels of a document status on the printed stub.
String docStatusLabel(String? value) => switch (value) {
  'VERIFIED' => 'Verified',
  'NOT_REQUIRED' => 'Not required',
  'SUBMITTED' => 'Submitted',
  'MISSING' => 'Missing',
  _ => 'Not recorded',
};

/// Shows only the last 4 digits of a mobile number.
String maskMobile(String? mobile) {
  final digits = (mobile ?? '').replaceAll(RegExp(r'\D'), '');
  return digits.length < 4 ? '—' : '•••• ${digits.substring(digits.length - 4)}';
}

/// The 1-page claim stub / folder cover of an Active representative, as a
/// self-contained HTML page. Personal data is limited to what the folder
/// needs: the representative's ID and mobile number are masked.
String claimStubHtml(ProxyClaimStub stub, {required String condition, required String relationship}) {
  final d = stub.representative;
  final esc = const HtmlEscape(HtmlEscapeMode.element);
  String e(String? v) => v == null || v.trim().isEmpty ? '—' : esc.convert(v);
  String row(String label, String? value, {bool mono = false}) =>
      '<tr><th>${e(label)}</th><td${mono ? ' class="num"' : ''}>${e(value)}</td></tr>';

  final docs = {
    'doc_med': d.docMed,
    'doc_letter': d.docLetter,
    'doc_body_photo': d.docBodyPhoto,
    'doc_photo': d.docPhoto,
    'doc_osca_id': d.docOscaId,
    'doc_id': d.docId,
    'doc_relationship': d.docRelationship,
    'doc_barangay': d.docBarangay,
  };
  final checklist = StringBuffer();
  var n = 0;
  for (final doc in proxyDocuments) {
    n++;
    final status = docs[doc.key];
    final ok = status == 'VERIFIED' || status == 'NOT_REQUIRED';
    var label = doc.label;
    if (doc.key == 'doc_letter' && d.letterIsSpa) label = '$label (SPA)';
    checklist.write(
      '<tr><td class="num">$n</td><td>${e(label)}</td>'
      '<td class="status ${ok ? 'ok' : 'todo'}">${ok ? '&#10003; ' : ''}${e(docStatusLabel(status))}</td></tr>',
    );
  }

  final visit = d.visitStatus == null
      ? ''
      : '<h2>Home visit validation</h2><table class="facts">'
            '${row('Visit status', d.visitStatus == 'VISITED' ? 'Visited and confirmed' : 'Pending visit')}'
            '${row('Date visited', d.visitedOn == null ? null : Fmt.isoDate(d.visitedOn), mono: true)}'
            '${row('Validated by', d.visitValidatedByName)}'
            '${row('Notes', d.visitNotes)}'
            '</table>';

  return '''<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<title>Claim stub ${e(d.referenceNo)}</title>
<style>
  @page { size: A4; margin: 14mm; }
  * { box-sizing: border-box; }
  body { margin: 0; font: 11pt/1.4 "Segoe UI", Roboto, Arial, sans-serif; color: #1d2b24; background: #fff; }
  .num, .ref { font-variant-numeric: tabular-nums; }
  header { display: flex; justify-content: space-between; align-items: flex-end; border-bottom: 2px solid #157347;
    padding-bottom: 8px; margin-bottom: 12px; }
  header .org { font-size: 9pt; color: #4b5e54; }
  header h1 { margin: 2px 0 0; font-size: 15pt; color: #157347; }
  .refbox { text-align: right; border: 1px solid #157347; background: #F6F7EF; padding: 6px 10px; }
  .refbox small { display: block; font-size: 8pt; color: #4b5e54; text-transform: uppercase; letter-spacing: .04em; }
  .ref { font-size: 15pt; font-weight: 700; color: #157347; }
  .badge { display: inline-block; border: 1px solid #5FC79A; background: #e9f7ef; color: #157347; font-weight: 600;
    font-size: 9pt; padding: 1px 8px; border-radius: 10px; }
  h2 { font-size: 10.5pt; color: #157347; margin: 12px 0 4px; text-transform: uppercase; letter-spacing: .03em; }
  .cols { display: flex; gap: 14px; }
  .cols > div { flex: 1; }
  table { width: 100%; border-collapse: collapse; }
  table.facts th { width: 42%; text-align: left; font-weight: 500; color: #4b5e54; }
  table.facts th, table.facts td { border-bottom: 1px solid #dfe5dc; padding: 3px 4px; vertical-align: top; }
  table.list th { background: #F6F7EF; text-align: left; font-size: 9pt; }
  table.list th, table.list td { border: 1px solid #c9d3c6; padding: 4px 6px; }
  td.status { white-space: nowrap; font-weight: 600; }
  td.ok { color: #157347; }
  td.todo { color: #a33a2a; }
  .signs { display: flex; gap: 24px; margin-top: 26px; }
  .signs div { flex: 1; border-top: 1px solid #1d2b24; padding-top: 3px; font-size: 9pt; text-align: center; }
  footer { margin-top: 14px; border-top: 1px solid #dfe5dc; padding-top: 6px; font-size: 8.5pt; color: #4b5e54; }
</style></head>
<body>
<header>
  <div>
    <div class="org">PhilSenior Benefits Connect · Office of Senior Citizens Affairs (OSCA)</div>
    <h1>Authorized representative · Claim stub</h1>
    <span class="badge">Active</span>
  </div>
  <div class="refbox"><small>Reference ID</small><span class="ref">${e(d.referenceNo)}</span></div>
</header>
<div class="cols">
  <div>
    <h2>Senior citizen</h2>
    <table class="facts">
      ${row('Name', d.beneficiaryName)}
      ${row('OSCA ID', d.oscaId, mono: true)}
      ${row('Barangay', d.barangayName)}
      ${row('Condition', condition)}
    </table>
  </div>
  <div>
    <h2>Authorized representative</h2>
    <table class="facts">
      ${row('Name', d.repName)}
      ${row('Relationship', relationship)}
      ${row('ID type', d.idType)}
      ${row('ID number', d.idMasked, mono: true)}
      ${row('Mobile number', maskMobile(d.repMobile), mono: true)}
    </table>
  </div>
</div>
<h2>Authorization</h2>
<table class="facts">
  ${row('Valid from', d.validFrom == null ? null : Fmt.isoDate(d.validFrom), mono: true)}
  ${row('Valid until', d.validUntil == null ? 'No end date' : Fmt.isoDate(d.validUntil), mono: true)}
  ${row('Verified', d.verifiedAt == null ? null : Fmt.dateTime(d.verifiedAt), mono: true)}
</table>
<h2>OSCA checklist (8 requirements)</h2>
<table class="list">
  <tr><th style="width:28px">#</th><th>Requirement</th><th style="width:120px">Status</th></tr>
  $checklist
</table>
$visit
<div class="signs"><div>Representative's signature over printed name</div><div>Released by (OSCA staff)</div></div>
<footer class="num">Printed ${e(Fmt.dateTime(stub.printedAt))} by ${e(stub.printedBy)}. This print was recorded in the
audit log. ID and mobile numbers are masked; the full records stay with OSCA.</footer>
</body></html>''';
}
