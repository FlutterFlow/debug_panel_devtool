import 'package:flutter/material.dart';

/// FlutterFlow's current design system, as far as this panel needs it. The
/// widgets under `src/widgets` keep the classic look.
class PanelTheme {
  const PanelTheme._({
    required this.card,
    required this.foreground,
    required this.mutedForeground,
    required this.muted,
    required this.border,
    required this.borderSubtle,
    required this.ring,
    required this.accentInk,
    required this.success,
    required this.warning,
    required this.destructive,
  });

  static const _light = PanelTheme._(
    card: Color(0xFFFFFFFF),
    foreground: Color(0xFF090F13),
    mutedForeground: Color(0xFF59636B),
    muted: Color(0xFFF6F8FA),
    border: Color(0xFFE0E3E7),
    borderSubtle: Color(0xFFECEFF3),
    ring: Color(0xFF4B39EF),
    accentInk: Color(0xFF4B39EF),
    success: Color(0xFF1B7A6E),
    warning: Color(0xFFA85A00),
    destructive: Color(0xFFD32F2F),
  );

  static const _dark = PanelTheme._(
    card: Color(0xFF15191D),
    foreground: Color(0xFFF4F6F8),
    mutedForeground: Color(0xFF9AA5AE),
    muted: Color(0xFF1C2126),
    border: Color(0xFF333B43),
    borderSubtle: Color(0xFF262C33),
    ring: Color(0xFF6C5CF7),
    accentInk: Color(0xFFB7ADFF),
    success: Color(0xFF26A091),
    warning: Color(0xFFFB8C00),
    destructive: Color(0xFFE85C5C),
  );

  static PanelTheme of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? _dark : _light;

  final Color card, foreground, mutedForeground, muted, border, borderSubtle;
  final Color ring, accentInk, success, warning, destructive;

  static const radius = 8.0;
  static const radiusSmall = 4.0;
  static const rowHeight = 32.0;
  static const iconSize = 14.0;

  TextStyle get control => _text(13, FontWeight.w400);
  TextStyle get controlMedium => _text(13, FontWeight.w500);
  TextStyle get controlStrong => _text(13, FontWeight.w600);
  TextStyle get meta => _text(12, FontWeight.w400).copyWith(
        color: mutedForeground,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  TextStyle _text(double size, FontWeight weight) => TextStyle(
        fontFamily: 'Inter',
        fontSize: size,
        fontWeight: weight,
        height: 1.45,
        letterSpacing: 0,
        color: foreground,
      );
}

/// The Lucide glyphs this panel uses, from a subset font: a package would
/// become a dependency of every exported app.
abstract final class PanelIcons {
  static const _font = 'Lucide300';

  static const hash = IconData(57583, fontFamily: _font);
  static const percent = IconData(57650, fontFamily: _font);
  static const type = IconData(57752, fontFamily: _font);
  static const clock = IconData(57479, fontFamily: _font);
  static const calendarRange = IconData(58045, fontFamily: _font);
  static const mapPin = IconData(57617, fontFamily: _font);
  static const palette = IconData(57821, fontFamily: _font);
  static const mapPinned = IconData(58685, fontFamily: _font);
  static const fileUp = IconData(58154, fontFamily: _font);
  static const braces = IconData(58218, fontFamily: _font);
  static const list = IconData(57606, fontFamily: _font);
  static const database = IconData(57517, fontFamily: _font);
  static const rows = IconData(58762, fontFamily: _font);
  static const zap = IconData(57780, fontFamily: _font);
  static const unknown = IconData(57474, fontFamily: _font);
  static const chevronDown = IconData(57453, fontFamily: _font);
  static const chevronRight = IconData(57455, fontFamily: _font);
  static const externalLink = IconData(57529, fontFamily: _font);
  static const search = IconData(57681, fontFamily: _font);
  static const x = IconData(57778, fontFamily: _font);
  static const bug = IconData(57868, fontFamily: _font);
  static const searchX = IconData(58541, fontFamily: _font);
  static const sliders = IconData(58010, fontFamily: _font);
  static const collapseAll = IconData(59028, fontFamily: _font);
  static const expandAll = IconData(59030, fontFamily: _font);
  static const circleX = IconData(57476, fontFamily: _font);
  static const trash = IconData(57742, fontFamily: _font);
  static const send = IconData(57682, fontFamily: _font);
  static const circleStop = IconData(57475, fontFamily: _font);
  static const split = IconData(58432, fontFamily: _font);
  static const circleCheck = IconData(57894, fontFamily: _font);
  static const variable = IconData(58483, fontFamily: _font);
}

class PanelTooltip extends StatelessWidget {
  const PanelTooltip({super.key, required this.message, required this.child});

