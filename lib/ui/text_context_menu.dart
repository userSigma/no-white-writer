import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/i18n/i18n.dart';
import 'menu_surface.dart';

/// Keep Flutter's editing callbacks and anchors, but share the app's menu surface.
Widget buildAppTextContextMenu(
  BuildContext context,
  EditableTextState editableTextState,
) => AppTextContextMenu(editableTextState: editableTextState);

class AppTextContextMenu extends StatefulWidget {
  const AppTextContextMenu({super.key, required this.editableTextState});

  final EditableTextState editableTextState;

  @override
  State<AppTextContextMenu> createState() => _AppTextContextMenuState();
}

class _AppTextContextMenuState extends State<AppTextContextMenu> {
  final ScrollController _scroll = ScrollController();
  int _selected = -1;
  bool _keyboard = false;

  List<ContextMenuButtonItem> get _items =>
      widget.editableTextState.contextMenuButtonItems;

  @override
  void initState() {
    super.initState();
    // TextBox rebuilds its focus attachment when focus changes. Moving primary
    // focus into its overlay would repeatedly detach / reattach the field and
    // lose the selection. Handle menu keys while leaving input focus intact.
    FocusManager.instance.addEarlyKeyEventHandler(_handleKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_handleKey);
    _scroll.dispose();
    super.dispose();
  }

  void _dismiss() {
    final editable = widget.editableTextState;
    editable.hideToolbar();
    if (editable.mounted) editable.widget.focusNode.requestFocus();
  }

  void _step(int direction) {
    final items = _items;
    if (items.isEmpty) return;
    setState(() {
      _keyboard = true;
      _selected = _selected < 0
          ? (direction > 0 ? 0 : items.length - 1)
          : (_selected + direction + items.length) % items.length;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final itemContext = _itemKeys[_selected]?.currentContext;
      if (itemContext != null) {
        Scrollable.ensureVisible(
          itemContext,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }

  final Map<int, GlobalKey> _itemKeys = <int, GlobalKey>{};

  KeyEventResult _handleKey(KeyEvent event) {
    if (!mounted || !widget.editableTextState.mounted) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _dismiss();
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _step(1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _step(-1);
    } else if (key == LogicalKeyboardKey.tab) {
      _step(HardwareKeyboard.instance.isShiftPressed ? -1 : 1);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.space) {
      final items = _items;
      if (_selected >= 0 && _selected < items.length) {
        items[_selected].onPressed?.call();
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  String _label(BuildContext context, ContextMenuButtonItem item) {
    if (item.label != null) return item.label!;
    final key = switch (item.type) {
      ContextMenuButtonType.cut => 'text.cut',
      ContextMenuButtonType.copy => 'text.copy',
      ContextMenuButtonType.paste => 'text.paste',
      ContextMenuButtonType.selectAll => 'text.selectAll',
      ContextMenuButtonType.delete => 'common.delete',
      _ => null,
    };
    return key == null ? item.type.name : t(context, key);
  }

  String? _shortcut(ContextMenuButtonType type) {
    final key = switch (type) {
      ContextMenuButtonType.cut => 'X',
      ContextMenuButtonType.copy => 'C',
      ContextMenuButtonType.paste => 'V',
      ContextMenuButtonType.selectAll => 'A',
      _ => null,
    };
    if (key == null) return null;
    return '${defaultTargetPlatform == TargetPlatform.macOS ? '⌘' : 'Ctrl+'}$key';
  }

  @override
  Widget build(BuildContext context) {
    final editable = widget.editableTextState;
    return ValueListenableBuilder<ClipboardStatus>(
      valueListenable: editable.clipboardStatus,
      builder: (context, clipboard, child) {
        final items = _items;
        if (items.isEmpty) return const SizedBox.shrink();
        return LayoutBuilder(
          key: const ValueKey('text-context-menu'),
          builder: (context, constraints) {
            const inset = 8.0;
            final anchor = editable.contextMenuAnchors.primaryAnchor;
            final menuWidth = measureAppMenuWidth(
              context,
              items.map(
                (item) => (
                  label: _label(context, item),
                  shortcut: _shortcut(item.type),
                  checked: false,
                  hasChildren: false,
                ),
              ),
              maxAvailableWidth: constraints.maxWidth - inset * 2,
            );
            final menuHeight = math.max(1.0, constraints.maxHeight - inset * 2);
            return Padding(
              padding: const EdgeInsets.all(inset),
              child: CustomSingleChildLayout(
                delegate: DesktopTextSelectionToolbarLayoutDelegate(
                  anchor: Offset(
                    math.max(0, anchor.dx - inset),
                    math.max(0, anchor.dy - inset),
                  ),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: menuWidth,
                    maxHeight: menuHeight,
                  ),
                  child: SizedBox(
                    width: menuWidth,
                    child: AppMenuSurface(
                      child: SingleChildScrollView(
                        controller: _scroll,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            for (int i = 0; i < items.length; i++)
                              MouseRegion(
                                key: _itemKeys.putIfAbsent(i, GlobalKey.new),
                                onEnter: (_) => setState(() {
                                  _selected = i;
                                  _keyboard = false;
                                }),
                                child: AppMenuItem(
                                  key: ValueKey(
                                    'text-action-${items[i].type.name}',
                                  ),
                                  label: _label(context, items[i]),
                                  shortcut: _shortcut(items[i].type),
                                  selected: i == _selected,
                                  keyboardFocused: _keyboard && i == _selected,
                                  onPressed: items[i].onPressed,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
