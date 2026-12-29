import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutterflow_debug_panel/src/utils/action_trace.dart';
import 'package:flutterflow_debug_panel/src/utils/ff_icons.dart';
import 'package:flutterflow_debug_panel/src/v2/panel_ui.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:url_launcher/url_launcher.dart';

const _kRunHeight = 52.0;

/// The leading icon column the timeline runs through.
const _kLeadingWidth = 16.0;

/// A block's steps sit under the name of the step that called it.
const _kIndent = _kLeadingWidth + 8.0;

/// Deeper steps keep this indent, so their names stay readable.
const _kMaxDepth = 4;

final _startTime = DateFormat('h:mm:ss a');

/// Steps of one run often start within the same second.
final _stepStartTime = DateFormat('h:mm:ss.SSS a');

/// Which actions ran, grouped by the trigger firing that ran them.
class ActionTracePanel extends StatefulWidget {
  const ActionTracePanel({super.key, required this.store});

  final ActionTraceStore store;

  @override
  State<ActionTracePanel> createState() => _ActionTracePanelState();
}

class _ActionTracePanelState extends State<ActionTracePanel> {
  /// An app can report hundreds of updates a second.
  static const _refreshInterval = Duration(milliseconds: 200);

  /// Runs for [_refreshInterval] after each refresh.
  Timer? _refreshTimer;
  bool _stale = false;

  final _search = TextEditingController();

