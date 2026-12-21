import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../core/i18n/i18n.dart';
import '../core/platform/path_utils.dart';
import '../core/storage/data_directory_config.dart';
import '../core/text/composing.dart';
import 'breakpoints.dart';
import 'menu_surface.dart';
import 'motion.dart';
import 'spacing.dart';
import 'text_context_menu.dart';
import 'theme/tokens.dart';

/// 显示 Android 外部存储目录选择器，返回用户选中的目录绝对路径；取消返回 `null`。
///
/// 在 [rootDirectory] 边界内浏览与新建子目录，禁止向上越界离开 [rootDirectory]。
Future<String?> showAndroidDirectoryPicker(
  BuildContext context, {
  required Directory rootDirectory,
  String? initialDirectory,
}) {
  return Navigator.of(context, rootNavigator: true).push<String?>(
    _DirectoryPickerRoute(
      transitionDuration: reducedMotion(context, motionBase),
      builder: (_) => _AndroidDirectoryPickerDialog(
        rootDirectory: rootDirectory,
        initialDirectory: initialDirectory,
      ),
    ),
  );
}

typedef _FolderEntry = ({String name, String path});

/// 规范化目录绝对路径并折叠 `.` / `..` 段；路径解析失败时 fail-closed 返回空串。
String _canonicalDirectoryPath(String rawPath) {
  final String trimmed = rawPath.trim();
  if (trimmed.isEmpty) return '';
  try {
    final String absolute = Directory(trimmed).absolute.path;
    final Uri uri = Uri.file(absolute, windows: Platform.isWindows);
    return normalizeDirectoryPath(uri.toFilePath(windows: Platform.isWindows));
  } catch (_) {
    return '';
  }
}

bool _isWithinOrSameRoot(String candidate, String root) {
  final String left = _canonicalDirectoryPath(candidate);
  final String right = _canonicalDirectoryPath(root);
  if (left.isEmpty || right.isEmpty) return false;
  if (isSameDirectoryPath(left, right)) return true;
  final bool isWin = Platform.isWindows;
  final String sep = isWin ? r'\' : '/';
  final String cmpLeft = isWin ? left.toLowerCase() : left;
  final String cmpRight = isWin ? right.toLowerCase() : right;
  final String prefix = cmpRight.endsWith(sep) ? cmpRight : '$cmpRight$sep';
  return cmpLeft.startsWith(prefix);
}

bool _isResolvedWithinRoot(String candidate, String root) {
  try {
    final String resolvedRoot = _canonicalDirectoryPath(
      Directory(root).resolveSymbolicLinksSync(),
    );
    final String resolvedCandidate = _canonicalDirectoryPath(
      Directory(candidate).resolveSymbolicLinksSync(),
    );
    if (resolvedRoot.isEmpty || resolvedCandidate.isEmpty) return false;
    return _isWithinOrSameRoot(resolvedCandidate, resolvedRoot);
  } catch (_) {
    return false;
  }
}

bool _isValidFolderName(String trimmed) {
  if (trimmed.isEmpty) return false;
  if (trimmed == '.' || trimmed == '..') return false;
  if (trimmed.endsWith('.')) return false;
  for (final int rune in trimmed.runes) {
    if (rune < 0x20 || rune == 0x7f || '\\/:*?"<>|'.codeUnits.contains(rune)) {
      return false;
    }
  }
  return true;
}

String _formatFsError(Object error) {
  if (error is FileSystemException) {
    final String osMsg = (error.osError?.message ?? '').trim();
    if (osMsg.isNotEmpty && !error.message.contains(osMsg)) {
      return '${error.message} ($osMsg)';
    }
    return osMsg.isNotEmpty ? osMsg : error.message;
  }
  return '$error';
}

