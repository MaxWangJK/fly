import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../shared/data/workspace_folder_repository.dart';

String businessFolderId(String kind, String id) =>
    'fly-business-$kind-${base64Url.encode(utf8.encode(id)).replaceAll('=', '')}';

class BusinessFileLocation {
  const BusinessFileLocation(
    this.id,
    this.name,
    this.parentId, {
    this.customerId,
    this.orderId,
  });
  final String id, name;
  final String? parentId, customerId, orderId;
}

/// Virtual owner roots preserve existing attachment IDs and ownership. Normal
/// child folders are only created after an explicit folder/import action.
class BusinessFileIndex {
  BusinessFileIndex(this.db);
  final AppDatabase db;
  Stream<BusinessFileSnapshot> watch() => db
      .customSelect(
        'SELECT 1 AS tick',
        readsFrom: {
          db.attachments,
          db.fileFolders,
          db.customers,
          db.orders,
          db.orderPayments,
          db.orderCostEntries,
        },
      )
      .watch()
      .asyncMap((_) => load());

  Future<BusinessFileSnapshot> load() => db.transaction(() async {
    final customers = await (db.select(
      db.customers,
    )..where((c) => c.deletedAt.isNull())).get();
    final orders = await (db.select(
      db.orders,
    )..where((o) => o.deletedAt.isNull())).get();
    final folders = (await WorkspaceFolderRepository(
      db,
      WorkspaceFolderKind.files,
    ).all()).where((f) => f.deletedAt == null).toList();
    final files = await (db.select(
      db.attachments,
    )..where((a) => a.deletedAt.isNull())).get();
    final payments = await (db.select(
      db.orderPayments,
    )..where((p) => p.deletedAt.isNull())).get();
    final costs = await (db.select(
      db.orderCostEntries,
    )..where((p) => p.deletedAt.isNull())).get();
    final nodes = <String, BusinessFileLocation>{};
    final customerRoots = <String, String>{};
    final orderRoots = <String, String>{};
    for (final c in customers) {
      final id = businessFolderId('customer', c.id);
      customerRoots[c.id] = id;
      nodes[id] = BusinessFileLocation(id, c.name, null, customerId: c.id);
    }
    for (final o in orders) {
      final parent = customerRoots[o.customerId];
      if (parent == null) continue;
      final id = businessFolderId('order', o.id);
      orderRoots[o.id] = id;
      nodes[id] = BusinessFileLocation(
        id,
        o.orderNumber,
        parent,
        customerId: o.customerId,
        orderId: o.id,
      );
    }
    const legacy = WorkspaceFolderRepository.customerFilesRootId;
    // Preserve existing unassigned customer-library folders without claiming
    // that their names identify a customer.
    for (final folder in folders.where(
      (f) =>
          f.parentId == legacy &&
          !nodes.containsKey(f.id) &&
          !f.id.startsWith('fly-business-'),
    )) {
      nodes[folder.id] = BusinessFileLocation(folder.id, folder.name, null);
    }
    if (files.any((f) => f.ownerType == 'library' && f.folderId == legacy)) {
      nodes[legacy] = const BusinessFileLocation(legacy, '其他客户资料', null);
    }
    final remaining = folders
        .where(
          (f) => !nodes.containsKey(f.id) && !f.id.startsWith('fly-business-'),
        )
        .toList();
    var changed = true;
    while (changed) {
      changed = false;
      for (final f in [...remaining]) {
        final parent = nodes[f.parentId];
        if (parent == null) continue;
        nodes[f.id] = BusinessFileLocation(
          f.id,
          f.name,
          f.parentId,
          customerId: parent.customerId,
          orderId: parent.orderId,
        );
        remaining.remove(f);
        changed = true;
      }
    }
    final paymentOrders = {for (final p in payments) p.id: p.orderId};
    final costOrders = {for (final c in costs) c.id: c.orderId};
    final fileParents = <String, String>{};
    final included = <AttachmentRecord>[];
    for (final f in files) {
      String? parent = nodes.containsKey(f.folderId) ? f.folderId : null;
      parent ??= switch (f.ownerType) {
        'customer' => customerRoots[f.ownerId],
        'order' => orderRoots[f.ownerId],
        'payment' => orderRoots[paymentOrders[f.ownerId]],
        'cost' => orderRoots[costOrders[f.ownerId]],
        _ => null,
      };
      if (parent != null) {
        fileParents[f.id] = parent;
        included.add(f);
      }
    }
    final visible = <String>{};
    void includeAncestors(String? id) {
      final visited = <String>{};
      while (id != null && visited.add(id)) {
        visible.add(id);
        id = nodes[id]?.parentId;
      }
    }

    for (final parent in fileParents.values) {
      includeAncestors(parent);
    }
    // A user-created empty child folder is content; virtual empty owner roots aren't.
    for (final f in folders) {
      if (nodes.containsKey(f.id) &&
          !customerRoots.containsValue(f.id) &&
          !orderRoots.containsValue(f.id)) {
        includeAncestors(f.id);
      }
    }
    return BusinessFileSnapshot(nodes, included, fileParents, visible);
  });

