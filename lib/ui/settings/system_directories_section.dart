import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/storage/app_paths.dart';
import '../theme/tokens.dart';
import 'settings_row.dart';

/// 设置「文件」分类中的系统目录快捷入口：桌面端打开日志目录，移动端提供只读路径与分享最新日志。
class SystemDirectoriesSection extends StatelessWidget {
  const SystemDirectoriesSection({
    super.key,
    required this.paths,
    required this.disabled,
    required this.onOpenDirectory,
    this.supportsOpenDirectory = true,
    this.onShareLatestLog,
    this.onCopyLogsPath,
  });

  final AppPaths paths;
  final bool disabled;
  final Future<void> Function(String directory) onOpenDirectory;
  final bool supportsOpenDirectory;
  final Future<void> Function()? onShareLatestLog;
  final Future<void> Function()? onCopyLogsPath;

  @override
  Widget build(BuildContext context) {
    if (supportsOpenDirectory) {
      return SettingsRow(
        label: t(context, 'settings.systemDir'),
        showDivider: false,
        child: Button(
          key: const ValueKey('settings-system-logs-dir'),
          onPressed: disabled
              ? null
              : () => unawaited(onOpenDirectory(paths.logsDir)),
          child: Text(t(context, 'settings.logsDir')),
        ),
      );
    }
    return SettingsRow(
      label: t(context, 'settings.systemDir'),
      stacked: true,
      showDivider: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: paperOrInk(context),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: hairlineColor(context)),
            ),
            child: SelectableText(
              paths.logsDir,
              key: const ValueKey('settings-logs-path'),
              style: TextStyle(fontSize: 12.5, color: mutedTextColor(context)),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              if (onShareLatestLog != null)
                Button(
                  key: const ValueKey('settings-share-latest-log'),
                  onPressed: disabled
                      ? null
                      : () => unawaited(onShareLatestLog!()),
                  child: Text(t(context, 'settings.logsShare')),
                ),
              if (onCopyLogsPath != null)
                Button(
                  key: const ValueKey('settings-copy-logs-path'),
                  onPressed: disabled
                      ? null
                      : () => unawaited(onCopyLogsPath!()),
                  child: Text(t(context, 'settings.dataDir.copy')),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
