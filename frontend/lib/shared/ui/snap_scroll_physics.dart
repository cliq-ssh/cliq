import 'package:flutter/widgets.dart';

/// The scroll offset that centers the item starting at [start] with the given
/// [extent] (which includes the [gap] after it) in the [viewport]
double centeredScrollOffset(
  double start,
  double extent,
  double viewport, {
  double gap = 0,
}) => start + (extent - gap) / 2 - viewport / 2;

/// Snaps a list of same sized items to a centered item, like [PageScrollPhysics]
class SnapScrollPhysics extends ScrollPhysics {
  final double Function() extent;
  final double gap;

  const new({required this.extent, this.gap = 0, super.parent});

  @override
  SnapScrollPhysics applyTo(ScrollPhysics? ancestor) => SnapScrollPhysics(
    extent: extent,
    gap: gap,
    parent: buildParent(ancestor),
  );

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }

    final tolerance = toleranceFor(position);
    final extent = this.extent();
    final offset = centeredScrollOffset(
      0,
      extent,
      position.viewportDimension,
      gap: gap,
    );
    var index = (position.pixels - offset) / extent;
    if (velocity < -tolerance.velocity) {
      index -= 0.5;
    } else if (velocity > tolerance.velocity) {
      index += 0.5;
    }
    final target = (index.roundToDouble() * extent + offset).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < tolerance.distance) return null;

    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: tolerance,
    );
  }

  @override
  bool get allowImplicitScrolling => false;
}
