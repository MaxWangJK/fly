import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fly/features/orders/presentation/order_create_dialog.dart';
import 'package:fly/shared/design_system/app_theme.dart';
import 'package:fly/shared/design_system/form_dialog.dart';
import 'package:fly/shared/design_system/record_identity.dart';
import 'package:fly/shared/design_system/overlay_anchor.dart';
import 'package:fly/shared/design_system/retained_details.dart';
import 'package:fly/shared/design_system/sidebar_destination.dart';
import 'package:fly/shared/design_system/workspace_components.dart';

import 'input_continuity_widget_test.dart' as ui;

void main() {
  testWidgets('pointer menu respects the integrated caption offset', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => Column(
          children: [
            const SizedBox(height: 34),
            Expanded(child: child!),
          ],
        ),
        home: Builder(
          builder: (context) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (event) => showMenu<void>(
              context: context,
              position: flyMenuAnchor(context, event.globalPosition),
              items: const [
                PopupMenuItem(
                  key: ValueKey('anchored-item'),
                  child: Text('Menu action'),
                ),
              ],
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.tapAt(const Offset(100, 150));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(const ValueKey('anchored-item')));
    expect(rect.top, inInclusiveRange(150, 166));
    expect(tester.takeException(), isNull);
  });
  testWidgets('dirty order form protects input on Cancel and Escape', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: ui.app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const OrderCreateDialog(
                  customerId: 'test-only',
                  customerName: 'Demo customer',
                ),
              ),
              child: const Text('Open form'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open form'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('create-order-number')),
      'PI-15',
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的内容？'), findsOneWidget);
    await tester.tap(find.text('继续填写'));
    await tester.pumpAndSettle();
    expect(find.text('PI-15'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的内容？'), findsOneWidget);
    await tester.tap(find.text('继续填写'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的内容？'), findsOneWidget);
    await tester.tap(find.text('放弃内容'));
    await tester.pumpAndSettle();
    expect(find.byType(OrderCreateDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('detail sections are lazy and retain independent unsent drafts', (
    tester,
  ) async {
    var active = 'none';
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return FlyRetainedDetails(
                identity: 'customer-a',
                active: active,
                overview: const Text('Overview'),
                panes: const {
                  'notes': TextField(key: ValueKey('draft-notes')),
                  'history': TextField(key: ValueKey('draft-history')),
                },
              );
            },
          ),
        ),
      ),
    );
    expect(find.byType(TextField, skipOffstage: false), findsNothing);
    update(() => active = 'notes');
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('draft-notes')),
      'Unsent note 15',
    );
    final state = tester.state(find.byType(EditableText));
    update(() => active = 'history');
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('draft-history')),
      'Unsent follow-up',
    );
    update(() => active = 'none');
    await tester.pump();
    update(() => active = 'notes');
    await tester.pump();
    expect(find.text('Unsent note 15'), findsOneWidget);
    expect(tester.state(find.byType(EditableText)), same(state));
    update(() => active = 'history');
    await tester.pump();
    expect(find.text('Unsent follow-up'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('detail navigation preserves live input and cursor', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: FlyTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => FlyDetailNavigation(
              labels: const ['Overview', 'History'],
              selected: selected,
              onSelected: (value) => setState(() => selected = value),
              child: TextField(controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Customer 15');
    final editor = tester.state(find.byType(EditableText));
    controller.selection = const TextSelection.collapsed(offset: 7);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(EditableText)), same(editor));
    expect(controller.text, 'Customer 15');
    expect(controller.selection.baseOffset, 7);
  });

  for (final dark in [false, true]) {
    testWidgets(
      'custom status foreground stays readable ${dark ? "dark" : "light"}',
      (tester) async {
        for (final tone in [
          Colors.yellow,
          Colors.green,
          const Color(0xFFDDEEDD),
          Colors.blueGrey,
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: dark ? FlyTheme.dark() : FlyTheme.light(),
              home: Scaffold(
                body: Center(
                  child: FlyStatusChip(label: 'Custom status', color: tone),
                ),
              ),
            ),
          );
          final label = tester.widget<Text>(find.text('Custom status'));
          final chip = tester.widget<Container>(
            find
                .descendant(
                  of: find.byType(FlyStatusChip),
                  matching: find.byType(Container),
                )
                .first,
          );
          final background = (chip.decoration! as BoxDecoration).color!;
          final a = label.style!.color!.computeLuminance(),
              b = background.computeLuminance();
          final ratio =
              (a > b ? a + .05 : b + .05) / (a > b ? b + .05 : a + .05);
          expect(ratio, greaterThanOrEqualTo(4.5));
          expect(tester.takeException(), isNull);
        }
      },
    );
  }

  for (final width in [320.0, 390.0, 600.0]) {
    testWidgets('record and form handle narrow large text $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: FlyTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(
            body: Column(
              children: [
                FlySidebarDestination(
                  label: 'A long customer category',
                  icon: Icons.person_outline,
                  selected: true,
                  onTap: () {},
                ),
                const SizedBox(
                  height: 80,
                  child: FlyRecordIdentity(
                    id: 'a',
                    name: 'A very long international customer name',
                    subtitle: 'Company and location',
                  ),
                ),
                Expanded(
                  child: FlyFormDialog(
                    title: const Text('Create a customer'),
                    content: const SingleChildScrollView(child: TextField()),
                    actions: [
                      TextButton(onPressed: () {}, child: const Text('Cancel')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
