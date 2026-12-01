import 'package:cupertino_ui/cupertino_ui.dart';

/// 100-row list with a pinned metrics header.
///
/// UIKit twin: `ScrollBaselineViewController`. The header shows three lines a
/// tester can read without a console: `contentOffset.y` (did a scroll happen;
/// scroll-to-top), the last scroll gesture as `pt = % of viewport` (native
/// VoiceOver page scrolls move ~100% of the viewport, Flutter's semantic
/// scroll actions move 80%), and `last tapped: Item #N` (did activation reach
/// the app). Page/row status announcements are left entirely to the system;
/// nothing here feeds UIAccessibility.
class ScrollBaselinePage extends StatefulWidget {
  const ScrollBaselinePage({super.key});

  @override
  State<ScrollBaselinePage> createState() => _ScrollBaselinePageState();
}

class _ScrollBaselinePageState extends State<ScrollBaselinePage> {
  static const int rowCount = 100;
  static const double rowHeight = 72;
  static const int chipCount = 20;
  static const double chipStripHeight = 72;
  static const double chipWidth = 120;
  static const double chipSpacing = 8;

  double _contentOffsetY = 0;
  double _viewportHeight = 0;
  double _deltaY = 0;
  double _gestureStartOffsetY = 0;
  String _scrollSource = 'none';
  String _lastTapped = 'none';
  // Horizontal chip strip: its own page step and viewport width, so a results
  // sheet can derive the strip's page count (content width is a constant:
  // chipCount*chipWidth + (chipCount-1)*chipSpacing + 2*16 = 2584 pt).
  double _stripDeltaX = 0;
  double _stripViewportWidth = 0;
  double _stripGestureStartX = 0;

  double get _ratio => _viewportHeight > 0 ? _deltaY / _viewportHeight : 0;

  bool _handleMetricsNotification(ScrollMetricsNotification notification) {
    final ScrollMetrics metrics = notification.metrics;
    setState(() {
      _contentOffsetY = metrics.pixels;
      _viewportHeight = metrics.viewportDimension;
    });
    return false;
  }

  bool _handleStripNotification(ScrollNotification notification) {
    final ScrollMetrics metrics = notification.metrics;
    if (notification is ScrollStartNotification) {
      _stripGestureStartX = metrics.pixels;
      return false;
    }
    if (notification is! ScrollUpdateNotification &&
        notification is! ScrollEndNotification) {
      return false;
    }
    setState(() {
      _stripViewportWidth = metrics.viewportDimension;
      _stripDeltaX = metrics.pixels - _stripGestureStartX;
    });
    return false;
  }

