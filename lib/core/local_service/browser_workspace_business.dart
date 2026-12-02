import 'dart:convert';

import 'package:uuid/uuid.dart';

import 'browser_bridge.dart';
import 'business_service.dart';

/// Fixed, reviewed Workspace operations; no arbitrary Desktop command channel.
final class BrowserWorkspaceBusiness {
  BrowserWorkspaceBusiness(
    this.business,
    this.bridge, {
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;
  final LocalBusinessService business;
  final BrowserBridge bridge;
  final DateTime Function() clock;
  final _plans =
      <
        String,
        ({
          String principal,
          String grant,
          String request,
          String encoded,
          DateTime expires,
          String command,
          Map<String, dynamic> spec,
        })
      >{};
  static const views = {
    'business_detail',
    'business_options',
    'business_preview',
    'business_commit',
  };
  static const fields = {
    'customers': {
      'name',
      'companyName',
      'country',
      'website',
      'categoryId',
      'statusId',
      'nextAction',
      'nextFollowUpDate',
    },
    'tasks': {
      'title',
      'description',
      'dueDate',
      'listId',
      'importance',
      'urgency',
      'completed',
    },
  };

  void checkScope(Object? view, String extension, String profile) {
    if (!views.contains(view)) throw const BusinessFailure('invalid_view');
    // Per-object scopes are checked below, including again after async work.
    bridge.requireScope(extension, profile, 'workspace.business.read');
  }

  void _keys(Map value, Set<String> keys) {
    if (value.keys.any((key) => !keys.contains(key))) {
      throw const BusinessFailure('invalid_request');
    }
  }

  String _kind(Object? value) {
    if (!fields.containsKey(value)) throw const BusinessFailure('invalid_view');
    return value as String;
  }

  Future<Map<String, Object?>> _detail(String kind, String id) async {
    final row = kind == 'customers'
        ? await business.customer(id)
        : await business.task(id);
    if (row == null || row['deletedAt'] != null) {
      throw const BusinessFailure('not_found');
    }
    final projected = <String, Object?>{};
    final truncated = <String>[];
    for (final field in fields[kind]!) {
      final value = field == 'completed'
          ? row['status'] == 'completed'
          : row[field];
      final maximum = field == 'description' ? 4000 : 500;
      if (value is String && value.length > maximum) {
        projected[field] = value.substring(0, maximum);
        truncated.add(field);
      } else {
        projected[field] = value;
      }
    }
    return {
      'kind': kind,
      'id': id,
      'version': row['version'],
      'fields': projected,
      'truncated': truncated,
    };
  }

  Future<Map<String, Object?>> handle(
    Map<String, dynamic> args,
    String extension,
    String profile,
  ) async {
    _keys(args, {'view', 'payload'});
    final view = args['view'];
    checkScope(view, extension, profile);
    if (args['payload'] is! Map<String, dynamic>) {
      throw const BusinessFailure('invalid_request');
    }
    final payload = args['payload'] as Map<String, dynamic>;
    final principal = '$extension:$profile',
        grant = bridge.grantRevision(extension, profile);
    void check(String scope) {
      bridge.requireScope(extension, profile, scope);
      if (bridge.grantRevision(extension, profile) != grant) {
        throw const BusinessFailure('browser_unpaired');
      }
    }

    _plans.removeWhere((_, plan) => !clock().isBefore(plan.expires));
    if (view == 'business_detail' || view == 'business_options') {
      _keys(payload, view == 'business_detail' ? {'kind', 'id'} : {'kind'});
      final kind = _kind(payload['kind']);
      check('$kind.read');
      final Map<String, Object?> result;
      if (view == 'business_detail') {
        result = await _detail(
          kind,
          LocalBusinessService.text(payload['id'], max: 128, required: true),
        );
      } else if (kind == 'customers') {
        result = {
          'kind': kind,
          'categories': [
            for (final c
                in (await business.customers.watchCategories().first).take(100))
              {'id': c.id, 'name': c.name},
          ],
          'statuses': [
            for (final s
                in (await business.customers.watchStatuses().first).take(100))
              {'id': s.id, 'name': s.name},
          ],
        };
      } else {
        result = {
          'kind': kind,
          'lists': [
            for (final row in (await business.tasks.watchLists().first).take(
              100,
            ))
              {'id': row.id, 'name': row.name, 'parentId': row.parentId},
          ],
        };
      }
      check('$kind.read');
      return result;
    }
    if (view == 'business_preview') {
      _keys(payload, {'kind', 'id', 'expectedVersion', 'fields', 'requestId'});
      final kind = _kind(payload['kind']),
          id = LocalBusinessService.optionalId(payload['id']);
      final operation =
          '${kind == 'customers' ? 'customer' : 'task'}.${id == null ? 'create' : 'patch'}';
      final scope = '$kind.${id == null ? 'create' : 'update'}';
      check('$kind.read');
      check(scope);
      final raw = payload['fields'];
      final version = payload['expectedVersion'];
      if (raw is! Map<String, dynamic> ||
          raw.isEmpty ||
          version is! int ||
          version < 0 ||
          (id == null && version != 0) ||
          raw.keys.any(
            (key) =>
                !(id == null
                        ? kind == 'customers'
                              ? {
                                  'name',
                                  'country',
                                  'categoryId',
                                  'statusId',
                                  'source',
                                }
                              : {
                                  'title',
                                  'description',
                                  'listId',
                                  'dueDate',
                                  'importance',
                                  'urgency',
                                }
                        : fields[kind]!)
                    .contains(key),
          )) {
        throw const BusinessFailure('invalid_field');
      }
      final request = LocalBusinessService.text(
        payload['requestId'],
        max: 36,
        required: true,
      );
      if (!RegExp(r'^[0-9a-f-]{36}$').hasMatch(request) ||
          utf8.encode(jsonEncode(raw)).length > 12000) {
        throw const BusinessFailure('invalid_request');
      }
      for (final entry in raw.entries) {
        if ({'importance', 'urgency', 'completed'}.contains(entry.key)) {
          if (entry.value is! bool) {
            throw const BusinessFailure('invalid_field');
          }
        } else if ({
              'categoryId',
              'statusId',
              'dueDate',
              'nextFollowUpDate',
            }.contains(entry.key) &&
            entry.value == null) {
          continue;
        } else {
          LocalBusinessService.text(
            entry.value,
            max: entry.key == 'description' ? 4000 : 500,
          );
        }
      }
      final spec = <String, dynamic>{
        'kind': kind,
        'operation': operation,
        'scope': scope,
        'id': id,
        'expectedVersion': version,
        'fields': jsonDecode(jsonEncode(raw)) as Map<String, dynamic>,
      };
      final encoded = jsonEncode(spec);
      final prior = _plans.entries
          .where(
            (entry) =>
                entry.value.principal == principal &&
                entry.value.request == request,
          )
          .firstOrNull;
      if (prior != null) {
        if (prior.value.grant != grant || prior.value.encoded != encoded) {
          throw const BusinessFailure('idempotency_conflict');
        }
        return _preview(prior.key, prior.value.spec, prior.value.expires);
      }
      if (id != null && (await _detail(kind, id))['version'] != version) {
        throw const BusinessFailure('version_conflict');
      }
      check(scope);
      if (_plans.length >= 64) throw const BusinessFailure('busy');
      final token = browserRandom(16),
          expires = clock().add(const Duration(minutes: 5));
      _plans[token] = (
        principal: principal,
        grant: grant,
        request: request,
        encoded: encoded,
        expires: expires,
        command: const Uuid().v4(),
        spec: spec,
      );
      return _preview(token, spec, expires);
    }
    _keys(payload, {'previewId', 'confirmed'});
    final token = LocalBusinessService.text(
          payload['previewId'],
          max: 32,
          required: true,
        ),
        plan = _plans[token];
    if (plan == null ||
        plan.principal != principal ||
        plan.grant != grant ||
        payload['confirmed'] != true) {
      throw const BusinessFailure('preview_expired');
    }
    final spec = plan.spec,
        kind = spec['kind'] as String,
        scope = spec['scope'] as String;
    check('$kind.read');
    check(scope);
    return business.database.transaction(() async {
      check(scope);
      final result = await business.command(
        commandId: plan.command,
        operation: spec['operation'] as String,
        id: spec['id'] as String?,
        body: {
          if (spec['id'] != null) 'expectedVersion': spec['expectedVersion'],
          if (spec['id'] != null)
            'patch': spec['fields']
          else
            ...spec['fields'] as Map<String, dynamic>,
        },
      );
      check(scope);
      // Do not return the internal command receipt's broad Desktop projection.
      return {
        'kind': kind,
        'id': result['id'],
        'version': result['version'],
        'committed': true,
      };
    });
  }

  Map<String, Object?> _preview(
    String token,
    Map<String, dynamic> spec,
    DateTime expires,
  ) => {
    'previewId': token,
    'expiresAt': expires.toUtc().toIso8601String(),
    'kind': spec['kind'],
    'id': spec['id'],
    'expectedVersion': spec['expectedVersion'],
    'fields': jsonDecode(jsonEncode(spec['fields'])),
  };
}
