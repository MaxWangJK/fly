import 'ai_core.dart';
import 'ai_types.dart';

/// Desktop-authenticated command projection. No SQL, arbitrary paths or tools.
class AiApi {
  AiApi(this.core);
  final AiCore core;
  Future<Json> handle(String method, List<String> segments, Json body) async {
    final path = segments.join('/');
    if (path == 'workflows/glossary/list' && method == 'POST') {
      return core.glossary.list(body);
    }
    if (path == 'workflows/glossary/mutate' && method == 'POST') {
      return core.mutateGlossary(body);
    }
    if (path == 'workflows/annotate' && method == 'POST') {
      return core.annotateWorkflow(body);
    }
    if (path == 'workflows/catalog' && method == 'GET') {
      return {'items': core.workflows.catalog};
    }
    if (path == 'workflows/configuration') {
      if (method == 'GET') return core.workflows.actions.configuration();
      if (method == 'PUT') return core.configureWorkflows(body);
    }
    if (path == 'workflows/actions/preview' && method == 'POST') {
      return core.workflows.actions.preview(body);
    }
    if (path == 'workflows/actions/mutate' && method == 'POST') {
      return core.workflowAction(body);
    }
    if (segments.length == 3 &&
        segments[0] == 'workflows' &&
        segments[1] == 'results' &&
        method == 'GET') {
      return core.workflows.actions.detail(segments[2]);
    }
    if (path == 'workflows/dashboard' && method == 'GET') {
      return core.workflows.dashboard();
    }
    if (path == 'workflows/preview' && method == 'POST') {
      return core.workflows.prepare(body);
    }
    if (path == 'workflows/start' && method == 'POST') {
      return core.workflows.start(body);
    }
    if (path == 'workflows/history' && method == 'POST') {
      return core.workflows.history(body);
    }
    if (path == 'memory/preferences' && method == 'POST') {
      final configuration = await core.configuration();
      return core.memory.preferencesPreview(
        body,
        (configuration['providers'] as List)
            .map((c) => AiProviderConfig.fromJson(c as Json))
            .toList(),
      );
    }
    if (path == 'memory/metrics' && method == 'GET') {
      return core.memory.metrics();
    }
    if (path == 'memory/subjects' && method == 'POST') {
      return core.memory.subjects(body);
    }
    if (path == 'memory/configuration') {
      if (method == 'GET') {
        return {
          ...await core.memory.settings(),
          'identity': await core.memory.identity(),
        };
      }
      if (method == 'PUT') return core.memory.configure(body);
    }
    if (path == 'memory/list' && method == 'POST') {
      return core.memory.list(body);
    }
    if (path == 'memory/mutate' && method == 'POST') {
      return core.memory.mutate(body);
    }
    if (path == 'memory/preview' && method == 'POST') {
      final configuration = await core.configuration();
      return core.memory.prepare(
        body,
        (configuration['providers'] as List)
            .map((c) => AiProviderConfig.fromJson(c as Json))
            .toList(),
        (configuration['models'] as List)
            .map((m) => AiModel.fromJson(m as Json))
            .toList(),
      );
    }
    if (path == 'memory/state' && method == 'POST') {
      return core.memory.status(body);
    }
    if (path == 'memory/clear' && method == 'POST') {
      return core.memory.clearScope(body);
    }
    if (segments.length == 3 &&
        segments[0] == 'memory' &&
        segments[1] == 'items' &&
        method == 'GET') {
      return core.memory.detail(segments[2]);
    }
    if (segments.length == 3 &&
        segments[0] == 'business' &&
        segments[1] == 'intents' &&
        method == 'GET') {
      return core.businessIntent(segments[2]);
    }
    if (path == 'business/configuration') {
      if (method == 'GET') return core.businessConfiguration();
      if (method == 'PUT') return core.configureBusiness(body);
    }
    if (path == 'business/preview' && method == 'POST') {
      return core.prepareBusiness(body);
    }
    if (path == 'business/analyses' && method == 'POST') {
      return core.analyses(body);
    }
    if (segments.length == 3 &&
        segments[0] == 'business' &&
        segments[1] == 'queries' &&
        method == 'DELETE') {
      core.business.cancel(segments[2]);
      return {'cancelled': true};
    }
    if (segments.length == 3 &&
        segments[0] == 'business' &&
        segments[1] == 'analyses') {
      if (method == 'GET') return core.analysis(segments[2]);
      if (method == 'PUT') return core.annotateAnalysis(segments[2], body);
      if (method == 'DELETE') return core.deleteAnalysis(segments[2]);
    }
    if (method == 'GET' && path == 'configuration') return core.configuration();
    if (method == 'PUT' && path == 'configuration') return core.configure(body);
    if (segments.length == 2 &&
        segments.first == 'providers' &&
        method == 'PUT') {
      if (body['id'] != segments[1]) throw const AiFailure('INVALID_REQUEST');
      return core.configureProvider(body);
    }
    if (segments.length == 3 &&
        segments.first == 'providers' &&
        segments.last == 'models' &&
        method == 'POST') {
      return core.discover(segments[1]);
    }
    if (path == 'attachments' && method == 'POST') {
      return core.importAttachment(body);
    }
    if (segments.length == 2 &&
        segments.first == 'attachments' &&
        method == 'GET') {
      return core.attachment(segments[1]);
    }
    if (segments.length == 2 &&
        segments.first == 'attachments' &&
        method == 'DELETE') {
      return core.discardAttachment(segments[1]);
    }
    if (path == 'requests' && method == 'POST') return core.start(body);
    if (segments.length == 2 &&
        segments.first == 'requests' &&
        method == 'GET') {
      return core.getJob(segments[1]);
    }
    if (segments.length == 3 &&
        segments.first == 'requests' &&
        segments.last == 'correction' &&
        method == 'POST') {
      return core.correctTranscript(segments[1], body['content'] as String);
    }
    if (segments.length == 3 &&
        segments.first == 'requests' &&
        segments.last == 'cancel' &&
        method == 'POST') {
      core.cancel(segments[1]);
      return {'cancelRequested': true};
    }
    if (path == 'conversations' && method == 'GET') {
      return {'items': await core.repository.conversations()};
    }
    if (segments.length == 2 && segments.first == 'conversations') {
      validateAiId(segments[1]);
      if (method == 'GET') {
        return {
          'items': await core.repository.messages(segments[1]),
          'jobs': (await core.repository.rows(
            'SELECT * FROM ai_jobs WHERE conversation_id=? ORDER BY created_at',
            [segments[1]],
          )).map(core.publicJob).toList(),
        };
      }
      if (method == 'DELETE') {
        await core.deleteConversation(segments[1]);
        return {'deleted': true};
      }
    }
    if (path == 'usage' && method == 'GET') {
      return {'items': await core.repository.usage()};
    }
    throw const AiFailure('NOT_FOUND');
  }
}
