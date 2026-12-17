/// Fractional sort-order utilities.
/// Keeps drag-to-reorder O(1) (updates a single row) and conflict-friendly for future sync.
class SortOrderUtils {
  static const double step = 1024.0;

  static double nextOrder(Iterable<double> existingOrders) {
    if (existingOrders.isEmpty) return step;
    double maxVal = existingOrders.first;
    for (final v in existingOrders) {
      if (v > maxVal) maxVal = v;
    }
    return maxVal + step;
  }

  static double firstOrder(Iterable<double> existingOrders) {
    if (existingOrders.isEmpty) return step;
    double minVal = existingOrders.first;
    for (final v in existingOrders) {
      if (v < minVal) minVal = v;
    }
    return minVal - step;
  }

  /// Compute a new sortOrder between [before] and [after].
  static double between(double? before, double? after) {
    if (before == null && after == null) return step;
    if (before == null) return after! - step;
    if (after == null) return before + step;
    return (before + after) / 2.0;
  }
}
