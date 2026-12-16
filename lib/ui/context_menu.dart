import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import 'breakpoints.dart';
import 'input_mode.dart';
import 'menu_surface.dart';
import 'motion.dart';
import 'theme/tokens.dart';

class MenuAction {
  const MenuAction(
    this.id,
    this.label, {
    this.enabled = true,
    this.checked = false,
    this.children,
    this.destructive = false,
  });
  final String id;
  final String label;
  final bool enabled;
  final bool checked;
  final List<MenuAction>? children;
  final bool destructive;
  bool get hasChildren => children != null && children!.isNotEmpty;
}

/// Opens a pointer-anchored menu. Set [keyboardInvoked] when a keyboard command
/// opened it so its first enabled row receives a visible keyboard focus cue.
Future<String?> showContextMenu(
  BuildContext context,
  Offset position,
  List<MenuAction> actions, {
  bool keyboardInvoked = false,
}) {
  if (actions.isEmpty) return Future<String?>.value();
  if (Breakpoints.isCompact(context)) {
    return Navigator.of(context, rootNavigator: true).push<String>(
      _MobileSheetRoute(
        actions: actions,
        transitionDuration: reducedMotion(context, motionSlow),
      ),
    );
  }
  return Navigator.of(context, rootNavigator: true).push<String>(
    _ContextRoute(
      position: position,
      actions: actions,
      keyboardInvoked: keyboardInvoked,
    ),
  );
}

class _MobileSheetRoute extends PopupRoute<String> {
  _MobileSheetRoute({required this.actions, required this.transitionDuration});

  final List<MenuAction> actions;

  @override
  final Duration transitionDuration;

  @override
  Color get barrierColor => Colors.black.withValues(alpha: 0.36);

  @override
  bool get barrierDismissible => false;

  @override
  String get barrierLabel => '关闭菜单';

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final Widget sheet = Listener(
      behavior: HitTestBehavior.opaque,
      child: _MobileActionSheet(
        key: const ValueKey('mobile-action-sheet'),
        actions: actions,
      ),
    );
    final Widget animatedSheet = transitionDuration == Duration.zero
        ? sheet
        : SlideTransition(
            position: animation.drive(
              Tween<Offset>(
                begin: const Offset(0, 1),
                end: Offset.zero,
              ).chain(CurveTween(curve: Curves.easeOutCubic)),
            ),
            child: FadeTransition(
              opacity: animation.drive(CurveTween(curve: Curves.easeOutCubic)),
              child: sheet,
            ),
          );
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: Semantics(
            button: true,
            label: barrierLabel,
            child: GestureDetector(
              key: const ValueKey('mobile-action-sheet-scrim'),
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
        ),
        Align(alignment: Alignment.bottomCenter, child: animatedSheet),
      ],
    );
  }
}

class _MobileActionSheet extends StatefulWidget {
  const _MobileActionSheet({super.key, required this.actions});

  final List<MenuAction> actions;

  @override
  State<_MobileActionSheet> createState() => _MobileActionSheetState();
}

class _MobileActionSheetState extends State<_MobileActionSheet> {
  final FocusNode _focus = FocusNode(debugLabel: 'Mobile action sheet');
  final List<({String? title, List<MenuAction> actions})> _stack = [];

