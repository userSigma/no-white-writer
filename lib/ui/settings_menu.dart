import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../core/i18n/i18n.dart';
import '../core/models.dart';
import '../core/platform/path_utils.dart';
import '../core/platform/platform_services.dart';
import '../core/storage/app_paths.dart';
import '../state/editor_controller.dart';
import '../state/export_controller.dart';
import '../state/settings_controller.dart';
import '../state/ui_operation_guards.dart';
import 'android_directory_picker_dialog.dart';
import 'app_notice.dart';
import 'breakpoints.dart';
import 'motion.dart';
import 'settings/about_section.dart';
import 'settings/appearance_preview.dart';
import 'settings/custom_theme_section.dart';
import 'settings/data_directory_section.dart';
import 'settings/system_directories_section.dart';
import 'settings/settings_row.dart';
import 'settings/settings_categories.dart';
import 'spacing.dart';
import 'theme/tokens.dart';

/// 字号与行距候选只构造一次，避免每次重建都重新分配。
final List<double> _fontSizes = List.generate(15, (index) => 14.0 + index);
final List<double> _lineHeights = List.generate(
  11,
  (index) => (14 + index) / 10,
);

/// 书架与编辑器共用的设置入口，只接收实际使用的依赖。
class SettingsMenuButton extends StatefulWidget {
  const SettingsMenuButton({
    super.key,
    required this.settings,
    required this.i18n,
    required this.platform,
    required this.paths,
    required this.editor,
    required this.exporter,
    required this.uiGuards,
    this.enabled = true,
    this.beforeOpen,
    this.style,
  });
  final EditorController editor;
  final ExportController exporter;
  final SettingsController settings;
  final I18nController i18n;
  final PlatformServices platform;
  final AppPaths paths;
  final UiOperationGuards uiGuards;
  final bool enabled;
  final ButtonStyle? style;
  final Future<bool> Function()? beforeOpen;
  @override
  State<SettingsMenuButton> createState() => SettingsMenuButtonState();
}

class SettingsMenuButtonState extends State<SettingsMenuButton> {
  bool _opening = false;

  /// 开发验收入口也通过此方法打开真实浮窗。
  Future<void> open() async {
    if (_opening ||
        !widget.enabled ||
        widget.exporter.busy ||
        widget.editor.isComposing) {
      return;
    }
    _opening = true;
    try {
      if (widget.beforeOpen != null && !await widget.beforeOpen!()) return;
      if (!await widget.uiGuards.flush() ||
          !await widget.editor.flush() ||
          !mounted) {
        return;
      }
      final AppNoticeController? notices = AppNoticeScope.readOf(context);
      await Navigator.of(context, rootNavigator: true).push<void>(
        _SettingsModalRoute(
          transitionDuration: reducedMotion(context, motionBase),
          builder: (_) => _SettingsDialog(
            settings: widget.settings,
            i18n: widget.i18n,
            platform: widget.platform,
            paths: widget.paths,
            uiGuards: widget.uiGuards,
            notices: notices,
          ),
        ),
      );
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed =
        widget.enabled && !widget.exporter.busy && !widget.editor.isComposing
        ? open
        : null;
    return Tooltip(
      message: t(context, 'settings.title'),
      useMousePosition: false,
      style: const TooltipThemeData(preferBelow: true, verticalOffset: 24),
      child: IconButton(
        key: const ValueKey('settings-button'),
        icon: const Icon(FluentIcons.settings),
        onPressed: onPressed,
        style: widget.style,
      ),
    );
  }
}

class _SettingsModalRoute extends PopupRoute<void> {
  _SettingsModalRoute({
    required this.builder,
    required this.transitionDuration,
  });

  final WidgetBuilder builder;

  @override
  final Duration transitionDuration;

  @override
  Color get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => false;

  @override
  String get barrierLabel => '';

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (transitionDuration == Duration.zero) return child;
    return FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.easeOutCubic)),
      child: child,
    );
  }
}

