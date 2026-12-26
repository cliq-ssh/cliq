import 'package:cliq/shared/ui/hover_builder.dart';
import 'package:flutter/widgets.dart';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

class const TitleCard({
  super.key,
  final Widget? title,
  final Widget? subtitle,
  final Widget? child,
  final Color? tintColor,
  final VoidCallback? onTap,
  final VoidCallback? onDoubleTap,
  final Function(bool)? onHover,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final style = context.theme.cardStyle;
    return GestureDetector(
      onTap: onTap,
      onDoubleTap: onDoubleTap,
      child: HoverBuilder(
        builder: (context, hover) {
          onHover?.call(hover);
          final shouldShowHover =
              hover && (onTap != null || onDoubleTap != null);

          return FCard(
            style: style.copyWith(
              decoration: .boxDelta(
                color: Color.lerp(
                  Color.lerp(style.decoration.color, tintColor, 0.05),
                  context.theme.colors.foreground,
                  shouldShowHover ? 0.05 : 0.0,
                ),
              ),
            ),
            child: Padding(
              padding: style.padding,
              child: Column(
                crossAxisAlignment: .start,
                mainAxisSize: .min,
                children: [
                  if (title != null) ...[
                    DefaultTextStyle.merge(
                      textHeightBehavior: const TextHeightBehavior(
                        applyHeightToFirstAscent: false,
                        applyHeightToLastDescent: false,
                      ),
                      style: style.titleTextStyle,
                      child: title!,
                    ),
                    const SizedBox(height: 2),
                  ],
                  if (subtitle != null) ...[
                    DefaultTextStyle.merge(
                      textHeightBehavior: const TextHeightBehavior(
                        applyHeightToFirstAscent: false,
                        applyHeightToLastDescent: false,
                      ),
                      style: style.subtitleTextStyle,
                      child: subtitle!,
                    ),
                    const SizedBox(height: 6),
                  ],
                  ?child,
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