  Future<String> ensureDestination(BusinessFileLocation target) =>
      db.transaction(() async {
        final owner = await ensureOwner(
          target.customerId!,
          orderId: target.orderId,
        );
        if (target.id == owner) return owner;
        final current = (await load()).locations[target.id];
        if (current == null ||
            current.customerId != target.customerId ||
            current.orderId != target.orderId) {
          throw StateError('business_folder_unavailable');
        }
        return current.id;
      });

  Future<String> ensureOwner(
    String customerId, {
    String? orderId,
  }) => db.transaction(() async {
    final c =
        await (db.select(db.customers)
              ..where((c) => c.id.equals(customerId) & c.deletedAt.isNull()))
            .getSingleOrNull();
    if (c == null) throw StateError('customer_not_found');
    final folders = WorkspaceFolderRepository(db, WorkspaceFolderKind.files);
    final root = await folders.ensureCustomerFilesRoot('客户文件');
    Future<String> ensure(String id, String name, String parent) async {
      final old = await (db.select(
        db.fileFolders,
      )..where((f) => f.id.equals(id))).getSingleOrNull();
      if (old != null) {
        if (old.deletedAt != null || old.parentId != parent) {
          throw StateError('business_folder_unavailable');
        }
        return id;
      }
      final now = DateTime.now();
      await db
          .into(db.fileFolders)
          .insert(
            FileFoldersCompanion.insert(
              id: id,
              parentId: Value(parent),
              name: name,
              sortOrder: const Value(0),
              createdAt: now,
              updatedAt: now,
            ),
          );
      return id;
    }

    final customerRoot = await ensure(
      businessFolderId('customer', customerId),
      c.name,
      root,
    );
    if (orderId == null) return customerRoot;
    final o =
        await (db.select(db.orders)..where(
              (o) =>
                  o.id.equals(orderId) &
                  o.customerId.equals(customerId) &
                  o.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (o == null) throw StateError('order_not_found');
    return ensure(
      businessFolderId('order', orderId),
      o.orderNumber,
      customerRoot,
    );
  });

  Future<String> createFolder(String name, BusinessFileLocation location) =>
      db.transaction(() async {
        final owner = await ensureOwner(
          location.customerId!,
          orderId: location.orderId,
        );
        final parent =
            location.id ==
                businessFolderId(
                  location.orderId == null ? 'customer' : 'order',
                  location.orderId ?? location.customerId!,
                )
            ? owner
            : location.id;
        return WorkspaceFolderRepository(
          db,
          WorkspaceFolderKind.files,
        ).create(name, parentId: parent);
      });
}

class BusinessFileSnapshot {
  BusinessFileSnapshot(
    this.locations,
    this.files,
    this.fileParents,
    this.visible,
  );
  final Map<String, BusinessFileLocation> locations;
  final List<AttachmentRecord> files;
  final Map<String, String> fileParents;
  final Set<String> visible;
  List<BusinessFileLocation> folders(String? parent) =>
      locations.values
          .where((f) => f.parentId == parent && visible.contains(f.id))
          .toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  List<AttachmentRecord> contents(String? parent) =>
      files.where((f) => fileParents[f.id] == parent).toList()..sort((a, b) {
        final ai = a.mimeType.startsWith('image/'),
            bi = b.mimeType.startsWith('image/');
        return ai != bi
            ? (ai ? -1 : 1)
            : a.originalName.compareTo(b.originalName);
      });
}
