import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';

import 'page_frame.dart';
import 'theme/tokens.dart';

const Duration kAutoDismissNoticeDuration = Duration(seconds: 5);

/// 应用统一底部单列通知条目。
class AppNoticeEntry {
  const AppNoticeEntry({
    required this.id,
    required this.title,
    required this.severity,
    required this.autoDismiss,
    required this.dismissible,
    this.slot,
    this.barKey,
    this.content,
    this.action,
    this.onDismiss,
  });

  final String id;
  final String? slot;
  final Key? barKey;
  final String title;
  final String? content;
  final InfoBarSeverity severity;
  final Widget? action;
  final bool autoDismiss;
  final bool dismissible;
  final VoidCallback? onDismiss;
}

/// 统一管理底部通知栈与非确认类通知的 5 秒自动消除。
class AppNoticeController extends ChangeNotifier {
  final List<AppNoticeEntry> _entries = <AppNoticeEntry>[];
  final Map<String, Timer> _timers = <String, Timer>{};
  int _nextId = 0;
  bool _disposed = false;

  List<AppNoticeEntry> get entries =>
      List<AppNoticeEntry>.unmodifiable(_entries);

  String show({
    String? slot,
    Key? barKey,
    required String title,
    String? content,
    InfoBarSeverity severity = InfoBarSeverity.info,
    Widget? action,
    bool autoDismiss = true,
    Duration duration = kAutoDismissNoticeDuration,
    bool dismissible = true,
    VoidCallback? onDismiss,
  }) {
    if (_disposed) return '';
    final String id = 'notice-${++_nextId}';
    final AppNoticeEntry entry = AppNoticeEntry(
      id: id,
      slot: slot,
      barKey: barKey,
      title: title,
      content: content,
      severity: severity,
      action: action,
      autoDismiss: autoDismiss,
      dismissible: dismissible,
      onDismiss: onDismiss,
    );

    if (slot != null) {
      final int existing = _entries.indexWhere(
        (AppNoticeEntry item) => item.slot == slot,
      );
      if (existing >= 0) {
        _timers.remove(_entries[existing].id)?.cancel();
        _entries[existing] = entry;
      } else {
        _entries.add(entry);
      }
    } else {
      _entries.add(entry);
    }

    if (autoDismiss) {
      _timers[id] = Timer(duration, () => dismiss(id, invokeCallback: true));
    }
    notifyListeners();
    return id;
  }

  void dismiss(String id, {bool invokeCallback = true}) {
    _timers.remove(id)?.cancel();
    if (_disposed) return;
    final int index = _entries.indexWhere(
      (AppNoticeEntry item) => item.id == id,
    );
    if (index < 0) return;
    final AppNoticeEntry removed = _entries.removeAt(index);
    notifyListeners();
    if (invokeCallback) {
      removed.onDismiss?.call();
    }
  }

  void dismissSlot(String slot, {bool invokeCallback = false}) {
    if (_disposed) return;
    final List<AppNoticeEntry> removed = <AppNoticeEntry>[];
    _entries.removeWhere((AppNoticeEntry item) {
      if (item.slot != slot) return false;
      _timers.remove(item.id)?.cancel();
      removed.add(item);
      return true;
    });
    if (removed.isEmpty) return;
    notifyListeners();
    if (invokeCallback) {
      for (final AppNoticeEntry entry in removed) {
        entry.onDismiss?.call();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final Timer timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    _entries.clear();
    super.dispose();
  }
}

class AppNoticeScope extends InheritedNotifier<AppNoticeController> {
  const AppNoticeScope({
    super.key,
    required AppNoticeController super.notifier,
    required super.child,
  });

  static AppNoticeController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppNoticeScope>()?.notifier;

  static AppNoticeController? readOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppNoticeScope>()?.notifier;
}

/// 将应用内全部通知汇聚到主窗口下边沿上方的单一垂直列。
class AppNoticeHost extends StatelessWidget {
  const AppNoticeHost({
    super.key,
    required this.controller,
    required this.child,
  });

  final AppNoticeController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final Widget layer = _AppNoticeLayer(controller: controller);
    return AppNoticeScope(
      notifier: controller,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          child,
          if (Overlay.maybeOf(context) != null)
            layer
          else
            Overlay(
              initialEntries: <OverlayEntry>[
                OverlayEntry(builder: (BuildContext _) => layer),
              ],
            ),
        ],
      ),
    );
  }
}

class _AppNoticeLayer extends StatelessWidget {
  const _AppNoticeLayer({required this.controller});

  final AppNoticeController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, _) {
        final List<AppNoticeEntry> entries = controller.entries;
        if (entries.isEmpty) return const SizedBox.shrink();
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, kPageFrameInset + 12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                key: const ValueKey('app-notice-layer'),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (int i = 0; i < entries.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(height: 8),
                    _NoticeCard(
                      entry: entries[i],
                      onClose: entries[i].dismissible
                          ? () => controller.dismiss(entries[i].id)
                          : null,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.entry, required this.onClose});

  final AppNoticeEntry entry;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: menuSurfaceColor(context),
        borderRadius: BorderRadius.circular(6),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: InfoBar(
        key: entry.barKey,
        title: Text(entry.title),
        content: entry.content == null ? null : Text(entry.content!),
        severity: entry.severity,
        action: entry.action,
        onClose: onClose,
      ),
    );
  }
}

/// 优先复用外层 [AppNoticeScope]；独立页面测试无宿主时就地兜底一个单列通知层。
class AppNoticeBoundary extends StatefulWidget {
  const AppNoticeBoundary({super.key, required this.child});

  final Widget child;

  @override
  State<AppNoticeBoundary> createState() => _AppNoticeBoundaryState();
}

class _AppNoticeBoundaryState extends State<AppNoticeBoundary> {
  AppNoticeController? _fallback;

  @override
  void dispose() {
    _fallback?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppNoticeScope.maybeOf(context) != null) {
      return widget.child;
    }
    _fallback ??= AppNoticeController();
    return AppNoticeHost(controller: _fallback!, child: widget.child);
  }
}

String? showAppNotice(
  BuildContext context, {
  String? slot,
  Key? barKey,
  required String title,
  String? content,
  InfoBarSeverity severity = InfoBarSeverity.info,
  Widget? action,
  bool autoDismiss = true,
  Duration duration = kAutoDismissNoticeDuration,
  bool dismissible = true,
  VoidCallback? onDismiss,
}) {
  return AppNoticeScope.maybeOf(context)?.show(
    slot: slot,
    barKey: barKey,
    title: title,
    content: content,
    severity: severity,
    action: action,
    autoDismiss: autoDismiss,
    duration: duration,
    dismissible: dismissible,
    onDismiss: onDismiss,
  );
}

void dismissAppNoticeSlot(BuildContext context, String slot) {
  AppNoticeScope.maybeOf(context)?.dismissSlot(slot);
}
