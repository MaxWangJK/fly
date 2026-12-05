import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/app/shell/desktop_window_frame.dart';
import 'package:fly/shared/design_system/app_theme.dart';
import 'package:fly/shared/design_system/success_feedback.dart';

void main() {
  testWidgets('late frame negotiation preserves the mounted editor and draft', (
    tester,
  ) async {
    final enabled = Completer<bool>();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      DesktopWindowFrame.channel,
      (_) => enabled.future,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        DesktopWindowFrame.channel,
        null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: FlyTheme.light(),
        builder: (_, child) => DesktopWindowFrame(child: child!),
        home: const Scaffold(body: TextField()),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Unsent customer draft 15');
    final editor = tester.state(find.byType(EditableText));
    enabled.complete(true);
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(EditableText)), same(editor));
    expect(find.text('Unsent customer draft 15'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('dark card keeps its surface and readable foreground on hover', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FlyTheme.light(),
        home: Scaffold(
          body: Center(
            child: Material(
              color: const Color(0xFF183B32),
              child: InkWell(
                onTap: () {},
                child: const SizedBox(
                  width: 300,
                  height: 160,
                  child: Text(
                    'USD 5000.00',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final context = tester.element(find.byType(InkWell));
    expect(Theme.of(context).hoverColor.a, lessThan(.1));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byType(InkWell)));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Material>(
            find
                .ancestor(
                  of: find.byType(InkWell),
                  matching: find.byType(Material),
                )
                .first,
          )
          .color,
      const Color(0xFF183B32),
    );
    await mouse.removePointer();
  });

  for (final reduced in [false, true]) {
    testWidgets(
      'success burst is bounded, replaces prior burst, reduced=$reduced',
      (tester) async {
        var taps = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: FlyTheme.light(),
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () {
                      taps++;
                      showFlySuccess(context);
                    },
                    child: const Text('save'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('save'));
        await tester.pump();
        await tester.tap(find.text('save'));
        await tester.pump();
        expect(taps, 2);
        expect(find.byIcon(Icons.check_rounded), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 1000));
        expect(find.byIcon(Icons.check_rounded), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('save'));
        await tester.pump();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'native title controls use fixed actions and never bypass close',
    (tester) async {
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        DesktopWindowFrame.channel,
        (call) async {
          calls.add(call.method);
          return call.method == 'enable' ? true : null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          DesktopWindowFrame.channel,
          null,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: FlyTheme.light(),
          builder: (_, child) => DesktopWindowFrame(child: child!),
          home: const Scaffold(body: Text('workspace')),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('desktop-integrated-titlebar')),
        findsOneWidget,
      );
      for (final command in ['minimize', 'maximize', 'close']) {
        await tester.tap(find.byKey(ValueKey('window-$command')));
        await tester.pump();
      }
      expect(calls, ['enable', 'minimize', 'maximize', 'close']);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'older runner keeps system frame when negotiation is unavailable',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FlyTheme.light(),
          home: const DesktopWindowFrame(child: Scaffold(body: Text('legacy'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('legacy'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('desktop-integrated-titlebar')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
