import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/state/workspace_tabs_controller.dart';

BookSummary _summary(String id, String title) => BookSummary(
  id: id,
  title: title,
  createdAt: DateTime(2026, 12, 9),
  updatedAt: DateTime(2026, 12, 9),
  coverSeed: title.hashCode,
);

void main() {
  test('初始状态仅激活固定主页标签，无书籍标签', () {
    final tabs = WorkspaceTabsController();
    addTearDown(tabs.dispose);
    expect(tabs.isHomeActive, isTrue);
    expect(tabs.activeBookId, isNull);
    expect(tabs.activeTab, isNull);
    expect(tabs.tabs, isEmpty);
  });

  test('每本新书打开新标签，重复打开同一本书切到已有标签并同步标题', () {
    final tabs = WorkspaceTabsController();
    addTearDown(tabs.dispose);
    var notifications = 0;
    tabs.addListener(() => notifications++);

    expect(tabs.openOrActivate('b1', '长夜'), isTrue);
    expect(tabs.openOrActivate('b2', '雪线'), isTrue);
    expect(tabs.tabs.map((t) => (t.bookId, t.title)).toList(), [
      ('b1', '长夜'),
      ('b2', '雪线'),
    ]);
    expect(tabs.activeBookId, 'b2');
    expect(tabs.isHomeActive, isFalse);

    // 重复打开已存在书籍不新建标签，直接激活并更新标题。
    expect(tabs.openOrActivate('b1', '长夜修订'), isFalse);
    expect(tabs.tabs.length, 2);
    expect(tabs.activeBookId, 'b1');
    expect(tabs.activeTab?.title, '长夜修订');
    expect(notifications, 3);

    // 重复激活当前已激活且标题相同的书籍不产生冗余通知。
    expect(tabs.openOrActivate('b1', '长夜修订'), isFalse);
    expect(notifications, 3);
  });

  test('可在固定主页与书籍标签之间自由切换', () {
    final tabs = WorkspaceTabsController();
    addTearDown(tabs.dispose);
    tabs.openOrActivate('b1', '甲');
    tabs.openOrActivate('b2', '乙');

    tabs.activateHome();
    expect(tabs.isHomeActive, isTrue);
    expect(tabs.activeBookId, isNull);
    expect(tabs.tabs.length, 2);

    expect(tabs.activateBook('b1'), isTrue);
    expect(tabs.activeBookId, 'b1');
    expect(tabs.activateBook('missing'), isFalse);
    expect(tabs.activeBookId, 'b1');
  });

  test('关闭标签按浏览器规则回退：非激活保持原焦点，激活优先右邻、其次左邻、最后主页', () {
    final tabs = WorkspaceTabsController();
    addTearDown(tabs.dispose);
    tabs.openOrActivate('b1', '一');
    tabs.openOrActivate('b2', '二');
    tabs.openOrActivate('b3', '三');
    tabs.activateBook('b2');

    // 关闭非激活标签，保持 b2 激活。
    expect(tabs.closeBook('b1'), 'b2');
    expect(tabs.tabs.map((t) => t.bookId).toList(), ['b2', 'b3']);
    expect(tabs.activeBookId, 'b2');

    // 再次打开一个并激活中间项 b2 -> 列表 [b2, b3, b4]。
    tabs.openOrActivate('b4', '四');
    tabs.activateBook('b2');
    // 关闭激活的 b2，优先激活右侧邻居 b3。
    expect(tabs.closeBook('b2'), 'b3');
    expect(tabs.activeBookId, 'b3');

    // 激活最右侧 b4 后关闭它，回退左侧邻居 b3。
    tabs.activateBook('b4');
    expect(tabs.closeBook('b4'), 'b3');
    expect(tabs.activeBookId, 'b3');

    // 关闭最后一本，回退固定主页标签。
    expect(tabs.closeBook('b3'), isNull);
    expect(tabs.isHomeActive, isTrue);
    expect(tabs.tabs, isEmpty);
  });

  test('syncFromLibrary 同步书名修改并移除已删除作品标签', () {
    final tabs = WorkspaceTabsController();
    addTearDown(tabs.dispose);
    tabs.openOrActivate('b1', '旧名一');
    tabs.openOrActivate('b2', '旧名二');
    tabs.openOrActivate('b3', '旧名三');
    tabs.activateBook('b2');

    // 重命名 b1、删除当前激活的 b2。
    final changed = tabs.syncFromLibrary([
      _summary('b1', '新名一'),
      _summary('b3', '旧名三'),
    ]);
    expect(changed, isTrue);
    expect(tabs.tabs.map((t) => (t.bookId, t.title)).toList(), [
      ('b1', '新名一'),
      ('b3', '旧名三'),
    ]);
    // 删除激活项 b2 后切至右邻 b3。
    expect(tabs.activeBookId, 'b3');

    // 无变化时不通知。
    var notifications = 0;
    tabs.addListener(() => notifications++);
    expect(
      tabs.syncFromLibrary([_summary('b1', '新名一'), _summary('b3', '旧名三')]),
      isFalse,
    );
    expect(notifications, 0);
  });
}
