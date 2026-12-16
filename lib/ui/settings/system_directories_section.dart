import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/storage/app_paths.dart';
import 'settings_row.dart';

/// 设置「文件」分类中的系统目录快捷入口：打开日志目录。
class SystemDirectoriesSection extends StatelessWidget {
  const SystemDirectoriesSection({
    super.key,
    required this.paths,
    required this.disabled,
    required this.onOpenDirectory,
  });

  final AppPaths paths;
  final bool disabled;
  final Future<void> Function(String directory) onOpenDirectory;

  @override
  Widget build(BuildContext context) => SettingsRow(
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
