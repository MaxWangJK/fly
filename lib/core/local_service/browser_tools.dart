import '../ai/ai_core.dart';
import '../ai/ai_types.dart';
import '../ai/memory/memory_types.dart';
import 'browser_bridge.dart';
import 'browser_quick_ai.dart';
import 'browser_phrases.dart';
import 'browser_actions.dart';
import 'browser_media.dart';
import 'browser_screenshots.dart';
import 'business_service.dart';

/// Fixed browser tools on existing services. An op name is never SQL, a file
/// path, a desktop token or a caller-selected internal API endpoint.
final class BrowserTools {
  BrowserTools(AiCore core, LocalBusinessService business, BrowserBridge bridge)
    : quick = BrowserQuickAi(core, business, bridge),
      phrases = BrowserPhrases(core.repository, bridge),
      actions = BrowserActions(core, business, bridge),
      media = BrowserMedia(core, bridge),
      screenshots = BrowserScreenshots(core, bridge);
  final BrowserQuickAi quick;
  final BrowserPhrases phrases;
  final BrowserActions actions;
  final BrowserMedia media;
  final BrowserScreenshots screenshots;
  void checkScope(Object? view, String extension, String profile) {
    if (view is! String) throw const AiFailure('TOOL_INVALID');
    final parts = view.split('.');
    if (parts.length != 2) throw const AiFailure('TOOL_INVALID');
    switch (parts.first) {
      case 'ai':
        quick.checkScope(parts.last, extension, profile);
      case 'phrases':
        phrases.checkScope(parts.last, extension, profile);
      case 'actions':
        actions.checkScope(parts.last, extension, profile);
      case 'screenshots':
        screenshots.checkScope(parts.last, extension, profile);
      case 'media':
        media.checkScope(parts.last, extension, profile);
      default:
        throw const AiFailure('TOOL_INVALID');
    }
  }

  Future<Json> handle(Json args, String extension, String profile) {
    memoryKeys(args, {'view', 'payload'});
    checkScope(args['view'], extension, profile);
    final view = args['view'] as String, parts = view.split('.');
    final body = {
      'view': parts.last,
      'payload': args['payload'] ?? <String, dynamic>{},
    };
    return parts.first == 'screenshots'
        ? screenshots.handle(body, extension, profile)
        : parts.first == 'ai'
        ? quick.handle(body, extension, profile)
        : parts.first == 'media'
        ? media.handle(body, extension, profile)
        : parts.first == 'actions'
        ? actions.handle(body, extension, profile)
        : phrases.handle(body, extension, profile);
  }
}
