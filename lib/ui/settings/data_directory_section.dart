import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../../core/i18n/i18n.dart';
import '../../core/storage/app_paths.dart';
import '../../core/storage/atomic_file_writer.dart';
import '../../core/storage/data_directory_config.dart';
import '../../core/storage/data_directory_service.dart';
import '../../state/settings_controller.dart';
import '../breakpoints.dart';
import '../text_context_menu.dart';
import '../theme/tokens.dart';
import 'settings_row.dart';

enum _DataDirAction { cancel, switchOnly, copyAndSwitch }

/// 设置浮窗私有的数据目录会话：读写启动期指针文件，按需复制现有数据，不修改当前进程活动路径。
class DataDirectoryDraft extends ChangeNotifier {
  DataDirectoryDraft({
    required this.settings,
    required this.paths,
    required this.configRoot,
    required this.selectDirectory,
    required this.revealDirectory,
    required this.onModalChanged,
    required this.notice,
    this.dataRootOverride,
    this.service = const DataDirectoryService(),
    AtomicFileWriter? writer,
  }) : _writer = writer ?? const AtomicFileWriter(),
       path = TextEditingController(text: paths.dataRootPath) {
    _initialLoad = _loadSaved();
  }

  final SettingsController settings;
  final AppPaths paths;
  final Future<Directory> Function() configRoot;
  final Future<String?> Function({String? initialDirectory}) selectDirectory;
  final Future<bool> Function(String) revealDirectory;
  final ValueChanged<bool> onModalChanged;
  final void Function(String?, bool) notice;
  final String? dataRootOverride;
  final DataDirectoryService service;
  final AtomicFileWriter _writer;
  final TextEditingController path;

  late final Future<void> _initialLoad;
  String? _savedCustomPath;
  bool _loaded = false;
  bool working = false;
  bool _disposed = false;

  String get configuredPath => _savedCustomPath ?? paths.defaultDataRootPath;

  bool get pendingRestart =>
      dataRootOverride == null &&
      _loaded &&
      !isSameDirectoryPath(configuredPath, paths.dataRootPath);

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _loadSaved() async {
    try {
      final Directory root = await configRoot();
      final String? saved = await DataDirectoryStore(
        root,
        _writer,
      ).loadCustomDirectory();
      if (_disposed) return;
      _savedCustomPath = saved;
      _loaded = true;
      _syncText();
    } catch (_) {
      if (_disposed) return;
      _loaded = true;
      _changed();
    }
  }

  void _syncText() {
    if (_disposed) return;
    final String effective = _loaded ? configuredPath : paths.dataRootPath;
    if (path.text != effective) path.text = effective;
    _changed();
  }

  bool get canClose => !working;

