import 'ai_core.dart';
import 'ai_types.dart';

/// Desktop-authenticated command projection. No SQL, arbitrary paths or tools.
class AiApi {
  AiApi(this.core);
  final AiCore core;
  Future<Json> handle(String method, List<String> segments, Json body) async {
    final path = segments.join('/');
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
