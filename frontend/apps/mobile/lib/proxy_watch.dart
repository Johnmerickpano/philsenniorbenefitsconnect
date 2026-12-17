import 'package:psbc_api/psbc_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'payout_watch.dart';

/// One change of the representative request that this phone noticed.
class ProxyNotice {
  const ProxyNotice(this.code, this.at);

  /// `REQ:` + request status, or `STAGE:` + representative stage.
  final String code;
  final DateTime at;

  /// The title shown in the banner and the notices list (English key).
  String get title => switch (code) {
    'REQ:FOR_REVIEW' => 'Your representative request is being reviewed',
    'REQ:INCOMPLETE' => 'OSCA asks you to fix your representative request',
    'REQ:DENIED' => 'Your representative request was not approved',
    'STAGE:AWAITING_DOCUMENTS' => 'Your representative request was approved',
    'STAGE:DOCUMENTS_CHECKING' => "OSCA is checking your representative's documents",
    'STAGE:ACTIVE' => 'Your representative can now claim for you',
    'STAGE:REVOKED' => 'Your representative is no longer authorized',
    _ => 'Your representative information changed',
  };

  /// What to do next (English key).
  String get message => switch (code) {
    'REQ:FOR_REVIEW' => 'OSCA staff will check it. Please wait for the result.',
    'REQ:INCOMPLETE' => 'Open the request to see what to fix, then send it again.',
    'REQ:DENIED' => 'Open the request to see the reason. You may visit the OSCA office for help.',
    'STAGE:AWAITING_DOCUMENTS' =>
      'OSCA checked your documents. Your representative must now bring the originals and photocopies to the OSCA office.',
    'STAGE:DOCUMENTS_CHECKING' => 'Please wait while OSCA checks the documents.',
    'STAGE:ACTIVE' => 'Your representative may now claim your payout. They must bring your OSCA ID card.',
    'STAGE:REVOKED' => 'Please visit the OSCA office if you need a new representative.',
    _ => 'Open the request to see the details.',
  };
}

/// Remembers, per senior, a short code of the representative status last
/// shown on this phone, so the app can say "Your request was updated", and
/// keeps a short list of those notices.
///
/// Privacy (same as [PayoutWatch]): no name, birth date or ID number is
/// stored. The key is a fingerprint of the OSCA ID; the values are status codes.
class ProxyWatch {
  ProxyWatch(this._prefs);
  final SharedPreferences _prefs;

  static const _statePrefix = 'proxy_fp_';
  static const _listPrefix = 'proxy_notes_';
  static const maxNotices = 20;

  /// The code of what the senior sees now, or 'none'.
  static String codeOf(SeniorProxy? p) {
    if (p == null || p.isEmpty) return 'none';
    if (p.stage.isNotEmpty) return 'STAGE:${p.stage}';
    return 'REQ:${p.requestStatus}';
  }

  static String _id(String oscaId) => PayoutWatch.fingerprint(oscaId.trim().toUpperCase());

  /// Compares [proxy] with what was last shown for [oscaId] and remembers it.
  /// Returns the new notice, or null on the first check or when nothing changed.
  ProxyNotice? check(String oscaId, SeniorProxy? proxy, {DateTime? now}) {
    final id = _id(oscaId);
    final current = codeOf(proxy);
    final previous = _prefs.getString(_statePrefix + id);
    _prefs.setString(_statePrefix + id, current);
    if (previous == null || previous == current || current == 'none') return null;
    final notice = ProxyNotice(current, now ?? DateTime.now());
    final list = _prefs.getStringList(_listPrefix + id) ?? [];
    list.insert(0, '${notice.code}|${notice.at.millisecondsSinceEpoch}');
    _prefs.setStringList(_listPrefix + id, list.take(maxNotices).toList());
    return notice;
  }

  /// Records a change the senior made on this phone (sending a request), so
  /// it does not come back as a notice.
  void remember(String oscaId, String code) => _prefs.setString(_statePrefix + _id(oscaId), code);

  /// Notices for [oscaId], newest first.
  List<ProxyNotice> notices(String oscaId) => [
    for (final line in _prefs.getStringList(_listPrefix + _id(oscaId)) ?? const <String>[])
      if (line.split('|') case [final code, final ms] when int.tryParse(ms) != null)
        ProxyNotice(code, DateTime.fromMillisecondsSinceEpoch(int.parse(ms))),
  ];
}