  Future<void> change(BuildContext context, {bool useDefault = false}) async {
    if (working || _disposed) return;
    working = true;
    notice(null, false);
    _changed();
    try {
      await _initialLoad;
      if (_disposed || !context.mounted) return;

      final String targetPath;
      if (useDefault) {
        targetPath = normalizeDirectoryPath(paths.defaultDataRootPath);
      } else {
        final String? selected = await selectDirectory(
          initialDirectory: path.text,
        );
        if (_disposed || !context.mounted || selected == null) return;
        targetPath = normalizeDirectoryPath(selected);
        if (targetPath.isEmpty) return;
      }

      final bool alreadyConfigured = isSameDirectoryPath(
        targetPath,
        configuredPath,
      );
      if (alreadyConfigured && (!useDefault || _savedCustomPath == null)) {
        if (!_disposed && context.mounted) {
          notice(t(context, 'settings.dataDir.sameDir'), false);
        }
        return;
      }

      if (!isSameDirectoryPath(targetPath, paths.dataRootPath) &&
          isNestedDirectoryPath(paths.dataRootPath, targetPath)) {
        if (!_disposed && context.mounted) {
          notice(
            t(context, 'settings.dataDir.saveError', <String, String>{
              'error': t(context, 'settings.dataDir.nestedError'),
            }),
            true,
          );
        }
        return;
      }

      final Directory targetDir = Directory(targetPath);
      final DataDirectoryTargetState targetState = await service.inspectTarget(
        paths.dataRoot,
        targetDir,
      );
      if (_disposed || !context.mounted) return;

      bool copyExistingData = false;
      if (targetState == DataDirectoryTargetState.hasExistingData) {
        final bool confirmed = await _confirmExistingTarget(
          context,
          targetPath,
        );
        if (_disposed || !context.mounted || !confirmed) return;
      } else if (targetState == DataDirectoryTargetState.emptyTarget) {
        final bool hasData = await service.hasCopyableData(paths.dataRoot);
        if (_disposed || !context.mounted) return;
        if (hasData) {
          final _DataDirAction action = await _confirmCopyOrSwitch(
            context,
            targetPath,
          );
          if (_disposed ||
              !context.mounted ||
              action == _DataDirAction.cancel) {
            return;
          }
          copyExistingData = action == _DataDirAction.copyAndSwitch;
        }
      }

      await settings.flush();
      if (_disposed || !context.mounted) return;

      final Directory root = await configRoot();
      final DataDirectoryStore store = DataDirectoryStore(root, _writer);
      final String? persisted = await service.applyChange(
        activeDir: paths.dataRoot,
        defaultDir: paths.defaultDataRoot,
        store: store,
        targetPath: useDefault ? null : targetPath,
        copyExistingData: copyExistingData,
      );
      if (_disposed) return;
      _savedCustomPath = persisted;
      _loaded = true;
      _syncText();
      if (context.mounted) {
        final String key;
        if (useDefault) {
          key = pendingRestart
              ? 'settings.dataDir.resetPending'
              : 'settings.dataDir.resetActive';
        } else if (copyExistingData) {
          key = 'settings.dataDir.savedCopied';
        } else {
          key = 'settings.dataDir.saved';
        }
        notice(t(context, key), false);
      }
    } catch (error) {
      if (!_disposed && context.mounted) {
        notice(
          t(context, 'settings.dataDir.saveError', <String, String>{
            'error': '$error',
          }),
          true,
        );
      }
    } finally {
      working = false;
      _changed();
    }
  }

