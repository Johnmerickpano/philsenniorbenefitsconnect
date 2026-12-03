import 'package:psbc_api/psbc_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How a senior's payout schedule compares with the last time this phone showed it.
enum PayoutChange {
  /// First check on this phone, or nothing changed: no notice.
  none,

  /// The date, time, venue or amount is different.
  updated,

  /// A schedule was shown before and now there is none.
  removed,
}

/// Remembers, per senior, a short code (fingerprint) of the last payout schedule
/// shown on this phone, so the app can say "Your payout schedule was updated".
///
/// Privacy: it stores no name, birth date or schedule. The key is a fingerprint of
/// the OSCA ID, and the value a fingerprint of date|time|venue|amount.
class PayoutWatch {
  PayoutWatch(this._prefs);
  final SharedPreferences _prefs;

  static const _prefix = 'payout_fp_';
  static const _noSchedule = 'none';

  /// Compares [payout] with what was last shown for [oscaId], then remembers it.
  PayoutChange check(String oscaId, LookupPayout? payout) {
    final key = _prefix + fingerprint(oscaId.trim().toUpperCase());
    final current = payout == null ? _noSchedule : fingerprint(scheduleText(payout));
    final previous = _prefs.getString(key);
    _prefs.setString(key, current);
    if (previous == null || previous == current) return PayoutChange.none;
    return current == _noSchedule ? PayoutChange.removed : PayoutChange.updated;
  }

  /// The parts of a schedule a senior cares about. updated_at is left out, so
  /// re-saving an unchanged schedule does not trigger a notice.
  static String scheduleText(LookupPayout p) => [p.date, p.time, p.venueName, p.venueAddress ?? '', p.amount].join('|');

  /// 32-bit FNV-1a hash as 8 hex characters (a change detector, not encryption).
  static String fingerprint(String text) {
    var hash = 0x811c9dc5;
    for (final unit in text.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}
