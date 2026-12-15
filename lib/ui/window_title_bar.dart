import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';

import '../core/platform/platform_services.dart';
import 'page_frame.dart';
import 'theme/tokens.dart';

const double windowTitleBarHeight = 40;
const double _buttonWidth = 46;

/// Keep one set of window buttons above Navigator's modal barriers. Page-local
/// bars reserve that space, so dialogs never make the native window unclosable.
class WindowFrame extends StatelessWidget {
  const WindowFrame({super.key, required this.platform, required this.child});
  final PlatformServices platform;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!platform.supportsCustomTitleBar) return child;
    return _HostedWindowControls(
      child: Overlay.wrap(
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            ValueListenableBuilder<DesktopWindowState>(
              valueListenable: platform.windowState,
              builder: (context, state, _) => state.fullScreen
                  ? const SizedBox.shrink()
                  : Positioned(
                      top: 0,
                      right: 0,
                      child: WindowControls(platform: platform),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HostedWindowControls extends InheritedWidget {
  const _HostedWindowControls({required super.child});
  @override
  bool updateShouldNotify(_HostedWindowControls oldWidget) => false;
}

/// Captures window drag and double-click maximize without stealing focus.
class WindowDragArea extends StatelessWidget {
  const WindowDragArea({
    super.key,
    required this.platform,
    required this.child,
  });

  final PlatformServices platform;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onPanStart: platform.supportsCustomTitleBar
        ? (_) => unawaited(platform.startWindowDrag())
        : null,
    onDoubleTap: platform.supportsCustomTitleBar
        ? () => unawaited(platform.toggleWindowMaximized())
        : null,
    child: child,
  );
}

/// Page navigation/actions/tabs are siblings of, never descendants of, the drag area.
class WindowTitleBar extends StatelessWidget {
  const WindowTitleBar({
    super.key,
    required this.platform,
    this.leading,
    this.tabs,
    this.actions,
    this.draggableLeading = false,
    this.bottomLineLeftInset = 0,
    this.bottomLineRightInset = 0,
  });

  final PlatformServices platform;
  final Widget? leading;
  final Widget? tabs;
  final Widget? actions;
  final bool draggableLeading;
  final double bottomLineLeftInset;
  final double bottomLineRightInset;

  @override
  Widget build(
    BuildContext context,
  ) => ValueListenableBuilder<DesktopWindowState>(
    valueListenable: platform.windowState,
    builder: (context, state, _) {
      if (platform.supportsCustomTitleBar && state.fullScreen) {
        return const SizedBox.shrink();
      }
      final hosted =
          context.dependOnInheritedWidgetOfExactType<_HostedWindowControls>() !=
          null;
      return SizedBox(
        key: const ValueKey('window-title-bar'),
        height: windowTitleBarHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: tabBarSurfaceColor(context)),
            Positioned(
              left: bottomLineLeftInset,
              right: bottomLineRightInset,
              bottom: 0,
              height: 1,
              child: ColoredBox(color: hairlineColor(context)),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (tabs != null)
                  Expanded(child: tabs!)
                else ...[
                  if (leading != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Center(
                        child: draggableLeading
                            ? WindowDragArea(
                                platform: platform,
                                child: leading!,
                              )
                            : leading!,
                      ),
                    ),
                  Expanded(
                    child: WindowDragArea(
                      key: const ValueKey('window-drag-area'),
                      platform: platform,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
                ?actions,
                if (actions != null) const SizedBox(width: 12),
                if (platform.supportsCustomTitleBar)
                  if (hosted)
                    const SizedBox(width: _buttonWidth * 3)
                  else
                    WindowControls(platform: platform),
              ],
            ),
          ],
        ),
      );
    },
  );
}

class WindowControls extends StatelessWidget {
  const WindowControls({super.key, required this.platform});
  final PlatformServices platform;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<DesktopWindowState>(
        valueListenable: platform.windowState,
        builder: (context, state, _) => SizedBox(
          width: _buttonWidth * 3,
          height: windowTitleBarHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 底部留 1px 给前景色发丝线，且最右端让位给 AppPageFrame 右上角圆弧衔接。
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                bottom: 1,
                child: ColoredBox(
                  color: tabBarSurfaceColor(context),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _button(
                        context,
                        'minimize',
                        '最小化',
                        FluentIcons.chrome_minimize,
                        platform.minimizeWindow,
                      ),
                      _button(
                        context,
                        'maximize',
                        state.maximized ? '还原' : '最大化',
                        state.maximized
                            ? FluentIcons.chrome_restore
                            : WindowsIcons.chrome_maximize,
                        platform.toggleWindowMaximized,
                      ),
                      _button(
                        context,
                        'close',
                        '关闭窗口',
                        FluentIcons.chrome_close,
                        platform.requestWindowClose,
                        danger: true,
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: kPageFrameInset + kPageFrameRadius,
                bottom: 0,
                height: 1,
                child: ColoredBox(color: hairlineColor(context)),
              ),
            ],
          ),
        ),
      );

  Widget _button(
    BuildContext context,
    String id,
    String label,
    IconData icon,
    Future<void> Function() action, {
    bool danger = false,
  }) => Tooltip(
    message: label,
    style: const TooltipThemeData(preferBelow: true),
    child: SizedBox(
      width: _buttonWidth,
      height: windowTitleBarHeight - 1,
      child: Semantics(
        label: label,
        button: true,
        child: Button(
          key: ValueKey('window-$id'),
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.isPressed) {
                return danger
                    ? AppColors.windowDangerPressed
                    : bodyTextColor(context).withValues(alpha: .12);
              }
              if (states.isHovered) {
                return danger
                    ? AppColors.windowDangerHover
                    : bodyTextColor(context).withValues(alpha: .07);
              }
              return (danger
                      ? AppColors.windowDangerHover
                      : bodyTextColor(context))
                  .withValues(alpha: 0);
            }),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => danger && (states.isHovered || states.isPressed)
                  ? Colors.white
                  : bodyTextColor(context),
            ),
          ),
          onPressed: () => unawaited(action()),
          child: Icon(icon, size: 10),
        ),
      ),
    ),
  );
}

/// Shared window branding using the bundled application logo.
class WindowBrand extends StatelessWidget {
  const WindowBrand({
    super.key,
    this.title = '不白写作',
    this.textColor,
    this.fontWeight = FontWeight.w600,
  });
  final String title;
  final Color? textColor;
  final FontWeight fontWeight;
  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey('window-brand'),
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/branding/app_icon.png',
          width: 22,
          height: 22,
          fit: BoxFit.contain,
        ),
        const SizedBox(width: 8),
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: fontWeight,
            color: textColor ?? bodyTextColor(context),
          ),
        ),
      ],
    ),
  );
}
