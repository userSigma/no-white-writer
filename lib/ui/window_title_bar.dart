import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';

import '../core/platform/platform_services.dart';
import 'theme/tokens.dart';

const double windowTitleBarHeight = 40;
const double _buttonWidth = 46;

/// Pass-through window shell hook; window controls are rendered inside
/// [WindowTitleBar] so Navigator modal barriers dim them uniformly and dialogs
/// are never occluded.
class WindowFrame extends StatelessWidget {
  const WindowFrame({super.key, required this.platform, required this.child});
  final PlatformServices platform;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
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
  });

  final PlatformServices platform;
  final Widget? leading;
  final Widget? tabs;
  final Widget? actions;
  final bool draggableLeading;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<DesktopWindowState>(
        valueListenable: platform.windowState,
        builder: (context, state, _) {
          if (platform.supportsCustomTitleBar && state.fullScreen) {
            return const SizedBox.shrink();
          }
          return SizedBox(
            key: const ValueKey('window-title-bar'),
            height: windowTitleBarHeight,
            child: ColoredBox(
              color: tabBarSurfaceColor(context),
              child: Row(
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
                    WindowControls(platform: platform),
                ],
              ),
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
      height: windowTitleBarHeight,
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
