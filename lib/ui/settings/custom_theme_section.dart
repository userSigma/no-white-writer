import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/models.dart';
import '../../state/settings_controller.dart';
import '../breakpoints.dart';
import '../context_menu.dart';
import '../context_menu_trigger.dart';
import '../input_mode.dart';
import '../menu_surface.dart';
import '../motion.dart';
import '../theme/tokens.dart';
import 'custom_theme_dialog.dart';
import 'settings_row.dart';

typedef SettingsNotice = void Function(String? text, {bool error});

class CustomThemeSection extends StatefulWidget {
  const CustomThemeSection({
    super.key,
    required this.settings,
    required this.blocked,
    required this.onModalChanged,
    required this.notice,
  });

  final SettingsController settings;
  final bool blocked;
  final ValueChanged<bool> onModalChanged;
  final SettingsNotice notice;

  @override
  State<CustomThemeSection> createState() => _CustomThemeSectionState();
}

class _CustomThemeSectionState extends State<CustomThemeSection> {
  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_refresh);
  }

  @override
  void didUpdateWidget(CustomThemeSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings) {
      oldWidget.settings.removeListener(_refresh);
      widget.settings.addListener(_refresh);
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<T?> _showThemeDialog<T>(Widget dialog) async {
    widget.onModalChanged(true);
    try {
      return await showDialog<T>(context: context, builder: (_) => dialog);
    } finally {
      widget.onModalChanged(false);
    }
  }

  void _limitNotice() {
    widget.notice(
      t(context, 'settings.theme.limitReached', {
        'limit': '${SettingsController.customThemeLimit}',
      }),
      error: true,
    );
  }

  Future<void> _createCustomTheme() async {
    if (widget.settings.settings.customThemes.length >=
        SettingsController.customThemeLimit) {
      _limitNotice();
      return;
    }
    final CustomThemeDraft? draft = await _showThemeDialog<CustomThemeDraft>(
      const CustomThemeDialog(),
    );
    if (draft == null || !mounted) return;
    final CustomTheme? created = widget.settings.addCustomTheme(
      background: draft.background,
      accent: draft.accent,
      name: draft.name,
    );
    if (created == null) {
      _limitNotice();
      return;
    }
    widget.settings.setThemeMode('custom:${created.id}');
    widget.notice(t(context, 'settings.theme.created', {'name': created.name}));
  }

  Future<void> _editCustomTheme(CustomTheme theme) async {
    final CustomThemeDraft? draft = await _showThemeDialog<CustomThemeDraft>(
      CustomThemeDialog(initialTheme: theme),
    );
    if (draft == null || !mounted) return;
    if (!widget.settings.updateCustomTheme(
      theme.id,
      background: draft.background,
      accent: draft.accent,
      name: draft.name,
    )) {
      widget.notice(t(context, 'settings.theme.rename.failed'), error: true);
      return;
    }
    widget.notice(
      t(context, 'settings.theme.updated', {'name': draft.name.trim()}),
    );
  }

  Future<void> _openCustomThemeMenu(CustomTheme theme, Offset position) async {
    widget.onModalChanged(true);
    String? choice;
    try {
      choice = await showContextMenu(context, position, <MenuAction>[
        MenuAction('edit', t(context, 'common.edit')),
        MenuAction('delete', t(context, 'common.delete'), destructive: true),
      ]);
    } finally {
      widget.onModalChanged(false);
    }
    if (!mounted || choice == null) return;
    if (choice == 'edit') {
      await _editCustomTheme(theme);
    } else if (choice == 'delete') {
      await _deleteCustomTheme(theme);
    }
  }

  Future<void> _deleteCustomTheme(CustomTheme theme) async {
    final bool? ok = await _showThemeDialog<bool>(
      ContentDialog(
        title: Text(t(context, 'settings.theme.delete', {'name': theme.name})),
        content: Text(t(context, 'settings.theme.delete.confirm.body')),
        actions: <Widget>[
          Button(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t(context, 'common.cancel')),
          ),
          FilledButton(
            style: dangerFilledButtonStyle(),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(t(context, 'common.delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    widget.settings.deleteCustomTheme(theme.id);
  }

  void _selectMode(String mode) {
    if (!widget.blocked) widget.settings.setThemeMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings.settings;
    final systemPreview = AppThemeData.builtinFor(
      MediaQuery.platformBrightnessOf(context),
    );
    return SettingsRow(
      label: t(context, 'settings.theme'),
      stacked: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double cardWidth = math.min(132.0, constraints.maxWidth);
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              _ThemeSwatchCard(
                key: const ValueKey('theme-card-system'),
                width: cardWidth,
                label: t(context, 'settings.theme.system'),
                preview: systemPreview,
                selected: settings.themeMode == 'system',
                onTap: widget.blocked ? null : () => _selectMode('system'),
              ),
              _ThemeSwatchCard(
                key: const ValueKey('theme-card-light'),
                width: cardWidth,
                label: t(context, 'settings.theme.light'),
                preview: AppThemeData.light,
                selected: settings.themeMode == 'light',
                onTap: widget.blocked ? null : () => _selectMode('light'),
              ),
              _ThemeSwatchCard(
                key: const ValueKey('theme-card-dark'),
                width: cardWidth,
                label: t(context, 'settings.theme.dark'),
                preview: AppThemeData.dark,
                selected: settings.themeMode == 'dark',
                onTap: widget.blocked ? null : () => _selectMode('dark'),
              ),
              for (final CustomTheme theme in settings.customThemes)
                _ThemeSwatchCard(
                  key: ValueKey('theme-card-custom-${theme.id}'),
                  width: cardWidth,
                  label: theme.name,
                  preview: AppThemeData.fromCustom(theme),
                  selected: settings.themeMode == 'custom:${theme.id}',
                  onTap: widget.blocked
                      ? null
                      : () => _selectMode('custom:${theme.id}'),
                  customId: theme.id,
                  onMenu: widget.blocked
                      ? null
                      : (Offset position) =>
                            unawaited(_openCustomThemeMenu(theme, position)),
                ),
              if (settings.customThemes.length <
                  SettingsController.customThemeLimit)
                _CreateThemeCard(
                  key: const ValueKey('settings-theme-create'),
                  width: cardWidth,
                  label: t(context, 'settings.theme.newCustom'),
                  onTap: widget.blocked
                      ? null
                      : () => unawaited(_createCustomTheme()),
                ),
            ],
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    widget.settings.removeListener(_refresh);
    super.dispose();
  }
}

class _SwatchCardShell extends StatefulWidget {
  const _SwatchCardShell({
    required this.width,
    required this.idleColor,
    required this.onActivate,
    required this.builder,
    this.onSecondaryActivate,
    this.selected = false,
    this.padding = const EdgeInsets.all(6),
  });

  final double width;
  final Color idleColor;
  final VoidCallback? onActivate;
  final ValueChanged<Offset>? onSecondaryActivate;
  final bool selected;
  final EdgeInsetsGeometry padding;
  final Widget Function(BuildContext context, bool hovered, bool focused)
  builder;

  @override
  State<_SwatchCardShell> createState() => _SwatchCardShellState();
}

class _SwatchCardShellState extends State<_SwatchCardShell> {
  final FocusNode _focusNode = FocusNode();
  bool _hovered = false;
  bool _focused = false;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onActivate != null;
    final bool emphasized = widget.selected || _focused;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: FocusableActionDetector(
        focusNode: _focusNode,
        enabled: enabled,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onActivate?.call();
              return null;
            },
          ),
        },
        onShowHoverHighlight: (value) {
          if (_hovered != value) setState(() => _hovered = value);
        },
        onFocusChange: (value) {
          if (_focused != value) setState(() => _focused = value);
        },
        child: _wrapPointerActivation(
          enabled: enabled,
          child: SizedBox(
            width: widget.width,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 74),
              child: AnimatedContainer(
                duration: reducedMotion(context, motionFast),
                padding: widget.padding,
                decoration: BoxDecoration(
                  color: widget.selected
                      ? activeSurfaceColor(context)
                      : (_hovered
                            ? hoverSurfaceColor(context)
                            : widget.idleColor),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: emphasized
                        ? accentColor(context)
                        : hairlineColor(context),
                    width: emphasized ? 1.5 : 1,
                  ),
                ),
                child: widget.builder(context, _hovered, _focused),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _wrapPointerActivation({
    required bool enabled,
    required Widget child,
  }) {
    final ValueChanged<Offset>? onSecondary = widget.onSecondaryActivate;
    if (onSecondary != null) {
      return ContextMenuTrigger(
        enabled: enabled,
        excludeFromSemantics: true,
        onTap: widget.onActivate,
        onOpen: onSecondary,
        child: child,
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: widget.onActivate,
      child: child,
    );
  }
}

class _ThemeSwatchCard extends StatelessWidget {
  const _ThemeSwatchCard({
    super.key,
    required this.width,
    required this.label,
    required this.preview,
    required this.selected,
    required this.onTap,
    this.customId,
    this.onMenu,
  });

  final double width;
  final String label;
  final AppThemeData preview;
  final bool selected;
  final VoidCallback? onTap;
  final String? customId;
  final ValueChanged<Offset>? onMenu;

  @override
  Widget build(BuildContext context) {
    final bool isCustom = customId != null;
    final labelText = Text(
      label,
      softWrap: true,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.normal,
        color: selected ? accentTextColor(context) : bodyTextColor(context),
      ),
    );
    return _SwatchCardShell(
      width: width,
      idleColor: cardSurfaceColor(context),
      selected: selected,
      onActivate: onTap,
      onSecondaryActivate: isCustom ? onMenu : null,
      builder: (context, hovered, focused) {
        final bool actionsFull =
            hovered ||
            focused ||
            selected ||
            !Breakpoints.isLarge(context) ||
            InputModeScope.isTouchOf(context);
        if (!isCustom) {
          return Semantics(
            button: true,
            selected: selected,
            label: label,
            container: true,
            onTap: onTap,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _SwatchPreviewStrip(preview: preview),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    Expanded(child: labelText),
                    if (selected)
                      Icon(
                        FluentIcons.check_mark,
                        size: 10,
                        color: accentTextColor(context),
                      ),
                  ],
                ),
              ],
            ),
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              button: true,
              selected: selected,
              label: label,
              container: true,
              onTap: onTap,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _SwatchPreviewStrip(preview: preview),
                  const SizedBox(height: 6),
                ],
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(child: ExcludeSemantics(child: labelText)),
                const SizedBox(width: 4),
                AnimatedOpacity(
                  duration: reducedMotion(context, motionFast),
                  opacity: actionsFull ? 1 : 0.65,
                  child: Builder(
                    builder: (BuildContext buttonContext) => Tooltip(
                      message: t(context, 'settings.theme.more'),
                      triggerMode: TooltipTriggerMode.manual,
                      child: SizedBox(
                        width: 20,
                        height: 18,
                        child: IconButton(
                          key: ValueKey('custom-theme-menu-$customId'),
                          icon: Icon(
                            FluentIcons.more,
                            size: 12,
                            color: mutedTextColor(context),
                          ),
                          style: const ButtonStyle(
                            padding: WidgetStatePropertyAll(EdgeInsets.zero),
                          ),
                          onPressed: onMenu == null
                              ? null
                              : () {
                                  final RenderBox box =
                                      buttonContext.findRenderObject()!
                                          as RenderBox;
                                  onMenu!(
                                    box.localToGlobal(
                                      Offset(0, box.size.height),
                                    ),
                                  );
                                },
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _SwatchPreviewStrip extends StatelessWidget {
  const _SwatchPreviewStrip({required this.preview});

  final AppThemeData preview;

  @override
  Widget build(BuildContext context) => Container(
    height: 34,
    decoration: BoxDecoration(
      color: preview.background,
      borderRadius: BorderRadius.circular(5),
      border: Border.all(color: preview.hairline),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          height: 8,
          color: preview.troughSurface,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          alignment: AlignmentDirectional.centerEnd,
          child: Container(
            width: 4,
            height: 4,
            decoration: BoxDecoration(
              color: preview.accent,
              shape: BoxShape.circle,
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Container(
                        height: 3,
                        width: 34,
                        decoration: BoxDecoration(
                          color: preview.bodyText.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(1.5),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        height: 2.5,
                        width: 22,
                        decoration: BoxDecoration(
                          color: preview.mutedText.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(1.5),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: preview.accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _CreateThemeCard extends StatelessWidget {
  const _CreateThemeCard({
    super.key,
    required this.width,
    required this.label,
    required this.onTap,
  });

  final double width;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => _SwatchCardShell(
    width: width,
    idleColor: Colors.transparent,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    onActivate: onTap,
    builder: (context, hovered, focused) => Semantics(
      button: true,
      label: label,
      container: true,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(FluentIcons.add, size: 14, color: mutedTextColor(context)),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            softWrap: true,
            style: TextStyle(fontSize: 11.5, color: mutedTextColor(context)),
          ),
        ],
      ),
    ),
  );
}
