import 'package:debug_panel_proto/debug_panel_proto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutterflow_debug_panel/src/utils/debug_utils.dart';
import 'package:flutterflow_debug_panel/src/utils/ff_icons.dart';
import 'package:flutterflow_debug_panel/src/v2/panel_ui.dart';
import 'package:flutterflow_debug_panel/src/widgets/action_text.dart'
    show openUrl;
import 'package:flutterflow_debug_panel/src/widgets/narrow_modal.dart'
    show NarrowModalFieldContent;
import 'package:flutterflow_tree_view/flutterflow_tree_view.dart';
import 'package:provider/provider.dart';

typedef _Type = DebugDataField_ParamType;

/// The most of a row a variable's name takes before it ellipsizes.
const _kMaxNameShare = 0.55;

const _kTypeIcons = <_Type, IconData>{
  _Type.INT: PanelIcons.hash,
  _Type.DOUBLE: PanelIcons.percent,
  _Type.STRING: PanelIcons.type,
  // Lucide's toggle is unreadable at this size.
  _Type.BOOL: Icons.toggle_on_outlined,
  _Type.DATE_TIME: PanelIcons.clock,
  _Type.DATE_TIME_RANGE: PanelIcons.calendarRange,
  _Type.LAT_LNG: PanelIcons.mapPin,
  _Type.COLOR: PanelIcons.palette,
  _Type.FF_PLACE: PanelIcons.mapPinned,
  _Type.FF_UPLOADED_FILE: PanelIcons.fileUp,
  _Type.JSON: PanelIcons.braces,
  _Type.DATA_STRUCT: PanelIcons.braces,
  _Type.ENUM: PanelIcons.list,
  _Type.DOCUMENT_REFERENCE: PanelIcons.database,
  _Type.DOCUMENT: PanelIcons.database,
  _Type.SUPABASE_ROW: FFIcons.supabase,
  _Type.POSTGRES_ROW: FFIcons.postgres,
  _Type.SQLITE_ROW: PanelIcons.rows,
  _Type.ACTION: PanelIcons.zap,
};

final _kUrl = RegExp(r'^(?:https?://|www\.)\S+$');

/// The running app's variables, laid out as in FlutterFlow's Test Mode.
class VariablesView extends StatefulWidget {
  const VariablesView({super.key});

  @override
  State<VariablesView> createState() => _VariablesViewState();
}

class _VariablesViewState extends State<VariablesView> {
  final _search = TextEditingController();
  final _treeController = TreeController();

  /// Rows toggled away from [_expandedByDefault], by path so live updates and
  /// filtering don't move the state onto another row.
  final _toggled = <String>{};
  bool _expandedByDefault = true;

  final _types = <_Type>{};
  bool _onlyNonNullable = false;
  bool _onlyNull = false;

  bool get _filtersActive => _types.isNotEmpty || _onlyNonNullable || _onlyNull;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(TreeNode node) {
    final data = node.metaData;
    if (data is! Map || !data.containsKey('type')) return false;
    if (_types.isNotEmpty && !_types.contains(data['type'])) return false;
    if (_onlyNonNullable && data['isNullable'] == true) return false;
    if (_onlyNull && data['isValueNull'] != true) return false;
    final query = _search.text.trim().toLowerCase();
    return query.isEmpty ||
        '${data['name']}'.toLowerCase().contains(query) ||
        '${data['value'] ?? ''}'.toLowerCase().contains(query);
  }

