import 'dart:io';

import '../platform/path_utils.dart';
import 'data_directory_config.dart';

/// 目标目录状态，用于决定切换时直接生效、确认切换或询问是否复制现有数据。
enum DataDirectoryTargetState { sameAsActive, emptyTarget, hasExistingData }

/// 数据存储目录的校验、探测、无损复制与配置持久化。
class DataDirectoryService {
  const DataDirectoryService();

  static const List<String> _copyableFiles = <String>[
    'library.json',
    'settings.json',
  ];

  static const List<String> _copyableDirs = <String>[
    'books',
    'trash',
    'languages',
  ];

  Future<DataDirectoryTargetState> inspectTarget(
    Directory activeDir,
    Directory targetDir,
  ) async {
    if (isSameDirectoryPath(activeDir.path, targetDir.path)) {
      return DataDirectoryTargetState.sameAsActive;
    }
    if (await hasExistingData(targetDir)) {
      return DataDirectoryTargetState.hasExistingData;
    }
    return DataDirectoryTargetState.emptyTarget;
  }

  /// 目标目录是否已有不白写作的作品或索引数据。
  Future<bool> hasExistingData(Directory dir) async {
    if (!await dir.exists()) return false;
    if (await File(pathJoin(dir.path, 'library.json')).exists()) {
      return true;
    }
    final Directory books = Directory(pathJoin(dir.path, 'books'));
    if (await books.exists()) {
      await for (final FileSystemEntity entity in books.list(
        followLinks: false,
      )) {
        if (entity is Directory) return true;
      }
    }
    return false;
  }

  /// 当前目录是否存在值得复制到新目录的作品、设置、回收站或语言包。
  Future<bool> hasCopyableData(Directory dir) async {
    if (!await dir.exists()) return false;
    for (final String name in _copyableFiles) {
      if (await File(pathJoin(dir.path, name)).exists()) return true;
    }
    for (final String name in _copyableDirs) {
      final Directory sub = Directory(pathJoin(dir.path, name));
      if (!await sub.exists()) continue;
      await for (final FileSystemEntity _ in sub.list(followLinks: false)) {
        return true;
      }
    }
    return false;
  }

  /// 验证目标目录可创建且可写入，不留残余探测文件。
  Future<void> ensureWritable(Directory targetDir) async {
    await targetDir.create(recursive: true);
    final File probe = File(
      pathJoin(
        targetDir.path,
        '.nww_write_probe_${DateTime.now().microsecondsSinceEpoch}.tmp',
      ),
    );
    await probe.writeAsString('ok', flush: true);
    try {
      await probe.delete();
    } catch (_) {
      // 删除探测文件失败不影响可写性判断，但正常路径会立即清理。
    }
  }

  /// 将现有作品、设置、回收站与语言包复制到新目录，绝不删除原目录内容。
  /// 跳过 `instance.lock` 与 `logs/`，并拒绝跟随符号链接。
  Future<void> copyUserData(Directory source, Directory target) async {
    if (isSameDirectoryPath(source.path, target.path)) return;
    if (isNestedDirectoryPath(source.path, target.path)) {
      throw FileSystemException('不能选择当前数据目录的子目录或父目录', target.path);
    }
    await target.create(recursive: true);
    for (final String name in _copyableFiles) {
      final File srcFile = File(pathJoin(source.path, name));
      if (await FileSystemEntity.type(srcFile.path, followLinks: false) !=
          FileSystemEntityType.file) {
        continue;
      }
      final File destFile = File(pathJoin(target.path, name));
      if (!await destFile.exists()) {
        await destFile.writeAsBytes(await srcFile.readAsBytes(), flush: true);
      }
    }
    for (final String name in _copyableDirs) {
      final Directory srcDir = Directory(pathJoin(source.path, name));
      if (await FileSystemEntity.type(srcDir.path, followLinks: false) !=
          FileSystemEntityType.directory) {
        continue;
      }
      await _copyDirectoryRecursive(
        srcDir,
        Directory(pathJoin(target.path, name)),
      );
    }
    for (final String name in const <String>[
      'logs',
      'books',
      'trash',
      'languages',
    ]) {
      await Directory(pathJoin(target.path, name)).create(recursive: true);
    }
  }

  Future<void> _copyDirectoryRecursive(
    Directory source,
    Directory target,
  ) async {
    await target.create(recursive: true);
    await for (final FileSystemEntity entity in source.list(
      followLinks: false,
    )) {
      final String name = fileNameOf(entity.path);
      if (name == 'instance.lock') continue;
      final String destPath = pathJoin(target.path, name);
      if (entity is Link) {
        throw FileSystemException('数据目录包含不支持复制的符号链接', entity.path);
      }
      if (entity is Directory) {
        await _copyDirectoryRecursive(entity, Directory(destPath));
      } else if (entity is File) {
        final File destFile = File(destPath);
        if (!await destFile.exists()) {
          await destFile.writeAsBytes(await entity.readAsBytes(), flush: true);
        }
      }
    }
  }

  /// 校验目标目录、按需复制现有数据并原子更新指针文件。
  /// 返回持久化后的自定义路径（恢复默认或等于默认路径时返回 null）。
  Future<String?> applyChange({
    required Directory activeDir,
    required Directory defaultDir,
    required DataDirectoryStore store,
    required String? targetPath,
    bool copyExistingData = false,
  }) async {
    final String trimmed = (targetPath ?? '').trim();
    final String effectivePath = trimmed.isEmpty
        ? normalizeDirectoryPath(defaultDir.path)
        : normalizeDirectoryPath(trimmed);
    final String? persisted =
        isSameDirectoryPath(effectivePath, defaultDir.path)
        ? null
        : effectivePath;

    if (!isSameDirectoryPath(activeDir.path, effectivePath)) {
      if (isNestedDirectoryPath(activeDir.path, effectivePath)) {
        throw FileSystemException('不能选择当前数据目录的子目录或父目录', effectivePath);
      }
      final Directory targetDir = Directory(effectivePath);
      await ensureWritable(targetDir);
      if (copyExistingData) {
        await copyUserData(activeDir, targetDir);
      }
    }
    await store.saveCustomDirectory(persisted);
    return persisted;
  }
}
