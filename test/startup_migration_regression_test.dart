import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/storage/data_root_service.dart';
import 'package:fly/main.dart';
import 'package:fly/shared/data/tag_garbage_collector.dart';

void main() {
  test('startup preserves tags shared by two active categories', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.ensureBuiltInData();
    await (db.update(
      db.customerCategories,
    )..where((row) => row.id.equals('category-b'))).write(
      const CustomerCategoriesCompanion(tagId: Value('category-a-tag')),
    );
    final cleanup = TagCleanupService(db);
    for (var i = 0; i < 2; i++) {
      await db.ensureBuiltInData();
      await cleanup.cleanupOrphanTags();
      expect(await cleanup.isDeletableTag('category-a-tag'), isFalse);
      expect(
        await (db.select(
          db.customerCategories,
        )..where((row) => row.tagId.equals('category-a-tag'))).get(),
        hasLength(2),
      );
      expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    }
  });

  testWidgets(
    'failed saved-directory boot keeps the existing directory selected',
    (tester) async {
      await tester.pumpWidget(FlyBootstrap(dataRootService: _SavedRoots()));
      await tester.pumpAndSettle();
      final input = tester.widget<TextField>(
        find.byKey(const ValueKey('first-run-data-root')),
      );
      expect(input.controller!.text, 'E:/Previously selected Fly Data');
      expect(find.textContaining('数据目录正被'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );
  test(
    'CRM defaults ignore same-name tags belonging to other domains',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.ensureBuiltInData();
      final now = DateTime.now();
      for (final scope in ['order', 'task', 'note']) {
        await db
            .into(db.tags)
            .insert(
              TagsCompanion.insert(
                id: '$scope-same-name',
                scope: Value(scope),
                name: 'A级',
                createdAt: now,
                updatedAt: now,
              ),
            );
      }
      await db.ensureBuiltInData();
      await db.ensureBuiltInData();
      final category = await (db.select(
        db.customerCategories,
      )..where((t) => t.id.equals('category-a'))).getSingle();
      expect(category.tagId, 'category-a-tag');
      expect(
        await (db.select(db.tags)..where((t) => t.name.equals('A级'))).get(),
        hasLength(4),
      );
      expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    },
  );

  testWidgets(
    'first-run startup failure leaves loading and preserves chosen directory',
    (tester) async {
      await tester.pumpWidget(FlyBootstrap(dataRootService: _FailedRoots()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('first-run-start')));
      await tester.pumpAndSettle();
      expect(find.byType(FlyFirstRunPage), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.textContaining('data_root_in_use'), findsNothing);
      expect(find.textContaining('数据目录正被'), findsOneWidget);
      final input = tester.widget<TextField>(
        find.byKey(const ValueKey('first-run-data-root')),
      );
      expect(input.controller!.text, 'E:/Synthetic Fly Data');
      expect(tester.takeException(), isNull);
    },
  );
}

class _FailedRoots extends FlyDataRootService {
  @override
  Future<String?> loadDataRoot() async => null;
  @override
  Future<String> recommendedDataRoot() async => 'E:/Synthetic Fly Data';
  @override
  Future<DataRootInspection> inspect(String path) async => DataRootInspection(
    path: path,
    hasDatabase: false,
    hasLegacyDatabase: false,
  );
  @override
  Future<void> prepareFirstRun(
    String path, {
    required bool useExistingDatabase,
    required bool migrateLegacyDatabase,
  }) async {}
  @override
  Future<void> ensureStructure(String root) async =>
      throw StateError('data_root_in_use');
}

class _SavedRoots extends _FailedRoots {
  @override
  Future<String?> loadDataRoot() async => 'E:/Previously selected Fly Data';
}
