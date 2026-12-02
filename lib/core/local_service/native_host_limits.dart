/// Keep legacy Workspace requests small; only new, fixed business/settings
/// contracts need the existing 32KB business payload budget. Native input
/// framing remains 64KiB and no arbitrary Desktop operation is admitted here.
int nativeHostRequestLimit(Object? operation, Object? data) {
  if ({'chat', 'files', 'tools'}.contains(operation)) return 32000;
  if (operation == 'workspace' &&
      data is Map &&
      const {
        'workspace_preferences',
        'workspace_preferences_save',
        'business_detail',
        'business_options',
        'business_preview',
        'business_commit',
      }.contains(data['view'])) {
    return 32000;
  }
  return 512;
}

int nativeHostResponseLimit(
  Object? operation,
  Object? data, {
  bool serviceWire = false,
}) => 64 * 1024;
