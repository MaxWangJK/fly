import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/fly_localizations.dart';
import '../../shared/design_system/record_identity.dart';
import '../../shared/design_system/retained_details.dart';
import '../../features/customers/presentation/customer_detail_panel.dart';
import '../../features/customers/presentation/customer_extension_panel.dart';
import '../../features/customers/presentation/customer_providers.dart';
import '../../features/orders/presentation/order_detail_panel.dart';
import '../../features/orders/presentation/order_providers.dart';
import '../../features/files/presentation/business_files_panel.dart';

class CustomerDetailBody extends ConsumerWidget {
  const CustomerDetailBody({required this.id, super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const types = [
      DetailExtensionType.none,
      DetailExtensionType.followUps,
      DetailExtensionType.orders,
      DetailExtensionType.information,
      DetailExtensionType.files,
    ];
    final selected = ref.watch(customerDetailExtensionProvider);
    final type = selected == DetailExtensionType.notes
        ? DetailExtensionType.none
        : selected;
    return FlyDetailNavigation(
      labels: context.l10n.isZh
          ? ['概览', '跟进', '订单', '基本信息', '文件']
          : ['Overview', 'Follow-ups', 'Orders', 'Information', 'Files'],
      selected: types.indexOf(type),
      onSelected: (i) =>
          ref.read(customerDetailExtensionProvider.notifier).state = types[i],
      child: FlyRetainedDetails(
        identity: id,
        active: type.name,
        overview: CustomerDetailPanel(customerId: id),
        panes: {
          DetailExtensionType.orders.name: CustomerDetailPanel(
            customerId: id,
            section: CustomerDetailSection.orders,
          ),
          DetailExtensionType.information.name: CustomerDetailPanel(
            customerId: id,
            section: CustomerDetailSection.information,
          ),
          DetailExtensionType.followUps.name: CustomerExtensionPanel(
            customerId: id,
            type: DetailExtensionType.followUps,
            embedded: true,
            onClose: () =>
                ref.read(customerDetailExtensionProvider.notifier).state =
                    DetailExtensionType.none,
          ),
          DetailExtensionType.files.name: BusinessFilesPanel(
            key: ValueKey('customer-files-$id'),
            customerId: id,
          ),
        },
      ),
    );
  }
}

class OrderDetailBody extends ConsumerWidget {
  const OrderDetailBody({required this.id, super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const types = [
      OrderExtensionType.none,
      OrderExtensionType.financial,
      OrderExtensionType.orderDetails,
      OrderExtensionType.files,
    ];
    final type = ref.watch(orderExtensionProvider);
    final order = ref.watch(orderProvider(id)).valueOrNull;
    return FlyDetailNavigation(
      labels: context.l10n.isZh
          ? ['概览', '财务', '明细', '文件']
          : ['Overview', 'Finance', 'Details', 'Files'],
      selected: types.indexOf(type).clamp(0, types.length - 1),
      onSelected: (i) =>
          ref.read(orderExtensionProvider.notifier).state = types[i],
      child: FlyRetainedDetails(
        identity: id,
        active: type.name,
        overview: OrderDetailPanel(orderId: id),
        panes: {
          for (final section in [
            OrderExtensionType.financial,
            OrderExtensionType.orderDetails,
            OrderExtensionType.notes,
          ])
            section.name: OrderExtensionPanel(
              orderId: id,
              type: section,
              embedded: true,
              onClose: () => ref.read(orderExtensionProvider.notifier).state =
                  OrderExtensionType.none,
            ),
          if (order != null)
            OrderExtensionType.files.name: BusinessFilesPanel(
              key: ValueKey('order-files-$id'),
              customerId: order.customerId,
              orderId: id,
            ),
        },
      ),
    );
  }
}
