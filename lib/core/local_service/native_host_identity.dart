import 'dart:io';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

String nativeHostParentDiagnostic = 'not_checked';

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
try {
Import-Module (Join-Path $PSHOME 'Modules\CimCmdlets\CimCmdlets.psd1') -ErrorAction Stop
Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Security\Microsoft.PowerShell.Security.psd1') -ErrorAction Stop
$node = Get-CimInstance Win32_Process -Filter 'ProcessId=__FLY_PID__'
$parent = Get-CimInstance Win32_Process -Filter ("ProcessId=" + $node.ParentProcessId)
if ($parent.Name -eq 'cmd.exe' -and $parent.ExecutablePath -eq ([IO.Path]::Combine([Environment]::GetFolderPath('System'), 'cmd.exe'))) {
  $parent = Get-CimInstance Win32_Process -Filter ("ProcessId=" + $parent.ParentProcessId)
}
$valid = $false
$reason = 'parent_not_chrome'
if ($parent.Name -eq 'chrome.exe' -and $parent.ExecutablePath) {
  $signature = Get-AuthenticodeSignature -LiteralPath $parent.ExecutablePath
  $valid = $signature.Status -eq 'Valid' -and $signature.SignerCertificate.Subject -match '(?:^|,\s*)O=Google (?:LLC|Inc)'
  $reason = if ($valid) {'verified'} elseif ($signature.Status -ne 'Valid') {'signature_not_valid'} else {'signer_not_matched'}
}
if ($valid) { 'true|verified' } else { 'false|' + $reason }
} catch { 'false|inspection_error|' + $_.Exception.GetType().Name + '|' + $_.FullyQualifiedErrorId }
''';
    try {
      final systemRoot = Platform.environment['SystemRoot'];
      if (systemRoot == null || !p.isAbsolute(systemRoot)) {
        throw StateError('system_directory_missing');
      }
      final systemPowerShell = p.join(
        systemRoot,
        'System32',
        'WindowsPowerShell',
        'v1.0',
      );
      final process = await Process.start(
        p.join(systemPowerShell, 'powershell.exe'),
        [
          '-NoProfile',
          '-NonInteractive',
          '-WindowStyle',
          'Hidden',
          '-Command',
          script.replaceAll('__FLY_PID__', '$pid'),
        ],
        environment: {'PSModulePath': p.join(systemPowerShell, 'Modules')},
      );
      final output = process.stdout.transform(utf8.decoder).join();
      final errors = process.stderr.drain<void>();
      final result = await process.exitCode.timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          process.kill();
          return -1;
        },
      );
      final text = (await output).trim();
      verified = result == 0 && text == 'true|verified';
      nativeHostParentDiagnostic = result == -1
          ? 'inspection_timeout'
          : result != 0
          ? 'inspection_failed'
          : switch (text) {
              'true|verified' => 'verified',
              'false|parent_not_chrome' => 'parent_not_chrome',
              'false|signature_not_valid' => 'signature_not_valid',
              'false|signer_not_matched' => 'signer_not_matched',
              _ =>
                RegExp(r'^false\|inspection_error\|[A-Za-z0-9_.,| -]{1,180}$')
                        .hasMatch(text)
                    ? text.substring(6)
                    : 'inspection_failed',
            };
      await errors;
    } on Object catch (error) {
      nativeHostParentDiagnostic = 'inspection_failed_${error.runtimeType}';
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
