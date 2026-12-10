import 'package:flutter/foundation.dart';

import '../core/models.dart';

/// 顶栏中一本已打开作品的标签项。
@immutable
class BookTab {
  const BookTab({required this.bookId, required this.title});

  final String bookId;
  final String title;

  BookTab copyWith({String? title}) =>
      BookTab(bookId: bookId, title: title ?? this.title);

  @override
  bool operator ==(Object other) =>
      other is BookTab && other.bookId == bookId && other.title == title;

  @override
  int get hashCode => Object.hash(bookId, title);
}

/// 浏览器式标签页内存状态：固定主页标签（activeBookId == null）+ 已打开书籍标签。
///
/// 仅负责纯内存标签序、去重与关闭回退规则；切离保存与守卫由外壳编排。
class WorkspaceTabsController extends ChangeNotifier {
  final List<BookTab> _tabs = <BookTab>[];
  String? _activeBookId;
  bool _disposed = false;

  List<BookTab> get tabs => List<BookTab>.unmodifiable(_tabs);
  String? get activeBookId => _activeBookId;
  bool get isHomeActive => _activeBookId == null;
  BookTab? get activeTab =>
      _activeBookId == null ? null : tabById(_activeBookId!);

  BookTab? tabById(String bookId) {
    final int index = indexOfBook(bookId);
    return index < 0 ? null : _tabs[index];
  }

  bool containsBook(String bookId) => indexOfBook(bookId) >= 0;

  int indexOfBook(String bookId) =>
      _tabs.indexWhere((BookTab tab) => tab.bookId == bookId);

  /// 打开书籍标签；若已打开则直接激活并更新标题。返回是否新建了标签。
  bool openOrActivate(String bookId, String title) {
    final int existing = indexOfBook(bookId);
    if (existing >= 0) {
      bool changed = false;
      if (_tabs[existing].title != title) {
        _tabs[existing] = _tabs[existing].copyWith(title: title);
        changed = true;
      }
      if (_activeBookId != bookId) {
        _activeBookId = bookId;
        changed = true;
      }
      if (changed) _notify();
      return false;
    }
    _tabs.add(BookTab(bookId: bookId, title: title));
    _activeBookId = bookId;
    _notify();
    return true;
  }

  void activateHome() {
    if (_activeBookId == null) return;
    _activeBookId = null;
    _notify();
  }

  bool activateBook(String bookId) {
    if (!containsBook(bookId)) return false;
    if (_activeBookId != bookId) {
      _activeBookId = bookId;
      _notify();
    }
    return true;
  }

  /// 关闭指定书籍标签；若该标签正被激活，优先切至右邻，否则左邻，最后回退主页。
  String? closeBook(String bookId) {
    final int index = indexOfBook(bookId);
    if (index < 0) return _activeBookId;
    _tabs.removeAt(index);
    if (_activeBookId == bookId) {
      _activeBookId = _fallbackAfterRemoval(index);
    }
    _notify();
    return _activeBookId;
  }

  /// 与书库摘要同步：更新重命名后的标题，移除已被删除作品的标签。
  bool syncFromLibrary(Iterable<BookSummary> summaries) {
    final Map<String, String> titles = <String, String>{
      for (final BookSummary summary in summaries) summary.id: summary.title,
    };
    bool changed = false;
    int? removedActiveIndex;
    for (int i = _tabs.length - 1; i >= 0; i--) {
      final BookTab tab = _tabs[i];
      final String? latestTitle = titles[tab.bookId];
      if (latestTitle == null) {
        if (_activeBookId == tab.bookId) removedActiveIndex = i;
        _tabs.removeAt(i);
        changed = true;
      } else if (latestTitle != tab.title) {
        _tabs[i] = tab.copyWith(title: latestTitle);
        changed = true;
      }
    }
    if (removedActiveIndex != null) {
      _activeBookId = _fallbackAfterRemoval(removedActiveIndex);
      changed = true;
    }
    if (changed) _notify();
    return changed;
  }

  void reset() {
    if (_tabs.isEmpty && _activeBookId == null) return;
    _tabs.clear();
    _activeBookId = null;
    _notify();
  }

  String? _fallbackAfterRemoval(int removedIndex) {
    if (_tabs.isEmpty) return null;
    if (removedIndex < _tabs.length) return _tabs[removedIndex].bookId;
    return _tabs[removedIndex - 1].bookId;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
