import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../database/app_database.dart';
import 'browser_bridge.dart';
import 'business_service.dart';

/// Only layout/explicit navigation bookmarks, never arbitrary app settings.
final class BrowserWorkspacePreferences {
  const BrowserWorkspacePreferences(this.business, this.bridge);
  final LocalBusinessService business;
  final BrowserBridge bridge;
  static const views = {'workspace_preferences', 'workspace_preferences_save'};
  static const widgetIds = {
    'overview',
    'followups',
    'today',
    'orders',
    'files',
    'shortcuts',
  };

  void checkScope(Object? view, String extension, String profile) {
    if (!views.contains(view)) throw const BusinessFailure('invalid_view');
    bridge.requireScope(
      extension,
      profile,
      view == 'workspace_preferences'
          ? 'workspace.preferences.read'
          : 'workspace.preferences.write',
    );
  }

  static Map<String, Object?> defaults() => {
    'widgets': [
      for (final id in widgetIds)
        {
          'id': id,
          'size': id == 'overview' ? 'wide' : 'normal',
          'visible': true,
        },
    ],
    'websites': <Object>[],
  };

  Map<String, Object?> _validate(Object? input) {
    if (input is! Map ||
        input.length != 2 ||
        !input.containsKey('widgets') ||
        !input.containsKey('websites')) {
      throw const BusinessFailure('invalid_preferences');
    }
    final widgets = input['widgets'], websites = input['websites'];
    if (widgets is! List ||
        widgets.length != widgetIds.length ||
        websites is! List ||
        websites.length > 24) {
      throw const BusinessFailure('invalid_preferences');
    }
    final seen = <String>{}, sites = <String>{};
    final cleanWidgets = <Map<String, Object?>>[],
        cleanSites = <Map<String, Object?>>[];
    for (final widget in widgets) {
      if (widget is! Map ||
          widget.length != 3 ||
          !widgetIds.contains(widget['id']) ||
          !seen.add(widget['id'] as String) ||
          !{'normal', 'wide'}.contains(widget['size']) ||
          widget['visible'] is! bool) {
        throw const BusinessFailure('invalid_preferences');
      }
      cleanWidgets.add({
        'id': widget['id'],
        'size': widget['size'],
        'visible': widget['visible'],
      });
    }
    for (final website in websites) {
      if (website is! Map ||
          website.length != 3 ||
          website.keys.any((k) => !{'id', 'title', 'url'}.contains(k))) {
        throw const BusinessFailure('invalid_preferences');
      }
      final id = LocalBusinessService.text(
        website['id'],
        max: 64,
        required: true,
      );
      final title = LocalBusinessService.text(
        website['title'],
        max: 80,
        required: true,
      ).trim();
      final url = LocalBusinessService.text(
        website['url'],
        max: 1000,
        required: true,
      );
      final uri = Uri.tryParse(url);
      if (!RegExp(r'^[a-zA-Z0-9_-]{1,64}$').hasMatch(id) ||
          !sites.add(id) ||
          uri == null ||
          !{'http', 'https'}.contains(uri.scheme) ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          uri.toString().length > 1000 ||
          url.contains(RegExp(r'[\x00-\x20\x7f]'))) {
        throw const BusinessFailure('invalid_preferences');
      }
      cleanSites.add({'id': id, 'title': title, 'url': uri.toString()});
    }
    final result = {'widgets': cleanWidgets, 'websites': cleanSites};
    if (utf8.encode(jsonEncode(result)).length > 30000) {
      throw const BusinessFailure('invalid_preferences');
    }
    return result;
  }

  Map<String, Object?> _stored(String? raw) {
    if (raw != null) {
      try {
        final saved = jsonDecode(raw) as Map;
        final version = saved['version'];
        if (version is int && version >= 0 && version < 9007199254740991) {
          return {'version': version, 'value': _validate(saved['value'])};
        }
      } on FormatException {
        // Keep the corrupt row intact; only an explicit save replaces it.
      } on BusinessFailure {
        // Layout cannot affect business records.
      } on TypeError {
        // A future/incompatible layout gets a usable, non-destructive default.
      }
    }
    return {'version': 0, 'value': defaults()};
  }

  Future<Map<String, Object?>> handle(
    Map<String, dynamic> data,
    String extension,
    String profile,
  ) async {
    final view = data['view'];
    checkScope(view, extension, profile);
    final save = view == 'workspace_preferences_save';
    if (data.keys.any(
          (key) => !(save ? {'view', 'expectedVersion', 'value'} : {'view'})
              .contains(key),
        ) ||
        (save &&
            (data['expectedVersion'] is! int ||
                (data['expectedVersion'] as int) < 0))) {
      throw const BusinessFailure('invalid_preferences');
    }
    final value = save ? _validate(data['value']) : null;
    final grant = bridge.grantRevision(extension, profile);
    void recheck() {
      checkScope(view, extension, profile);
      if (bridge.grantRevision(extension, profile) != grant) {
        throw const BusinessFailure('browser_unpaired');
      }
    }

    final db = business.database;
    final key =
        'browser.workspace.v1.${sha256.convert(utf8.encode('$extension:$profile'))}';
    return db.transaction(() async {
      final row = await (db.select(
        db.appSettings,
      )..where((s) => s.key.equals(key))).getSingleOrNull();
      final previous = _stored(row?.value);
      final version = previous['version'] as int;
      recheck();
      if (!save) {
        return {'version': version, 'value': _validate(previous['value'])};
      }
      if (data['expectedVersion'] != version) {
        // A repeated, identical save is safe to acknowledge after a lost reply.
        if (data['expectedVersion'] == version - 1 &&
            jsonEncode(value) == jsonEncode(previous['value'])) {
          return {'version': version, 'value': value};
        }
        throw const BusinessFailure('binding_conflict', status: 409);
      }
      final result = {'version': version + 1, 'value': value};
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: key,
              value: jsonEncode(result),
              updatedAt: DateTime.now(),
            ),
          );
      recheck();
      return result;
    });
  }
}
