import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/modules/manga/reader/utils/reader_motion.dart';
import 'package:mangayomi/modules/manga/reader/utils/strip_position.dart';
import 'package:shiori/shiori.dart';
import 'package:mangayomi/models/settings.dart';

/// Service for handling page navigation in the manga reader.
///
/// Abstracts the complexity of navigating between different reader modes:
/// - Paged modes (vertical, LTR, RTL)
/// - Continuous modes (vertical continuous, webtoon, horizontal continuous)
class PageNavigationService {
  final ReaderListController listController;
  final ScrollController continuousScrollController;
  final PageController extendedController;

  const PageNavigationService({
    required this.listController,
    required this.continuousScrollController,
    required this.extendedController,
  });

  /// Navigates to a specific page index.
  ///
  /// Parameters:
  /// - [index]: The target page index
  /// - [readerMode]: Current reader mode
  /// - [animate]: Whether to animate the transition
  void navigateToPage({
    required int index,
    required ReaderMode readerMode,
    required bool animate,
  }) {
    if (index < 0) return;

    if (readerMode.isContinuous) {
      _navigateContinuous(index, animate);
    } else {
      _navigatePaged(index, animate);
    }
  }

  /// Navigates to next page.
  void nextPage({
    required ReaderMode readerMode,
    required int currentIndex,
    required int maxPages,
    required bool animate,
  }) {
    var target = currentIndex + 1;
    if (readerMode.isContinuous && _stripReady) {
      // The page being read may start below the top of the screen: that page
      // comes first, or the rest of it would be skipped.
      final position = continuousScrollController.position;
      target = listController.visibleRange!.$1;
      while (target < maxPages &&
          listController.revealOffset(target, position.viewportDimension) <=
              position.pixels + 1) {
        target++;
      }
    }
    if (target >= maxPages) return;
    navigateToPage(index: target, readerMode: readerMode, animate: animate);
  }

  /// Navigates to previous page.
  void previousPage({
    required ReaderMode readerMode,
    required int currentIndex,
    required bool animate,
  }) {
    var target = currentIndex - 1;
    if (readerMode.isContinuous && _stripReady) {
      // Short pages can share the screen: the first one back that moves it.
      final position = continuousScrollController.position;
      while (target > 0 &&
          listController.revealOffset(target, position.viewportDimension) >=
              position.pixels - 1) {
        target--;
      }
      if (target < 0) target = 0;
    }
    if (target < 0) return;
    navigateToPage(index: target, readerMode: readerMode, animate: animate);
  }

  /// Jumps to a page without animation (for slider).
  void jumpToPage({required int index, required ReaderMode readerMode}) {
    if (index < 0) return;

    if (readerMode.isContinuous) {
      jumpInStrip(index);
    } else {
      if (extendedController.hasClients) {
        extendedController.jumpToPage(index);
      }
    }
  }

  bool get _stripReady =>
      listController.isAttached &&
      continuousScrollController.hasClients &&
      listController.visibleRange != null;

  /// Puts page [index] of the continuous strip on screen as the page being
  /// read. Half a pixel past its edge: aligned exactly, rounding leaves a
  /// sliver of the page before it in view (S6).
  void jumpInStrip(int index) {
    if (!listController.isAttached ||
        !continuousScrollController.hasClients ||
        index < 0 ||
        index >= listController.numberOfItems) {
      return;
    }
    final position = continuousScrollController.position;
    listController.jumpToItem(
      index: index,
      scrollController: continuousScrollController,
      alignment: listController.revealAlignment(
        index,
        position.viewportDimension,
      ),
    );
    continuousScrollController.jumpTo(
      (position.pixels + 0.5).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  void _navigateContinuous(int index, bool animate) {
    if (!listController.isAttached || !continuousScrollController.hasClients) {
      return;
    }

    if (animate) {
      // ignore: invalid_use_of_visible_for_testing_member
      final offset = listController.getOffsetToReveal(
        index,
        listController.revealAlignment(
          index,
          continuousScrollController.position.viewportDimension,
        ),
      );
      if (offset.isFinite) {
        final minExtent = continuousScrollController.position.minScrollExtent;
        final maxExtent = continuousScrollController.position.maxScrollExtent;
        final clampedOffset = offset.clamp(minExtent, maxExtent);
        continuousScrollController.animateTo(
          clampedOffset,
          duration: ShioriMotion.standard,
          curve: Curves.easeOutCubic,
        );
      } else {
        jumpInStrip(index);
      }
    } else {
      jumpInStrip(index);
    }
  }

  void _navigatePaged(int index, bool animate) {
    if (!extendedController.hasClients) return;

    if (animate) {
      // 100 ms a page plus 100 ms, landing softly: a page turned by a tap
      // reads as a slide rather than a cut.
      final position = extendedController.position;
      final from = extendedController.page ?? index.toDouble();
      final duration = ReaderMotion.settle(
        distance: (index - from) * position.viewportDimension,
        extent: position.viewportDimension,
      );
      if (duration == Duration.zero) return;
      extendedController.animateToPage(
        index,
        duration: duration,
        curve: ReaderMotion.quinticOut,
      );
    } else {
      extendedController.jumpToPage(index);
    }
  }
}

/// Mixin to add page navigation capabilities to reader state.
mixin PageNavigationMixin<T extends StatefulWidget> on State<T> {
  PageNavigationService? _navigationService;

  /// Initializes the navigation service with the required controllers.
  void initPageNavigation({
    required ReaderListController listController,
    required ScrollController continuousScrollController,
    required PageController extendedController,
  }) {
    _navigationService = PageNavigationService(
      listController: listController,
      continuousScrollController: continuousScrollController,
      extendedController: extendedController,
    );
  }

  /// Gets the navigation service.
  PageNavigationService get navigationService {
    assert(
      _navigationService != null,
      'PageNavigationService not initialized. Call initPageNavigation first.',
    );
    return _navigationService!;
  }
}
