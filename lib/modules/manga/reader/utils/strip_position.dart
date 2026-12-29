import 'dart:math';

import 'package:super_sliver_list/super_sliver_list.dart';

/// ListController.getOffsetToReveal prepares a jump by scheduling another
/// layout. Calling it from a layout listener keeps the strip laying out even
/// at rest. Use the delegate's measurement-only lookup for progress tracking.
class ReaderListController extends ListController {
  double Function(int)? _measureStart;

  @override
  void setDelegate(delegate) {
    super.setDelegate(delegate);
    _measureStart = (index) =>
        delegate.getOffsetToReveal(index, 0.0, estimationOnly: true);
  }

  @override
  void unsetDelegate(delegate) {
    super.unsetDelegate(delegate);
    if (!isAttached) _measureStart = null;
  }

  double itemStart(int index) => _measureStart!(index);

  double itemExtent(int index) => extentForIndex(index).$1;

  /// Where a jump to page [index] puts it: 0 at the start of the screen, or
  /// 0.5 in its middle for a page too short to reach the middle from there,
  /// which would leave a later page as the current one.
  double revealAlignment(int index, double viewport) =>
      itemExtent(index) >= viewport * 0.6 ? 0.0 : 0.5;

  /// The scroll offset [revealAlignment] gives, before clamping it.
  double revealOffset(int index, double viewport) {
    final start = itemStart(index);
    return revealAlignment(index, viewport) == 0
        ? start
        : start + (itemExtent(index) - viewport) / 2;
  }
}

/// What of the continuous strip is on screen, along the axis it is read in.
/// Lengths are the strip's own: zooming in shows less of it.
class StripView {
  const StripView({
    required this.pixels,
    required this.minExtent,
    required this.maxExtent,
    required this.viewport,
    this.scale = 1,
    this.pan = 0,
  });

  final double pixels;
  final double minExtent;
  final double maxExtent;
  final double viewport;

  /// The zoom, about the middle of the viewport, and how far the zoomed
  /// strip is moved towards its start, in screen pixels.
  final double scale;
  final double pan;

  /// The middle of the screen, from the start of the viewport.
  double get middleInViewport => viewport / 2 - pan / scale;

  /// The middle of the screen, from the start of the strip.
  double get middle => pixels + middleInViewport;

  double get _halfShown => viewport / 2 / max(scale, 1.0);

  bool get atStart => middle - _halfShown <= minExtent + 0.5;
  bool get atEnd => middle + _halfShown >= maxExtent + viewport - 0.5;

  /// The page being read: the last one whose start has reached the middle of
  /// the screen, of those from [first] to [last].
  ///
  /// The middle never reaches a short page at either end of the strip, so
  /// the very start is always the first page and the very end the last one.
  /// [isPage] tells pages from the screens between chapters.
  int currentIndex({
    required int first,
    required int last,
    required int count,
    required double Function(int index) startOf,
    required bool Function(int index) isPage,
  }) {
    var index = first;
    while (index < last && startOf(index + 1) <= middle + 0.5) {
      index++;
    }
    if (!isPage(index)) return index;
    if (atStart) return first;
    if (atEnd && last == count - 1) {
      for (var i = last; i > index; i--) {
        if (isPage(i)) return i;
      }
    }
    return index;
  }
}
