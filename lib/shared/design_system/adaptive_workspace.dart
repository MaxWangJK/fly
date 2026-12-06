import 'workspace_surface.dart';
import 'fly_color_scheme.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings/workspace_preferences.dart';
import '../../l10n/fly_localizations.dart';
import 'resizable_pane.dart';

/// Presentation-only request. Selecting the same record reopens a closed pane.
final workspaceDetailRequestProvider = StateProvider.family<int, String>(
  (ref, module) => 0,
);

class FlyAdaptiveWorkspace extends ConsumerStatefulWidget {
  const FlyAdaptiveWorkspace({
    required this.module,
    required this.recordId,
    required this.list,
    required this.detail,
    this.minListWidth = 480,
    this.wideDetail = false,
    super.key,
  });
  final String module;
  final String? recordId;
  final Widget list, detail;
  final double minListWidth;
  final bool wideDetail;
  @override
  ConsumerState<FlyAdaptiveWorkspace> createState() =>
      _FlyAdaptiveWorkspaceState();
}

class _FlyAdaptiveWorkspaceState extends ConsumerState<FlyAdaptiveWorkspace> {
  bool closed = false, full = false;
  double? wideRatio;
  // These keys move only inside this live workspace/ProviderScope, never to
  // a maintenance screen. Keep draft controllers alive across pane modes.
  final listKey = GlobalKey();
  final detailKey = GlobalKey();
  @override
  void didUpdateWidget(covariant FlyAdaptiveWorkspace old) {
    super.didUpdateWidget(old);
    if (old.wideDetail != widget.wideDetail) wideRatio = null;
    if (old.module != widget.module) {
      closed = false;
      full = false;
    } else if (old.recordId != widget.recordId) {
      closed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      workspaceDetailRequestProvider(widget.module),
      (_, _) => setState(() => closed = false),
    );
    final prefs = ref.watch(workspacePreferencesProvider);
    final zh = context.l10n.isZh;
    final show = widget.recordId != null && !closed;
    final list = FlyWorkspaceSurface(
      child: KeyedSubtree(key: listKey, child: widget.list),
    );
    final detail = KeyedSubtree(
      key: detailKey,
      child: FlyWorkspaceSurface(
        child: Column(
          children: [
            Container(
              height: 40,
              decoration: BoxDecoration(
                color: context.flyColors.selected.withValues(alpha: .35),
                border: Border(
                  bottom: BorderSide(color: Theme.of(context).dividerColor),
                ),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      zh ? '详情' : 'Details',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('workspace-detail-full'),
                    tooltip: full
                        ? (zh ? '恢复双栏' : 'Restore split')
                        : (zh ? '详情全宽' : 'Full-width detail'),
                    onPressed: () => setState(() => full = !full),
                    icon: Icon(
                      full ? Icons.vertical_split_outlined : Icons.open_in_full,
                      size: 17,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('workspace-detail-close'),
                    tooltip: context.l10n.t('close'),
                    onPressed: () => setState(() {
                      closed = true;
                      full = false;
                    }),
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
              ),
            ),
            Expanded(child: widget.detail),
          ],
        ),
      ),
    );
    Widget parked(Widget pane, double width) => Offstage(
      offstage: true,
      child: ExcludeFocus(
        child: TickerMode(
          enabled: false,
          child: SizedBox(
            width: width,
            height: MediaQuery.sizeOf(context).height,
            child: pane,
          ),
        ),
      ),
    );
    if (show && full) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: detail),
          parked(list, widget.minListWidth),
        ],
      );
    }
    if (!show) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: list),
          parked(detail, 380),
          if (widget.recordId != null)
            Positioned(
              top: 4,
              right: 8,
              child: IconButton(
                key: const ValueKey('workspace-detail-reopen'),
                tooltip: zh ? '打开详情' : 'Open details',
                onPressed: () => setState(() => closed = false),
                icon: const Icon(Icons.vertical_split_outlined),
              ),
            ),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final available = box.maxWidth - 8;
        final max = (available - 380).clamp(0.0, available);
        final min = (widget.wideDetail ? 320.0 : widget.minListWidth).clamp(
          0.0,
          max,
        );
        final width =
            (widget.wideDetail
                    ? (wideRatio == null
                          ? available - 800
                          : available * wideRatio!)
                    : available * prefs.ratio(widget.module))
                .clamp(min, max);
        Future<void> save(double ratio) async {
          await prefs.update(module: widget.module, ratio: ratio);
          if (context.mounted && prefs.error != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(context.l10n.t(prefs.error!))),
            );
          }
        }

        return Row(
          children: [
            FlyResizablePane(
              key: ValueKey('pane-${widget.module}'),
              width: width,
              minWidth: min,
              maxWidth: max,
              onChanged: (value) {
                if (widget.wideDetail) {
                  setState(() => wideRatio = value / available);
                } else {
                  save(value / available);
                }
              },
              onReset: () {
                if (widget.wideDetail) {
                  setState(() => wideRatio = null);
                } else {
                  save(.55);
                }
              },
              child: list,
            ),
            Expanded(child: detail),
          ],
        );
      },
    );
  }
}
