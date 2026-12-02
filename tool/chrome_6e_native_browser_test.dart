import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/core/local_service/service_identity.dart';
import 'package:fly/core/local_service/credential_vault.dart';

Future<void> main(List<String> args) async {
  if (args.length != 2) {
    throw ArgumentError('service executable, host executable');
  }
  final fixture = await Directory.systemTemp.createTemp('fly-chrome6e-native-'),
      root = Directory('${fixture.path}/data'),
      roaming = Directory('${fixture.path}/roaming');
  await root.create();
  await roaming.create();
  final canonical = await root.resolveSymbolicLinks();
  final hostName = 'com.flyproduct.workspace.test6e${browserRandom(6)}',
      registry = r'HKCU\Software\Google\Chrome\NativeMessagingHosts\';
  final key = '$registry$hostName';
  final vault = CredentialVault.system();
  ServiceClient? client;
  var registered = false;
  final sourceCommit = await Process.run('git', ['rev-parse', 'HEAD']);
  final report = <String, dynamic>{
    'date': DateTime.now().toUtc().toIso8601String(),
    'complete': false,
    'originalRegistrationChanged': false,
    'sourceCommit': sourceCommit.stdout.toString().trim(),
    'serviceSha256': (await sha256.bind(File(args[0]).openRead()).first)
        .toString(),
    'hostSha256': (await sha256.bind(File(args[1]).openRead()).first)
        .toString(),
  };
  try {
    await File('${fixture.path}/.owned')
        .writeAsString('Fly isolated Chrome6E native test');
    final startup = Stopwatch()..start();
    client = await ServiceClient.connect(
      root.path,
      executable: File(args[0]).absolute.path,
    );
    report['serviceStartAndConnectMs'] = startup.elapsedMilliseconds;
    await client.request(
      'POST',
      '/internal/browser/trust_enable',
      body: {
        'confirmed': true,
        'hostSha256': (await sha256.bind(File(args[1]).openRead()).first)
            .toString(),
        'migrateExisting': false,
      },
    );
    final locator = browserLocator(roaming.path);
    await locator.parent.create(recursive: true);
    await locator.writeAsString(canonical);
    final manifest = File('${fixture.path}/host.json');
    await manifest.writeAsString(
      jsonEncode({
        'name': hostName,
        'description': 'Fly isolated acceptance host',
        'path': File(args[1]).absolute.path,
        'type': 'stdio',
        'allowed_origins': [
          'chrome-extension://aedkbfkpaakddjnknbdaehlnlcbfkeia/',
        ],
      }),
    );
    final registration = await Process.run('reg.exe', [
      'add',
      key,
      '/ve',
      '/t',
      'REG_SZ',
      '/d',
      manifest.path,
      '/f',
    ]);
    if (registration.exitCode != 0) {
      throw StateError('isolated registration failed');
    }
    registered = true;
    final process = await Process.start('node', [
      'tool/chrome_6e_native_browser_test.mjs',
    ]);
    process.stdin.write(
      jsonEncode({
        'fixture': fixture.path,
        'roaming': roaming.path,
        'hostName': hostName,
      }),
    );
    await process.stdin.close();
    final output = process.stdout.transform(utf8.decoder).join(),
        errors = process.stderr.transform(utf8.decoder).join();
    final exit = await process.exitCode;
    if (exit != 0) throw StateError('isolated Chrome: ${await errors}');
    report.addAll((jsonDecode(await output) as Map).cast<String, dynamic>());
    final tasks = await client.request('GET', '/v1/tasks');
    report['serviceConfirmedTask'] = (tasks['items'] as List).any(
      (row) => row['title'] == 'Isolated Chrome real Native task',
    );
    final status = await client.request('GET', '/v1/status');
    final servicePid = status['pid'] as int;
    Future<Map<String, dynamic>> sample() async {
      final result = await Process.run(
        '${Platform.environment['SystemRoot']}/System32/WindowsPowerShell/v1.0/powershell.exe',
        [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          'Get-Process -Id $servicePid | Select-Object Id,CPU,WorkingSet64,PrivateMemorySize64 | ConvertTo-Json -Compress',
        ],
      );
      if (result.exitCode != 0) throw StateError('owned process sample failed');
      return (jsonDecode(result.stdout.toString()) as Map)
          .cast<String, dynamic>();
    }

    final before = await sample();
    final idle = Stopwatch()..start();
    await Future<void>.delayed(const Duration(seconds: 8));
    final after = await sample();
    report['idleServiceSample'] = {
      'windowMs': idle.elapsedMilliseconds,
      'cpuSeconds': (after['CPU'] as num) - (before['CPU'] as num),
      'workingSetBytes': after['WorkingSet64'],
      'privateBytes': after['PrivateMemorySize64'],
      'scope': 'isolated synthetic workspace; Native Host stopped with Chrome; not full Desktop or production load',
    };
    if (report['serviceConfirmedTask'] != true) {
      throw StateError('no persisted task');
    }
    report['complete'] = true;
  } catch (error) {
    report['error'] = '$error';
    rethrow;
  } finally {
    if (client != null) {
      try {
        await client.stop();
      } catch (_) {
        report['serviceStopFailed'] = true;
      } finally {
        client.dispose();
      }
    }
    if (registered) {
      final result = await Process.run('reg.exe', ['delete', key, '/f']);
      report['isolatedRegistrationRemoved'] = result.exitCode == 0;
    }
    for (final name in [
      ServiceIdentity.key(canonical),
      browserVaultKey(canonical),
      '${browserVaultKey(canonical)}.Grants',
      '${browserVaultKey(canonical)}.Trust',
    ]) {
      vault.delete(name);
    }
    report['fixture'] = fixture.path;
    await File('docs/verification/chrome6e_native_browser.json')
        .writeAsString(const JsonEncoder.withIndent('  ').convert(report));
    // Keep owned synthetic Profile/screenshot as evidence; contains no user data.
  }
  stdout.writeln('Isolated real Chrome/Native/Service verified.');
}
