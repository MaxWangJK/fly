import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/domain/priority.dart';
import '../domain/customer.dart';

/// A presentation projection of the existing query, never a second CRM model.
class CustomerUiFilters {
  const CustomerUiFilters({
    this.country,
    this.status,
    this.priority,
    this.dates = 'any',
  });
  final String? country, status;
  final PriorityLevel? priority;
  final String dates;
  bool get active =>
      country != null || status != null || priority != null || dates != 'any';
  bool matches(Customer item, DateTime now) {
    if (country != null &&
        item.country.trim().toLowerCase() != country!.toLowerCase()) {
      return false;
    }
    if (status != null && item.statusId != status) return false;
    if (priority != null && item.priority != priority) return false;
    if (dates != 'any') {
      final date = item.nextFollowUpDate;
      if (date == null || item.followedUpToday(now)) return false;
      final day = DateTime(date.year, date.month, date.day);
      final today = DateTime(now.year, now.month, now.day);
      if (dates == 'overdue' && !day.isBefore(today)) return false;
      if (dates == 'today' && day != today) return false;
      if (dates == 'upcoming' &&
          (day.isBefore(today) ||
              !day.isBefore(
                DateTime(today.year, today.month, today.day + 7),
              ))) {
        return false;
      }
    }
    return true;
  }

  CustomerUiFilters without(String key) => CustomerUiFilters(
    country: key == 'country' ? null : country,
    status: key == 'status' ? null : status,
    priority: key == 'priority' ? null : priority,
    dates: key == 'dates' ? 'any' : dates,
  );
}

final customerUiFiltersProvider = StateProvider<CustomerUiFilters>(
  (ref) => const CustomerUiFilters(),
);
final customerBoardViewProvider = StateProvider<bool>((ref) => false);
