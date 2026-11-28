import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Viewport width breakpoints and content width constraints for Caskade
/// Companion's adaptive phone, tablet, and iPad layouts.
abstract final class CaskadeBreakpoints {
  /// Minimum viewport width (in logical pixels) to replace the bottom
  /// [NavigationBar] with a left [NavigationRail], mirroring desktop Caskade's
  /// sidebar.
  static const double tablet = 720.0;

  /// Minimum viewport width to show the two-pane Library split layout with an
  /// inline Quick Look side panel alongside the game list.
  static const double wideSplit = 840.0;

  /// Minimum content width inside [NowPlayingScreen] to lay out the hero card
  /// and instance controls side by side.
  static const double homeTwoColumn = 760.0;

  /// Minimum content width inside [NowPlayingScreen] to lay out Recently Played
  /// cards as a responsive multi-column grid instead of a narrow strip.
  static const double homeGridShelf = 600.0;

  /// Minimum content width inside [DevicesScreen] to show paired devices and
  /// nearby network discovery side by side.
  static const double devicesTwoColumn = 680.0;

  /// Minimum viewport width to expand the left [NavigationRail] with inline
  /// text labels beside icons.
  static const double expandedRail = 1024.0;

  /// Maximum comfortable content width for tablet Home layout.
  static const double maxContentWidth = 1120.0;

  /// Maximum comfortable content width for tablet Devices layout.
  static const double maxDevicesContentWidth = 1040.0;

  /// Maximum comfortable width for a full-screen [GameDetailScreen] on tablet
  /// portrait viewports.
  static const double maxDetailPageWidth = 760.0;

  /// Maximum comfortable width for the Remote deck in tablet portrait.
  static const double maxRemotePortraitWidth = 640.0;

  /// Maximum comfortable width for the Remote deck in tablet landscape so
  /// left-thumb D-pad and right-thumb face buttons stay ergonomically spaced.
  static const double maxRemoteLandscapeWidth = 880.0;

  /// Maximum comfortable height for the Remote deck in tablet landscape.
  static const double maxRemoteLandscapeHeight = 620.0;

  /// Returns whether [width] should use the tablet shell with a left
  /// [NavigationRail].
  static bool isTabletViewport(double width) => width >= tablet;

  /// Returns whether [width] should use the two-pane Library split layout.
  static bool isWideSplitViewport(double width) => width >= wideSplit;

  /// Returns whether [width] should render the expanded [NavigationRail].
  static bool isExpandedRailViewport(double width) => width >= expandedRail;

  /// Computes symmetric horizontal padding that centres scrollable content
  /// within [maxWidth] while preserving at least [minPadding] on narrow screens.
  static double centeredHorizontalPadding({
    required double availableWidth,
    required double maxWidth,
    required double minPadding,
  }) {
    final extra = (availableWidth - maxWidth) / 2;
    return math.max(minPadding, extra);
  }
}

/// Stable [PageStorageKey]s preserving each primary tab's scroll offset across
/// orientation and viewport width transitions.
abstract final class CaskadeScrollKeys {
  static const PageStorageKey<String> homeList = PageStorageKey<String>(
    'home_list',
  );
  static const PageStorageKey<String> libraryList = PageStorageKey<String>(
    'library_list',
  );
  static const PageStorageKey<String> remotePortraitList =
      PageStorageKey<String>('remote_portrait_list');
  static const PageStorageKey<String> devicesList = PageStorageKey<String>(
    'devices_list',
  );
}
