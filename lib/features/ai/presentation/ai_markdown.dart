import 'package:flutter/material.dart';
import 'package:markdown/markdown.dart' as md;

/// Native rendering only. No WebView, scripts, remote images or automatic URLs.
class AiMarkdown extends StatelessWidget {
  const AiMarkdown(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final nodes = md.Document(extensionSet: md.ExtensionSet.gitHubFlavored)
        .parseLines(text.split('\n'));
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: nodes.map((n) => _block(context, n)).toList(),
      ),
    );
  }

  Widget _block(BuildContext context, md.Node node) {
    if (node is! md.Element) return Text(node.textContent);
    if (node.tag == 'table') {
      final rows = <md.Element>[];
      void collect(md.Node n) {
        if (n is md.Element) {
          if (n.tag == 'tr') {
            rows.add(n);
          } else {
            for (final c in n.children ?? []) {
              collect(c);
            }
          }
        }
      }

      collect(node);
      final count = rows.fold<int>(
        0,
        (n, r) => n > (r.children?.length ?? 0) ? n : r.children?.length ?? 0,
      );
      if (count > 0) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: count * 170.0,
              child: Table(
                border: TableBorder.all(color: Theme.of(context).dividerColor),
                children: [
                  for (final row in rows)
                    TableRow(
                      children: [
                        for (var i = 0; i < count; i++)
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(
                              i < (row.children?.length ?? 0)
                                  ? row.children![i].textContent
                                  : '',
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      }
    }
    if (node.tag == 'pre') {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          node.textContent,
          style: const TextStyle(fontFamily: 'monospace'),
        ),
      );
    }
    if (node.tag == 'ul' || node.tag == 'ol') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final item in node.children ?? [])
            Padding(
              padding: const EdgeInsets.only(left: 12, bottom: 4),
              child: Text('• ${item.textContent}'),
            ),
        ],
      );
    }
    final heading = RegExp(r'^h[1-6]$').hasMatch(node.tag);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Text.rich(
        _inline(node),
        style: heading ? Theme.of(context).textTheme.titleMedium : null,
      ),
    );
  }

  TextSpan _inline(md.Node node) {
    if (node is! md.Element) return TextSpan(text: node.textContent);
    if (node.tag == 'img') {
      return TextSpan(text: '[${node.attributes['alt'] ?? '图片'}]');
    }
    return TextSpan(
      style: TextStyle(
        fontWeight: node.tag == 'strong' ? FontWeight.bold : null,
        fontStyle: node.tag == 'em' ? FontStyle.italic : null,
        fontFamily: node.tag == 'code' ? 'monospace' : null,
      ),
      children: [for (final c in node.children ?? []) _inline(c)],
    );
  }
}
