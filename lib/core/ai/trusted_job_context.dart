import 'ai_types.dart';

enum TrustedJobDomain { chat, quick }

/// In-process extension point; never deserialized from an HTTP/RPC payload.
/// The original scheduler, credential broker, cancellation and usage ledger
/// remain authoritative for all jobs, including browser chat workflows.
final class TrustedJobContext {
  const TrustedJobContext({
    required this.metadata,
    required this.rules,
    required this.authorize,
    required this.commit,
    this.domain = TrustedJobDomain.chat,
    this.structuredOutput = true,
  });
  final Json metadata;
  final TrustedJobDomain domain;
  final bool structuredOutput;
  final String rules;
  final Future<void> Function() authorize;
  final Future<void> Function(String id, String content, String? finish) commit;
}
