import 'package:flutter/foundation.dart';

enum TraceStatus { running, done, dispatched, stopped, failed, yes, no }

/// The event a Local Run app posts for each step that starts or ends.
const kActionTraceEvent = 'ext.flutterflow_debug_panel.updateActionTrace';

/// Metadata only: an app's values never leave it.
class ActionStep {
  const ActionStep(
    this.widgetKey,
    this.run,
    this.id,
    this.actionKey,
    this.branch,
    this.status,
    this.milliseconds,
    this.output, {
    this.parent = '',
    this.title = '',
    this.runTitle = '',
    this.project = '',
  });

  /// What started the run: a widget, or an action block nothing traced called.
  final String widgetKey;
  final String run, id, actionKey, output;

  /// The names FlutterFlow shows for this action and for what started its run.
  final String title, runTitle;

  /// The FlutterFlow project the app was generated from, or empty.
  final String project;

  /// The step whose action block this one runs in, or empty.
  final String parent;
  final int branch, milliseconds;
  final TraceStatus status;

  static final _wire = RegExp(
    r'^ff_action_v1\|([\w-]{1,128})\|(\d{1,20}-\d{1,16})\|(\d{0,16})\|(\d{1,16})\|([\w-]{1,128})\|(\d{1,5})\|(running|done|dispatched|stopped|failed|yes|no)\|(\d{1,12})\|(set|null|)$',
  );

  static final _projectId = RegExp(r'^[\w-]{1,128}$');

  static ActionStep? parse(Map<String, dynamic> event) {
    final message = event['step'];
    if (message is! String || message.length > 400) {
      return null;
    }
    final m = _wire.firstMatch(message);
    if (m == null) {
      return null;
    }
    final project = '${event['project'] ?? ''}';
    return ActionStep(
      m[1]!,
      m[2]!,
      m[4]!,
      m[5]!,
      int.parse(m[6]!),
      TraceStatus.values.byName(m[7]!),
      int.parse(m[8]!),
      m[9]!,
      parent: m[3]!,
      title: '${event['title'] ?? ''}',
      runTitle: '${event['run_title'] ?? ''}',
      project: _projectId.hasMatch(project) ? project : '',
    );
  }
}

/// One firing of one trigger. Repeated taps and overlapping async callbacks
/// are separate runs, however their steps interleave on the wire.
class ActionRun {
  ActionRun._(this.id, this.widgetKey, this.startedAt) : _lastAt = startedAt;

  final String id, widgetKey;

  String get title {
    final title = steps.firstOrNull?.runTitle ?? '';
    return title.isEmpty ? widgetKey.split('_').first : title;
  }

  final DateTime startedAt;
  DateTime _lastAt;
  final _steps = <String, ActionStep>{};
  final _stepStarts = <String, DateTime>{};

  /// In start order, even when parallel actions finish in reverse.
  Iterable<ActionStep> get steps => _steps.values;

  DateTime startOf(ActionStep step) => _stepStarts[step.id] ?? startedAt;

  /// First start to latest event: steps can overlap, so they don't sum.
  Duration get elapsed => _lastAt.difference(startedAt);

  int _unsent = 0, _dropped = 0;

  /// Steps that ran and aren't in [steps]: the app reports only so many a
  /// second, and the store keeps only so many.
  int get notShown => _unsent + _dropped;

  bool get isRunning => steps.any((s) => s.status == TraceStatus.running);

  /// An error inside a block also fails the step that called it: one failure.
  int get failures {
    final failed = steps.where((s) => s.status == TraceStatus.failed);
    final callers = {for (final step in failed) step.parent};
    return failed.where((s) => !callers.contains(s.id)).length;
  }

