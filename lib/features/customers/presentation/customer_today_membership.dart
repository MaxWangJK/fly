import 'dart:convert';

import '../../../core/database/app_database.dart';
import '../domain/customer.dart';

/// A local daily UI cohort. Rescheduling is not completing a follow-up.
/// Stores only IDs, expires at the next local calendar day, never revives deletes.
class CustomerTodayMembership {
  CustomerTodayMembership(this.db, this.day);
  final AppDatabase db;
  final DateTime day;
  static const key = 'customerTodayMembership.v1';
  final Set<String> ids = {};
  String get date => '${day.year}-${day.month}-${day.day}';

  Future<void> load() async {
    final row = await (db.select(
      db.appSettings,
    )..where((r) => r.key.equals(key))).getSingleOrNull();
    if (row == null) return;
    try {
      final data = jsonDecode(row.value);
      if (data is Map && data['date'] == date && data['ids'] is List) {
        ids.addAll((data['ids'] as List).whereType<String>());
      }
    } on FormatException {
      /* A malformed preference must not prevent reading CRM. */
    }
  }

  Future<List<Customer>> project(List<Customer> customers) async {
    final tomorrow = DateTime(day.year, day.month, day.day + 1);
    final next = {...ids};
    for (final c in customers) {
      if (c.deletedAt == null &&
          ((c.nextFollowUpDate?.isBefore(tomorrow) ?? false) ||
              c.followedUpToday(day))) {
        next.add(c.id);
      }
    }
    if (next.length != ids.length) {
      await db.transaction(() async {
        // Different filtered views can be subscribed at the same time.
        // Merge their observed IDs under the same transaction.
        await load();
        next.addAll(ids);
        await db
            .into(db.appSettings)
            .insertOnConflictUpdate(
              AppSettingsCompanion.insert(
                key: key,
                value: jsonEncode({'date': date, 'ids': next.toList()}),
                updatedAt: DateTime.now(),
              ),
            );
      });
      ids.addAll(next);
    }
    return customers
        .where((c) => c.deletedAt == null && ids.contains(c.id))
        .toList();
  }
}
