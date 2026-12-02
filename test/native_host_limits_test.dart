import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/local_service/native_host_limits.dart';

void main() {
  test('only fixed new Workspace contracts get the bounded business payload budget', () {
    for (final view in [
      'workspace_preferences',
      'workspace_preferences_save',
      'business_detail',
      'business_options',
      'business_preview',
      'business_commit',
    ]) {
      expect(nativeHostRequestLimit('workspace', {'view': view}), 32000);
    }
    for (final view in [
      'customers',
      'tasks',
      'orders',
      'chat_bind',
      'arbitrary_sql',
      'shell',
    ]) {
      expect(nativeHostRequestLimit('workspace', {'view': view}), 512);
    }
    expect(nativeHostRequestLimit('files', {}), 32000);
    expect(nativeHostRequestLimit('status', {}), 512);
    expect(
      nativeHostResponseLimit('files', {'view': 'transfer_read_batch'}),
      64 * 1024,
    );
    expect(
      nativeHostResponseLimit('files', {
        'view': 'transfer_read_batch',
      }, serviceWire: true),
      64 * 1024,
    );
    expect(
      nativeHostResponseLimit('files', {'view': 'transfer_read'}),
      64 * 1024,
    );
    expect(
      nativeHostResponseLimit('workspace', {'view': 'business_detail'}),
      64 * 1024,
    );
  });
}
