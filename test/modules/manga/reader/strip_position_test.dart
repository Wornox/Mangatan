import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/manga/reader/utils/strip_position.dart';

/// The page being read in a strip of pages [heights] tall, scrolled to
/// [pixels] on a screen [viewport] high.
int _current(
  List<double> heights,
  double viewport,
  double pixels, {
  double scale = 1,
  double pan = 0,
  Set<int> transitions = const {},
}) {
  final starts = <double>[0];
  for (final h in heights) {
    starts.add(starts.last + h);
  }
  final last = heights.length - 1;
  var first = 0;
  while (first < last && starts[first + 1] <= pixels) {
    first++;
  }
  var lastShown = first;
  while (lastShown < last && starts[lastShown + 1] < pixels + viewport) {
    lastShown++;
  }
  return StripView(
    pixels: pixels,
    minExtent: 0,
    maxExtent: (starts.last - viewport).clamp(0, double.infinity),
    viewport: viewport,
    scale: scale,
    pan: pan,
  ).currentIndex(
    first: first,
    last: lastShown,
    count: heights.length,
    startOf: (i) => starts[i],
    isPage: (i) => !transitions.contains(i),
  );
}

void main() {
  test('the page changes as the next one reaches the middle', () {
    for (final viewport in [360.0, 800.0, 1080.0, 2400.0]) {
      final heights = List.filled(5, viewport * 1.4);
      final edge = viewport * 1.4 - viewport / 2;
      expect(_current(heights, viewport, edge - 2), 0);
      expect(_current(heights, viewport, edge + 1), 1);
    }
  });

  test('a very tall page stays current until its end passes the middle', () {
    expect(_current([9000, 9000], 1000, 8498), 0);
    expect(_current([9000, 9000], 1000, 8501), 1);
  });

  test('short pages: the first at the very start, the last at the very end, '
      'the middle one between', () {
    final heights = List.filled(10, 200.0);
    expect(_current(heights, 1000, 0), 0);
    expect(_current(heights, 1000, 10), 2);
    expect(_current(heights, 1000, 990), 7);
    expect(_current(heights, 1000, 1000), 9);
  });

  test('a chapter that fits the screen opens on its first page', () {
    expect(_current([200, 200], 1000, 0), 0);
  });

  test('the end screen between chapters does not hide the last page', () {
    expect(_current([1400, 200, 400], 1000, 1000, transitions: {2}), 1);
    expect(_current([1400, 200, 1000], 1000, 1600, transitions: {2}), 2);
  });

  test('zoomed in, the middle is that of what is shown', () {
    // Twice as large, moved to show the upper half: its middle is a quarter
    // down the strip's viewport.
    const heights = [1400.0, 1400.0, 1400.0];
    expect(_current(heights, 1000, 1000), 1);
    expect(_current(heights, 1000, 1000, scale: 2, pan: 500), 0);
    expect(_current(heights, 1000, 1200, scale: 2, pan: 500), 1);
    expect(_current(heights, 1000, 700, scale: 2, pan: -500), 1);
  });
}
