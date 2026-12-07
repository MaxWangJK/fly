import '../chat/chat_platform.dart';

import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'browser_bridge.dart';
import 'business_service.dart';
import 'browser_contact_resolver.dart';
import '../database/app_database.dart';

/// Service-local identity mapping. Keys are account and conversation digests,
/// never display names, and use the active Service workspace's database.
final class BrowserChatBindings {
  const BrowserChatBindings(this.business, this.bridge);
  final LocalBusinessService business;
  final BrowserBridge bridge;
  static const views = {
    'chat_lookup',
    'chat_bind',
    'chat_unbind',
    ...BrowserContactResolver.views,
  };

  void checkScope(Object? view, String extension, String profile) {
    bridge.requireScope(extension, profile, 'customers.read');
    bridge.requireScope(extension, profile, 'chat.bindings.read');
    if (view != 'chat_lookup') {
      bridge.requireScope(extension, profile, 'chat.bindings.write');
    }
  }

  Future<Map<String, Object?>> handle(
    Map<String, dynamic> args,
    String extension,
    String profile,
  ) async {
    if (BrowserContactResolver.views.contains(args['view'])) {
      return BrowserContactResolver(
        business,
        bridge,
      ).handle(args, extension, profile);
    }
    final platform = chatPlatform(args['platform']);
    final view = args['view'];
    if (!views.contains(view)) throw const BusinessFailure('invalid_view');
    checkScope(view, extension, profile);
    final mutate = view != 'chat_lookup';
    final bind = view == 'chat_bind';
    final keys = {
      'view',
      if (args.containsKey('platform')) 'platform',
      'account',
      'conversation',
      if (mutate) ...['version', 'command', 'confirmed'],
      if (bind) 'customerId',
    };
    final account = args['account'];
    final conversation = args['conversation'];
    final command = args['command'];
    final revision = args['version'];
    if (args.length != keys.length ||
        args.keys.any((key) => !keys.contains(key)) ||
        account is! String ||
        !browserProfilePattern.hasMatch(account) ||
        conversation is! String ||
        !browserProfilePattern.hasMatch(conversation) ||
        (mutate &&
            (args['confirmed'] != true ||
                revision is! int ||
                revision < 0 ||
                command is! String ||
                !browserProfilePattern.hasMatch(command)))) {
      throw const BusinessFailure('invalid_request');
    }
    final target = bind
        ? LocalBusinessService.text(
            args['customerId'],
            max: 128,
            required: true,
          )
        : null;
    final db = business.database;
    final key = chatBindingKey(platform, account, conversation);
    return db.transaction(() async {
      checkScope(view, extension, profile);
      final row = await (db.select(
        db.appSettings,
      )..where((entry) => entry.key.equals(key))).getSingleOrNull();
      final previous = row == null
          ? <String, dynamic>{}
          : jsonDecode(row.value) as Map<String, dynamic>;
      var version = previous['version'] as int? ?? 0;
      var customerId = previous['customerId'] as String?;
      if (mutate) {
        final digest = sha256
            .convert(
              utf8.encode(
                jsonEncode([view, revision, target, extension, profile]),
              ),
            )
            .toString();
        if (previous['command'] == command) {
          if (previous['digest'] != digest) {
            throw const BusinessFailure('binding_conflict', status: 409);
          }
        } else {
          if (version != revision) {
            throw const BusinessFailure('binding_conflict', status: 409);
          }
          if (target != null && await _customer(target) == null) {
            throw const BusinessFailure('customer_not_found', status: 404);
          }
          checkScope(view, extension, profile);
          customerId = target;
          version++;
          await db
              .into(db.appSettings)
              .insertOnConflictUpdate(
                AppSettingsCompanion.insert(
                  key: key,
                  updatedAt: DateTime.now(),
                  value: jsonEncode({
                    'platform': platform,
                    'account': account,
                    'conversation': conversation,
                    'principal': '$extension:$profile',
                    'version': version,
                    'customerId': target,
                    'command': command,
                    'digest': digest,
                  }),
                ),
              );
        }
      }
      final customer = customerId == null ? null : await _customer(customerId);
      checkScope(view, extension, profile);
      return {
        'platform': platform,
        'version': version,
        'missingCustomer': customerId != null && customer == null,
        'customer': customer,
        if (previous['contact'] is Map)
          'contact': {
            'id': previous['contact']['id'],
            'name': previous['contact']['name'],
            'kind': 'prospect',
            'version': previous['contact']['version'],
          },
      };
    });
  }

  Future<Map<String, Object?>?> _customer(String id) async {
    final results = await business.readForAi('get_customer_profile', {
      'id': id,
    }, DateTime.now());
    final items = results['items'] as List;
    if (items.isEmpty) return null;
    final row = items.single as Map;
    final record = await business.customers.watchCustomer(id).first;
    if (record == null) return null;
    return {
      for (final key in [
        'id',
        'name',
        'company_name',
        'country',
        'category',
        'status',
        'priority',
        'last_follow_up_at',
        'next_follow_up_date',
      ])
        key: switch (row[key]) {
          final String value when value.length > 250 => value.substring(0, 250),
          final value => value,
        },
      'next_action': switch (record.nextAction) {
        final String value when value.length > 250 => value.substring(0, 250),
        final value => value,
      },
    };
  }
}
