import 'package:debug_panel_proto/debug_panel_proto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutterflow_debug_panel/src/utils/debug_utils.dart';
import 'package:flutterflow_debug_panel/src/v2/variables_view.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('shows, searches, filters and collapses variables',
      (tester) async {
    variableDebugData.appState = AppStateDebugData(
      values: {
        'total': DebugDataField(
          type: DebugDataField_ParamType.INT,
          serializedValue: '84',
        ),
        'coupon': DebugDataField(
          type: DebugDataField_ParamType.STRING,
          nullable: true,
        ),
      }.entries,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChangeNotifierProvider<VariableDebugData>.value(
            value: variableDebugData,
            child: const VariablesView(),
          ),
        ),
      ),
    );
    expect(find.text('App State'), findsOneWidget);
    expect(find.text('84'), findsOneWidget);
    expect(find.text('coupon?'), findsOneWidget);
    expect(find.text('Null'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'tot');
    await tester.pump();
    expect(find.text('coupon?'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();

    await tester.tap(find.byTooltip('Filter variables'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Currently null'));
    await tester.pumpAndSettle();
    expect(find.text('total'), findsNothing);
    expect(find.text('coupon?'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('total'), findsOneWidget);
    await tester.tapAt(const Offset(5, 500));
    await tester.pumpAndSettle();

    await tester.tap(find.text('App State'));
    await tester.pump();
    expect(find.text('total'), findsNothing);
  });
}