class _DirectoryPickerRoute extends PopupRoute<String?> {
  _DirectoryPickerRoute({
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

class _AndroidDirectoryPickerDialog extends StatefulWidget {
  const _AndroidDirectoryPickerDialog({
    required this.rootDirectory,
    this.initialDirectory,
  });

  final Directory rootDirectory;
  final String? initialDirectory;

  @override
  State<_AndroidDirectoryPickerDialog> createState() =>
      _AndroidDirectoryPickerDialogState();
}

class _AndroidDirectoryPickerDialogState
    extends State<_AndroidDirectoryPickerDialog> {
  final ScrollController _scrollController = ScrollController();
  late final String _rootPath;
  late String _currentPath;
  int _loadGeneration = 0;
  bool _loading = true;
  bool _dialogOpen = false;
  List<_FolderEntry> _entries = const <_FolderEntry>[];
  String? _listError;

  bool get _isAtRoot =>
      _rootPath.isEmpty || isSameDirectoryPath(_currentPath, _rootPath);

  bool get _canActOnCurrentDir =>
      !_loading &&
      _listError == null &&
      !_dialogOpen &&
      _currentPath.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _rootPath = _canonicalDirectoryPath(widget.rootDirectory.path);
    _currentPath = _resolveInitialPath();
    _startLoadSubdirectories();
  }

  @override
  void dispose() {
    _loadGeneration++;
    _scrollController.dispose();
    super.dispose();
  }

  String _resolveInitialPath() {
    if (_rootPath.isEmpty) return '';
    final String? raw = widget.initialDirectory;
    if (raw == null || raw.trim().isEmpty) return _rootPath;
    final String candidate = _canonicalDirectoryPath(raw);
    if (candidate.isEmpty) return _rootPath;
    if (!_isWithinOrSameRoot(candidate, _rootPath)) return _rootPath;
    try {
      if (!Directory(candidate).existsSync()) return _rootPath;
      if (Directory(_rootPath).existsSync() &&
          !_isResolvedWithinRoot(candidate, _rootPath)) {
        return _rootPath;
      }
      return candidate;
    } catch (_) {
      return _rootPath;
    }
  }

  void _startLoadSubdirectories() {
    final int generation = ++_loadGeneration;
    final String targetPath = _currentPath;
    _loading = true;
    _listError = null;
    _entries = const <_FolderEntry>[];
    unawaited(_loadSubdirectories(targetPath, generation));
  }

  Future<void> _loadSubdirectories(String targetPath, int generation) async {
    final List<_FolderEntry> next = <_FolderEntry>[];
    String? errorMessage;
    if (targetPath.isEmpty) {
      errorMessage = 'Invalid directory path';
    } else {
      try {
        final Directory dir = Directory(targetPath);
        await for (final FileSystemEntity entity in dir.list(
          followLinks: false,
        )) {
          if (!mounted || generation != _loadGeneration) return;
          if (entity is! Directory) continue;
          final String normalized = normalizeDirectoryPath(
            entity.absolute.path,
          );
          final String name = fileNameOf(normalized);
          if (name.isEmpty || name.startsWith('.')) continue;
          next.add((name: name, path: normalized));
        }
        next.sort((_FolderEntry a, _FolderEntry b) {
          final int cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          return cmp != 0 ? cmp : a.name.compareTo(b.name);
        });
      } catch (error) {
        errorMessage = _formatFsError(error);
      }
    }
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      _loading = false;
      _entries = next;
      _listError = errorMessage;
    });
  }

