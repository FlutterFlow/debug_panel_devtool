import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutterflow_debug_panel/src/utils/action_trace.dart';
import 'package:flutterflow_debug_panel/src/v2/action_trace_panel.dart';

Map<String, dynamic> event(
  int id,
  String status, {
  String parent = '',
  String title = 'Step',
  int ms = 5,
  int run = 0,
  String project = 'shop-1',
}) =>
    {
      'step': 'ff_action_v1|Button_go|1-$run|$parent|$id|key$id|0|$status|$ms|',
      'title': title,
      'run_title': 'Pay · On Tap',
      'project': project,
    };

void main() {
  late ActionTraceStore store;
  late DateTime clock;

  void send(Map<String, dynamic> data) {
    clock = clock.add(const Duration(milliseconds: 10));
    store.add(ActionStep.parse(data)!, at: clock);
  }

  setUp(() {
    clock = DateTime(2026, 12, 23, 14, 5, 9);
    store = ActionTraceStore();
    send(event(1, 'running', title: 'Process payment'));
    send(event(2, 'running', parent: '1', title: 'Charge card'));
    send(event(2, 'failed', parent: '1', title: 'Charge card'));
    send(event(1, 'failed', title: 'Process payment'));
    send(event(3, 'running', title: 'Show error'));
    send(event(3, 'done', title: 'Show error'));
  });

  test('ignores malformed events', () {
    expect(ActionStep.parse({}), isNull);
    expect(ActionStep.parse({'step': 'ff_action_v1|nope'}), isNull);
    expect(ActionStep.parse({'step': 4}), isNull);
  });

  test('a long run keeps its failure and counts the steps it left out', () {
    final store = ActionTraceStore();
    for (var i = 1; i <= 350; i++) {
      store
        ..addEvent(event(i, 'running'), at: clock)
        ..addEvent(event(i, i == 10 ? 'failed' : 'done'), at: clock);
    }
    store
      ..addEvent({'step': 'ff_action_v1|Button_go|1-0||unsent|7'}, at: clock)
      ..addEvent({'step': 4}, at: clock);
    final run = store.runs.single;
    expect(run.steps, hasLength(300));
    expect(run.failures, 1);
    expect(run.notShown, 57);
  });

  test('an old failure outlasts the newer steps that went well', () {
    final store = ActionTraceStore()
      ..addEvent(event(1, 'running'), at: clock)
      ..addEvent(event(1, 'failed'), at: clock);
    for (var i = 1; i <= 310; i++) {
      store
        ..addEvent(event(i, 'running', run: 1), at: clock)
        ..addEvent(event(i, 'done', run: 1), at: clock);
    }
    final [loop, tap] = store.runs;
    expect(tap.failures, 1);
    expect(loop.steps, hasLength(299));
    expect(loop.steps.first.id, '12');
    expect(loop.notShown, 11);
  });

  test('links only to a well-formed project id', () {
    for (final project in ['', 'shop/../other', 'shop?tab=1', 'a' * 129]) {
      final run = (ActionTraceStore()
            ..addEvent(event(1, 'running', project: project), at: clock))
          .runs
          .single;
      expect(run.link(run.steps.single), isNull, reason: project);
    }
  });

  test('links a step to its action flow, with the steps beside it', () {
    final run = store.runs.single;
    Uri link(String title) =>
        run.link(run.steps.firstWhere((s) => s.title == title))!;
    expect(
      Uri.decodeComponent('${link('Show error')}'),
      'flutterflow://project/shop-1?tracedActionOwner=Button_go'
      '&tracedAction=key3.0.done&actionTrace=key1.0.failed,key3.0.done',
    );
    expect(
      link('Charge card').queryParameters['actionTrace'],
      'key2.0.failed',
    );
  });

  testWidgets('a burst redraws the list a few times and ends up to date',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ActionTracePanel(store: store))),
    );
    final drawn = <String>{};
    void look() => drawn.add(
          tester.widget<Text>(find.textContaining('PM · ')).data!,
        );
    for (var id = 10; id < 110; id++) {
      send(event(id, 'running'));
      await tester.pump(const Duration(milliseconds: 10));
      look();
    }
    expect(drawn.length, inInclusiveRange(5, 6));
    await tester.pump(const Duration(milliseconds: 200));
    look();
    expect(drawn.last, endsWith('103 steps'));
  });

  testWidgets('a hidden tab keeps its search and skips updates',
      (tester) async {
    Future<void> show({required bool actions}) => tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: IndexedStack(
                index: actions ? 0 : 1,
                children: [
                  ActionTracePanel(store: store),
                  const Text('Other tab'),
                ],
              ),
            ),
          ),
        );
    await show(actions: true);
    await tester.enterText(find.byType(TextField), 'show');
    await tester.pump(const Duration(milliseconds: 200));

    await show(actions: false);
    send(event(4, 'running', title: 'Show receipt'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Show receipt', skipOffstage: false), findsNothing);

    await show(actions: true);
    expect(find.text('show'), findsOneWidget);
    expect(find.text('Show receipt'), findsOneWidget);
    expect(find.text('Charge card'), findsNothing);
  });

  testWidgets('names, nests, filters and clears runs', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ActionTracePanel(store: store))),
    );
    expect(find.text('Pay · On Tap'), findsOneWidget);
    expect(find.textContaining('2:05:09 PM · 3 steps'), findsOneWidget);
    expect(find.text('1 failed'), findsOneWidget);
    double left(String text) => tester.getTopLeft(find.text(text)).dx;
    expect(left('Charge card'), greaterThan(left('Process payment')));
    expect(left('Show error'), left('Process payment'));

    await tester.enterText(find.byType(TextField), 'charge');
    await tester.pump();
    expect(find.text('Charge card'), findsOneWidget);
    expect(find.text('Show error'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();

    await tester.tap(find.text('Pay · On Tap'));
    await tester.pump();
    expect(find.text('Show error'), findsNothing);

    store.clear();
    await tester.pump();
    expect(find.text('No actions yet'), findsOneWidget);
  });
}
