import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/models.dart';
import '../../state/settings_controller.dart';
import '../breakpoints.dart';
import '../menu_surface.dart';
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

  Future<void> _renameCustomTheme(CustomTheme theme) async {
    final String? name = await _showThemeDialog<String>(
      RenameThemeDialog(initial: theme.name),
    );
    if (name == null || !mounted) return;
    if (!widget.settings.renameCustomTheme(theme.id, name)) {
      widget.notice(t(context, 'settings.theme.rename.failed'), error: true);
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
                  onRename: widget.blocked
                      ? null
                      : () => unawaited(_renameCustomTheme(theme)),
                  onDelete: widget.blocked
                      ? null
                      : () => unawaited(_deleteCustomTheme(theme)),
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

class _ThemeSwatchCard extends StatefulWidget {
  const _ThemeSwatchCard({
    super.key,
    required this.width,
    required this.label,
    required this.preview,
    required this.selected,
    required this.onTap,
    this.customId,
    this.onRename,
    this.onDelete,
  });

  final double width;
  final String label;
  final AppThemeData preview;
  final bool selected;
  final VoidCallback? onTap;
  final String? customId;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;

  @override
  State<_ThemeSwatchCard> createState() => _ThemeSwatchCardState();
}

class _ThemeSwatchCardState extends State<_ThemeSwatchCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bool selected = widget.selected;
    final bool isCustom = widget.customId != null;
    final bool actionsFull =
        _hovered || selected || !Breakpoints.isLarge(context);
    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Semantics(
          button: true,
          selected: selected,
          label: widget.label,
          child: SizedBox(
            width: widget.width,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 74),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: selected
                      ? activeSurfaceColor(context)
                      : (_hovered
                            ? hoverSurfaceColor(context)
                            : cardSurfaceColor(context)),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected
                        ? accentColor(context)
                        : hairlineColor(context),
                    width: selected ? 1.5 : 1,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _SwatchPreviewStrip(preview: widget.preview),
                    const SizedBox(height: 6),
                    if (isCustom)
                      Text(
                        widget.label,
                        softWrap: true,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.normal,
                          color: selected
                              ? accentTextColor(context)
                              : bodyTextColor(context),
                        ),
                      )
                    else
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              widget.label,
                              softWrap: true,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                                color: selected
                                    ? accentTextColor(context)
                                    : bodyTextColor(context),
                              ),
                            ),
                          ),
                          if (selected)
                            Icon(
                              FluentIcons.check_mark,
                              size: 10,
                              color: accentTextColor(context),
                            ),
                        ],
                      ),
                    if (isCustom) ...<Widget>[
                      const SizedBox(height: 4),
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 120),
                        opacity: actionsFull ? 1 : 0.55,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: <Widget>[
                            if (selected)
                              Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: Icon(
                                  FluentIcons.check_mark,
                                  size: 10,
                                  color: accentTextColor(context),
                                ),
                              ),
                            const Spacer(),
                            IconButton(
                              key: ValueKey(
                                'custom-theme-rename-${widget.customId}',
                              ),
                              icon: Icon(
                                FluentIcons.edit,
                                size: 11,
                                color: mutedTextColor(context),
                              ),
                              style: const ButtonStyle(
                                padding: WidgetStatePropertyAll(
                                  EdgeInsets.all(4),
                                ),
                              ),
                              onPressed: widget.onRename,
                            ),
                            const SizedBox(width: 2),
                            IconButton(
                              key: ValueKey(
                                'custom-theme-delete-${widget.customId}',
                              ),
                              icon: Icon(
                                FluentIcons.delete,
                                size: 11,
                                color: dangerColor(context),
                              ),
                              style: const ButtonStyle(
                                padding: WidgetStatePropertyAll(
                                  EdgeInsets.all(4),
                                ),
                              ),
                              onPressed: widget.onDelete,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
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

class _CreateThemeCard extends StatefulWidget {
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
  State<_CreateThemeCard> createState() => _CreateThemeCardState();
}

class _CreateThemeCardState extends State<_CreateThemeCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: widget.onTap != null
        ? SystemMouseCursors.click
        : SystemMouseCursors.basic,
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: Semantics(
        button: true,
        label: widget.label,
        child: SizedBox(
          width: widget.width,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 74),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                color: _hovered
                    ? hoverSurfaceColor(context)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: hairlineColor(context)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    FluentIcons.add,
                    size: 14,
                    color: mutedTextColor(context),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.label,
                    textAlign: TextAlign.center,
                    softWrap: true,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: mutedTextColor(context),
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
}