  /// Runs toggled away from [_expandedByDefault].
  final _toggled = <String>{};
  bool _expandedByDefault = true;
  bool _failedOnly = false;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
  }

  @override
  void didUpdateWidget(ActionTracePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStoreChanged);
      widget.store.addListener(_onStoreChanged);
    }
  }

  void _onStoreChanged() {
    if (_refreshTimer?.isActive ?? false) {
      _stale = true;
    } else {
      _refresh();
    }
  }

  void _refresh() {
    setState(() => _stale = false);
    _refreshTimer = Timer(_refreshInterval, () {
      if (_stale) _refresh();
    });
  }

  void _clear() {
    widget.store.clear();
    setState(() {});
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    widget.store.removeListener(_onStoreChanged);
    _search.dispose();
    super.dispose();
  }

  /// What the tab last showed. While hidden it keeps this instead of building
  /// every update nobody sees.
  Widget? _shown;

  @override
  Widget build(BuildContext context) {
    if (Visibility.of(context)) {
      _shown = _content(context);
    }
    return _shown ?? const SizedBox.shrink();
  }

  Widget _content(BuildContext context) {
    final runs = widget.store.runs;
    if (runs.isEmpty) {
      return const PanelEmptyState(
        icon: FFIcons.actions,
        title: 'No actions yet',
        message: 'Interact with your app to see which actions run. If nothing '
            'shows up, run it again from the latest FlutterFlow with debug '
            'logging enabled.',
      );
    }
    final items = _items(runs);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _toolbar(hasFailures: runs.any((r) => r.failures > 0)),
        Expanded(
          child: items.isEmpty
              ? const PanelEmptyState(
                  icon: PanelIcons.searchX,
                  title: 'No matching actions',
                  message: 'Try another search or show every run.',
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 12),
                  itemCount: items.length,
                  itemBuilder: (context, index) => _row(
                    context,
                    items[index],
                    first: index == 0,
                    rail: _rail(items, index),
                  ),
                ),
        ),
      ],
    );
  }

  /// The visible rows. A run whose name matches the search keeps every step;
  /// otherwise only its matching steps show.
  List<_Item> _items(List<ActionRun> runs) {
    final query = _search.text.trim().toLowerCase();
    final items = <_Item>[];
    for (final run in runs) {
      if (_failedOnly && run.failures == 0) continue;
      var steps = run.nested;
      if (query.isNotEmpty && !run.title.toLowerCase().contains(query)) {
        // Matches alone say nothing about nesting: list them flat.
        steps = [
          for (final (:step, depth: _) in steps)
            if (step.title.toLowerCase().contains(query))
              (step: step, depth: 0),
        ];
        if (steps.isEmpty) continue;
      }
      final expanded = _expandedByDefault != _toggled.contains(run.id);
      items.add((run: run, step: null, depth: 0, expanded: expanded));
      if (!expanded) continue;
      for (final (:step, :depth) in steps) {
        items.add((
          run: run,
          step: step,
          depth: min(depth, _kMaxDepth),
          expanded: false,
        ));
      }
    }
    return items;
  }

  Widget _toolbar({required bool hasFailures}) => PanelToolbar(
        controller: _search,
        hintText: 'Search actions...',
        onChanged: () => setState(() {}),
        actions: [
          PanelIconButton(
            icon: PanelIcons.circleX,
            tooltip: _failedOnly ? 'Show every run' : 'Show failed runs only',
            selected: _failedOnly,
            // Stays usable while on, so clearing the trace can't strand it.
            onPressed: hasFailures || _failedOnly
                ? () => setState(() => _failedOnly = !_failedOnly)
                : null,
          ),
          PanelIconButton(
            icon: _expandedByDefault
                ? PanelIcons.collapseAll
                : PanelIcons.expandAll,
            tooltip: _expandedByDefault ? 'Collapse all' : 'Expand all',
            onPressed: () => setState(() {
              _expandedByDefault = !_expandedByDefault;
              _toggled.clear();
            }),
          ),
          PanelIconButton(
            icon: PanelIcons.trash,
            tooltip: 'Clear actions',
            onPressed: _clear,
          ),
        ],
      );

  /// Which of the timeline's lines cross the row at [index].
  _Rail _rail(List<_Item> items, int index) {
    final item = items[index];
    final next = index + 1 < items.length ? items[index + 1] : null;
    // Whether a later step sits at [depth] before the list leaves it.
    bool resumes(int depth) {
      for (final later in items.skip(index + 1)) {
        if (later.step == null || later.depth < depth) return false;
        if (later.depth == depth) return true;
      }
      return false;
    }

    return (
      depth: item.depth,
      above: item.step != null,
      // The first step of a block hangs off the step that called it.
      branches: item.depth > 0 && items[index - 1].depth < item.depth,
      below: item.step == null
          ? next?.step != null
          : resumes(item.depth) || (next?.depth ?? 0) > item.depth,
      through: [
        for (var depth = 0; depth < item.depth; depth++)
          if (resumes(depth)) depth,
      ],
    );
  }

  Widget _row(
    BuildContext context,
    _Item item, {
    required bool first,
    required _Rail rail,
  }) {
    final t = PanelTheme.of(context);
    final step = item.step;
    final row = Container(
      height: step == null ? _kRunHeight : PanelTheme.rowHeight,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: step?.status == TraceStatus.failed
            ? t.destructive.withValues(alpha: 0.07)
            : null,
        // A hairline sets each run apart from the one above it.
        border: step != null || first
            ? null
            : Border(top: BorderSide(color: t.borderSubtle)),
      ),
      child: CustomPaint(
        painter: _RailPainter(
          color: t.mutedForeground.withValues(alpha: 0.4),
          rail: rail,
        ),
        child: Row(
          children:
              step == null ? _runCells(t, item) : _stepCells(t, item, step),
        ),
      ),
    );
    final link = step == null ? null : item.run.link(step);
    return Material(
      key: ValueKey((item.run.id, step?.id)),
      color: Colors.transparent,
      child: InkWell(
        hoverColor: PanelTheme.of(context).muted,
        splashFactory: NoSplash.splashFactory,
        onTap: step == null
            ? () => setState(() {
                  if (!_toggled.remove(item.run.id)) _toggled.add(item.run.id);
                })
            : link == null
                ? null
                // In place: a new tab would be left behind, empty.
                : () => launchUrl(link, webOnlyWindowName: '_self'),
        child: row,
      ),
    );
  }

  List<Widget> _runCells(PanelTheme t, _Item item) {
    final run = item.run;
    final count = run.steps.length;
    final total = count + run.notShown;
    return [
      Icon(FFIcons.actions, size: _kLeadingWidth, color: t.foreground),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              run.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.controlStrong,
            ),
            Text(
              '${_startTime.format(run.startedAt)} · '
              '${total > count ? '$count of ' : ''}'
              '$total ${total == 1 ? 'step' : 'steps'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.meta,
            ),
          ],
        ),
      ),
      if (run.failures > 0) ...[
        const SizedBox(width: 8),
        Text(
          '${run.failures} failed',
          style: t.meta.copyWith(color: _ink(t, TraceStatus.failed)),
        ),
      ],
      const SizedBox(width: 8),
      Text(
        run.isRunning ? 'Running' : _duration(run.elapsed.inMilliseconds),
        style: run.isRunning
            ? t.meta.copyWith(color: _ink(t, TraceStatus.running))
            : t.meta,
      ),
      const SizedBox(width: 8),
      Icon(
        item.expanded ? PanelIcons.chevronDown : PanelIcons.chevronRight,
        size: PanelTheme.iconSize,
        color: t.mutedForeground,
      ),
    ];
  }

  List<Widget> _stepCells(PanelTheme t, _Item item, ActionStep step) {
    final status = step.status;
    // The icon already says Done; a word is for what needs reading.
    final note = [
      if (step.output == 'null') 'Returned null',
      if (status != TraceStatus.done) _label(status),
    ].join(' · ');
    return [
      SizedBox(width: item.depth * _kIndent),
      SizedBox(
        width: _kLeadingWidth,
        child: Icon(
          _icon(status),
          size: PanelTheme.iconSize,
          color: _ink(t, status),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        // Rows span the window, so the tooltip belongs to the name.
        child: Align(
          alignment: Alignment.centerLeft,
          child: PanelTooltip(
            message:
                'Started at ${_stepStartTime.format(item.run.startOf(step))}',
            child: Text(
              step.title.isEmpty ? 'Action' : step.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.control,
            ),
          ),
        ),
      ),
      const SizedBox(width: 8),
      if (note.isNotEmpty)
        Text(
          note,
          style: status == TraceStatus.done
              ? t.meta
              : t.meta.copyWith(color: _ink(t, status)),
        ),
      if (status == TraceStatus.done ||
          status == TraceStatus.failed ||
          status == TraceStatus.stopped) ...[
        const SizedBox(width: 8),
        Text(_duration(step.milliseconds), style: t.meta),
      ],
      // Durations line up with the run's.
      const SizedBox(width: 8 + PanelTheme.iconSize),
    ];
  }

  static String _label(TraceStatus status) => switch (status) {
        TraceStatus.yes => 'True',
        TraceStatus.no => 'False',
        TraceStatus.failed => 'Failed',
        TraceStatus.dispatched => 'Dispatched',
        TraceStatus.stopped => 'Stopped',
        TraceStatus.running => 'Running',
        TraceStatus.done => 'Done',
      };

  static IconData _icon(TraceStatus status) => switch (status) {
        TraceStatus.running => PanelIcons.clock,
        TraceStatus.dispatched => PanelIcons.send,
        TraceStatus.stopped => PanelIcons.circleStop,
        TraceStatus.failed => PanelIcons.circleX,
        TraceStatus.yes || TraceStatus.no => PanelIcons.split,
        TraceStatus.done => PanelIcons.circleCheck,
      };

  static Color _ink(PanelTheme t, TraceStatus status) => switch (status) {
        TraceStatus.failed => t.destructive,
        TraceStatus.done => t.success,
        TraceStatus.stopped => t.warning,
        _ => t.accentInk,
      };

  static String _duration(int ms) => ms < 1
      ? '<1 ms'
      : ms < 1000
          ? '$ms ms'
          : '${(ms / 1000).toStringAsFixed(ms < 10000 ? 2 : 1)} s';
}

