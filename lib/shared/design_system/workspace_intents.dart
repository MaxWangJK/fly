import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Presentation-only requests. Subscribers invoke their existing UI actions.
final workspaceSearchRequestProvider = StateProvider<int>((ref) => 0);

// A one-shot UI request, consumed by Files after its saved location is ready.
final workspaceImportRequestProvider = StateProvider<bool>((ref) => false);
