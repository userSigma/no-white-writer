import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import 'input_mode.dart';
import 'menu_surface.dart';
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
  return Navigator.of(context, rootNavigator: true).push<String>(
    _ContextRoute(
      position: position,
      actions: actions,
      keyboardInvoked: keyboardInvoked,
    ),
  );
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