  @override
  void initState() {
    super.initState();
    _stack.add((title: null, actions: widget.actions));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  bool get _canPopLevel => _stack.length > 1;

  void _popLevel() {
    if (_canPopLevel) {
      setState(() => _stack.removeLast());
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    if (_canPopLevel) {
      _popLevel();
    } else {
      Navigator.of(context).pop();
    }
    return KeyEventResult.handled;
  }

  void _activate(MenuAction action) {
    if (!action.enabled) return;
    if (action.hasChildren) {
      setState(
        () => _stack.add((title: action.label, actions: action.children!)),
      );
      return;
    }
    Navigator.of(context).pop(action.id);
  }

  static bool _hasDivider(List<MenuAction> actions) =>
      actions.any((action) => action.destructive) &&
      actions.any((action) => !action.destructive);

  @override
  Widget build(BuildContext context) {
    final current = _stack.last;
    final double maxHeight = MediaQuery.sizeOf(context).height * 0.72;
    return PopScope(
      canPop: !_canPopLevel,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop && _canPopLevel) _popLevel();
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _handleKey,
        child: Semantics(
          namesRoute: true,
          label: '上下文菜单',
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(maxHeight: maxHeight),
            decoration: BoxDecoration(
              color: menuSurfaceColor(context),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
              border: Border.all(color: hairlineColor(context)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x28000000),
                  blurRadius: 20,
                  offset: Offset(0, -4),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 6),
                    child: Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: hairlineColor(context),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                  if (_canPopLevel)
                    Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: hairlineColor(context)),
                        ),
                      ),
                      padding: const EdgeInsets.only(left: 4, right: 16),
                      child: Row(
                        children: <Widget>[
                          Tooltip(
                            message: FluentLocalizations.of(context)
                                .backButtonTooltip,
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: IconButton(
                                key: const ValueKey('mobile-sheet-back'),
                                icon: const Icon(FluentIcons.back, size: 16),
                                onPressed: _popLevel,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              current.title ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: bodyTextColor(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Flexible(
                    child: SingleChildScrollView(
                      key: ValueKey<int>(_stack.length),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _buildRows(context, current.actions),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildRows(BuildContext context, List<MenuAction> actions) {
    final bool showDivider = _hasDivider(actions);
    final bool hasCheck = actions.any((action) => action.checked);
    return <Widget>[
      for (int i = 0; i < actions.length; i++) ...<Widget>[
        if (showDivider &&
            i > 0 &&
            actions[i].destructive &&
            !actions[i - 1].destructive)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Container(height: 1, color: hairlineColor(context)),
          ),
        _buildRow(context, actions[i], reserveCheckSlot: hasCheck),
      ],
    ];
  }

  Widget _buildRow(
    BuildContext context,
    MenuAction action, {
    required bool reserveCheckSlot,
  }) {
    final Color fg = !action.enabled
        ? hintTextColor(context)
        : action.destructive
        ? dangerColor(context)
        : action.checked
        ? accentTextColor(context)
        : bodyTextColor(context);
    return MergeSemantics(
      child: Semantics(
        checked: action.checked,
        enabled: action.enabled,
        child: Button(
          key: ValueKey('mobile-sheet-item-${action.id}'),
          onPressed: action.enabled ? () => _activate(action) : null,
          style: borderlessRowStyle(
            padding: EdgeInsets.zero,
            background: menuSurfaceColor(context),
            hoverBackground: hoverSurfaceColor(context),
            foreground: fg,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: <Widget>[
                  if (action.checked || reserveCheckSlot) ...<Widget>[
                    SizedBox(
                      width: 22,
                      child: action.checked
                          ? Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Icon(
                                FluentIcons.check_mark,
                                size: 14,
                                color: action.enabled
                                    ? accentTextColor(context)
                                    : hintTextColor(context),
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Expanded(
                    child: Text(
                      action.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.start,
                      style: TextStyle(fontSize: 15, height: 1.25, color: fg),
                    ),
                  ),
                  if (action.hasChildren) ...<Widget>[
                    const SizedBox(width: 8),
                    Icon(
                      FluentIcons.chevron_right,
                      size: 12,
                      color: action.enabled
                          ? mutedTextColor(context)
                          : hintTextColor(context),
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
}

class _ContextRoute extends PopupRoute<String> {
  _ContextRoute({
    required this.position,
    required this.actions,
    required this.keyboardInvoked,
  });
  final Offset position;
  final List<MenuAction> actions;
  final bool keyboardInvoked;

  @override
  Color get barrierColor => Colors.transparent;
  @override
  bool get barrierDismissible => true;
  @override
  String get barrierLabel => '关闭菜单';
  @override
  Duration get transitionDuration => Duration.zero;
  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => _MenuTree(
    key: const ValueKey('context-menu-tree'),
    origin: position,
    actions: actions,
    keyboardInvoked: keyboardInvoked,
  );
}

class _MenuLevel {
  _MenuLevel(this.actions, {this.anchor, int initialSelection = -1})
    : selected = initialSelection,
      rowKeys = List.generate(actions.length, (_) => GlobalKey());

  final List<MenuAction> actions;
  final GlobalKey? anchor;
  final List<GlobalKey> rowKeys;
  int selected;
}

class _MenuTree extends StatefulWidget {
  const _MenuTree({
    super.key,
    required this.origin,
    required this.actions,
    required this.keyboardInvoked,
  });
  final Offset origin;
  final List<MenuAction> actions;
  final bool keyboardInvoked;

  @override
  State<_MenuTree> createState() => _MenuTreeState();
}

class _MenuTreeState extends State<_MenuTree> {
  static const Duration _hoverDelay = Duration(milliseconds: 240);
  static const double _dividerHeight = 7;

  final FocusNode _focus = FocusNode(debugLabel: 'App context menu');
  final List<ScrollController> _scrolls = [];
  final List<_MenuLevel> _levels = [];
  Timer? _hoverTimer;
  bool _keyboardFocus = false;

  @override
  void initState() {
    super.initState();
    _keyboardFocus = widget.keyboardInvoked;
    _levels.add(
      _MenuLevel(
        widget.actions,
        initialSelection: _firstEnabled(widget.actions),
      ),
    );
    _scrolls.add(ScrollController());
  }

  @override
  void dispose() {
    _hoverTimer?.cancel();
    for (final scroll in _scrolls) {
      scroll.dispose();
    }
    _focus.dispose();
    super.dispose();
  }

  int _firstEnabled(List<MenuAction> actions) =>
      actions.indexWhere((action) => action.enabled);

  /// Drops every level deeper than [keep] and disposes its scroll controller.
  void _popLevelsAfter(int keep) {
    while (_levels.length > keep) {
      _levels.removeLast();
      _scrolls.removeLast().dispose();
    }
  }

  /// Danger rows get a separator only when they mix with normal rows.
  static bool _hasDivider(List<MenuAction> actions) =>
      actions.any((action) => action.destructive) &&
      actions.any((action) => !action.destructive);

  void _setKeyboardMode() {
    if (!_keyboardFocus) setState(() => _keyboardFocus = true);
  }

  void _step(int delta) {
    final level = _levels.last;
    final actions = level.actions;
    if (actions.isEmpty || !actions.any((action) => action.enabled)) return;
    var index = level.selected;
    if (index < 0) index = delta > 0 ? -1 : 0;
    for (int count = 0; count < actions.length; count++) {
      index = (index + delta) % actions.length;
      if (index < 0) index += actions.length;
      if (actions[index].enabled) break;
    }
    setState(() {
      _keyboardFocus = true;
      level.selected = index;
    });
    final scroll = _scrolls.last;
    if (scroll.hasClients) {
      final rowHeight = appMenuRowHeight(context);
      final target =
          (index * rowHeight -
                  (scroll.position.viewportDimension - rowHeight) / 2)
              .clamp(0.0, scroll.position.maxScrollExtent);
      scroll.jumpTo(target);
    }
  }

  void _openSubmenu(int levelIndex, int actionIndex) {
    final action = _levels[levelIndex].actions[actionIndex];
    if (!action.hasChildren) return;
    _hoverTimer?.cancel();
    final next = _MenuLevel(
      action.children!,
      anchor: _levels[levelIndex].rowKeys[actionIndex],
      initialSelection: _firstEnabled(action.children!),
    );
    setState(() {
      _popLevelsAfter(levelIndex + 1);
      _levels.add(next);
      _scrolls.add(ScrollController());
    });
  }

  void _hoverRow(int levelIndex, int actionIndex) {
    final action = _levels[levelIndex].actions[actionIndex];
    _hoverTimer?.cancel();
    setState(() {
      _keyboardFocus = false;
      _levels[levelIndex].selected = actionIndex;
      _popLevelsAfter(levelIndex + 1);
    });
    if (action.enabled && action.hasChildren) {
      _hoverTimer = Timer(_hoverDelay, () {
        if (mounted &&
            _levels.length > levelIndex &&
            _levels[levelIndex].selected == actionIndex) {
          _openSubmenu(levelIndex, actionIndex);
        }
      });
    }
  }

  void _activate(int levelIndex, int actionIndex) {
    final action = _levels[levelIndex].actions[actionIndex];
    if (!action.enabled) return;
    if (action.hasChildren) {
      _openSubmenu(levelIndex, actionIndex);
    } else {
      Navigator.of(context).pop(action.id);
    }
  }

  void _closeLevel() {
    if (_levels.length <= 1) {
      Navigator.of(context).pop();
      return;
    }
    _hoverTimer?.cancel();
    final anchor = _levels.last.anchor;
    setState(() {
      _popLevelsAfter(_levels.length - 1);
      final parent = _levels.last;
      final index = parent.rowKeys.indexOf(anchor!);
      if (index >= 0) parent.selected = index;
      _keyboardFocus = true;
    });
    _focus.requestFocus();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.arrowLeft) {
      _closeLevel();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.tab) {
      final backwards =
          key == LogicalKeyboardKey.arrowUp ||
          (key == LogicalKeyboardKey.tab &&
              HardwareKeyboard.instance.isShiftPressed);
      _step(backwards ? -1 : 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      final level = _levels.last;
      final selected = level.selected;
      if (selected >= 0 && level.actions[selected].enabled) {
        _setKeyboardMode();
        _openSubmenu(_levels.length - 1, selected);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space) {
      final level = _levels.last;
      if (level.selected >= 0) {
        _setKeyboardMode();
        _activate(_levels.length - 1, level.selected);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  double _heightFor(
    BuildContext context,
    List<MenuAction> actions,
    double maxHeight,
  ) {
    // AppMenuSurface 上下内边距 + 上下各 1px 发丝描边。
    var height =
        actions.length * appMenuRowHeight(context) +
        (kAppMenuSurfacePadding * 2 + 2.0);
    if (_hasDivider(actions)) height += _dividerHeight;
    return math.min(height, math.max(1, maxHeight - 16)).toDouble();
  }

  Rect _place({
    required Offset origin,
    required double width,
    required double height,
    required Size bounds,
    Rect? parent,
  }) {
    var left = origin.dx;
    if (left + width > bounds.width - 8 && parent != null) {
      left = parent.left - width - 2;
    }
    left = left.clamp(8.0, math.max(8.0, bounds.width - width - 8)).toDouble();
    final top = origin.dy
        .clamp(8.0, math.max(8.0, bounds.height - height - 8))
        .toDouble();
    return Rect.fromLTWH(left, top, width, height);
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focus,
    autofocus: true,
    onKeyEvent: _handleKey,
    child: Semantics(
      namesRoute: true,
      label: '上下文菜单',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bounds = Size(constraints.maxWidth, constraints.maxHeight);
          final positions = <Rect>[];
          for (var i = 0; i < _levels.length; i++) {
            final level = _levels[i];
            final width = measureAppMenuWidth(
              context,
              level.actions.map(
                (action) => (
                  label: action.label,
                  shortcut: null,
                  checked: action.checked,
                  hasChildren: action.hasChildren,
                ),
              ),
              maxAvailableWidth: bounds.width - 16,
            );
            final height = _heightFor(context, level.actions, bounds.height);
            Offset origin;
            Rect? parent;
            if (i == 0) {
              origin = widget.origin;
            } else {
              parent = positions[i - 1];
              final anchorContext = level.anchor?.currentContext;
              final anchorBox = anchorContext?.findRenderObject();
              final anchor = anchorBox is RenderBox && anchorBox.attached
                  ? anchorBox.localToGlobal(Offset.zero)
                  : Offset(parent.right, parent.top);
              origin = Offset(parent.right + 2, anchor.dy);
            }
            positions.add(
              _place(
                origin: origin,
                width: width,
                height: height,
                bounds: bounds,
                parent: parent,
              ),
            );
          }
          return Stack(
            clipBehavior: Clip.none,
            children: [
              for (
                var levelIndex = 0;
                levelIndex < _levels.length;
                levelIndex++
              )
                Positioned.fromRect(
                  rect: positions[levelIndex],
                  child: _buildPanel(levelIndex),
                ),
            ],
          );
        },
      ),
    ),
  );

  Widget _buildPanel(int levelIndex) {
    final level = _levels[levelIndex];
    final levelKey = levelIndex == 0
        ? const ValueKey('context-menu')
        : ValueKey('context-submenu-$levelIndex');
    return AppMenuSurface(
      child: Container(
        key: levelKey,
        // 空 BoxDecoration 是测试契约：menu_revision_test 断言此 Container
        // 的 decoration.border 为 null（无描边），勿删。
        decoration: const BoxDecoration(),
        child: ListView(
          controller: _scrolls[levelIndex],
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          children: _panelRows(levelIndex, level),
        ),
      ),
    );
  }

  List<Widget> _panelRows(int levelIndex, _MenuLevel level) {
    final actions = level.actions;
    final rowHeight = appMenuRowHeight(context);
    final showDivider = _hasDivider(actions);
    final hasCheck = actions.any((action) => action.checked);
    final hasSubmenu = actions.any((action) => action.hasChildren);
    return <Widget>[
      for (var i = 0; i < actions.length; i++) ...[
        if (showDivider &&
            i > 0 &&
            actions[i].destructive &&
            !actions[i - 1].destructive)
          SizedBox(
            height: _dividerHeight,
            child: Center(
              child: Container(
                height: 1,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                color: hairlineColor(context),
              ),
            ),
          ),
        SizedBox(
          key: level.rowKeys[i],
          height: rowHeight,
          child: MouseRegion(
            onEnter: (e) {
              if (isRealMousePointer(e)) _hoverRow(levelIndex, i);
            },
            child: AppMenuItem(
              label: actions[i].label,
              onPressed: actions[i].enabled
                  ? () => _activate(levelIndex, i)
                  : null,
              checked: actions[i].checked,
              hasChildren: actions[i].hasChildren,
              reserveCheckSlot: hasCheck,
              reserveChevronSlot: hasSubmenu,
              selected: _keyboardFocus && level.selected == i,
              keyboardFocused: _keyboardFocus && level.selected == i,
              destructive: actions[i].destructive,
            ),
          ),
        ),
      ],
    ];
  }
}
