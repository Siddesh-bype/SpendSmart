/// Direction of the change between two spending periods.
enum SpendingTrend { unknown, up, down, flat }

/// Result of comparing one period's spending with the previous one.
class SpendingComparison {
  final SpendingTrend trend;

  /// Null when there is nothing to compare, i.e. the previous period is empty.
  /// A rendered "0.0%" in that state reads as measured data and is not.
  final double? percentChange;

  const SpendingComparison({required this.trend, this.percentChange});

  bool get hasPercentage => percentChange != null;
}

/// One comparison for every screen.
///
/// Insights and Analytics each computed this inline and drifted apart: both
/// turned "no previous period" into a 0% change, and Insights coloured that
/// green and called it "Spending down".
SpendingComparison compareSpending(double current, double previous) {
  // Nothing was spent in the previous period, so no rate of change exists.
  // Current spending of zero is still "unknown", not "flat": there is no
  // baseline to be flat against.
  if (previous <= 0) {
    return const SpendingComparison(trend: SpendingTrend.unknown);
  }

  final change = (current - previous) / previous * 100;
  // Round to the precision the UI prints; a sub-0.05% movement is a visual
  // 0.0% and calling it "up" or "down" would contradict the number shown.
  final rounded = double.parse(change.toStringAsFixed(1));
  if (rounded == 0) {
    return const SpendingComparison(
      trend: SpendingTrend.flat,
      percentChange: 0,
    );
  }

  return SpendingComparison(
    trend: rounded > 0 ? SpendingTrend.up : SpendingTrend.down,
    percentChange: rounded,
  );
}
