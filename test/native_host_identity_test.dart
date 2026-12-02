import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/local_service/native_host_identity.dart';

void main() {
  test('bounded parent inspection never trusts a non-Chrome test caller', () async {
    final identity = await nativeHostIdentity();
    expect(identity.keys.toSet(), {
      'trustedClient',
      'hostSha256',
      'nativeHostVersion',
      'chromeParentVerified',
    });
    expect(identity['hostSha256'], matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(identity['chromeParentVerified'], false);
    // Under a loaded Windows test runner CIM can hit its deliberate deadline.
    // Both outcomes deny access; successful signed-Chrome inspection is tested
    // separately with the actual Native Messaging browser harness.
    expect(
      nativeHostParentDiagnostic,
      isIn(['parent_not_chrome', 'inspection_timeout']),
    );
  }, skip: !Platform.isWindows);
}
