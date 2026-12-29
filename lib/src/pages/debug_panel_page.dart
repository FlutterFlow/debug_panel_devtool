import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutterflow_debug_panel/src/utils/action_trace.dart';
import 'package:flutterflow_debug_panel/src/utils/debug_utils.dart';
import 'package:flutterflow_debug_panel/src/v2/action_trace_panel.dart';
import 'package:flutterflow_debug_panel/src/v2/panel_ui.dart';
import 'package:flutterflow_debug_panel/src/v2/variables_view.dart';
import 'package:flutterflow_debug_panel/src/utils/ff_icons.dart';
import 'package:devtools_extensions/devtools_extensions.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vm_service/vm_service.dart';

class DebugPanelPage extends StatefulWidget {
  const DebugPanelPage({super.key});

  @override
  State<DebugPanelPage> createState() => _DebugPanelPageState();
}

class _DebugPanelPageState extends State<DebugPanelPage> {
  late final StreamSubscription extensionEventSubscription;
  late final VmService vmService;
  final _actions = ActionTraceStore();
  bool _showActions = false;

  /// Handles the application event.
  Future<void> _appEventHandler() async {
    vmService = await serviceManager.onServiceAvailable;
    extensionEventSubscription = vmService.onExtensionEvent.listen((event) {
      if (event.extensionKind == kActionTraceEvent) {
        _actions.addEvent(
          event.extensionData!.data,
          at: DateTime.fromMillisecondsSinceEpoch(event.timestamp!),
        );
        return;
      }
      // Check whether it's a FlutterFlow debug data event.
      final isUpdateEvent =
          event.extensionKind == 'ext.flutterflow_debug_panel.updateDebugData';
      if (!isUpdateEvent) return;

      deserializeDebugEvent(event.extensionData!.data['data'] as String);
    });
  }

  @override
  void initState() {
    super.initState();
    // Disable the browser's default context menu, so that we can show our
    // custom right-click menu on the variables.
    BrowserContextMenu.disableContextMenu();
    _appEventHandler();
  }

  @override
  void dispose() {
    extensionEventSubscription.cancel();
    vmService.dispose();
    _actions.dispose();
    // Re-enable the browser's default context menu.
    BrowserContextMenu.enableContextMenu();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (context) => variableDebugData,
        child: Material(
          color: PanelTheme.of(context).card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 320),
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  child: PanelTabs(
                    tabs: const [
                      (label: 'Variables', icon: PanelIcons.variable),
                      (label: 'Actions', icon: FFIcons.actions),
                    ],
                    selected: _showActions ? 1 : 0,
                    onSelect: (index) =>
                        setState(() => _showActions = index == 1),
                  ),
                ),
              ),
              Expanded(
                child: IndexedStack(
                  sizing: StackFit.expand,
                  index: _showActions ? 1 : 0,
                  children: [
                    const VariablesView(),
                    ActionTracePanel(store: _actions),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
