import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:uuid/uuid.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/core/local_service/service_identity.dart';

/// Actual AOT Host -> authenticated/encrypted AOT Service -> indexed real files
/// -> framed native response -> streamed disk writes and independent full hash.
/// Does not replace HKCU registration or launch a real customer/browser profile.
Future<void> main(List<String> args) async {
  if (args.length != 3) {
    throw ArgumentError('service-exe host-exe evidence-json');
  }
  final root = await Directory.systemTemp.createTemp('fly-file-native6d-');
  final roaming = await Directory.systemTemp.createTemp(
    'fly-file-native6d-roaming-',
  );
  final canonical = await root.resolveSymbolicLinks();
  const extension = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
  final profile = '1' * 32;
  ServiceClient? client;
  AppDatabase? db;
  Process? host;
  final pending = <String, Completer<Map<String, dynamic>>>{};
  final wire = <int>[];
  var maxFrame = 0, frames = 0;
  final errors = StringBuffer();
  final timers = <Timer>[];
  final report = <String, dynamic>{
    'date': DateTime.now().toUtc().toIso8601String(),
    'realAotService': true,
    'realAotHost': true,
    'realFilesAndDisk': true,
    'chromeNativeRegistrationChanged': false,
    'actualChromeDownloadToDisk': false,
    'paidCalls': 0,
    'profilingOnly': true,
    'complete': false,
    'fileTransportOptimization': 'active-progress idle TTL fixed; raw throughput optimization deferred; checks and 16KiB contract retained',
    'matrix': <Map<String, dynamic>>[],
  };
  Future<void> startHost() async {
    host = await Process.start(
      File(args[1]).absolute.path,
      ['chrome-extension://$extension/'],
      environment: {'APPDATA': roaming.path},
    );
    host!.stderr.transform(utf8.decoder).listen(errors.write);
    host!.stdout.listen((chunk) {
      wire.addAll(chunk);
      while (wire.length >= 4) {
        final length = ByteData.sublistView(
          Uint8List.fromList(wire.take(4).toList()),
        ).getUint32(0, Endian.host);
        if (length > 65536) throw StateError('oversize-native-response');
        if (wire.length < length + 4) break;
        maxFrame = length > maxFrame ? length : maxFrame;
        frames++;
        final row = (jsonDecode(
          utf8.decode(wire.sublist(4, length + 4)),
        ) as Map).cast<String, dynamic>();
        wire.removeRange(0, length + 4);
        pending.remove(row['id'])?.complete(row);
      }
    });
  }

  Future<void> closeHost() async {
    final current = host;
    if (current == null) return;
    await current.stdin.close();
    if (await current.exitCode.timeout(const Duration(seconds: 8)) != 0) {
      throw StateError('host-not-cleanly-closed');
    }
    host = null;
  }

  Future<Map<String, dynamic>> send(
    String op, [
    Map<String, dynamic>? data,
  ]) async {
    final id = const Uuid().v4().replaceAll('-', ''),
        result = Completer<Map<String, dynamic>>();
    pending[id] = result;
    final raw = utf8.encode(
      jsonEncode({
        'id': id,
        'profile': profile,
        'protocol': 1,
        'op': op,
        'data': ?data,
      }),
    );
    if (raw.length > 65536) throw StateError('oversize-request');
    final header = ByteData(4)..setUint32(0, raw.length, Endian.host);
    host!.stdin.add(header.buffer.asUint8List());
    host!.stdin.add(raw);
    await host!.stdin.flush();
    return result.future.timeout(const Duration(seconds: 30));
  }

  Future<Map<String, dynamic>> files(
    String view,
    Map<String, dynamic> data,
  ) async {
    var reply = <String, dynamic>{};
    for (var attempt = 0; attempt < 3; attempt++) {
      reply = await send('files', {'view': view, 'payload': data});
      if (!{'busy', 'service_unavailable'}.contains(reply['state'])) break;
      await Future<void>.delayed(Duration(milliseconds: 200 * (attempt + 1)));
    }
    if (reply['state'] != 'ready') {
      throw StateError('files-$view:${reply['state']}:${reply['error']}');
    }
    return (reply['data'] as Map).cast<String, dynamic>();
  }

  Future<List<Map<String, dynamic>>> metrics() async {
    final status = await client!.request('GET', '/v1/status'),
        pid = status['pid'] as int;
    final ids = [pid, if (host != null) host!.pid];
    final result = await Process.run('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      'Get-Process -Id ${ids.join(',')} | Select-Object Id,CPU,WorkingSet64,PrivateMemorySize64 | ConvertTo-Json -Compress',
    ]);
    if (result.exitCode != 0) throw StateError('metrics-failed');
    final json = jsonDecode('${result.stdout}');
    return (json is List ? json : [json])
        .map((v) => (v as Map).cast<String, dynamic>())
        .toList();
  }

  Future<Map<String, dynamic>> prepare(int size) async {
    final id = const Uuid().v4(),
        relative = 'files/native 中文/$id.bin',
        source = File('${root.path}/$relative');
    await source.parent.create(recursive: true);
    final block = Uint8List.fromList(List<int>.generate(65536, (i) => i % 251)),
        file = await source.open(mode: FileMode.writeOnly);
    try {
      for (var offset = 0; offset < size; offset += block.length) {
        await file.writeFrom(block, 0, (size - offset).clamp(0, block.length));
      }
      await file.flush();
    } finally {
      await file.close();
    }
    final checksum = (await sha256.bind(source.openRead()).first).toString(),
        now = DateTime.now();
    await db!
        .into(db.attachments)
        .insert(
          AttachmentsCompanion.insert(
            id: id,
            ownerType: 'library',
            ownerId: id,
            fileName: '$id.bin',
            originalName: 'Native matrix $size.bin',
            relativePath: relative,
            mimeType: const Value('application/octet-stream'),
            sha256: Value(checksum),
            fileSize: size,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return {'id': id, 'path': source.path, 'size': size, 'checksum': checksum};
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> record) async {
    final meta = await files('metadata', {'fileId': record['id']});
    var state = await files('transfer_create', {
      'fileId': record['id'],
      'version': meta['version'],
      'requestId': const Uuid().v4(),
      'confirmed': true,
    });
    for (var i = 0; state['state'] == 'preparing' && i < 600; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      state = await files('transfer_status', {
        'transferId': state['transferId'],
      });
    }
    if (state['state'] != 'authorized' ||
        state['checksum'] != record['checksum']) {
      throw StateError('snapshot-failed:${state['state']}');
    }
    return state;
  }

  try {
    report['serviceSha256'] =
        (await sha256.bind(File(args[0]).openRead()).first).toString();
    report['hostSha256'] = (await sha256.bind(File(args[1]).openRead()).first)
        .toString();
    await File('${root.path}/.fly-6d-native-profile')
        .writeAsString('Fly isolated Stage6D file benchmark');
    final cold = Stopwatch()..start();
    client = await ServiceClient.connect(
      root.path,
      executable: File(args[0]).absolute.path,
    );
    cold.stop();
    report['coldStartMs'] = cold.elapsedMilliseconds;
    final status = await client.request('GET', '/v1/status');
    report['serviceVersion'] = status['version'];
    report['schema'] = status['schema'];
    db = AppDatabase(await client.databaseConnection());
    await client.request('POST', '/internal/browser/enable', body: {});
    final locator = browserLocator(roaming.path);
    await locator.parent.create(recursive: true);
    await locator.writeAsString(canonical);
    await startHost();
    final ping = await send('ping');
    if (ping['fileBridge'] != 1 || ping['quickTools'] != 1) {
      throw StateError('capability-mismatch');
    }
    final pair = await send('pair');
    await client.request(
      'POST',
      '/internal/browser/approve',
      body: {'code': pair['code'], 'scopes': browserScopes.toList()},
    );
    if ((await send('status'))['state'] != 'connected') {
      throw StateError('pair-failed');
    }
    final beforeIdle = await metrics();
    final idle = Stopwatch()..start();
    await Future<void>.delayed(const Duration(seconds: 10));
    final afterIdle = await metrics();
    idle.stop();
    report['idleSampleMs'] = idle.elapsedMilliseconds;
    report['idleCpuOneCorePercent'] = [
      for (final a in afterIdle)
        {
          'pid': a['Id'],
          'percent':
              ((a['CPU'] as num) -
                  (beforeIdle.firstWhere((b) => b['Id'] == a['Id'])['CPU']
                      as num)) /
              (idle.elapsedMilliseconds / 1000) *
              100,
          'workingSetBytes': a['WorkingSet64'],
        },
    ];
    for (final size in [
      100 * 1024,
      1024 * 1024,
      5 * 1024 * 1024,
      20 * 1024 * 1024,
      50 * 1024 * 1024,
      100 * 1024 * 1024,
      256 * 1024 * 1024,
    ]) {
      final record = await prepare(size), before = await metrics();
      final peaks = <int, int>{};
      for (final m in before) {
        peaks[m['Id'] as int] = m['WorkingSet64'] as int;
      }
      var sampling = false;
      final samples = <Future<void>>[];
      final timer = Timer.periodic(const Duration(seconds: 2), (_) {
        if (sampling) return;
        sampling = true;
        final sample = () async {
          try {
            for (final m in await metrics()) {
              final pid = m['Id'] as int, bytes = m['WorkingSet64'] as int;
              peaks[pid] = bytes > (peaks[pid] ?? 0) ? bytes : peaks[pid]!;
            }
          } finally {
            sampling = false;
          }
        }();
        samples.add(sample);
      });
      timers.add(timer);
      final watch = Stopwatch()..start();
      final createWatch = Stopwatch()..start();
      final session = await create(record),
          transfer = session['transferId'] as String;
      createWatch.stop();
      var rpcUs = 0, decodeHashUs = 0, writeUs = 0;
      final output = File('${root.path}/received-$size.bin');
      final writer = await output.open(mode: FileMode.writeOnly);
      var offset = 0, chunks = 0, hostRestarted = false, paused = false;
      try {
        while (offset < size) {
          final phase = Stopwatch()..start();
          final part = await files('transfer_read', {
            'transferId': transfer,
            'offset': offset,
          });
          rpcUs += phase.elapsedMicroseconds;
          phase.reset();
          final raw = base64Decode(part['data'] as String);
          if (raw.isEmpty ||
              raw.length > 16384 ||
              part['offset'] != offset ||
              part['chunkIndex'] != offset ~/ 16384 ||
              sha256.convert(raw).toString() != part['checksum'] ||
              part['endOfFile'] != (offset + raw.length == size)) {
            throw StateError('chunk-integrity-failed');
          }
          decodeHashUs += phase.elapsedMicroseconds;
          phase.reset();
          await writer.writeFrom(raw);
          writeUs += phase.elapsedMicroseconds;
          phase.stop();
          offset += raw.length;
          chunks++;
          if (size == 5 * 1024 * 1024 && offset >= 128 * 1024 && !paused) {
            await files('transfer_pause', {'transferId': transfer});
            await files('transfer_resume', {'transferId': transfer});
            paused = true;
          }
          if (size == 5 * 1024 * 1024 &&
              offset >= 256 * 1024 &&
              !hostRestarted) {
            await closeHost();
            await startHost();
            hostRestarted = true;
          }
        }
        await writer.flush();
      } finally {
        await writer.close();
      }
      final received = (await sha256.bind(output.openRead()).first).toString();
      if (received != record['checksum']) {
        throw StateError('whole-file-mismatch');
      }
      final completed = await files('transfer_complete', {
        'transferId': transfer,
        'checksum': received,
        'size': size,
        'purpose': 'download',
      });
      if (completed['state'] != 'completed') throw StateError('not-completed');
      watch.stop();
      timer.cancel();
      await Future.wait(samples);
      final after = await metrics();
      for (final a in after) {
        final pid = a['Id'] as int, rss = a['WorkingSet64'] as int;
        peaks[pid] = rss > (peaks[pid] ?? 0) ? rss : peaks[pid]!;
      }
      final measurement = {
        'bytes': size,
        'elapsedMs': watch.elapsedMilliseconds,
        'prepareAndSnapshotMs': createWatch.elapsedMilliseconds,
        'nativeReadRoundTripsMs': rpcUs / 1000,
        'decodeAndChunkHashMs': decodeHashUs / 1000,
        'diskWritesMs': writeUs / 1000,
        'MiBPerSecond':
            size / (1024 * 1024) / (watch.elapsedMicroseconds / 1000000),
        'chunks': chunks,
        'checksumVerified': true,
        'diskVerified': await output.length() == size,
        'pausedResumed': paused,
        'hostRestartResumed': hostRestarted,
        'resources': [
          for (final a in after)
            {
              'pid': a['Id'],
              'cpuSecondsDuringTransfer': before.any((b) => b['Id'] == a['Id'])
                  ? (a['CPU'] as num) -
                        (before.firstWhere((b) => b['Id'] == a['Id'])['CPU']
                            as num)
                  : null,
              'workingSetBytes': a['WorkingSet64'],
              'sampledPeakWorkingSetBytes': peaks[a['Id']],
            },
        ],
      };
      (report['matrix'] as List).add(measurement);
      stdout.writeln(jsonEncode(measurement));
      await File(args[2]).writeAsString(
        const JsonEncoder.withIndent('  ').convert(report),
        flush: true,
      );
      await output.delete();
      await File(record['path'] as String).delete();
    }
    final small = await prepare(100 * 1024), cancelled = await create(small);
    await files('transfer_cancel', {'transferId': cancelled['transferId']});
    report['cancelPreservesSource'] = await File(small['path'] as String)
        .exists();
    final denied = await create(small);
    await client.request(
      'POST',
      '/internal/browser/update',
      body: {
        'id': '$extension:$profile',
        'scopes': browserScopes.where((s) => s != 'files.transfer').toList(),
      },
    );
    final denial = await send('files', {
      'view': 'transfer_read',
      'payload': {'transferId': denied['transferId'], 'offset': 0},
    });
    report['revocationDenied'] = denial['state'] == 'scope_required';
    final cache = Directory('${root.path}/cache/browser-transfers');
    report['remainingSnapshotFiles'] = await cache.exists()
        ? await cache
              .list(followLinks: false)
              .where((f) => f is File && f.path.endsWith('.bin'))
              .length
        : 0;
    report['maxNativeFrameBytes'] = maxFrame;
    report['nativeResponseFrames'] = frames;
    report['stderrClean'] = errors.isEmpty;
    if (report['remainingSnapshotFiles'] != 0 ||
        report['revocationDenied'] != true ||
        errors.isNotEmpty) {
      throw StateError('cleanup-or-revocation-failed');
    }
    await closeHost();
    await db.close();
    db = null;
    await client.stop();
    client.dispose();
    client = null;
    report['complete'] = true;
    await File(args[2]).writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
      flush: true,
    );
    stdout.writeln('AOT native file matrix verified.');
  } finally {
    for (final timer in timers) {
      timer.cancel();
    }
    host?.kill();
    await db?.close();
    try {
      await client?.stop();
    } catch (_) {}
    client?.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final vault = CredentialVault.system();
    for (final key in [
      ServiceIdentity.key(canonical),
      browserVaultKey(canonical),
      '${browserVaultKey(canonical)}.Grants',
    ]) {
      vault.delete(key);
    }
    await root.delete(recursive: true);
    await roaming.delete(recursive: true);
  }
}
