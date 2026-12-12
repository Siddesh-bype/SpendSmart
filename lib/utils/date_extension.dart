import 'package:intl/intl.dart';

/// The only date-only / same-day implementations in the app. Use these
/// instead of defining local copies, so calendar-day comparisons stay
/// consistent everywhere. [dateOnly] strips any time-of-day, returning
/// midnight at start of day.
DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

/// Whether [a] and [b] fall on the same calendar day, ignoring time-of-day.
bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Shared display format for standalone dates ('28 Oct 2026'). Reuse this
/// instance instead of building `DateFormat('dd MMM yyyy')` per call — intl
/// construction is not free and the pattern is app-wide.
final DateFormat displayDateFormat = DateFormat('dd MMM yyyy');

final DateFormat _ledgerTimeFormat = DateFormat('h:mm a');
final DateFormat _ledgerDayFormat = DateFormat('MMM d');

/// Compact timestamp for ledger rows: 'Today · 7:20 PM',
/// 'Yesterday · 8:05 AM', 'Dec 10 · 7:20 PM' within the same year, and a
/// dated fallback ('10 Dec 2025') for anything older.
///
/// The year is noise on a recent expense; the time is not. Keeping both out
/// of the common case left the subtitle wide enough to truncate at 2x text.
String formatLedgerTimestamp(DateTime date, {DateTime? now}) {
  final today = dateOnly(now ?? DateTime.now());
  final day = dateOnly(date);
  final time = _ledgerTimeFormat.format(date);
  final daysAgo = today.difference(day).inDays;
  if (daysAgo == 0) return 'Today · $time';
  if (daysAgo == 1) return 'Yesterday · $time';
  if (day.year == today.year) return '${_ledgerDayFormat.format(date)} · $time';
  return displayDateFormat.format(date);
}

/// Groups a list of items by calendar month label ('January 2026').
///
/// Returns a [LinkedHashMap]-ordered map so months appear in insertion order
/// (which matches the list's existing sort order).
///
/// Example:
/// ```dart
/// final grouped = groupByMonth(expenses, (e) => e.date);
/// ```
Map<String, List<T>> groupByMonth<T>(
  List<T> items,
  DateTime Function(T) dateOf,
) {
  final result = <String, List<T>>{};
  for (final item in items) {
    final key = DateFormat('MMMM yyyy').format(dateOf(item));
    result.putIfAbsent(key, () => []).add(item);
  }
  return result;
}