/// A run's heading when [step] is null, else one of its steps, [depth] action
/// blocks deep.
typedef _Item = ({ActionRun run, ActionStep? step, int depth, bool expanded});

typedef _Rail = ({
  int depth,
  bool above,
  bool branches,
  bool below,
  List<int> through,
});

/// The timeline's lines through the leading icons, broken around each icon.
/// Each action block a step is inside has a line of its own.
class _RailPainter extends CustomPainter {
  const _RailPainter({required this.color, required this.rail});

  static const _clearance = _kLeadingWidth / 2 + 3;

  final Color color;
  final _Rail rail;

  static double _x(int depth) => depth * _kIndent + _kLeadingWidth / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    void line(double x1, double y1, double x2, double y2) =>
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), paint);
    final center = size.height / 2;
    final x = _x(rail.depth);
    for (final depth in rail.through) {
      line(_x(depth), 0, _x(depth), size.height);
    }
    if (rail.branches) {
      final caller = _x(rail.depth - 1);
      line(caller, 0, caller, center);
      line(caller, center, x - _clearance, center);
    } else if (rail.above) {
      line(x, 0, x, center - _clearance);
    }
    if (rail.below) {
      line(x, center + _clearance, x, size.height);
    }
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      color != old.color || rail != old.rail;
}