  /// Opens [step]'s action flow in the FlutterFlow desktop app, along with how
  /// the steps beside it went. Null when the app didn't say which project it
  /// came from.
  Uri? link(ActionStep step) {
    if (step.project.isEmpty) return null;
    String wire(ActionStep s) => '${s.actionKey}.${s.branch}.${s.status.name}';
    return Uri(
      scheme: 'flutterflow',
      host: 'project',
      path: '/${step.project}',
      queryParameters: {
        'tracedActionOwner': widgetKey,
        'tracedAction': wire(step),
        // A looping flow repeats its steps: the last result of each will do.
        'actionTrace': {
          for (final s in steps)
            if (s.parent == step.parent) (s.actionKey, s.branch): wire(s),
        }.values.join(','),
      },
    );
  }

  /// [steps] with each block's own steps under the one that called it.
  List<({ActionStep step, int depth})> get nested {
    final children = <String, List<ActionStep>>{};
    for (final step in steps) {
      // A caller dropped by the step limit leaves its steps at the top.
      final parent = _steps.containsKey(step.parent) ? step.parent : '';
      (children[parent] ??= []).add(step);
    }
    final result = <({ActionStep step, int depth})>[];
    void visit(String parent, int depth) {
      for (final step in children[parent] ?? const <ActionStep>[]) {
        result.add((step: step, depth: depth));
        visit(step.id, depth + 1);
      }
    }

    visit('', 0);
    return result;
  }
}

class ActionTraceStore extends ChangeNotifier {
  static const _maxSteps = 300;
  static final _unsent = RegExp(
    r'^ff_action_v1\|[\w-]{1,128}\|(\d{1,20}-\d{1,16})\|\|unsent\|(\d{1,12})$',
  );

  final _runs = <String, ActionRun>{};
  int _stepCount = 0;

  /// Latest trigger first; each run keeps its own execution order.
  List<ActionRun> get runs => _runs.values.toList().reversed.toList();

  /// Reads one event the app posted, ignoring what isn't a trace.
  void addEvent(Map<String, dynamic> event, {required DateTime at}) {
    final step = ActionStep.parse(event);
    if (step != null) {
      add(step, at: at);
      return;
    }
    final message = event['step'];
    final m = message is String ? _unsent.firstMatch(message) : null;
    final run = _runs[m?[1]];
    if (m != null && run != null) {
      run._unsent = int.parse(m[2]!);
      notifyListeners();
    }
  }

  void add(ActionStep step, {required DateTime at}) {
    var run = _runs[step.run];
    final known = run != null && run._steps.containsKey(step.id);
    if (step.status != TraceStatus.running && !known) {
      return;
    }
    // The runtime prefix changes when main runs again. An ordinary log can
    // arrive halfway through the first flow, too late to mark its beginning.
    if (_runs.isNotEmpty &&
        _runs.keys.first.split('-').first != step.run.split('-').first) {
      _runs.clear();
      _stepCount = 0;
      run = null;
    }
    run ??= _runs[step.run] = ActionRun._(step.run, step.widgetKey, at);
    run
      .._steps[step.id] = step
      .._stepStarts.putIfAbsent(step.id, () => at)
      .._lastAt = at;
    if (!known && ++_stepCount > _maxSteps) {
      _dropOldest();
    }
    notifyListeners();
  }

  /// What failed, and what still runs, outlasts the steps that went well, in
  /// whichever run they are.
  void _dropOldest() {
    var run = _runs.values.first;
    var dropped = run.steps.first;
    search:
    for (final r in _runs.values) {
      for (final step in r.steps) {
        if (step.status != TraceStatus.failed &&
            step.status != TraceStatus.running) {
          run = r;
          dropped = step;
          break search;
        }
      }
    }
    run._dropped++;
    run._steps.remove(dropped.id);
    run._stepStarts.remove(dropped.id);
    if (run._steps.isEmpty) {
      _runs.remove(run.id);
    }
    _stepCount--;
  }

  void clear() {
    if (_runs.isEmpty) {
      return;
    }
    _runs.clear();
    _stepCount = 0;
    notifyListeners();
  }
}
