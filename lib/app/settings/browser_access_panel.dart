import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/local_service/browser_bridge.dart';
import '../../core/local_service/service_client.dart';

class BrowserAccessPanel extends StatefulWidget {
  const BrowserAccessPanel({required this.client, super.key});
  final ServiceClient client;

  @override
  State<BrowserAccessPanel> createState() => _BrowserAccessPanelState();
}

class _BrowserAccessPanelState extends State<BrowserAccessPanel> {
  Map<String, dynamic>? _access;
  bool _busy = false;
  String? _failure;

  String _copy(String zh, String en) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

  Future<void> _run(
    String operation, [
    Map<String, Object?> body = const {},
  ]) async {
    setState(() => _busy = true);
    var configuringLocator = false;
    try {
      final access = await widget.client
          .request('POST', '/internal/browser/$operation', body: body)
          .timeout(const Duration(seconds: 5));
      if (operation == 'enable') {
        configuringLocator = true;
        final appData = Platform.environment['APPDATA'];
        if (appData == null) throw StateError('browser_locator_unavailable');
        final file = browserLocator(appData);
        await file.parent.create(recursive: true);
        final temporary = File('${file.path}.${browserRandom(8)}.tmp');
        try {
          await temporary.writeAsString(widget.client.root, flush: true);
          await temporary.rename(file.path);
        } finally {
          if (await temporary.exists()) await temporary.delete();
        }
      }
      if (mounted) {
        setState(() {
          _access = access;
          _failure = null;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(
          () => _failure = configuringLocator
              ? _copy(
                  '无法保存浏览器发现配置，请检查当前 Windows 用户的 AppData 权限。',
                  'Could not save browser discovery. Check this Windows user’s AppData permissions.',
                )
              : _copy(
                  '后台操作失败（$error）。请检查后台版本和配对码。',
                  'Service operation failed ($error). Check the service version and pairing code.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _selectScopes(Map request, {required bool pairing}) async {
    final selected = {
      ...(request['scopes'] as List? ?? const []).cast<String>(),
    };
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, redraw) => AlertDialog(
          title: Text(
            pairing
                ? _copy('确认浏览器配对', 'Approve browser pairing')
                : _copy('浏览器权限', 'Browser permissions'),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (pairing) ...[
                  Text(
                    _copy('请核对 Chrome 显示的配对码。', 'Match this code in Chrome.'),
                  ),
                  SelectableText(request['code'] as String),
                  SelectableText(request['extension'] as String),
                  SelectableText(request['profile'] as String),
                ],
                for (final scope in browserScopes)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(switch (scope) {
                      'chat.bindings.read' => _copy(
                        '读取聊天客户关联',
                        'Read chat-to-customer bindings',
                      ),
                      'chat.bindings.write' => _copy(
                        '手动建立或解除聊天关联',
                        'Manually bind or unbind chats',
                      ),
                      'customers.read' => _copy('读取客户', 'Read customers'),
                      'files.screenshots.write' => _copy(
                        'Save confirmed webpage screenshots locally (no AI upload)',
                        '保存确认的网页截图到本地（不发送 AI）',
                      ),
                      'ai.media.read' => _copy(
                        '读取主动媒体识别结果',
                        'Read selected-media results',
                      ),
                      'ai.media.invoke' => _copy(
                        '经费用确认调用图片/语音模型',
                        'Invoke media models after cost confirmation',
                      ),
                      'ai.media.attachments' => _copy(
                        '导入用户主动选择的图片/音频',
                        'Import explicitly selected images/audio',
                      ),
                      'customers.create' => _copy(
                        '经预览确认新建客户',
                        'Create customers after explicit preview',
                      ),
                      'customers.notes.write' => _copy(
                        '经确认添加客户备注/需求',
                        'Add reviewed customer notes/requirements',
                      ),
                      'customers.followup.write' => _copy(
                        '经确认记录沟通/安排跟进',
                        'Record reviewed communication/schedule',
                      ),
                      'tasks.create' => _copy(
                        '经预览确认创建任务',
                        'Create tasks after explicit preview',
                      ),
                      'customers.followups.read' => _copy(
                        '读取客户跟进正文（敏感）',
                        'Read customer follow-up text (sensitive)',
                      ),
                      'tasks.read' => _copy('读取任务', 'Read tasks'),
                      'chat.messages.read' => _copy(
                        '读取已保存聊天',
                        'Read saved chats',
                      ),
                      'chat.messages.write' => _copy(
                        '保存/删除本地聊天',
                        'Save/delete local chats',
                      ),
                      'chat.capture' => _copy(
                        '用户主动采集聊天',
                        'Capture selected chats',
                      ),
                      'chat.analysis.read' => _copy(
                        '读取聊天分析结果',
                        'Read chat analysis',
                      ),
                      'chat.analysis.invoke' => _copy(
                        '主动调用付费聊天分析',
                        'Invoke paid chat analysis',
                      ),
                      'memory.read' => _copy('读取客户记忆', 'Read customer memory'),
                      'memory.confirm' => _copy(
                        '人工审核客户记忆',
                        'Review customer memory',
                      ),
                      'orders.read' => _copy(
                        '读取订单编号与状态',
                        'Read order numbers and status',
                      ),
                      'files.metadata.read' => _copy(
                        '读取文件详细信息',
                        'Read file metadata',
                      ),
                      'ai.quick.read' => _copy(
                        '读取本人快捷AI结果及模型',
                        'Read own Quick AI results and models',
                      ),
                      'ai.quick.invoke' => _copy(
                        '主动调用付费快捷AI及管理本人结果',
                        'Invoke paid Quick AI and manage own results',
                      ),
                      'ai.terms.read' => _copy(
                        '读取商务术语（企业记忆）',
                        'Read business glossary (enterprise memory)',
                      ),
                      'phrases.read' => _copy(
                        '读取商务话术模板',
                        'Read business phrase templates',
                      ),
                      'phrases.write' => _copy(
                        '管理商务话术模板',
                        'Manage business phrase templates',
                      ),
                      'files.customer.read' => _copy(
                        '读取客户及订单文件（敏感）',
                        'Read customer/order files (sensitive)',
                      ),
                      'files.preview' => _copy(
                        '读取安全图片缩略图',
                        'Read safe image thumbnails',
                      ),
                      'files.transfer' => _copy(
                        '用户确认后下载文件内容',
                        'Transfer explicitly selected files',
                      ),
                      'files.recent.read' => _copy(
                        '读取最近文件使用记录',
                        'Read recent file use',
                      ),
                      'files.favorites.write' => _copy(
                        '管理文件收藏',
                        'Manage file favorites',
                      ),
                      _ => _copy('读取素材库文件列表', 'Read file library listing'),
                    }),
                    value: selected.contains(scope),
                    onChanged: (value) => redraw(() {
                      if (value == true) {
                        selected.add(scope);
                      } else {
                        selected.remove(scope);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_copy('取消', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(_copy('确认', 'Confirm')),
            ),
          ],
        ),
      ),
    );
    if (accepted != true || !mounted) return;
    await _run(pairing ? 'approve' : 'update', {
      if (pairing) 'code': request['code'] else 'id': request['id'],
      'scopes': selected.toList(),
    });
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: Text(_copy('Chrome 浏览器配对', 'Chrome browser access')),
    onExpansionChanged: (open) {
      if (open && !_busy) _run('list');
    },
    children: [
      Wrap(
        spacing: 8,
        children: [
          OutlinedButton(
            onPressed: _busy ? null : () => _run('enable'),
            child: Text(
              _copy(
                '启用当前目录的浏览器连接',
                'Enable browser discovery for this workspace',
              ),
            ),
          ),
          TextButton(
            onPressed: _busy ? null : () => _run('list'),
            child: Text(_copy('刷新配对请求', 'Refresh pairing requests')),
          ),
        ],
      ),
      if (_failure case final failure?) Text(failure),
      if (_access != null)
        Text(
          _access!['discoveryEnabled'] == true
              ? _copy(
                  '当前目录已启用浏览器发现',
                  'Browser discovery is enabled for this workspace',
                )
              : _copy(
                  '当前目录尚未启用浏览器发现',
                  'Browser discovery has not been enabled',
                ),
        ),
      for (final request
          in (_access?['pending'] as List? ?? const []).cast<Map>())
        ListTile(
          title: Text(
            _copy('配对码 ${request['code']}', 'Pairing code ${request['code']}'),
          ),
          subtitle: Text(request['extension'] as String),
          trailing: Wrap(
            children: [
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _selectScopes(request, pairing: true),
                child: Text(_copy('核对并授权', 'Review and approve')),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _run('reject', {'code': request['code']}),
                child: Text(_copy('拒绝', 'Reject')),
              ),
            ],
          ),
        ),
      for (final grant in (_access?['grants'] as List? ?? const []).cast<Map>())
        ListTile(
          title: Text(
            grant['name'] as String? ??
                'Chrome · ${(grant['id'] as String).split(':').last.substring(0, 8)}',
          ),
          subtitle: Text(
            (grant['scopes'] as List).isEmpty
                ? _copy('无业务权限', 'No business permissions')
                : (grant['scopes'] as List).join(' · '),
          ),
          trailing: Wrap(
            children: [
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _selectScopes(grant, pairing: false),
                child: Text(_copy('权限', 'Permissions')),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _run('revoke', {'id': grant['id']}),
                child: Text(_copy('撤销', 'Revoke')),
              ),
            ],
          ),
        ),
    ],
  );
}
