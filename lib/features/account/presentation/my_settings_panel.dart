import 'package:flutter/material.dart';

/// Compatibility for callers that still open the old account-only panel.
class MySettingsPanel extends StatelessWidget {
  const MySettingsPanel({super.key});
  @override
  Widget build(BuildContext context) =>
      const ListTile(key: ValueKey('my-settings-panel'), title: Text('Fly'));
}