  /// Flattens [nodes] into the visible rows. A match keeps everything under
  /// it, and a section or parent stays while anything inside it matches.
  List<_Row> _flatten(
    List<TreeNode> nodes, {
    required bool filtering,
    String parent = '',
    int level = 0,
  }) {
    final rows = <_Row>[];
    final seen = <String, int>{};
    for (final node in nodes) {
      final repeat = seen.update(node.name, (n) => n + 1, ifAbsent: () => 0);
      final path = '$parent/${node.name}#$repeat';
      final children = node.children ?? const <TreeNode>[];
      if (node.content is! NarrowModalFieldContent && children.isEmpty) {
        continue;
      }
      final matched = !filtering || _matches(node);
      final below = _flatten(
        children,
        filtering: filtering && !matched,
        parent: path,
        level: level + 1,
      );
      if (!matched && below.isEmpty) continue;
      final expanded =
          children.isNotEmpty && _expandedByDefault != _toggled.contains(path);
      rows.add((
        node: node,
        path: path,
        level: level,
        expanded: children.isEmpty ? null : expanded,
      ));
      if (expanded) rows.addAll(below);
    }
    return rows;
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
    final tree =
        context.watch<VariableDebugData>().toTreeNode(context, _treeController);
    if (!tree.any((section) => section.children?.isNotEmpty ?? false)) {
      return const PanelEmptyState(
        icon: PanelIcons.bug,
        title: 'Waiting for debug data',
        message: "Your app's variables show up here once it is running.",
      );
    }
    final rows = _flatten(
      tree,
      filtering: _filtersActive || _search.text.trim().isNotEmpty,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelToolbar(
          controller: _search,
          hintText: 'Search variables...',
          onChanged: () => setState(() {}),
          actions: [
            _filterButton(context),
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
          ],
        ),
        Expanded(
          child: rows.isEmpty
              ? const PanelEmptyState(
                  icon: PanelIcons.searchX,
                  title: 'No matching variables',
                  message: 'Try another search or clear the filters.',
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 12),
                  itemExtent: PanelTheme.rowHeight,
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    return _VariableRow(
                      key: ValueKey(row.path),
                      row: row,
                      onToggle: row.expanded == null
                          ? null
                          : () => setState(() {
                                if (!_toggled.remove(row.path)) {
                                  _toggled.add(row.path);
                                }
                              }),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _filterButton(BuildContext context) {
    final t = PanelTheme.of(context);
    Widget check(String label, bool value, VoidCallback change) =>
        CheckboxMenuButton(
          value: value,
          closeOnActivate: false,
          style: panelMenuItemStyle(t),
          onChanged: (_) => setState(change),
          child: Text(label),
        );
    return CheckboxTheme(
      data: panelCheckboxStyle(t),
      child: MenuAnchor(
        style: panelMenuStyle(t),
        menuChildren: [
          MenuItemButton(
            closeOnActivate: false,
            style: panelMenuItemStyle(t),
            leadingIcon: const Icon(PanelIcons.x),
            onPressed: _filtersActive
                ? () => setState(() {
                      _types.clear();
                      _onlyNonNullable = false;
                      _onlyNull = false;
                    })
                : null,
            child: const Text('Clear filters'),
          ),
          Divider(height: 9, color: t.borderSubtle),
          check(
            "Can't be null",
            _onlyNonNullable,
            () => _onlyNonNullable = !_onlyNonNullable,
          ),
          check('Currently null', _onlyNull, () => _onlyNull = !_onlyNull),
          Divider(height: 9, color: t.borderSubtle),
          for (final MapEntry(key: label, value: type)
              in kDebugDataTypeNames.entries)
            check(label, _types.contains(type), () {
              if (!_types.remove(type)) _types.add(type);
            }),
        ],
        builder: (context, menu, _) => PanelIconButton(
          icon: PanelIcons.sliders,
          tooltip: _filtersActive ? 'Filters on' : 'Filter variables',
          selected: _filtersActive,
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        ),
      ),
    );
  }
}

/// [expanded] is null when there is nothing to expand.
typedef _Row = ({TreeNode node, String path, int level, bool? expanded});

class _VariableRow extends StatelessWidget {
  const _VariableRow({super.key, required this.row, required this.onToggle});

  final _Row row;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final t = PanelTheme.of(context);
    final content = row.node.content;
    final field = content is NarrowModalFieldContent ? content.dataField : null;
    return PanelHover(
      builder: (hovered) => Material(
        color: row.node.isError
            ? t.destructive.withValues(alpha: 0.07)
            : hovered
                ? t.muted
                : Colors.transparent,
        child: _withLinkMenu(
          t,
          field,
          (openMenu) => InkWell(
            onTap: onToggle,
            onSecondaryTapUp: openMenu,
            hoverColor: Colors.transparent,
            splashFactory: NoSplash.splashFactory,
            child: Padding(
              padding: EdgeInsets.only(left: 12.0 + row.level * 12, right: 12),
              child: Row(
                children: [
                  if (field == null)
                    Expanded(
                      child: Text(
                        row.node.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.controlMedium,
                      ),
                    )
                  else
                    ..._field(context, t, field, hovered),
                  if (row.expanded case final expanded?) ...[
                    const SizedBox(width: 8),
                    Icon(
                      expanded
                          ? PanelIcons.chevronDown
                          : PanelIcons.chevronRight,
                      size: PanelTheme.iconSize,
                      color: hovered ? t.foreground : t.mutedForeground,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Right-clicking a variable that FlutterFlow can open offers its links.
  Widget _withLinkMenu(
    PanelTheme t,
    DebugDataField? field,
    Widget Function(GestureTapUpCallback? openMenu) builder,
  ) {
    if (field == null || field.link.isEmpty) return builder(null);
    MenuItemButton item(String label, IconData icon, String url) =>
        MenuItemButton(
          style: panelMenuItemStyle(t),
          leadingIcon: Icon(icon),
          onPressed: () => openUrl(url),
          child: Text(label),
        );
    return MenuAnchor(
      style: panelMenuStyle(t),
      menuChildren: [
        item('See definition', PanelIcons.externalLink, field.link),
        if (field.searchReference.isNotEmpty)
          item(
            'See all instances',
            PanelIcons.search,
            '${field.link}&${field.searchReference}',
          ),
      ],
      builder: (context, menu, _) =>
          builder((details) => menu.open(position: details.localPosition)),
    );
  }

  List<Widget> _field(
    BuildContext context,
    PanelTheme t,
    DebugDataField field,
    bool hovered,
  ) {
    final isList = field.hasListValue();
    final ink = row.node.isError
        ? t.destructive
        : field.link.isNotEmpty
            ? t.accentInk
            : t.mutedForeground;
    final typeName = field.name.isNotEmpty &&
            const {_Type.DATA_STRUCT, _Type.DOCUMENT, _Type.DOCUMENT_REFERENCE}
                .contains(field.type)
        ? field.name
        : kDebugDataTypeNames.entries
                .where((e) => e.value == field.type)
                .map((e) => e.key)
                .firstOrNull ??
            'Unknown';
    return [
      PanelTooltip(
        message: '${isList ? 'List<$typeName>' : typeName}, '
            "${field.nullable ? 'can be null' : "can't be null"}",
        child: Icon(
          isList
              ? PanelIcons.list
              : _kTypeIcons[field.type] ?? PanelIcons.unknown,
          size: PanelTheme.iconSize,
          color: ink,
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        // The value takes what the name leaves, so it always sits flush right;
        // a long name still leaves the value room.
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth *
                      (row.expanded == null ? _kMaxNameShare : 1),
                ),
                child: Text(
                  // Nullable reads as it does in Dart; the icon's tooltip
                  // spells it out.
                  '${row.node.name}${field.nullable ? '?' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.control.copyWith(color: ink),
                ),
              ),
              if (row.expanded == null) ...[
                const SizedBox(width: 12),
                Expanded(child: _value(context, t, field, hovered)),
              ],
            ],
          ),
        ),
      ),
    ];
  }

  Widget _value(
    BuildContext context,
    PanelTheme t,
    DebugDataField field,
    bool hovered,
  ) {
    final isNull = !(field.hasSerializedValue() ||
        field.hasListValue() ||
        field.hasMapValue());
    final value = isNull ? '' : field.value;
    final style = t.control.copyWith(
      color: row.node.isError ? t.destructive : t.foreground,
    );
    if (value.isEmpty) {
      return Text(
        isNull ? 'Null' : 'Empty',
        textAlign: TextAlign.right,
        style: style.copyWith(
          color: row.node.isError ? null : t.mutedForeground,
          fontStyle: FontStyle.italic,
        ),
      );
    }
    final formatted = field.type == _Type.JSON || field.type == _Type.FF_PLACE
        ? field.jsonFormattedValue
        : value;
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Flexible(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                Clipboard.setData(ClipboardData(text: value));
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    width: 260,
                    backgroundColor: const Color(0xFF090F13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(PanelTheme.radius),
                      side: BorderSide(color: t.border),
                    ),
                    content: Text(
                      'Value copied to your clipboard.',
                      textAlign: TextAlign.center,
                      style: t.control.copyWith(color: Colors.white),
                    ),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
              child: _OverflowTooltipText(
                field.type == _Type.STRING ? '"$value"' : value,
                style: style,
                tooltip: formatted.length > 600
                    ? '${formatted.substring(0, 600)}…'
                    : formatted,
              ),
            ),
          ),
        ),
        if (hovered && _kUrl.hasMatch(value))
          PanelIconButton(
            icon: PanelIcons.externalLink,
            tooltip: 'Open link',
            onPressed: () => openUrl(
              value.startsWith('www.') ? 'https://$value' : value,
            ),
          ),
      ],
    );
  }
}

/// One line of text, with [tooltip] only when it doesn't fit.
class _OverflowTooltipText extends StatelessWidget {
  const _OverflowTooltipText(
    this.text, {
    required this.style,
    required this.tooltip,
  });

  final String text, tooltip;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            maxLines: 1,
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout(maxWidth: constraints.maxWidth);
          final overflows = painter.didExceedMaxLines;
          painter.dispose();
          final label = Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: style,
          );
          return overflows
              ? PanelTooltip(message: tooltip, child: label)
              : label;
        },
      );
}
