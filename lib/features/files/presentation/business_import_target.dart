import 'package:flutter/material.dart';

import '../../../l10n/fly_localizations.dart';
import '../data/business_file_index.dart';

String businessPath(
  BusinessFileSnapshot snapshot,
  BusinessFileLocation target,
) {
  final parts = <String>[];
  final visited = <String>{};
  BusinessFileLocation? node = target;
  while (node != null && visited.add(node.id)) {
    parts.insert(0, node.name);
    node = snapshot.locations[node.parentId];
  }
  return parts.join(' › ');
}

Future<BusinessFileLocation?> pickBusinessTarget(
  BuildContext context,
  BusinessFileSnapshot snapshot,
) {
  final zh = context.l10n.isZh;
  final targets = [
    for (final node in snapshot.locations.values)
      if (node.customerId != null)
        (node: node, path: businessPath(snapshot, node)),
  ]..sort((a, b) => a.path.compareTo(b.path));
  var query = '';
  return showDialog<BusinessFileLocation>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (_, update) {
        final matches = targets
            .where((item) => item.path.toLowerCase().contains(query))
            .toList();
        return AlertDialog(
          title: Text(zh ? '导入到客户或订单' : 'Import to customer or order'),
          content: SizedBox(
            width: 420,
            height: 360,
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: zh ? '客户、订单号或文件夹' : 'Search destinations',
                  ),
                  onChanged: (value) =>
                      update(() => query = value.trim().toLowerCase()),
                ),
                Expanded(
                  child: matches.isEmpty
                      ? Center(
                          child: Text(
                            zh ? '没有匹配的客户或订单' : 'No matching destinations',
                          ),
                        )
                      : ListView.builder(
                          itemCount: matches.length,
                          itemBuilder: (_, i) {
                            final item = matches[i];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(item.path),
                              leading: Icon(
                                item.node.orderId == null
                                    ? Icons.person_outline
                                    : Icons.receipt_long_outlined,
                              ),
                              onTap: () => Navigator.pop(dialog, item.node),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: Text(zh ? '取消' : 'Cancel'),
            ),
          ],
        );
      },
    ),
  );
}
