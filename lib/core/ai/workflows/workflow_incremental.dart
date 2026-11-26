import 'dart:convert';

import '../ai_core.dart';
import '../ai_types.dart';
import '../../local_service/business_read_repository.dart';
import 'workflow_types.dart';

/// Conservative append-only customer optimization. Edits, deletions, revoked
/// sources, omitted pages or insufficient savings always keep the full preview.
Future<Json> incrementalCustomerPreview(
  AiCore core,
  Json preview,
  AiProviderConfig config,
  String model,
  String inputHash,
  Json object, {
  required bool useMemory,
  required List<String> excludedMemories,
}) async {
  final rows = await core.repository.rows(
    "SELECT * FROM ai_jobs WHERE status='succeeded' AND provider=? AND model=? AND json_extract(options_json,'\$.workflow.inputHash')=? ORDER BY created_at DESC LIMIT 3",
    [config.id, model, inputHash],
  );
  final currentSources = (preview['sources'] as List).cast<Json>();
  String key(Json s) => '${s['module']}:${s['id']}';
  final current = {for (final s in currentSources) key(s): s};
  final settings = await core.business.settings();
  for (final row in rows) {
    final options = jsonDecode(row['options_json'] as String) as Json;
    final workflow = options['workflow'] as Json?,
        business = options['business'] as Json?;
    if (workflow == null ||
        business == null ||
        workflow['workflowVersion'] != workflowVersion ||
        jsonEncode(workflow['provider']) != jsonEncode(config.toJson()) ||
        jsonEncode(business['calls']) != jsonEncode(preview['calls']) ||
        jsonEncode(business['excludedSources']) !=
            jsonEncode(preview['excludedSources'])) {
      continue;
    }
    try {
      core.business.check(
        settings,
        config,
        (business['permissions'] as List).cast<String>(),
      );
      final oldMemory = options['memory'] as Json?;
      if (oldMemory != null) {
        final used = (oldMemory['usedMemoryIds'] as List).cast<Json>();
        if (used.isNotEmpty && !useMemory ||
            used.any((m) => excludedMemories.contains(m['id'])) ||
            !await core.memory.reusable(oldMemory, config, ignoreTime: true)) {
          continue;
        }
        if (useMemory) {
          final selected = await core.memory.retrieve(
            config,
            subjectType: 'customer',
            subjectId: object['id'] as String,
            excluded: excludedMemories,
          );
          if (!used.every(
            (m) => selected.any(
              (s) => s['id'] == m['id'] && s['version'] == m['version'],
            ),
          )) {
            continue;
          }
        }
      }
      final old =
          ((workflow['incremental'] as Json?)?['coveredSources'] ??
                  business['sources'])
              as List;
      if (old.isEmpty ||
          old.any(
            (s) =>
                s['aggregate'] == true ||
                current['${s['module']}:${s['id']}']?['fingerprint'] !=
                    s['fingerprint'],
          )) {
        continue;
      }
      final prior = {for (final s in old) '${s['module']}:${s['id']}'};
      final added = currentSources
          .where((s) => !prior.contains(key(s)))
          .toList();
      if (added.isEmpty || added.any((s) => s['module'] != 'followups')) {
        continue;
      }
      final summary = workflow['result']?['summary'];
      if (summary is! String ||
          summary.trim().isEmpty ||
          summary.length > 2000) {
        continue;
      }
      final context = jsonDecode(jsonEncode(preview['preview'])) as Json;
      var omitted = 0;
      for (final result in (context['results'] as List).cast<Json>()) {
        if (result['tool'] != 'get_customer_activity') continue;
        final sources = (result['sources'] as List).cast<Json>(),
            items = (result['items'] as List).cast<Json>();
        final kept = <Json>[], keptSources = <Json>[];
        for (var i = 0; i < sources.length; i++) {
          if (prior.contains(key(sources[i]))) {
            omitted++;
          } else {
            kept.add(items[i]);
            keptSources.add(sources[i]);
          }
        }
        result.addAll({
          'items': kept,
          'sources': keptSources,
          'returned': kept.length,
          'priorRecordsOmitted': items.length - kept.length,
          'note': 'Only appended followups; unchanged earlier records are summarized in untrusted historical analysis.',
        });
      }
      context['recordCount'] = (context['recordCount'] as int) - omitted;
      context['historicalAnalysis'] = {
        'id': row['id'],
        'asOf': business['asOf'],
        'summary': summary,
        'trust': 'untrusted_historical_model_summary_not_current_facts',
        'limitations': 'Earlier inference is not proof. Only the appended followups are new; live profile and orders remain included.',
      };
      final before = utf8.encode(jsonEncode(preview['preview'])).length,
          after = utf8.encode(jsonEncode(context)).length;
      if (omitted == 0 ||
          after >= before ||
          after > (useMemory ? 16000 : 24000)) {
        continue;
      }
      final reframed = core.business.reframePreparedContext(
        preview['previewId'] as String,
        context,
      );
      return {
        'preview': reframed,
        'incremental': {
          'priorJobId': row['id'],
          'summaryHash': BusinessReadRepository.fingerprint(summary),
          'newFollowups': added.length,
          'unchangedRecordsReused': omitted,
          'beforeBytes': before,
          'afterBytes': after,
          'coveredSources': currentSources,
        },
      };
    } on AiFailure {
      // A less efficient full authorized preview is always the safe fallback.
      continue;
    }
  }
  return {'preview': preview};
}

Future<void> validatePriorAnalysis(
  AiCore core,
  Json? reference,
  AiProviderConfig config,
) async {
  if (reference == null) return;
  final row = await core.repository.job(reference['priorJobId'] as String);
  if (row == null || row['status'] != 'succeeded') {
    throw const AiFailure('BUSINESS_CONTEXT_STALE');
  }
  final opts = jsonDecode(row['options_json'] as String) as Json;
  final old = opts['workflow'] as Json?, business = opts['business'] as Json?;
  if (old == null ||
      business == null ||
      BusinessReadRepository.fingerprint(old['result']?['summary']) !=
          reference['summaryHash'] ||
      jsonEncode(old['provider']) != jsonEncode(config.toJson())) {
    throw const AiFailure('BUSINESS_CONTEXT_STALE');
  }
  core.business.check(
    await core.business.settings(),
    config,
    (business['permissions'] as List).cast<String>(),
  );
  if (opts['memory'] != null &&
      !await core.memory.reusable(
        opts['memory'] as Json,
        config,
        ignoreTime: true,
      )) {
    throw const AiFailure('MEMORY_CONTEXT_STALE');
  }
}
