import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/core/local_service/service_identity.dart';
import 'package:uuid/uuid.dart';

Future<void> main(List<String> args) async {
  if (args.length != 2) throw ArgumentError('binary output-json');
  final executable = File(args[0]).absolute.path;
  ServiceClient? client;
  final metrics = <String, Object?>{};
  if (Platform.isWindows) {
    final image = ByteData.sublistView(await File(executable).readAsBytes());
    final pe = image.getUint32(0x3c, Endian.little);
    metrics['windowsSubsystem'] = image.getUint16(pe + 92, Endian.little);
    if (metrics['windowsSubsystem'] != 2) {
      throw StateError('background_image_must_not_allocate_console');
    }
  }
  final root = await Directory.systemTemp.createTemp('fly-p0-process-');
  final canonical = await root.resolveSymbolicLinks();
  Future<Map<String, dynamic>> processMetrics(int id) async {
    final result = await Process.run('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      'Get-Process -Id $id | Select-Object Id,CPU,WorkingSet64,PrivateMemorySize64 | ConvertTo-Json -Compress',
    ]);
    if (result.exitCode != 0) throw StateError('resource_measurement_failed');
    return (jsonDecode('${result.stdout}') as Map).cast<String, dynamic>();
  }

  try {
    final watch = Stopwatch()..start();
    client = await ServiceClient.connect(root.path, executable: executable);
    watch.stop();
    metrics['coldStartupMs'] = watch.elapsedMilliseconds;
    final firstStatus = await client.request('GET', '/v1/status');
    metrics['date'] = DateTime.now().toUtc().toIso8601String();
    metrics['serviceVersion'] = firstStatus['version'];
    metrics['schema'] = firstStatus['schema'];
    metrics['features'] = firstStatus['features'];
    final firstPid = firstStatus['pid'] as int;
    final memoryIdentity =
        (await client.request('GET', '/v1/ai/memory/configuration'))['identity']
            as Map;
    final profile = await client.request(
      'POST',
      '/v1/ai/memory/mutate',
      body: {
        'commandId': const Uuid().v4(),
        'action': 'create',
        'draft': {
          'type': 'user',
          'subjectType': 'user',
          'subjectId': memoryIdentity['user'],
          'semanticKey': 'reply.style',
          'title': 'Synthetic profile',
          'content': 'Keep business replies concise',
          'knowledgeType': 'preference',
        },
      },
    );
    await client.request(
      'POST',
      '/v1/ai/memory/mutate',
      body: {
        'commandId': const Uuid().v4(),
        'action': 'lock',
        'id': profile['id'],
        'expectedVersion': 1,
      },
    );
    final command = const Uuid().v4();
    final task = await client.command('tasks', {
      'title': 'survives-process-restart',
    }, commandId: command);
    final again = await client.command('tasks', {
      'title': 'survives-process-restart',
    }, commandId: command);
    if (task['id'] != again['id']) throw StateError('duplicate_command');
    final duplicate = await Process.run(executable, [
      '--root',
      canonical,
    ]).timeout(const Duration(seconds: 8));
    metrics['duplicateInstanceRejected'] = duplicate.exitCode != 0;
    client.dispose();
    client = null;
    await Future<void>.delayed(const Duration(seconds: 1));
    client = await ServiceClient.connect(
      root.path,
      executable: executable,
      launch: false,
    );
    metrics['reusedAfterClientClose'] =
        (await client.request('GET', '/v1/status'))['pid'] == firstPid;
    final before = await processMetrics(firstPid);
    final idle = Stopwatch()..start();
    await Future<void>.delayed(const Duration(seconds: 10));
    final after = await processMetrics(firstPid);
    idle.stop();
    metrics['workingSetBytes'] = after['WorkingSet64'];
    metrics['privateBytes'] = after['PrivateMemorySize64'];
    metrics['idleSampleMs'] = idle.elapsedMilliseconds;
    metrics['idleCpuOneCorePercent'] =
        (((after['CPU'] as num).toDouble() -
            (before['CPU'] as num).toDouble()) /
        (idle.elapsedMilliseconds / 1000) *
        100);
    if (!Process.killPid(firstPid)) {
      throw StateError('synthetic_process_crash_failed');
    }
    client.dispose();
    client = null;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final recovery = Stopwatch()..start();
    client = await ServiceClient.connect(root.path, executable: executable);
    recovery.stop();
    metrics['recoveryMs'] = recovery.elapsedMilliseconds;
    metrics['abnormalExitRecovered'] =
        (await client.request('GET', '/v1/status'))['pid'] != firstPid;
    metrics['persistedRecordRetained'] =
        (await client.request('GET', '/v1/tasks/${task['id']}'))['title'] ==
        task['title'];
    final restoredProfile = await client.request(
      'GET',
      "/v1/ai/memory/items/${profile['id']}",
    );
    metrics['memoryProfileRetainedAfterCrash'] =
        restoredProfile['content'] == 'Keep business replies concise' &&
        restoredProfile['locked'] == 1 &&
        restoredProfile['version'] == 2 &&
        (restoredProfile['revisions'] as List).length == 1;
    metrics['memoryIdentityRetained'] =
        (await client.request(
          'GET',
          '/v1/ai/memory/configuration',
        ))['identity'].toString() ==
        memoryIdentity.toString();
    if (metrics['memoryProfileRetainedAfterCrash'] != true ||
        metrics['memoryIdentityRetained'] != true) {
      throw StateError('memory_restart_verification_failed');
    }
    await client.stop();
    client.dispose();
    client = null;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    metrics['discoveryRemovedAfterStop'] = !await File(
      '${root.path}/.fly-service.json',
    ).exists();
    metrics['platform'] = Platform.operatingSystem;
    metrics['dart'] = Platform.version.split(' ').first;
    metrics['syntheticDataOnly'] = true;
    await File(args[1]).writeAsString(
      const JsonEncoder.withIndent('  ').convert(metrics),
      flush: true,
    );
    stdout.writeln(jsonEncode(metrics));
  } catch (error) {
    stderr.writeln('Isolated smoke failure: $error');
    rethrow;
  } finally {
    try {
      await client?.stop();
    } catch (_) {
      /* Only this isolated test service. */
    }
    client?.dispose();
    CredentialVault.system().delete(ServiceIdentity.key(canonical));
    // The resolved target was created by this test, contains no user data.
    for (var attempt = 0; attempt < 20 && await root.exists(); attempt++) {
      try {
        await root.delete(recursive: true);
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
  }
}
