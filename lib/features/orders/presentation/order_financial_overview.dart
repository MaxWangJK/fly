import 'package:flutter/material.dart';

import '../../../l10n/crm_copy.dart';
import '../../../l10n/fly_localizations.dart';
import '../../../shared/design_system/fly_color_scheme.dart';
import '../../../shared/design_system/workspace_components.dart';
import '../domain/order.dart';

/// Displays the existing financial summary. Never totals payments or converts
/// currencies here: those rules remain in OrderFinancialSummary.
class OrderFinancialOverview extends StatelessWidget {
  const OrderFinancialOverview({required this.summary, super.key});
  final OrderFinancialSummary summary;
  String _money(int amount, String code) =>
      '${code == 'CNY' ? 'RMB' : code} ${(amount / 100).toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    final order = summary.order;
    final received = summary.receivedInSalesCurrency;
    final outstanding = summary.outstandingAmount;
    final ratio = received != null && received >= 0 && order.salesAmount > 0
        ? received / order.salesAmount
        : null;
    final values = [
      (
        context.crmCopy('订单金额'),
        _money(order.salesAmount, order.currency),
        context.flyColors.textPrimary,
      ),
      (
        context.crmCopy('未收金额'),
        outstanding == null
            ? context.crmCopy('需填写汇率')
            : _money(outstanding, order.currency),
        context.flyColors.moneyOutstanding,
      ),
      (
        context.crmCopy('预计利润'),
        summary.profit == null
            ? context.crmCopy('需填写汇率')
            : _money(summary.profit!, 'RMB'),
        summary.profit != null && summary.profit! < 0
            ? context.flyColors.moneyNegative
            : context.flyColors.moneyPositive,
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final value in values)
                SizedBox(
                  width: box.maxWidth >= 640
                      ? (box.maxWidth - 32) / 3
                      : box.maxWidth >= 320 &&
                            MediaQuery.textScalerOf(context).scale(1) <= 1.25
                      ? (box.maxWidth - 16) / 2
                      : box.maxWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        value.$1,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 6),
                      FlyMoneyText(
                        value.$2,
                        color: value.$3,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            context.l10n.t('paymentProgress'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Text(
            received == null
                ? context.l10n.t('paymentConversionMissing')
                : '${context.crmCopy('已收合计')} · ${_money(received, order.currency)}',
          ),
          if (ratio != null) ...[
            const SizedBox(height: 8),
            Semantics(
              label: context.l10n.t('paymentProgress'),
              value: '${(ratio * 100).toStringAsFixed(1)}%',
              child: LinearProgressIndicator(
                key: const ValueKey('order-payment-progress'),
                value: ratio.clamp(0, 1),
                color: ratio > 1
                    ? context.flyColors.warning
                    : context.flyColors.primary,
                backgroundColor: context.flyColors.surfaceSubtle,
                minHeight: 5,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${(ratio * 100).toStringAsFixed(1)}%${ratio > 1 ? ' · ${context.l10n.t('paymentOverpaid')}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                context.l10n.t('paymentRatioUnavailable'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 6),
          Text(
            context.l10n.t('paymentSeparateFromStatus'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
