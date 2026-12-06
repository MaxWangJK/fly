import 'package:flutter/material.dart';

/// One horizontal viewport keeps the heading and records aligned while resizing.
class FlyScrollableRecordTable extends StatelessWidget {
  const FlyScrollableRecordTable({
    required this.children,
    this.minimumWidth = 560,
    super.key,
  });
  final List<Widget> children;
  final double minimumWidth;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width:
            box.maxWidth <
                minimumWidth *
                    MediaQuery.textScalerOf(context).scale(1).clamp(1, 2)
            ? minimumWidth *
                  MediaQuery.textScalerOf(context).scale(1).clamp(1, 2)
            : box.maxWidth,
        height: box.maxHeight,
        child: Column(children: children),
      ),
    ),
  );
}