  final String message;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = PanelTheme.of(context);
    return Tooltip(
      message: message,
      preferBelow: false,
      verticalOffset: 14,
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      textStyle: t.control,
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(PanelTheme.radius),
        border: Border.all(color: t.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14090F13),
            offset: Offset(0, 6),
            blurRadius: 16,
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Rebuilds [builder] as the pointer enters and leaves.
class PanelHover extends StatefulWidget {
  const PanelHover({super.key, required this.builder});

  final Widget Function(bool hovered) builder;

  @override
  State<PanelHover> createState() => _PanelHoverState();
}

class _PanelHoverState extends State<PanelHover> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: widget.builder(_hovered),
      );
}

class PanelIconButton extends StatelessWidget {
  const PanelIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = PanelTheme.of(context);
    return PanelTooltip(
      message: tooltip,
      child: PanelHover(
        builder: (hovered) => Material(
          color: selected ? t.muted : Colors.transparent,
          borderRadius: BorderRadius.circular(PanelTheme.radiusSmall),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(PanelTheme.radiusSmall),
            hoverColor: t.muted,
            splashFactory: NoSplash.splashFactory,
            child: SizedBox.square(
              dimension: 28,
              child: Icon(
                icon,
                size: PanelTheme.iconSize,
                color: onPressed == null
                    ? t.mutedForeground.withValues(alpha: 0.4)
                    : selected
                        ? t.accentInk
                        : hovered
                            ? t.foreground
                            : t.mutedForeground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The search field and the buttons beside it.
class PanelToolbar extends StatefulWidget {
  const PanelToolbar({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onChanged,
    required this.actions,
  });

  final TextEditingController controller;
  final String hintText;
  final VoidCallback onChanged;
  final List<Widget> actions;

  @override
  State<PanelToolbar> createState() => _PanelToolbarState();
}

class _PanelToolbarState extends State<PanelToolbar> {
  late final _focus = FocusNode()..addListener(() => setState(() {}));

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = PanelTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: t.card,
                borderRadius: BorderRadius.circular(PanelTheme.radius),
                border: Border.all(
                  color: _focus.hasFocus ? t.ring : t.border,
                  width: _focus.hasFocus ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    PanelIcons.search,
                    size: PanelTheme.iconSize,
                    color: t.mutedForeground,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: widget.controller,
                      focusNode: _focus,
                      cursorColor: t.foreground,
                      cursorWidth: 1.5,
                      style: t.control,
                      decoration: InputDecoration(
                        isCollapsed: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        hintText: widget.hintText,
                        hintStyle: t.control.copyWith(color: t.mutedForeground),
                      ),
                      onChanged: (_) => widget.onChanged(),
                    ),
                  ),
                  if (widget.controller.text.isNotEmpty)
                    InkWell(
                      onTap: () {
                        widget.controller.clear();
                        widget.onChanged();
                      },
                      child: Icon(
                        PanelIcons.x,
                        size: PanelTheme.iconSize,
                        color: t.mutedForeground,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          ...widget.actions,
        ],
      ),
    );
  }
}

/// Two alternatives in one track, the current one raised.
class PanelTabs extends StatelessWidget {
  const PanelTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelect,
  });

  final List<({String label, IconData icon})> tabs;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = PanelTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: t.muted,
        borderRadius: BorderRadius.circular(PanelTheme.radius),
        border: Border.all(color: t.border),
      ),
      child: Row(
        children: [
          for (final (index, tab) in tabs.indexed)
            Expanded(child: _tab(t, index, tab.label, tab.icon)),
        ],
      ),
    );
  }

  Widget _tab(PanelTheme t, int index, String label, IconData icon) {
    final current = index == selected;
    return Semantics(
      button: true,
      selected: current,
      child: PanelHover(
        builder: (hovered) {
          final ink = current || hovered ? t.foreground : t.mutedForeground;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelect(index),
            child: Container(
              height: 26,
              decoration: BoxDecoration(
                color: current ? t.card : null,
                borderRadius: BorderRadius.circular(PanelTheme.radiusSmall),
                border: Border.all(
                  color: current ? t.border : Colors.transparent,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: PanelTheme.iconSize, color: ink),
                  const SizedBox(width: 8),
                  Text(label, style: t.controlMedium.copyWith(color: ink)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class PanelEmptyState extends StatelessWidget {
  const PanelEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title, message;

  @override
  Widget build(BuildContext context) {
    final t = PanelTheme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 24, color: t.mutedForeground),
            const SizedBox(height: 12),
            Text(title, style: t.controlStrong),
            const SizedBox(height: 4),
            Text(
              message,
              textAlign: TextAlign.center,
              style: t.control.copyWith(color: t.mutedForeground),
            ),
          ],
        ),
      ),
    );
  }
}

MenuStyle panelMenuStyle(PanelTheme t) => MenuStyle(
      backgroundColor: WidgetStatePropertyAll(t.card),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      elevation: const WidgetStatePropertyAll(4),
      padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
      maximumSize: const WidgetStatePropertyAll(Size(260, 340)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PanelTheme.radius),
          side: BorderSide(color: t.border),
        ),
      ),
    );

ButtonStyle panelMenuItemStyle(PanelTheme t) => ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(200, 32)),
      visualDensity: VisualDensity.compact,
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 8),
      ),
      textStyle: WidgetStatePropertyAll(t.control),
      iconSize: const WidgetStatePropertyAll(PanelTheme.iconSize),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? t.mutedForeground.withValues(alpha: 0.5)
            : t.foreground,
      ),
      overlayColor: WidgetStatePropertyAll(t.muted),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PanelTheme.radiusSmall),
        ),
      ),
    );

CheckboxThemeData panelCheckboxStyle(PanelTheme t) => CheckboxThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PanelTheme.radiusSmall),
      ),
      side: BorderSide(color: t.mutedForeground.withValues(alpha: 0.6)),
      checkColor: const WidgetStatePropertyAll(Colors.white),
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Color(0xFF4B39EF)
            : Colors.transparent,
      ),
    );
