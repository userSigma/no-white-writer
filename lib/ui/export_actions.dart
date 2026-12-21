import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';

import '../core/i18n/i18n.dart';
import '../state/export_controller.dart';
import 'context_menu.dart';
import 'export_notice.dart';

/// 构造右键菜单中的「导出」二级子菜单（TXT / EPUB）。
MenuAction buildExportMenuAction(
  BuildContext context, {
  required String label,
  String idPrefix = 'export',
}) => MenuAction(
  idPrefix,
  label,
  children: <MenuAction>[
    MenuAction('$idPrefix-txt', t(context, 'export.format.txt')),
    MenuAction('$idPrefix-epub', t(context, 'export.format.epub')),
  ],
);

/// 解析由 [buildExportMenuAction] 产出的子菜单动作 ID；非导出项返回 null。
ExportFormat? parseExportMenuAction(
  String? action, {
  String idPrefix = 'export',
}) {
  if (action == '$idPrefix-txt') return ExportFormat.txt;
  if (action == '$idPrefix-epub') return ExportFormat.epub;
  return null;
}

class _ExportShareException implements Exception {
  const _ExportShareException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 书／卷／章共用的交互式导出流程：桌面端先调系统目录选择对话框，移动端直存默认导出目录，再执行严格快照导出并展示结果。
///
/// - 用户在目录对话框中取消时静默结束，不弹错误也不写文件；
/// - 写盘/读盘失败点击「重试」沿用本次已选目录，无需重复弹窗选目录；
/// - 目录解析/选择器本身异常点击「重试」会重新解析或打开目录选择对话框。
Future<void> runInteractiveExport({
  required BuildContext context,
  required ExportController exporter,
  required ExportTarget Function() buildTarget,
  required String label,
  required ExportFormat format,
  Future<String?> Function({String? initialDirectory})? selectDirectory,
  required String? fallbackDirectory,
  Future<String> Function()? resolveDirectDirectory,
  Future<bool> Function(String path)? shareFile,
  Future<bool> Function(String path)? revealPath,
  String? preselectedDirectory,
}) async {
  if (exporter.busy) {
    if (context.mounted) {
      await showExportNotice(
        context,
        title: label,
        message: t(context, 'export.busy'),
      );
    }
    return;
  }

  String? targetDir = preselectedDirectory;
  if (targetDir == null) {
    try {
      if (resolveDirectDirectory != null) {
        targetDir = await exporter.resolveDirectOutputDirectory(
          resolveDirectDirectory,
        );
      } else if (selectDirectory != null) {
        targetDir = await exporter.pickOutputDirectory(
          selectDirectory,
          fallbackDirectory: fallbackDirectory,
        );
      } else {
        return;
      }
    } catch (error) {
      if (!context.mounted) return;
      await showExportNotice(
        context,
        title: t(context, 'export.failed.title', <String, String>{
          'label': label,
        }),
        message: '$error',
        onRetry: () {
          if (context.mounted) {
            unawaited(
              runInteractiveExport(
                context: context,
                exporter: exporter,
                buildTarget: buildTarget,
                label: label,
                format: format,
                selectDirectory: selectDirectory,
                fallbackDirectory: fallbackDirectory,
                resolveDirectDirectory: resolveDirectDirectory,
                shareFile: shareFile,
                revealPath: revealPath,
              ),
            );
          }
        },
      );
      return;
    }
    if (targetDir == null || !context.mounted) return;
  }

  final String chosenDir = targetDir;
  try {
    final File? file = await exporter.export(
      buildTarget(),
      outputDirectory: chosenDir,
    );
    if (!context.mounted) return;
    if (file == null) {
      await showExportNotice(
        context,
        title: label,
        message: exporter.message ?? t(context, 'export.empty'),
      );
      return;
    }
    final String dir = file.parent.path;
    final String openDirFailed = t(context, 'export.openDir.failed');
    final String shareUnavailable =
        Localizations.maybeLocaleOf(context)?.languageCode == 'en'
        ? 'Unable to open system share sheet'
        : '系统未能打开分享面板';
    final String doneBodyKey = switch (format) {
      ExportFormat.txt => 'export.done.body.txt',
      ExportFormat.epub => 'export.done.body.epub',
    };
    await showExportNotice(
      context,
      title: t(context, 'export.done.title', <String, String>{'label': label}),
      message: t(context, doneBodyKey),
      filePath: file.path,
      shareFile: shareFile == null
          ? null
          : (filePath) async {
              if (!await shareFile(filePath)) {
                throw _ExportShareException(shareUnavailable);
              }
            },
      openDirectory: revealPath == null
          ? null
          : (_) async {
              if (!await revealPath(dir)) {
                throw StateError(openDirFailed);
              }
            },
    );
  } catch (error) {
    if (!context.mounted) return;
    await showExportNotice(
      context,
      title: t(context, 'export.failed.title', <String, String>{
        'label': label,
      }),
      message: '$error',
      onRetry: () {
        if (context.mounted) {
          unawaited(
            runInteractiveExport(
              context: context,
              exporter: exporter,
              buildTarget: buildTarget,
              label: label,
              format: format,
              selectDirectory: selectDirectory,
              fallbackDirectory: fallbackDirectory,
              resolveDirectDirectory: resolveDirectDirectory,
              shareFile: shareFile,
              revealPath: revealPath,
              preselectedDirectory: chosenDir,
            ),
          );
        }
      },
    );
  }
}
