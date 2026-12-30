import 'package:cliq/shared/data/database.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

class ConnectionIcon extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBackgroundColor;
  final double borderRadius;
  final double? size;
  final double? padding;

  const new({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.iconBackgroundColor,
    this.borderRadius = 6,
    this.size,
    this.padding,
  });

  new fromConnection(
    Connection connection, {
    super.key,
    this.borderRadius = 6,
    this.size,
    this.padding,
  }) : icon = connection.icon.iconData,
       iconColor = connection.iconColor,
       iconBackgroundColor = connection.iconBackgroundColor;

  /// A local session, styled like the default icon of a new connection.
  const new local({
    super.key,
    this.icon = LucideIcons.terminal,
    this.borderRadius = 6,
    this.size,
    this.padding,
  }) : iconColor = CupertinoColors.white,
       iconBackgroundColor = CupertinoColors.black;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: iconBackgroundColor,
        borderRadius: .circular(borderRadius),
      ),
      padding: EdgeInsets.all(padding ?? 4),
      child: Icon(icon, color: iconColor, size: size),
    );
  }
}