  void _handleRowTapped(int index) {
    setState(() => _lastTapped = 'Item #$index');
    debugPrint('[ScrollBaseline] Row tapped: Item #$index');
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    final ScrollMetrics metrics = notification.metrics;
    if (notification is ScrollStartNotification) {
      // scrollViewWillBeginDragging / accessibilityScroll(_:) twin.
      _gestureStartOffsetY = metrics.pixels;
      _scrollSource = notification.dragDetails != null
          ? 'drag'
          : 'programmatic/a11y';
      return false;
    }
    if (notification is! ScrollUpdateNotification &&
        notification is! OverscrollNotification &&
        notification is! ScrollEndNotification) {
      return false;
    }

    final double currentOffsetY = metrics.pixels;
    final double deltaY = currentOffsetY - _gestureStartOffsetY;

    setState(() {
      _contentOffsetY = currentOffsetY;
      _viewportHeight = metrics.viewportDimension;
      _deltaY = deltaY;
    });

    if (notification is ScrollEndNotification) {
      debugPrint(
        '[ScrollBaseline] scroll ended contentOffset.y=${currentOffsetY.toStringAsFixed(1)} '
        'deltaY=${deltaY.toStringAsFixed(1)} ratio=${_ratio.toStringAsFixed(3)} '
        'source=$_scrollSource',
      );
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      navigationBar: const CupertinoNavigationBar(
        middle: Text('Scroll Baseline'),
        previousPageTitle: 'Flutter A11y Benchmark',
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            _MetricsHeader(
              contentOffsetY: _contentOffsetY,
              deltaY: _deltaY,
              ratio: _ratio,
              viewportHeight: _viewportHeight,
              stripDeltaX: _stripDeltaX,
              stripViewportWidth: _stripViewportWidth,
              lastTapped: _lastTapped,
            ),
            // Horizontal chip strip: exercises ScrollLeft/ScrollRight and a
            // nested FlutterSemanticsScrollView (status-bar-tap interception,
            // #191565). Deliberately NOT primary so the status-bar tap still
            // targets the vertical list below.
            SizedBox(
              height: chipStripHeight,
              child: NotificationListener<ScrollNotification>(
                onNotification: _handleStripNotification,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  itemCount: chipCount,
                  itemBuilder: (BuildContext context, int index) => Padding(
                    padding: EdgeInsets.only(
                      right: index == chipCount - 1 ? 0 : chipSpacing,
                    ),
                    child: _Chip(index: index),
                  ),
                ),
              ),
            ),
            Expanded(
              child: NotificationListener<ScrollMetricsNotification>(
                onNotification: _handleMetricsNotification,
                child: NotificationListener<ScrollNotification>(
                  onNotification: _handleScrollNotification,
                  child: CupertinoScrollbar(
                    child: ListView.builder(
                      // Attached to the PrimaryScrollController so the iOS
                      // status-bar tap scrolls *this* list (UIKit: scrollsToTop).
                      primary: true,
                      itemExtent: rowHeight,
                      itemCount: rowCount,
                      itemBuilder: (BuildContext context, int index) =>
                          _BaselineRow(index: index, onTap: _handleRowTapped),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricsHeader extends StatelessWidget {
  const _MetricsHeader({
    required this.contentOffsetY,
    required this.deltaY,
    required this.ratio,
    required this.viewportHeight,
    required this.stripDeltaX,
    required this.stripViewportWidth,
    required this.lastTapped,
  });

  final double contentOffsetY;
  final double deltaY;
  final double ratio;
  final double viewportHeight;
  final double stripDeltaX;
  final double stripViewportWidth;
  final String lastTapped;

  @override
  Widget build(BuildContext context) {
    final Color backgroundColor = CupertinoColors
        .secondarySystemGroupedBackground
        .resolveFrom(context);
    final Color separatorColor = CupertinoColors.separator.resolveFrom(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border(bottom: BorderSide(color: separatorColor, width: 0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _MetricLabel(
              text: 'contentOffset.y: ${contentOffsetY.toStringAsFixed(1)}',
            ),
            // S and V in one line so a results sheet can derive exact row
            // ranges: after k page scrolls the visible rect is
            // [k*S, k*S + V]; UIKit announces rows floor(kS/72)+1 to
            // ceil((kS+V)/72) and focuses the first intersecting row.
            _MetricLabel(
              text:
                  'last scroll: ${deltaY.round()} pt = '
                  '${(ratio * 100).round()}% of '
                  '${viewportHeight.round()} pt',
            ),
            _MetricLabel(
              text:
                  'strip: ${stripDeltaX.round()} of '
                  '${stripViewportWidth.round()} pt · '
                  'last tapped: $lastTapped',
              secondary: true,
            ),
          ],
        ),
      ),
    );
  }
}

/// Plain metrics label, like the monospaced `UILabel`s in the UIKit header.
class _MetricLabel extends StatelessWidget {
  const _MetricLabel({required this.text, this.secondary = false});

  final String text;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    final Color textColor =
        (secondary ? CupertinoColors.secondaryLabel : CupertinoColors.label)
            .resolveFrom(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          color: textColor,
        ),
      ),
    );
  }
}

/// One fixed-width chip in the horizontal strip. Plain text in a filled
/// rounded box; no semantics are added.
class _Chip extends StatelessWidget {
  const _Chip({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) {
    final Color fillColor = CupertinoColors.tertiarySystemFill.resolveFrom(
      context,
    );
    final Color textColor = CupertinoColors.label.resolveFrom(context);
    return Container(
      width: _ScrollBaselinePageState.chipWidth,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'Chip ${index + 1}',
        style: TextStyle(fontSize: 15, color: textColor),
      ),
    );
  }
}

/// One fixed-height row (title + subtitle), the twin of a `UITableViewCell`
/// with a default content configuration. No semantics are added: whatever
/// Flutter produces for the two texts is what the benchmark compares.
class _BaselineRow extends StatelessWidget {
  const _BaselineRow({required this.index, required this.onTap});

  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final Color separatorColor = CupertinoColors.separator.resolveFrom(context);
    final Color primaryColor = CupertinoColors.label.resolveFrom(context);
    final Color secondaryColor = CupertinoColors.secondaryLabel.resolveFrom(
      context,
    );
    // Tappable like a selectable UITableViewCell (the UIKit twin records
    // didSelectRowAt in the header), so Voice Control treats rows as
    // actionable on both sides and activation is visible on screen.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onTap(index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: separatorColor, width: 0.5)),
        ),
        alignment: Alignment.centerLeft,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Item #$index',
              style: TextStyle(fontSize: 17, color: primaryColor),
            ),
            Text(
              'Baseline scroll row ${index + 1} of '
              '${_ScrollBaselinePageState.rowCount}',
              style: TextStyle(fontSize: 15, color: secondaryColor),
            ),
          ],
        ),
      ),
    );
  }
}
