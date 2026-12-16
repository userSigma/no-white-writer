import 'package:fluent_ui/fluent_ui.dart';

import '../core/i18n/i18n.dart';
import 'theme/tokens.dart';

/// 只呈现导出结果，不做任何文件 IO；打开目录与分享文件由调用方注入。
Future<void> showExportNotice(
  BuildContext context, {
  required String title,
  String? message,
  String? filePath,
  Future<void> Function(String path)? openDirectory,
  Future<void> Function(String path)? shareFile,
  VoidCallback? onRetry,
}) => showDialog<void>(
  context: context,
  builder: (context) => _ExportNoticeDialog(
    title: title,
    message: message,
    filePath: filePath,
    openDirectory: openDirectory,
    shareFile: shareFile,
    onRetry: onRetry,
  ),
);

class _ExportNoticeDialog extends StatefulWidget {
  const _ExportNoticeDialog({
    required this.title,
    this.message,
    this.filePath,
    this.openDirectory,
    this.shareFile,
    this.onRetry,
  });
  final String title;
  final String? message;
  final String? filePath;
  final Future<void> Function(String path)? openDirectory;
  final Future<void> Function(String path)? shareFile;
  final VoidCallback? onRetry;

  @override
  State<_ExportNoticeDialog> createState() => _ExportNoticeDialogState();
}

class _ExportNoticeDialogState extends State<_ExportNoticeDialog> {
  String? _openError;
  bool _opening = false;
  String? _shareError;
  bool _sharing = false;

  Future<void> _open() async {
    final path = widget.filePath;
    final open = widget.openDirectory;
    if (path == null || open == null || _opening) return;
    setState(() => _opening = true);
    try {
      await open(path);
    } catch (error) {
      if (mounted) setState(() => _openError = '$error');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  String _formatShareError(Object error) {
    if (error is StateError) return error.message;
    return '$error';
  }

  Future<void> _share() async {
    final path = widget.filePath;
    final share = widget.shareFile;
    if (path == null || share == null || _sharing) return;
    setState(() {
      _sharing = true;
      _shareError = null;
    });
    try {
      await share(path);
    } catch (error) {
      if (mounted) setState(() => _shareError = _formatShareError(error));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final path = widget.filePath;
    final openError = _openError;
    final shareError = _shareError;
    final retry = widget.onRetry;
    return ContentDialog(
      title: Text(widget.title),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message != null) SelectableText(message),
          if (path != null) ...[
            const SizedBox(height: 8),
            Container(
              key: const ValueKey('export-result-path-box'),
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: paperOrInk(context),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: hairlineColor(context)),
              ),
              child: SelectableText(
                path,
                key: const ValueKey('export-result-path'),
              ),
            ),
          ],
          if (openError != null) ...[
            const SizedBox(height: 8),
            Text(
              '打开文件夹失败：$openError',
              key: const ValueKey('export-open-error'),
              style: TextStyle(fontSize: 12, color: dangerColor(context)),
            ),
          ],
          if (shareError != null) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                t(context, 'export.shareFailed', <String, String>{
                  'error': shareError,
                }),
                key: const ValueKey('export-share-error'),
                style: TextStyle(fontSize: 12, color: dangerColor(context)),
              ),
            ),
          ],
        ],
      ),
      actions: [
        if (path != null && widget.shareFile != null)
          Button(
            key: const ValueKey('export-share-file'),
            onPressed: _sharing ? null : _share,
            child: Text(t(context, 'export.share')),
          ),
        if (path != null && widget.openDirectory != null)
          Button(
            key: const ValueKey('export-open-directory'),
            onPressed: _opening ? null : _open,
            child: const Text('打开文件夹'),
          ),
        if (retry != null)
          Button(
            key: const ValueKey('export-retry'),
            onPressed: () {
              Navigator.pop(context);
              retry();
            },
            child: const Text('重试'),
          ),
        FilledButton(
          key: const ValueKey('export-close'),
          onPressed: () => Navigator.pop(context),
          child: const Text('知道了'),
        ),
      ],
    );
  }
}
