import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

QueryExecutor openDefaultDatabase() => driftDatabase(
  name: const String.fromEnvironment('FLY_DATABASE_NAME', defaultValue: 'fly'),
  native: const DriftNativeOptions(
    databaseDirectory: getApplicationSupportDirectory,
  ),
);
