import 'package:flutter/widgets.dart';

/// Captures secondary-click and touch long-press context menu triggers with
/// opaque hit-testing and 500ms deduplication so Windows touch press-and-hold
/// never fires both a long-press and a synthesized right-click.
class ContextMenuTrigger extends StatefulWidget {
  const ContextMenuTrigger({
    super.key,
    required this.onOpen,
    required this.child,
    this.onTap,
    this.enabled = true,
    this.excludeFromSemantics = false,
    this.dedupeWindow = const Duration(milliseconds: 500),
    this.now,
  });

  final ValueChanged<Offset> onOpen;
  final VoidCallback? onTap;
  final bool enabled;
  final bool excludeFromSemantics;
  final Duration dedupeWindow;
  final DateTime Function()? now;
  final Widget child;

  @override
  State<ContextMenuTrigger> createState() => _ContextMenuTriggerState();
}

class _ContextMenuTriggerState extends State<ContextMenuTrigger> {
  DateTime? _lastOpenedAt;

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  void _trigger(Offset globalPosition) {
    if (!widget.enabled) return;
    final DateTime current = _now();
    final DateTime? last = _lastOpenedAt;
    if (last != null && current.difference(last) < widget.dedupeWindow) {
      return;
    }
    _lastOpenedAt = current;
    widget.onOpen(globalPosition);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: widget.excludeFromSemantics,
      onTap: widget.enabled ? widget.onTap : null,
      onSecondaryTapDown: widget.enabled
          ? (TapDownDetails d) => _trigger(d.globalPosition)
          : null,
      onLongPressStart: widget.enabled
          ? (LongPressStartDetails d) => _trigger(d.globalPosition)
          : null,
      child: widget.child,
    );
  }
}
