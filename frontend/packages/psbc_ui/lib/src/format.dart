import 'package:intl/intl.dart';

/// Display formatting shared by the dashboard and the app (Philippine time).
abstract final class Fmt {
  static final _money = NumberFormat.currency(locale: 'en_PH', symbol: '₱', decimalDigits: 2);
  static final _count = NumberFormat.decimalPattern('en_PH');
  static final _date = DateFormat('MMM d, y');
  static final _longDate = DateFormat('EEEE, MMMM d, y');
  static final _dateTime = DateFormat('MMM d, y · h:mm a');
  static final _time = DateFormat('h:mm a');

  /// Philippine time (UTC+8, no daylight saving).
  static DateTime manila(DateTime t) => t.toUtc().add(const Duration(hours: 8));

  static String money(String? amount) {
    final value = double.tryParse((amount ?? '').replaceAll(',', ''));
    return value == null ? '—' : _money.format(value);
  }

  static String count(num? n) => n == null ? '—' : _count.format(n);

  /// "2026-11-15" -> "Nov 15, 2026"
  static String isoDate(String? iso) {
    final d = iso == null ? null : DateTime.tryParse(iso);
    return d == null ? '—' : _date.format(d);
  }

  static String isoDateLong(String? iso) {
    final d = iso == null ? null : DateTime.tryParse(iso);
    return d == null ? '—' : _longDate.format(d);
  }

  static String date(DateTime? t) => t == null ? '—' : _date.format(manila(t));
  static String dateTime(DateTime? t) => t == null ? '—' : _dateTime.format(manila(t));

  /// "09:00" -> "9:00 AM"
  static String timeOfDay(String? hhmm) {
    if (hhmm == null || !hhmm.contains(':')) return '—';
    final parts = hhmm.split(':');
    final t = DateTime(2000, 1, 1, int.tryParse(parts[0]) ?? 0, int.tryParse(parts[1]) ?? 0);
    return _time.format(t);
  }

  /// "Good Morning/Afternoon/Evening" by the hour in the Philippines.
  static String greeting(DateTime now) {
    final hour = manila(now).hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 18) return 'Good Afternoon';
    return 'Good Evening';
  }
}