  void _navigateTo(String targetPath) {
    final String canonical = _canonicalDirectoryPath(targetPath);
    if (canonical.isEmpty || !_isWithinOrSameRoot(canonical, _rootPath)) {
      return;
    }
    setState(() {
      _currentPath = canonical;
      _startLoadSubdirectories();
    });
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _goUp() {
    if (_isAtRoot || _dialogOpen) return;
    final String parentPath = _canonicalDirectoryPath(
      Directory(_currentPath).parent.path,
    );
    if (parentPath.isEmpty ||
        isSameDirectoryPath(parentPath, _currentPath) ||
        !_isWithinOrSameRoot(parentPath, _rootPath)) {
      _navigateTo(_rootPath);
      return;
    }
    _navigateTo(parentPath);
  }

  Future<void> _openNewFolderDialog() async {
    if (!_canActOnCurrentDir) return;
    setState(() => _dialogOpen = true);
    String? createdPath;
    try {
      createdPath = await showDialog<String>(
        context: context,
        barrierDismissible: true,
        builder: (_) => _NewFolderDialog(parentPath: _currentPath),
      );
    } finally {
      if (mounted) {
        setState(() => _dialogOpen = false);
      }
    }
    if (!mounted || createdPath == null) return;
    _navigateTo(createdPath);
  }

  void _cancel() {
    if (_dialogOpen) return;
    Navigator.of(context).pop<String?>(null);
  }

  void _selectCurrent() {
    if (!_canActOnCurrentDir) return;
    Navigator.of(context).pop<String?>(_currentPath);
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.escape ||
        _dialogOpen ||
        event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    unawaited(Navigator.of(context).maybePop());
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final bool compact = Breakpoints.isCompact(context);
    return PopScope<String?>(
      canPop: _isAtRoot && !_dialogOpen,
      onPopInvokedWithResult: (bool didPop, String? result) {
        if (!didPop && !_dialogOpen && !_isAtRoot) {
          _goUp();
        }
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: compact ? _buildCompactModal(context) : _buildWideModal(context),
      ),
    );
  }

  Widget _buildCompactModal(BuildContext context) {
    return Semantics(
      namesRoute: true,
      label: t(context, 'dirPicker.title'),
      child: ColoredBox(
        key: const ValueKey('android-directory-picker'),
        color: menuSurfaceColor(context),
        child: SafeArea(child: _buildBody(context, compact: true)),
      ),
    );
  }

  Widget _buildWideModal(BuildContext context) {
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: Semantics(
            button: true,
            label: t(context, 'common.close'),
            child: GestureDetector(
              key: const ValueKey('dir-picker-backdrop'),
              behavior: HitTestBehavior.opaque,
              onTap: _dialogOpen ? null : _cancel,
              child: const ColoredBox(color: Color(0x8A000000)),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(Spacing.lg),
            child: Center(
              child: Semantics(
                namesRoute: true,
                label: t(context, 'dirPicker.title'),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 520,
                    maxHeight: 600,
                  ),
                  child: DecoratedBox(
                    key: const ValueKey('android-directory-picker'),
                    decoration: BoxDecoration(
                      color: menuSurfaceColor(context),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: hairlineColor(context)),
                      boxShadow: const <BoxShadow>[
                        BoxShadow(
                          color: Color(0x28000000),
                          blurRadius: 24,
                          offset: Offset(0, 10),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: _buildBody(context, compact: false),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBody(BuildContext context, {required bool compact}) {
    final Color hairline = hairlineColor(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildTopBar(context, hairline),
        _buildPathAndActions(context, hairline, compact: compact),
        Expanded(child: _buildDirectoryList(context)),
        _buildBottomBar(context, hairline, compact: compact),
      ],
    );
  }

  Widget _buildTopBar(BuildContext context, Color hairline) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: hairline)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.only(left: Spacing.lg, right: Spacing.xs),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    t(context, 'dirPicker.title'),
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
                    key: const ValueKey('dir-picker-close'),
                    icon: const Icon(FluentIcons.chrome_close, size: 16),
                    onPressed: _dialogOpen ? null : _cancel,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPathAndActions(
    BuildContext context,
    Color hairline, {
    required bool compact,
  }) {
    final ButtonStyle toolbarButtonStyle = ButtonStyle(
      padding: WidgetStatePropertyAll<EdgeInsets>(
        EdgeInsets.symmetric(
          horizontal: Spacing.md,
          vertical: compact ? Spacing.sm + 2 : Spacing.sm,
        ),
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.lg,
          Spacing.md,
          Spacing.lg,
          Spacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(
                color: cardSurfaceColor(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: hairline),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.md,
                  vertical: Spacing.sm,
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      FluentIcons.folder_open,
                      size: 15,
                      color: accentTextColor(context),
                    ),
                    gapH(Spacing.sm),
                    Expanded(
                      child: Text(
                        _currentPath,
                        key: const ValueKey('dir-picker-current-path'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: mutedTextColor(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            gapV(Spacing.sm),
            Row(
              children: <Widget>[
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: compact ? 42 : 36),
                    child: Button(
                      key: const ValueKey('dir-picker-up'),
                      style: toolbarButtonStyle,
                      onPressed: _isAtRoot || _dialogOpen ? null : _goUp,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(FluentIcons.up, size: 13),
                          gapH(Spacing.xs),
                          Flexible(
                            child: Text(
                              t(context, 'dirPicker.up'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                gapH(Spacing.sm),
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: compact ? 42 : 36),
                    child: Button(
                      key: const ValueKey('dir-picker-new-folder'),
                      style: toolbarButtonStyle,
                      onPressed: _canActOnCurrentDir
                          ? () => unawaited(_openNewFolderDialog())
                          : null,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(FluentIcons.fabric_new_folder, size: 14),
                          gapH(Spacing.xs),
                          Flexible(
                            child: Text(
                              t(context, 'dirPicker.newFolder'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDirectoryList(BuildContext context) {
    if (_loading) {
      return const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: ProgressRing(
            key: ValueKey('dir-picker-loading'),
            strokeWidth: 2.5,
          ),
        ),
      );
    }

    if (_listError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.xl),
          child: Semantics(
            liveRegion: true,
            child: Row(
              key: const ValueKey('dir-picker-list-error'),
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  FluentIcons.warning,
                  size: 16,
                  color: dangerColor(context),
                ),
                gapH(Spacing.sm),
                Flexible(
                  child: Text(
                    _listError!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: dangerColor(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.xl),
          child: Text(
            t(context, 'dirPicker.empty'),
            key: const ValueKey('dir-picker-empty'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: mutedTextColor(context)),
          ),
        ),
      );
    }

    final Color hairline = hairlineColor(context);
    return ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
      itemCount: _entries.length,
      separatorBuilder: (BuildContext context, int index) => Padding(
        padding: const EdgeInsets.only(
          left: Spacing.lg + 28,
          right: Spacing.lg,
        ),
        child: ColoredBox(
          color: hairline,
          child: const SizedBox(height: 1, width: double.infinity),
        ),
      ),
      itemBuilder: (BuildContext context, int index) {
        final _FolderEntry entry = _entries[index];
        return _FolderRow(
          entry: entry,
          onPressed: () => _navigateTo(entry.path),
        );
      },
    );
  }

  Widget _buildBottomBar(
    BuildContext context,
    Color hairline, {
    required bool compact,
  }) {
    final ButtonStyle actionStyle = ButtonStyle(
      padding: WidgetStatePropertyAll<EdgeInsets>(
        EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: compact ? Spacing.md : Spacing.sm,
        ),
      ),
    );
    final Widget cancelButton = Button(
      key: const ValueKey('dir-picker-cancel'),
      style: actionStyle,
      onPressed: _dialogOpen ? null : _cancel,
      child: Text(
        t(context, 'common.cancel'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final Widget selectButton = FilledButton(
      key: const ValueKey('dir-picker-select'),
      style: actionStyle,
      onPressed: _canActOnCurrentDir ? _selectCurrent : null,
      child: Text(
        t(context, 'dirPicker.selectHere'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.md,
        ),
        child: compact
            ? Row(
                children: <Widget>[
                  Expanded(child: cancelButton),
                  gapH(Spacing.sm),
                  Expanded(flex: 2, child: selectButton),
                ],
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  Flexible(child: cancelButton),
                  gapH(Spacing.sm),
                  Flexible(child: selectButton),
                ],
              ),
      ),
    );
  }
}

class _FolderRow extends StatelessWidget {
  const _FolderRow({required this.entry, required this.onPressed});

  final _FolderEntry entry;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Button(
        style: borderlessRowStyle(
          background: menuSurfaceColor(context),
          hoverBackground: hoverSurfaceColor(context),
          foreground: bodyTextColor(context),
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg,
            vertical: Spacing.md,
          ),
        ),
        onPressed: onPressed,
        child: Row(
          children: <Widget>[
            Icon(
              FluentIcons.folder_horizontal,
              size: 18,
              color: accentTextColor(context),
            ),
            gapH(Spacing.md),
            Expanded(
              child: Text(
                entry.name,
                textAlign: TextAlign.start,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: bodyTextColor(context)),
              ),
            ),
            gapH(Spacing.sm),
            Icon(
              FluentIcons.chevron_right,
              size: 12,
              color: mutedTextColor(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _NewFolderDialog extends StatefulWidget {
  const _NewFolderDialog({required this.parentPath});

  final String parentPath;

  @override
  State<_NewFolderDialog> createState() => _NewFolderDialogState();
}

class _NewFolderDialogState extends State<_NewFolderDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _creating = false;
  String? _error;

  bool get _composing => isComposingValue(_controller.value);

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _submit() async {
    if (_creating || _composing) return;
    final String name = _controller.text.trim();
    if (!_isValidFolderName(name)) {
      setState(() {
        _error = t(context, 'dirPicker.invalidName');
      });
      return;
    }

    setState(() {
      _creating = true;
      _error = null;
    });

    final String targetPath = normalizeDirectoryPath(
      pathJoin(widget.parentPath, name),
    );
    bool succeeded = false;
    try {
      await Directory(targetPath).create();
      succeeded = true;
      if (mounted) {
        Navigator.of(context).pop<String>(targetPath);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = t(context, 'dirPicker.createFailed', <String, String>{
            'error': _formatFsError(error),
          });
        });
      }
    } finally {
      if (mounted && !succeeded && _creating) {
        setState(() => _creating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool busyOrComposing = _creating || _composing;
    return PopScope(
      canPop: !busyOrComposing,
      child: ContentDialog(
        key: const ValueKey('dir-picker-new-folder-dialog'),
        title: Text(t(context, 'dirPicker.newFolder')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextBox(
                key: const ValueKey('dir-picker-new-folder-input'),
                controller: _controller,
                autofocus: true,
                enabled: !_creating,
                maxLines: 1,
                placeholder: t(context, 'dirPicker.newFolderHint'),
                contextMenuBuilder: buildAppTextContextMenu,
                onChanged: (_) {
                  if (_error != null) {
                    setState(() => _error = null);
                  }
                },
                onSubmitted: (_) => unawaited(_submit()),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: Spacing.sm),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      key: const ValueKey('dir-picker-new-folder-error'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: dangerColor(context),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: <Widget>[
          Button(
            key: const ValueKey('dir-picker-new-folder-cancel'),
            onPressed: busyOrComposing
                ? null
                : () => Navigator.of(context).pop(),
            child: Text(t(context, 'common.cancel')),
          ),
          FilledButton(
            key: const ValueKey('dir-picker-new-folder-confirm'),
            onPressed: busyOrComposing ? null : () => unawaited(_submit()),
            child: Text(t(context, 'common.confirm')),
          ),
        ],
      ),
    );
  }
}
