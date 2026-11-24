import 'package:drift/drift.dart';

/// Headless callers must select an explicit, validated user data root.
QueryExecutor openDefaultDatabase() => throw StateError(
  'Headless database access requires an explicit connection.',
);
