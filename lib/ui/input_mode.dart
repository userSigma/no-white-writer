import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Returns true for genuine mouse pointer events (excluding touch-synthesized mouse moves).
bool isRealMousePointer(PointerEvent event) =>
    event.kind == PointerDeviceKind.mouse && !event.synthesized;

/// Tracks whether the active interaction mode is touch/stylus (Windows tablet mode)
/// vs mouse/keyboard.
class InputModeScope extends InheritedWidget {
  const InputModeScope({
    super.key,
    required this.isTouch,
    required super.child,
  });

  final bool isTouch;

  /// Returns whether touch mode is currently active, defaulting to false if no
  /// [InputModeScope] ancestor is present.
  static bool isTouchOf(BuildContext context) {
    final InputModeScope? scope = context
        .dependOnInheritedWidgetOfExactType<InputModeScope>();
    return scope?.isTouch ?? false;
  }

  @override
  bool updateShouldNotify(InputModeScope oldWidget) =>
      isTouch != oldWidget.isTouch;
}

/// Top-level listener that switches between mouse and touch modes from real
/// pointer events, ignoring synthetic mouse hover immediately after touch.
class InputModeHost extends StatefulWidget {
  const InputModeHost({
    super.key,
    required this.child,
    this.initialTouch = false,
    this.mouseCooldown = const Duration(milliseconds: 400),
    this.now,
  });

  final Widget child;
  final bool initialTouch;
  final Duration mouseCooldown;
  final DateTime Function()? now;

  @override
  State<InputModeHost> createState() => _InputModeHostState();
}

class _InputModeHostState extends State<InputModeHost> {
  late bool _isTouch = widget.initialTouch;
  DateTime? _lastTouchAt;

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  void _setTouch(bool value) {
    if (_isTouch != value) {
      setState(() => _isTouch = value);
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    final PointerDeviceKind kind = event.kind;
    if (kind == PointerDeviceKind.touch ||
        kind == PointerDeviceKind.stylus ||
        kind == PointerDeviceKind.invertedStylus) {
      _lastTouchAt = _now();
      _setTouch(true);
    } else if (isRealMousePointer(event)) {
      _setTouch(false);
    }
  }

  void _onPointerHover(PointerHoverEvent event) {
    if (!isRealMousePointer(event)) return;
    final DateTime? lastTouch = _lastTouchAt;
    if (lastTouch == null ||
        _now().difference(lastTouch) >= widget.mouseCooldown) {
      _setTouch(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerHover: _onPointerHover,
      child: InputModeScope(isTouch: _isTouch, child: widget.child),
    );
  }
}