class _SettingsDialog extends StatefulWidget {
  const _SettingsDialog({
    required this.settings,
    required this.i18n,
    required this.platform,
    required this.paths,
    required this.uiGuards,
    this.notices,
  });
  final SettingsController settings;
  final I18nController i18n;
  final PlatformServices platform;
  final AppPaths paths;
  final UiOperationGuards uiGuards;
  final AppNoticeController? notices;
  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late final DataDirectoryDraft _dataDirectory;
  late final Object _guard;
  SettingsCategory _category = SettingsCategory.appearance;
  bool _closing = false;
  bool _confirming = false;
  bool _flushing = false;
  bool _openingSystemDir = false;
  bool get _working => _dataDirectory.working || _openingSystemDir || _flushing;

  /// 目录选择进行中或子对话框打开时不允许关闭。
  bool get _blocked => _working || _confirming;

  @override
  void initState() {
    super.initState();
    _dataDirectory = DataDirectoryDraft(
      settings: widget.settings,
      paths: widget.paths,
      configRoot: widget.platform.configRoot,
      selectDirectory: widget.platform.isMobile
          ? _selectAndroidDirectory
          : widget.platform.selectDirectory,
      revealDirectory: widget.platform.revealInFileManager,
      onModalChanged: (value) {
        if (mounted) setState(() => _confirming = value);
      },
      notice: (text, error) => _notice(text, error: error),
      dataRootOverride: widget.platform.dataRootOverride,
    )..addListener(_refresh);
    widget.settings.addListener(_refresh);
    _guard = widget.uiGuards.register(_prepareClose);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  // ComboBox 弹层先消费 Esc；未消费的 Esc 才关闭设置浮窗。
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.escape ||
        _confirming ||
        event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    unawaited(requestClose());
    return KeyEventResult.handled;
  }

  void _notice(String? text, {bool error = false, InfoBarSeverity? severity}) {
    if (!mounted) return;
    final AppNoticeController? notices =
        widget.notices ?? AppNoticeScope.readOf(context);
    if (text == null) {
      notices?.dismissSlot('settings-notice');
      return;
    }
    notices?.show(
      slot: 'settings-notice',
      barKey: const ValueKey('settings-notice'),
      title: text,
      severity:
          severity ?? (error ? InfoBarSeverity.error : InfoBarSeverity.success),
      autoDismiss: true,
    );
  }

  Future<bool> _prepareClose() async {
    if (_confirming ||
        !_dataDirectory.canClose ||
        _openingSystemDir ||
        _flushing) {
      return false;
    }
    _flushing = true;
    _refresh();
    try {
      await widget.settings.flush();
      return true;
    } catch (error) {
      if (mounted) {
        _notice(
          t(context, 'settings.saveError', {'error': '$error'}),
          error: true,
        );
      }
      return false;
    } finally {
      _flushing = false;
      _refresh();
    }
  }

  Future<void> _retrySave() async {
    if (_working) return;
    _flushing = true;
    _refresh();
    try {
      await widget.settings.flush();
      if (mounted) _notice(t(context, 'settings.saved'));
    } catch (error) {
      if (mounted) {
        _notice(
          t(context, 'settings.saveError', {'error': '$error'}),
          error: true,
        );
      }
    } finally {
      _flushing = false;
      _refresh();
    }
  }

  Future<Directory> _androidStorageRoot() async {
    final Directory docs = await widget.platform.documentsRoot();
    final Directory parent = docs.parent;
    if (parent.path != docs.path && await parent.exists()) {
      return parent;
    }
    return docs;
  }

