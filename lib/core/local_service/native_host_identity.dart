import 'dart:io';
import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Installation pin + OS-verified Chrome ancestry supplements the caller origin.
/// This is not hardware attestation and cannot defend a compromised OS account
/// whose vault and executables can already be read or modified by malware.
Future<Map<String, Object>> nativeHostIdentity() async {
  final hash =
      (await sha256.bind(File(Platform.resolvedExecutable).openRead()).first)
          .toString();
  var verified = false;
  if (Platform.isWindows) {
    const script = r'''
$ErrorActionPreference = 'Stop'
$node = Get-CimInstance Win32_Process -Filter 'ProcessId=__FLY_PID__'
$parent = Get-CimInstance Win32_Process -Filter ("ProcessId=" + $node.ParentProcessId)
if ($parent.Name -eq 'cmd.exe' -and $parent.ExecutablePath -eq ([IO.Path]::Combine([Environment]::GetFolderPath('System'), 'cmd.exe'))) {
  $parent = Get-CimInstance Win32_Process -Filter ("ProcessId=" + $parent.ParentProcessId)
}
$valid = $false
if ($parent.Name -eq 'chrome.exe' -and $parent.ExecutablePath) {
  $signature = Get-AuthenticodeSignature -LiteralPath $parent.ExecutablePath
  $valid = $signature.Status -eq 'Valid' -and $signature.SignerCertificate.Subject -match '(?:^|,\s*)O=Google (?:LLC|Inc)'
}
if ($valid) { 'true' } else { 'false' }
''';
    try {
      final process = await Process.start('powershell.exe', [
        '-NoProfile',
        '-NonInteractive',
        '-WindowStyle',
        'Hidden',
        '-Command',
        script.replaceAll('__FLY_PID__', '$pid'),
      ]);
      final output = process.stdout.transform(utf8.decoder).join();
      final errors = process.stderr.drain<void>();
      final result = await process.exitCode.timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          process.kill();
          return -1;
        },
      );
      verified = result == 0 && (await output).trim() == 'true';
      await errors;
    } on Object {
      // Fail closed for automatic trust; explicit legacy pairing remains usable.
    }
  }
  return {
    'trustedClient': 1,
    'hostSha256': hash,
    'nativeHostVersion': '1.1.0',
    'chromeParentVerified': verified,
  };
}
