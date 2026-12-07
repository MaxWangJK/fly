import 'dart:convert';

import 'package:drift/drift.dart';

import '../ai/ai_types.dart';
import '../chat/chat_platform.dart';
import '../chat/chat_repository.dart';
import 'browser_bridge.dart';
import 'business_service.dart';

String? publicPhone(Object? value) {
  if (value is! String || value.length > 80) return null;
  var digits = value.replaceAll(RegExp(r'[\s().\-\u200e\u200f]'), '');
  if (digits.startsWith('00')) digits = '+${digits.substring(2)}';
  if (!RegExp(r'^\+?[1-9]\d{6,14}$').hasMatch(digits)) return null;
  return '+${digits.replaceFirst('+', '')}';
}

/// Typed public identity mappings, never names. Prospects live only in local
/// settings/chat tables; they are NOT placeholder CRM customer records.
final class BrowserContactResolver {
  const BrowserContactResolver(this.business, this.bridge);
  final LocalBusinessService business;
  final BrowserBridge bridge;
  static const views = {'chat_resolve', 'chat_register'};
  Future<List<Json>> rows(String sql, List<Object> args) async => [
    for (final r
        in await business.database
            .customSelect(sql, variables: [for (final v in args) Variable(v)])
            .get())
      r.data,
  ];
  Future<void> setting(String key, Json value) =>
      business.database.customStatement(
        'INSERT INTO app_settings(key,value,updated_at) VALUES(?,?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value,updated_at=excluded.updated_at',
        [key, jsonEncode(value), DateTime.now().millisecondsSinceEpoch ~/ 1000],
      );
  Future<Json> handle(Json args, String extension, String profile) async {
    final platform = chatPlatform(args['platform']);
    final create = args['view'] == 'chat_register';
    if (!views.contains(args['view']) ||
        args.keys.any(
          (k) => !{
            'view',
            'platform',
            'account',
            'contact',
            'confirmed',
            'categoryId',
            'command',
          }.contains(k),
        )) {
      throw const BusinessFailure('invalid_request');
    }
    void check() {
      for (final scope in [
        'customers.read',
        'chat.bindings.read',
        'chat.bindings.write',
        if (create) 'customers.create',
      ]) {
        bridge.requireScope(extension, profile, scope);
      }
    }

    check();
    final account = args['account'];
    final contact = args['contact'];
    if (account is! String ||
        !browserProfilePattern.hasMatch(account) ||
        contact is! Json ||
        contact.keys.any((k) => !{'kind', 'value', 'name'}.contains(k))) {
      throw const BusinessFailure('invalid_request');
    }
    final kind = contact['kind'];
    final name = LocalBusinessService.text(
      contact['name'],
      required: true,
      max: 200,
    );
    final String value;
    if (platform == 'whatsapp' && kind == 'phone') {
      final phone = publicPhone(contact['value']);
      if (phone == null) throw const BusinessFailure('invalid_phone');
      value = phone;
    } else if (platform != 'whatsapp' &&
        {'facebook_thread', 'facebook_profile'}.contains(kind) &&
        contact['value'] is String &&
        RegExp(r'^[A-Za-z0-9._-]{1,180}$')
            .hasMatch(contact['value'] as String)) {
      value = contact['value'] as String;
    } else {
      throw const BusinessFailure('invalid_identity');
    }
    if (create &&
        (args['confirmed'] != true ||
            args['command'] is! String ||
            !browserProfilePattern.hasMatch(args['command'] as String))) {
      throw const BusinessFailure('confirmation_required');
    }
    final id = chatHash([
      platform == 'messenger' ? 'facebook' : platform,
      kind,
      value,
    ]);
    final conversation = id.substring(0, 32);
    final contactKey = 'copilot.contact.$id';
    final key = chatBindingKey(platform, account, conversation);
    return business.database.transaction(() async {
      check();
      final requestHash = chatHash([extension, profile, args]);
      if (create) {
        final receipt = await rows(
          'SELECT operation,request_hash FROM service_commands WHERE command_id=?',
          [args['command'] as String],
        );
        if (receipt.isNotEmpty &&
            (receipt.single['operation'] != 'copilot.register' ||
                receipt.single['request_hash'] != requestHash)) {
          throw const BusinessFailure('request_id_reused');
        }
      }
      final stored = await rows('SELECT value FROM app_settings WHERE key=?', [
        contactKey,
      ]);
      final old = stored.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(stored.single['value'] as String) as Json;
      final matches = <String>{};
      final candidates = await rows(
        'SELECT id,name,phone,whatsapp,facebook FROM customers WHERE deleted_at IS NULL LIMIT 20001',
        [],
      );
      if (candidates.length > 20000) {
        throw const BusinessFailure('identity_lookup_limit');
      }
      if (kind == 'phone') {
        for (final c in candidates) {
          if ([c['phone'], c['whatsapp']].any((v) => publicPhone(v) == value)) {
            matches.add(c['id'] as String);
          }
        }
        final contacts = await rows(
          'SELECT p.customer_id,p.phone,p.whatsapp FROM customer_contacts p JOIN customers c ON c.id=p.customer_id WHERE p.deleted_at IS NULL AND c.deleted_at IS NULL LIMIT 20001',
          [],
        );
        if (contacts.length > 20000) {
          throw const BusinessFailure('identity_lookup_limit');
        }
        for (final c in contacts) {
          if ([c['phone'], c['whatsapp']].any((v) => publicPhone(v) == value)) {
            matches.add(c['customer_id'] as String);
          }
        }
      } else if (kind == 'facebook_profile') {
        for (final c in candidates) {
          if (c['facebook'] == value ||
              c['facebook'] ==
                  'https://www.facebook.com/profile.php?id=$value') {
            matches.add(c['id'] as String);
          }
        }
      }
      final savedCustomer = old['customerId'] as String?;
      if (savedCustomer != null) {
        if (!candidates.any((c) => c['id'] == savedCustomer)) {
          throw const BusinessFailure('customer_not_found');
        }
        matches.add(savedCustomer);
      }
      if (create && matches.length > 1) {
        throw const BusinessFailure('ambiguous_identity');
      }
      var customerId = matches.length == 1 ? matches.single : null;
      if (create && customerId == null) {
        var category = args['categoryId'] as String?;
        if (category == null || category.isEmpty) {
          final label = platform == 'whatsapp' ? 'WhatsApp' : 'Facebook';
          final categories = await rows(
            'SELECT id FROM customer_categories WHERE name=? AND deleted_at IS NULL AND is_active=1',
            [label],
          );
          category =
              categories.firstOrNull?['id'] as String? ??
              (await business.customers.createCategory(label)).id;
        }
        final displayName = candidates.any((c) => c['name'] == name)
            ? '$name · ${id.substring(0, 6)}'
            : name;
        final created = await business.customers.createCustomer(
          name: displayName,
          categoryId: category,
          source: platform == 'whatsapp' ? 'WhatsApp' : 'Facebook',
        );
        await business.customers.saveCustomer(
          created.copyWith(
            phone: kind == 'phone' ? value : '',
            whatsapp: kind == 'phone' ? value : '',
            facebook: kind == 'facebook_profile' ? value : '',
          ),
        );
        customerId = created.id;
      }
      final identityVersion =
          (old['version'] as int? ?? 0) +
          (old['customerId'] != customerId || old['name'] != name ? 1 : 0);
      final record = {
        'id': id,
        'name': name,
        'kind': kind,
        'value': value,
        'customerId': customerId,
        'version': identityVersion,
      };
      final bindings = await rows(
        'SELECT value FROM app_settings WHERE key=?',
        [key],
      );
      final previous = bindings.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(bindings.single['value'] as String) as Json;
      final version =
          (previous['version'] as int? ?? 0) +
          (previous.isEmpty ||
                  previous['customerId'] != customerId ||
                  (previous['contact'] as Json?)?['version'] != identityVersion
              ? 1
              : 0);
      check();
      await setting(contactKey, record);
      await setting(key, {
        'platform': platform,
        'account': account,
        'conversation': conversation,
        'principal': '$extension:$profile',
        'version': version,
        'customerId': customerId,
        'contact': record,
      });
      final customer = customerId == null
          ? null
          : (await rows('SELECT id,name,country FROM customers WHERE id=?', [
              customerId,
            ])).single;
      final result = <String, dynamic>{
        'version': version,
        'missingCustomer': false,
        'customer': customer,
        'contact': {
          'id': id,
          'name': name,
          'kind': 'prospect',
          'version': identityVersion,
        },
        'account': account,
        'conversation': conversation,
        'platform': platform,
        'ambiguous': matches.length > 1,
        'registered': customerId != null,
      };
      if (create) {
        await business.database.customStatement(
          'INSERT OR IGNORE INTO service_commands(command_id,request_hash,operation,result_json,created_at) VALUES(?,?,?,?,?)',
          [
            args['command'],
            requestHash,
            'copilot.register',
            jsonEncode(result),
            DateTime.now().millisecondsSinceEpoch ~/ 1000,
          ],
        );
      }
      return result;
    });
  }
}
