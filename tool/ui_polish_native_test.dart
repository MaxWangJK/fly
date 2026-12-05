import 'package:fly/app/shell/desktop_window_frame.dart';

// Windows-only instrumented UI fixture. No bootstrap, production data or login registration.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fly/app/app.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/storage/data_root_providers.dart';
import 'package:fly/features/files/presentation/files_workspace.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';

Future<void> main(List<String> arguments) async {
  if (!Platform.isWindows || arguments.length != 1) {
    throw ArgumentError('Windows fixture requires one report path');
  }
  WidgetsFlutterBinding.ensureInitialized();
  final report = File(arguments.single).absolute;
  final fixture = await Directory.systemTemp.createTemp(
    'fly-ui-polish-native-',
  );
  final db = AppDatabase(NativeDatabase.memory());
  final scope = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db),
      dataRootPathProvider.overrideWithValue(fixture.path),
    ],
  );
  final metrics = <String, dynamic>{
    'date': DateTime.now().toUtc().toIso8601String(),
    'complete': false,
    'productionDataOrBrowserTouched': false,
    'nativeWindowsRunner': true,
    'realPlatformDropVerified': false,
  };
  final errors = <String>[];
  bool sameWindow(Map<String, dynamic> a, Map<String, dynamic> b) =>
      a.length == b.length &&
      a.entries.every((entry) => b[entry.key] == entry.value);
  FlutterError.onError = (details) =>
      errors.add('${details.exception.runtimeType}');
  int fileWorkspaces() {
    var count = 0;
    void visit(Element element) {
      if (element.widget is FilesWorkspace) count++;
      element.visitChildElements(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
    return count;
  }

  Future<void> until(bool Function() predicate) async {
    for (var n = 0; n < 100; n++) {
      if (predicate()) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    throw StateError('UI transition timeout');
  }

  Future<Map<String, dynamic>> window({
    bool close = false,
    bool maximize = false,
  }) async {
    final script =
        '''
Add-Type -TypeDefinition @'
using System; using System.Text; using System.Runtime.InteropServices;
public static class FlyFixtureWindow {
 [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h,out Rect r);
 [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
 [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h,uint msg,IntPtr w,IntPtr l);

 [StructLayout(LayoutKind.Sequential)] public struct Rect {public int Left,Top,Right,Bottom;}
 [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h,out Rect r);
 [DllImport("user32.dll",EntryPoint="GetWindowLongPtrW")] public static extern IntPtr GetWindowLongPtr(IntPtr h,int i);
 [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h,uint m,IntPtr w,IntPtr l);
 [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h,int command);
 [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
 [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
 public delegate bool EnumProc(IntPtr h,IntPtr p);
 [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc callback,IntPtr p);
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint p);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int GetClassNameW(IntPtr h,StringBuilder text,int size);
 public static IntPtr Find(uint pid) {
  IntPtr found=IntPtr.Zero;
  EnumWindows((h,p)=>{uint owner;GetWindowThreadProcessId(h,out owner);if(owner!=pid)return true;
   var name=new StringBuilder(128);GetClassNameW(h,name,128);
   if(name.ToString()!="FLUTTER_RUNNER_WIN32_WINDOW")return true;found=h;return false;},IntPtr.Zero);
  return found;
 }
}
'@
\$h=[FlyFixtureWindow]::Find($pid)
if(\$h -eq 0){throw 'Owned window not found'}
${maximize ? '[void][FlyFixtureWindow]::ShowWindow(\$h,3)' : ''}
\$r=New-Object FlyFixtureWindow+Rect
[void][FlyFixtureWindow]::GetWindowRect(\$h,[ref]\$r)
\$client=New-Object FlyFixtureWindow+Rect
[void][FlyFixtureWindow]::GetClientRect(\$h,[ref]\$client)
\$point=(\$r.Left+1) -band 65535 -bor (((\$r.Top+1) -band 65535) -shl 16)
\$hit=[FlyFixtureWindow]::SendMessage(\$h,132,[IntPtr]::Zero,[IntPtr]\$point).ToInt64()
\$top=([FlyFixtureWindow]::GetWindowLongPtr(\$h,-20).ToInt64() -band 8) -ne 0
${close ? '[void][FlyFixtureWindow]::PostMessage(\$h,16,[IntPtr]::Zero,[IntPtr]::Zero)' : ''}
@{left=\$r.Left;top=\$r.Top;right=\$r.Right;bottom=\$r.Bottom;clientWidth=\$client.Right;clientHeight=\$client.Bottom;resizeHit=\$hit;minimized=[FlyFixtureWindow]::IsIconic(\$h);topmost=\$top;maximized=[FlyFixtureWindow]::IsZoomed(\$h);dpi=[FlyFixtureWindow]::GetDpiForWindow(\$h)}|ConvertTo-Json -Compress
''';
    final result = await Process.run(
      '${Platform.environment['SystemRoot']}/System32/WindowsPowerShell/v1.0/powershell.exe',
      ['-NoProfile', '-NonInteractive', '-Command', script],
    );
    if (result.exitCode != 0) throw StateError('Owned window sample failed');
    return (jsonDecode(result.stdout.toString()) as Map)
        .cast<String, dynamic>();
  }

  try {
    await db.ensureBuiltInData();
    runApp(UncontrolledProviderScope(container: scope, child: const FlyApp()));
    await WidgetsBinding.instance.waitUntilFirstFrameRasterized.timeout(
      const Duration(seconds: 20),
    );
    await Future<void>.delayed(const Duration(seconds: 2));
    final route = scope
        .read(appRouterProvider)
        .routeInformationProvider
        .value
        .uri;
    final before = await window();
    metrics['before'] = before;
    if (before['clientHeight'] !=
        (before['bottom'] as int) - (before['top'] as int)) {
      throw StateError('System caption still consumes client area');
    }
    if (before['resizeHit'] != 13) {
      throw StateError('Top-left resize hit missing');
    }
    await DesktopWindowFrame.channel.invokeMethod<void>('minimize');
    if ((await window())['minimized'] != true) {
      throw StateError('Minimize failed');
    }
    await DesktopWindowFrame.channel.invokeMethod<void>('maximize');
    if ((await window())['maximized'] != true) {
      throw StateError('Maximize failed');
    }
    await DesktopWindowFrame.channel.invokeMethod<void>('maximize');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!sameWindow(before, await window())) throw StateError('Restore failed');
    metrics['integratedClientArea'] = true;
    metrics['nativeResizeHit'] = true;
    metrics['minimizeMaximizeRestore'] = true;

    final trigger = await Process.run(Platform.resolvedExecutable, [
      '--fly-files',
    ]);
    if (trigger.exitCode != 0) throw StateError('Native forwarding failed');
    await until(() => fileWorkspaces() == 1);
    final palette = await window();
    metrics['palette'] = palette;
    if (palette['topmost'] != true) throw StateError('Palette not topmost');
    final repeat = await Process.run(Platform.resolvedExecutable, [
      '--fly-files',
    ]);
    if (repeat.exitCode != 0 || fileWorkspaces() != 1) {
      throw StateError('Repeated open did not reuse window');
    }
    await window(close: true);
    await until(() => fileWorkspaces() == 0);
    final restored = await window();
    metrics['restored'] = restored;
    if (!sameWindow(before, restored)) {
      throw StateError('Window bounds or topmost not restored');
    }
    if (scope.read(appRouterProvider).routeInformationProvider.value.uri !=
        route) {
      throw StateError('Original route lost');
    }
    await window(maximize: true);
    final maximized = await window();
    if (maximized['maximized'] != true) {
      throw StateError('Fixture not maximized');
    }
    await Process.run(Platform.resolvedExecutable, ['--fly-files']);
    await until(() => fileWorkspaces() == 1);
    await window(close: true);
    await until(() => fileWorkspaces() == 0);
    final maximizedRestored = await window();
    if (!sameWindow(maximized, maximizedRestored)) {
      throw StateError('Maximized state not restored');
    }
    metrics.addAll({
      'complete': errors.isEmpty,
      'nativeForwardingAndWindowReuse': true,
      'duplicateOpenSinglePalette': true,
      'nativeCloseRestoredOriginalWindow': true,
      'originalRoutePreserved': true,
      'before': before,
      'palette': palette,
      'restored': restored,
      'maximizedRestored': maximizedRestored,
      'maximizedStatePreserved': true,
    });
  } catch (error) {
    metrics['error'] = '$error';
  } finally {
    metrics['frameworkErrors'] = errors;
    runApp(const SizedBox.shrink());
    await Future<void>.delayed(const Duration(milliseconds: 100));
    scope.dispose();
    await db.close();
    if (!fixture.absolute.path.startsWith(
          Directory.systemTemp.absolute.path + Platform.pathSeparator,
        ) ||
        !fixture.path.contains('fly-ui-polish-native-')) {
      throw StateError('Unsafe fixture cleanup path');
    }
    await fixture.delete(recursive: true);
    metrics['complete'] = metrics['complete'] == true && errors.isEmpty;
    await report.parent.create(recursive: true);
    await report.writeAsString(
      const JsonEncoder.withIndent('  ').convert(metrics),
    );
  }
  exit(metrics['complete'] == true ? 0 : 1);
}
