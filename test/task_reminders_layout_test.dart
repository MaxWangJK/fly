import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/features/customers/presentation/customer_providers.dart';
import 'package:fly/features/tasks/presentation/today_business.dart';
import 'package:fly/l10n/fly_localizations.dart';

void main() {
  for (final count in [0, 12]) {
    testWidgets('today reminders take one row or none ($count orders)', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            allCustomersProvider.overrideWith((_) => Stream.value(const [])),
            pendingOrdersProvider.overrideWith(
              (_) => Stream.value([
                for (var i = 0; i < count; i++)
                  (id: '$i', number: 'PI-$i', urgent: true, missing: 1),
              ]),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: [FlyLocalizationsDelegate()],
            home: Scaffold(
              body: SizedBox(
                width: 310,
                child: Column(children: [TodayBusiness(), Text('First task')]),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final first = find.text('First task');
      final top = tester.getTopLeft(first).dy;
      expect(top, count == 0 ? 0 : 40);
      expect(find.text('PI-0'), findsNothing);
      if (count > 0) {
        await tester.tap(find.text('Orders to check'));
        await tester.pumpAndSettle();
        expect(find.text('PI-0'), findsOneWidget);
        expect(tester.getTopLeft(first).dy, top);
        await tester.tapAt(const Offset(700, 500));
        await tester.pumpAndSettle();
        expect(find.text('PI-0'), findsNothing);
      }
    });
  }
}