  Future<bool> _confirmExistingTarget(
    BuildContext context,
    String targetPath,
  ) async {
    onModalChanged(true);
    try {
      final bool? ok = await showDialog<bool>(
        context: context,
        barrierDismissible: true,
        builder: (BuildContext dialogContext) => ContentDialog(
          key: const ValueKey('data-dir-confirm-existing'),
          title: Text(
            t(dialogContext, 'settings.dataDir.confirmExisting.title'),
          ),
          content: Text(
            t(
              dialogContext,
              'settings.dataDir.confirmExisting.body',
              <String, String>{'path': targetPath},
            ),
          ),
          actions: <Widget>[
            Button(
              key: const ValueKey('data-dir-confirm-cancel'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(t(dialogContext, 'common.cancel')),
            ),
            FilledButton(
              key: const ValueKey('data-dir-confirm-switch'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                t(dialogContext, 'settings.dataDir.confirmExisting.switch'),
              ),
            ),
          ],
        ),
      );
      return ok == true;
    } finally {
      onModalChanged(false);
    }
  }

  Future<_DataDirAction> _confirmCopyOrSwitch(
    BuildContext context,
    String targetPath,
  ) async {
    onModalChanged(true);
    try {
      final _DataDirAction? choice = await showDialog<_DataDirAction>(
        context: context,
        barrierDismissible: true,
        builder: (BuildContext dialogContext) => ContentDialog(
          key: const ValueKey('data-dir-confirm-copy'),
          title: Text(t(dialogContext, 'settings.dataDir.confirmCopy.title')),
          content: Text(
            t(
              dialogContext,
              'settings.dataDir.confirmCopy.body',
              <String, String>{'path': targetPath},
            ),
          ),
          actions: <Widget>[
            Button(
              key: const ValueKey('data-dir-confirm-cancel'),
              onPressed: () =>
                  Navigator.of(dialogContext).pop(_DataDirAction.cancel),
              child: Text(t(dialogContext, 'common.cancel')),
            ),
            Button(
              key: const ValueKey('data-dir-switch-only'),
              onPressed: () =>
                  Navigator.of(dialogContext).pop(_DataDirAction.switchOnly),
              child: Text(
                t(dialogContext, 'settings.dataDir.confirmCopy.switchOnly'),
              ),
            ),
            FilledButton(
              key: const ValueKey('data-dir-copy-and-switch'),
              onPressed: () =>
                  Navigator.of(dialogContext).pop(_DataDirAction.copyAndSwitch),
              child: Text(
                t(dialogContext, 'settings.dataDir.confirmCopy.copyAndSwitch'),
              ),
            ),
          ],
        ),
      );
      return choice ?? _DataDirAction.cancel;
    } finally {
      onModalChanged(false);
    }
  }

  Future<void> openDirectory(BuildContext context) async {
    if (working || _disposed) return;
    working = true;
    _changed();
    try {
      final String target =
          path.text.isNotEmpty && Directory(path.text).existsSync()
          ? path.text
          : paths.dataRootPath;
      final bool opened = await revealDirectory(target);
      if (!_disposed && context.mounted) {
        notice(
          t(
            context,
            opened ? 'settings.openDir.opened' : 'settings.openDir.failed',
          ),
          !opened,
        );
      }
    } catch (error) {
      if (!_disposed && context.mounted) notice('$error', true);
    } finally {
      working = false;
      _changed();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    path.dispose();
    super.dispose();
  }
}

/// 数据存储目录设置分区：只读路径、原生目录选择、复制、打开与恢复默认。
class DataDirectorySection extends StatelessWidget {
  const DataDirectorySection({
    super.key,
    required this.draft,
    required this.paths,
  });

  final DataDirectoryDraft draft;
  final AppPaths paths;

  Future<void> _copyPath(BuildContext context) async {
    if (draft.working || draft.path.text.isEmpty) return;
    try {
      await Clipboard.setData(ClipboardData(text: draft.path.text));
      if (context.mounted) {
        draft.notice(t(context, 'settings.dataDir.copied'), false);
      }
    } catch (error) {
      if (context.mounted) draft.notice('$error', true);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: draft,
    builder: (BuildContext context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SettingsRow(
          label: t(context, 'settings.dataDir.label'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final Widget box = TextBox(
                    key: const ValueKey('settings-data-path'),
                    controller: draft.path,
                    readOnly: true,
                    contextMenuBuilder: buildAppTextContextMenu,
                    enabled: !draft.working,
                    maxLines: 2,
                    minLines: 1,
                  );
                  final Widget change = Button(
                    key: const ValueKey('settings-change-data-path'),
                    onPressed: draft.working
                        ? null
                        : () => unawaited(draft.change(context)),
                    child: Text(t(context, 'settings.dataDir.change')),
                  );
                  if (Breakpoints.isCompact(context)) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        box,
                        const SizedBox(height: 8),
                        change,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(child: box),
                      const SizedBox(width: 8),
                      change,
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  Button(
                    key: const ValueKey('settings-copy-data-path'),
                    onPressed: draft.working || draft.path.text.isEmpty
                        ? null
                        : () => unawaited(_copyPath(context)),
                    child: Text(t(context, 'settings.dataDir.copy')),
                  ),
                  Button(
                    key: const ValueKey('settings-open-data-path'),
                    onPressed: draft.working
                        ? null
                        : () => unawaited(draft.openDirectory(context)),
                    child: Text(t(context, 'settings.dataDir.open')),
                  ),
                  Button(
                    key: const ValueKey('settings-data-reset'),
                    onPressed: draft.working
                        ? null
                        : () => unawaited(
                            draft.change(context, useDefault: true),
                          ),
                    child: Text(t(context, 'settings.dataDir.reset')),
                  ),
                ],
              ),
              if (draft.pendingRestart)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    t(context, 'settings.dataDir.pendingHint', <String, String>{
                      'path': paths.dataRootPath,
                    }),
                    key: const ValueKey('settings-data-pending'),
                    style: TextStyle(
                      fontSize: 12,
                      color: accentTextColor(context),
                    ),
                  ),
                ),
              if (draft.dataRootOverride != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    t(context, 'settings.dataDir.envOverrideHint'),
                    key: const ValueKey('settings-data-env-override'),
                    style: TextStyle(
                      fontSize: 12,
                      color: mutedTextColor(context),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Container(height: 1, color: hairlineColor(context)),
        ),
      ],
    ),
  );
}
