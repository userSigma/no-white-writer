import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/state/library_controller.dart';
import 'package:no_white_writer/ui/book_details_dialog.dart';
import 'package:no_white_writer/ui/editor_page.dart';

import 'support/app_harness.dart';
import 'support/page_harness.dart';
import 'support/widget_harness.dart';

void main() {
  testWidgets('新建表单单行50字、备注固定三行，回车只移焦', (WidgetTester tester) async {
    final AppHarness h = await widgetHarness(tester);
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await tester.tap(find.byKey(const ValueKey('shelf-create')));
    await tester.pumpAndSettle();
    final Finder name = find.byKey(const ValueKey('book-title-input'));
    final Finder notes = find.byKey(const ValueKey('book-notes-input'));
    expect(name, findsOneWidget);
    expect(notes, findsOneWidget);
    final TextBox nameBox = tester.widget<TextBox>(name);
    final TextBox notesBox = tester.widget<TextBox>(notes);
    expect(nameBox.maxLines, 1);
    expect(nameBox.maxLength, 50);
    expect(nameBox.placeholder, '请输入作品名称');
    expect(find.text('作品名称（必填，最多 50 字）'), findsOneWidget);
    final Finder createButton = find.widgetWithText(FilledButton, '创建');
    expect(tester.widget<FilledButton>(createButton).onPressed, isNull);
    await tester.enterText(name, '   ');
    await tester.pump();
    expect(tester.widget<FilledButton>(createButton).onPressed, isNull);
    await tester.enterText(name, '有效书名');
    await tester.pump();
    expect(tester.widget<FilledButton>(createButton).onPressed, isNotNull);
    await tester.enterText(name, '');
    await tester.pump();
    expect(tester.widget<FilledButton>(createButton).onPressed, isNull);
    expect(notesBox.minLines, 3);
    expect(notesBox.maxLines, 3);
    await tester.enterText(name, '👩‍💻' * 51);
    expect(nameBox.controller!.text, '👩‍💻' * 50);
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: '中' * 51,
        selection: const TextSelection.collapsed(offset: 51),
        composing: const TextRange(start: 50, end: 51),
      ),
    );
    await tester.pump();
    expect(nameBox.controller!.text, '中' * 51);
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: '中' * 51,
        selection: const TextSelection.collapsed(offset: 51),
      ),
    );
    await tester.pump();
    expect(nameBox.controller!.text, '中' * 50);
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    expect(notesBox.focusNode!.hasFocus, isTrue);
    expect(h.app.library.books, isEmpty);
    await tester.enterText(notes, '一\n二\n三\n四\n五');
    expect(tester.widget<TextBox>(notes).maxLines, 3);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(h.app.library.books, isEmpty);
    await finishWidget(tester, h);
  });

  testWidgets('按书名排序新建作品仍打开创建目标并持久化备注', (WidgetTester tester) async {
    final AppHarness h = await widgetHarness(tester);
    await tester.runAsync(() => h.app.library.createBook('A旧作品'));
    h.app.library.setSort(LibrarySort.title);
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await tester.tap(find.byKey(const ValueKey('shelf-create')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('book-title-input')),
      'Z新作品',
    );
    await tester.enterText(
      find.byKey(const ValueKey('book-notes-input')),
      '备注一\n备注二',
    );
    await tester.tap(find.text('创建'));
    await finishIo(
      tester,
      until: () => h.app.editor.book?.title == 'Z新作品' && editorReady(tester),
    );
    expect(find.byType(EditorPage), findsOneWidget);
    expect(h.app.editor.book?.title, 'Z新作品');
    expect(h.app.editor.book?.notes, '备注一\n备注二');
    expect(find.byKey(const ValueKey('add-volume')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('book-menu-button')));
    await tester.pumpAndSettle();
    expect(find.text('新建卷'), findsOneWidget);
    expect(find.text('自动章节序号设置'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('旧长书名仅改备注不裁切，表单失败留草稿且提交去重', (WidgetTester tester) async {
    final String oldTitle = '旧' * 60;
    int calls = 0;
    final Completer<bool> submitted = Completer<bool>();
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (BuildContext context) => Button(
            child: const Text('打开表单'),
            onPressed: () => showDialog<bool>(
              context: context,
              builder: (_) => BookDetailsDialog<bool>(
                initialTitle: oldTitle,
                initialNotes: '旧备注',
                onSave: (String title, String notes) async {
                  calls++;
                  expect(title, oldTitle);
                  expect(notes, '新备注');
                  if (calls == 1) throw StateError('模拟失败');
                  return submitted.future;
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开表单'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('book-notes-input')),
      '新备注',
    );
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('未保存'), findsOneWidget);
    expect(
      tester
          .widget<TextBox>(find.byKey(const ValueKey('book-title-input')))
          .controller!
          .text,
      oldTitle,
    );
    await tester.tap(find.text('保存'));
    await tester.pump();
    expect(calls, 2);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '保存中…'))
          .onPressed,
      isNull,
    );
    submitted.complete(true);
    await tester.pumpAndSettle();
    expect(find.byType(BookDetailsDialog<bool>), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
