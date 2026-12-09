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