  Future<String?> _selectAndroidDirectory({String? initialDirectory}) async {
    if (!mounted) return null;
    setState(() => _confirming = true);
    try {
      final Directory root = await _androidStorageRoot();
      if (!mounted) return null;
      return await showAndroidDirectoryPicker(
        context,
        rootDirectory: root,
        initialDirectory: initialDirectory,
      );
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _openSystemDirectory(String directory) async {
    if (_working) return;
    _openingSystemDir = true;
    _refresh();
    try {
      final bool opened = await widget.platform.revealInFileManager(directory);
      if (mounted) {
        _notice(
          t(
            context,
            opened ? 'settings.openDir.opened' : 'settings.openDir.failed',
          ),
          error: !opened,
        );
      }
    } catch (error) {
      if (mounted) _notice('$error', error: true);
    } finally {
      _openingSystemDir = false;
      _refresh();
    }
  }

  Future<void> _shareLatestLog() async {
    if (_working) return;
    _openingSystemDir = true;
    _refresh();
    try {
      final Directory logsDir = Directory(widget.paths.logsDir);
      final List<({File file, DateTime modified})> preferred =
          <({File file, DateTime modified})>[];
      final List<({File file, DateTime modified})> fallback =
          <({File file, DateTime modified})>[];
      if (await logsDir.exists()) {
        await for (final FileSystemEntity entity in logsDir.list(
          followLinks: false,
        )) {
          if (entity is! File) continue;
          try {
            final DateTime modified = await entity.lastModified();
            final String lower = entity.path.toLowerCase();
            if (lower.endsWith('.log') || lower.endsWith('.txt')) {
              preferred.add((file: entity, modified: modified));
            } else {
              fallback.add((file: entity, modified: modified));
            }
          } on FileSystemException {
            continue;
          }
        }
      }
      final List<({File file, DateTime modified})> candidates =
          preferred.isNotEmpty ? preferred : fallback;
      if (candidates.isEmpty) {
        if (mounted) {
          _notice(
            t(context, 'settings.logsEmpty'),
            severity: InfoBarSeverity.warning,
          );
        }
        return;
      }
      candidates.sort((a, b) {
        final int byTime = b.modified.compareTo(a.modified);
        if (byTime != 0) return byTime;
        return b.file.path.compareTo(a.file.path);
      });
      final File latest = candidates.first.file;
      if (!mounted) return;
      final bool shared = await widget.platform.shareFile(
        latest.path,
        mimeType: 'text/plain',
        subject: fileNameOf(latest.path),
      );
      if (!shared && mounted) {
        final String shareUnavailable =
            Localizations.maybeLocaleOf(context)?.languageCode == 'en'
            ? 'Unable to open system share sheet'
            : '系统未能打开分享面板';
        _notice(
          t(context, 'export.shareFailed', <String, String>{
            'error': shareUnavailable,
          }),
          error: true,
        );
      }
    } catch (error) {
      if (mounted) {
        final String detail = error is StateError ? error.message : '$error';
        _notice(
          t(context, 'export.shareFailed', <String, String>{'error': detail}),
          error: true,
        );
      }
    } finally {
      _openingSystemDir = false;
      _refresh();
    }
  }

  Future<void> _copyLogsPath() async {
    if (_working || widget.paths.logsDir.isEmpty) return;
    try {
      await Clipboard.setData(ClipboardData(text: widget.paths.logsDir));
      if (mounted) _notice(t(context, 'settings.dataDir.copied'));
    } catch (error) {
      if (mounted) _notice('$error', error: true);
    }
  }

  Future<bool> requestClose() async {
    if (_closing || !mounted) return false;
    _closing = true;
    try {
      if (!await _prepareClose() || !mounted) return false;
      Navigator.of(context).pop();
      return true;
    } finally {
      _closing = false;
    }
  }

  void _setLanguage(String code) {
    if (widget.i18n.setLanguage(code)) widget.settings.setLanguage(code);
  }

  Widget _combo(
    BuildContext context, {
    required double? value,
    required List<double> values,
    required String Function(double) label,
    required ValueChanged<double?> onChanged,
    Key? comboKey,
  }) => SizedBox(
    width: Breakpoints.isCompact(context) ? double.infinity : 168,
    child: ComboBox<double>(
      key: comboKey,
      isExpanded: true,
      popupConstraints: const BoxConstraints(maxHeight: 280),
      value: value,
      items: [
        for (final v in values)
          ComboBoxItem(
            value: v,
            child: Text(
              label(v),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.start,
            ),
          ),
      ],
      onChanged: _working ? null : onChanged,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings.settings;
    final packs = widget.i18n.packs;
    final error = widget.settings.saveError;
    final bool compact = Breakpoints.isCompact(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(requestClose());
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: _key,
        child: compact
            ? _buildCompactPage(context, settings, packs, error)
            : _buildDesktopDialog(context, settings, packs, error),
      ),
    );
  }

  Widget _buildCompactPage(
    BuildContext context,
    AppSettings settings,
    List<LanguagePack> packs,
    String? error,
  ) => Semantics(
    namesRoute: true,
    label: t(context, 'settings.title'),
    child: SizedBox.expand(
      key: const ValueKey('settings-menu'),
      child: Container(
        color: menuSurfaceColor(context),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: const EdgeInsets.only(left: 16, right: 4),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: hairlineColor(context)),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          t(context, 'settings.title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: bodyTextColor(context),
                          ),
                        ),
                      ),
                    ),
                    Tooltip(
                      message: t(context, 'common.close'),
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: IconButton(
                          key: const ValueKey('settings-close'),
                          icon: const Icon(FluentIcons.chrome_close, size: 16),
                          onPressed: _blocked
                              ? null
                              : () => unawaited(requestClose()),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: hairlineColor(context)),
                  ),
                ),
                child: SettingsCategories(
                  key: const ValueKey('settings-categories'),
                  axis: Axis.horizontal,
                  selected: _category,
                  onChanged: _working
                      ? null
                      : (category) => setState(() => _category = category),
                ),
              ),
              Expanded(
                key: const ValueKey('settings-category-content'),
                child: SingleChildScrollView(
                  key: ValueKey(_category),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  child: _categoryBody(context, settings, packs, error),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _buildDesktopDialog(
    BuildContext context,
    AppSettings settings,
    List<LanguagePack> packs,
    String? error,
  ) => Stack(
    children: <Widget>[
      Positioned.fill(
        child: Semantics(
          button: true,
          label: t(context, 'common.close'),
          child: GestureDetector(
            key: const ValueKey('settings-desktop-backdrop'),
            behavior: HitTestBehavior.opaque,
            onTap: _blocked ? null : () => unawaited(requestClose()),
            child: const ColoredBox(color: Color(0x8A000000)),
          ),
        ),
      ),
      SafeArea(
        child: Center(
          child: ContentDialog(
            key: const ValueKey('settings-menu'),
            constraints: const BoxConstraints(maxWidth: 800, maxHeight: 640),
            style: ContentDialogThemeData(
              padding: const EdgeInsetsDirectional.fromSTEB(24, 20, 24, 22),
              decoration: BoxDecoration(
                color: menuSurfaceColor(context),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: hairlineColor(context)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x28000000),
                    blurRadius: 24,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
            ),
            title: Listener(
              behavior: HitTestBehavior.opaque,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      t(context, 'settings.title'),
                      style: TextStyle(
                        color: bodyTextColor(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Tooltip(
                    message: t(context, 'common.close'),
                    child: IconButton(
                      key: const ValueKey('settings-close'),
                      icon: const Icon(FluentIcons.chrome_close, size: 14),
                      onPressed: _blocked
                          ? null
                          : () => unawaited(requestClose()),
                    ),
                  ),
                ],
              ),
            ),
            content: Listener(
              behavior: HitTestBehavior.opaque,
              child: SizedBox(
                width: 800,
                height: 468,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 144,
                      child: SettingsCategories(
                        key: const ValueKey('settings-categories'),
                        selected: _category,
                        onChanged: _working
                            ? null
                            : (category) =>
                                  setState(() => _category = category),
                      ),
                    ),
                    gapH(Spacing.lg),
                    Container(width: 1, color: hairlineColor(context)),
                    gapH(Spacing.xl),
                    Expanded(
                      key: const ValueKey('settings-category-content'),
                      child: SingleChildScrollView(
                        key: ValueKey(_category),
                        child: _categoryBody(context, settings, packs, error),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _categoryBody(
    BuildContext context,
    AppSettings settings,
    List<LanguagePack> packs,
    String? error,
  ) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      ..._categoryWidgets(context, settings, packs),
      if (error != null) ..._saveError(context, error),
    ],
  );

  /// 每个分类只列举自己的条目；enum switch 由分析器保证不漏分类。
  List<Widget> _categoryWidgets(
    BuildContext context,
    AppSettings settings,
    List<LanguagePack> packs,
  ) => switch (_category) {
    SettingsCategory.appearance => <Widget>[
      SettingsRow(
        label: t(context, 'settings.language'),
        child: SizedBox(
          width: Breakpoints.isCompact(context) ? double.infinity : 168,
          child: ComboBox<String>(
            key: const ValueKey('settings-language'),
            isExpanded: true,
            value: packs.any((pack) => pack.code == widget.i18n.currentCode)
                ? widget.i18n.currentCode
                : null,
            items: [
              for (final pack in packs)
                ComboBoxItem(
                  value: pack.code,
                  child: Text(
                    '${pack.name} (${pack.code})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.start,
                  ),
                ),
            ],
            onChanged: _working
                ? null
                : (code) {
                    if (code != null) _setLanguage(code);
                  },
          ),
        ),
      ),
      CustomThemeSection(
        settings: widget.settings,
        blocked: _working,
        onModalChanged: (value) {
          if (mounted) setState(() => _confirming = value);
        },
        notice: _notice,
      ),
      const SizedBox(height: 16),
      WritingThemePreview(
        fontSize: settings.fontSize,
        lineHeight: settings.lineHeight,
      ),
    ],
    SettingsCategory.editor => <Widget>[
      SettingsRow(
        label: t(context, 'settings.fontSize'),
        child: _combo(
          context,
          comboKey: const ValueKey('settings-font-size'),
          value: _fontSizes.contains(settings.fontSize)
              ? settings.fontSize
              : null,
          values: _fontSizes,
          label: (value) => t(context, 'settings.fontSize.value', {
            'value': value.toInt().toString(),
          }),
          onChanged: _ignoreNull(widget.settings.setFontSize),
        ),
      ),
      SettingsRow(
        label: t(context, 'settings.lineHeight'),
        child: _combo(
          context,
          comboKey: const ValueKey('settings-line-height'),
          value: _lineHeights.contains(settings.lineHeight)
              ? settings.lineHeight
              : null,
          values: _lineHeights,
          label: (value) => t(context, 'settings.lineHeight.value', {
            'value': value.toStringAsFixed(1),
          }),
          onChanged: _ignoreNull(widget.settings.setLineHeight),
        ),
      ),
      SettingsRow(
        label: t(context, 'settings.autoIndent'),
        child: _toggle(
          'settings-auto-indent',
          checked: settings.autoIndent,
          onChanged: widget.settings.setAutoIndent,
        ),
      ),
      SettingsRow(
        label: t(context, 'settings.blankLine'),
        showDivider: false,
        child: _toggle(
          'settings-blank-line',
          checked: settings.blankLineBetween,
          onChanged: widget.settings.setBlankLineBetween,
        ),
      ),
    ],
    SettingsCategory.files => <Widget>[
      DataDirectorySection(
        draft: _dataDirectory,
        paths: widget.paths,
        supportsOpenDirectory: widget.platform.supportsRevealInFileManager,
      ),
      SystemDirectoriesSection(
        paths: widget.paths,
        disabled: _working,
        supportsOpenDirectory: widget.platform.supportsRevealInFileManager,
        onOpenDirectory: _openSystemDirectory,
        onShareLatestLog: widget.platform.supportsShareFile
            ? _shareLatestLog
            : null,
        onCopyLogsPath: _copyLogsPath,
      ),
    ],
    SettingsCategory.about => <Widget>[AboutSection(platform: widget.platform)],
  };

  /// ComboBox 会给出 null；编辑设置里一律忽略空值。
  ValueChanged<double?> _ignoreNull(void Function(double value) apply) =>
      (value) {
        if (value != null) apply(value);
      };

  Widget _toggle(
    String key, {
    required bool checked,
    required ValueChanged<bool> onChanged,
  }) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: ToggleSwitch(
      key: ValueKey(key),
      checked: checked,
      onChanged: _working ? null : onChanged,
    ),
  );

  List<Widget> _saveError(BuildContext context, String error) => <Widget>[
    const SizedBox(height: 8),
    Text(
      t(context, 'settings.saveError', {'error': error}),
      key: const ValueKey('settings-save-error'),
      style: TextStyle(fontSize: 12, color: dangerColor(context)),
    ),
    const SizedBox(height: 4),
    Button(
      onPressed: _working ? null : () => unawaited(_retrySave()),
      child: Text(t(context, 'settings.retrySave')),
    ),
  ];

  @override
  void dispose() {
    widget.uiGuards.remove(_guard);
    widget.settings.removeListener(_refresh);
    _dataDirectory.removeListener(_refresh);
    _dataDirectory.dispose();
    super.dispose();
  }
}
