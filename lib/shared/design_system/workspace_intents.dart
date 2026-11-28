import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Presentation-only requests. Subscribers invoke their existing UI actions.
final workspaceSearchRequestProvider = StateProvider<int>((ref) => 0);
