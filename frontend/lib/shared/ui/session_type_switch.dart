import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:forui/forui.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

class const SessionTypeSwitch({
  super.key,
  required final bool sftp,
  required final ValueChanged<bool> onChanged,
  final Duration duration = const Duration(milliseconds: 200),
}) extends StatelessWidget {
  static const double _segmentWidth = 76;
  static const double _padding = 3;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final textStyle = context.theme.typography.body.sm;

    buildSegment(IconData icon, String label, bool selected) {
      final color = selected ? colors.foreground : colors.mutedForeground;
      return SizedBox(
        width: _segmentWidth,
        child: Row(
          mainAxisAlignment: .center,
          spacing: 6,
          children: [
            TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: color),
              duration: duration,
              builder: (_, color, _) => Icon(icon, size: 14, color: color),
            ),
            AnimatedDefaultTextStyle(
              duration: duration,
              style: textStyle.copyWith(
                color: color,
                fontWeight: selected ? .w600 : .w500,
              ),
              child: Text(label),
            ),
          ],
        ),
      );
    }

    return Semantics(
      toggled: sftp,
      label: sftp ? 'SFTP' : 'SSH',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => onChanged(!sftp),
          child: Container(
            padding: const .all(_padding),
            decoration: BoxDecoration(
              color: colors.muted,
              borderRadius: .circular(10),
              border: .all(color: colors.border),
            ),
            child: Stack(
              fit: .passthrough,
              children: [
                AnimatedPositioned(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  top: 0,
                  bottom: 0,
                  left: sftp ? _segmentWidth : 0,
                  width: _segmentWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.background,
                      borderRadius: .circular(7),
                      border: .all(color: colors.border),
                      boxShadow: [
                        BoxShadow(
                          color: colors.foreground.withValues(alpha: 0.08),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: .min,
                  children: [
                    buildSegment(LucideIcons.terminal, 'SSH', !sftp),
                    buildSegment(LucideIcons.folder, 'SFTP', sftp),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
