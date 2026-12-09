import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/state/workspace_controller.dart';
import 'package:no_white_writer/ui/chapter_pane.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/widget_harness.dart';

void main() {
  testWidgets(
    'right-click target marker preserves selection and clears on Escape or outside tap',
    (tester) async {
      final h = await widgetHarness(tester);
      final book = (await tester.runAsync(() async {
        final summary = await h.app.library.createBook('章节右键目标');
        final book = await h.app.library.openBook(summary);
        final volume = book.volumes.first;
        await h.app.library.structure.appendChapter(
          book,
          volume,
          title: '非当前章',
        );
        await h.app.library.setVolumeExpanded(book, volume.id, true);
        return book;
      }))!;
      final workspace = WorkspaceController(
        book: book,
        library: h.app.library,
        editor: h.app.editor,
      );
      addTearDown(workspace.dispose);
      final volume = book.volumes.first;
      final current = volume.chapters.first;
      final target = volume.chapters.last;
      expect(
        await tester.runAsync(
          () => workspace.initialize(preferredChapter: current),
        ),
        isTrue,
      );
      await tester.pumpWidget(
        FluentApp(
          theme: buildFluentTheme(AppThemeData.light),
          home: ChapterPane(workspace: workspace, expanded: {volume.id}),
        ),
      );
      await tester.pumpAndSettle();
      expect(workspace.chapter?.id, current.id);

      Finder rowFor(ChapterMeta chapter) =>
          find.byKey(ValueKey('chapter-row-${chapter.id}'));
      Color markerColor(ChapterMeta chapter) => tester
          .widget<ColoredBox>(
            find.byKey(ValueKey('chapter-context-marker-${chapter.id}')),
          )
          .color;
      Future<void> secondaryClick(Finder row) async {
        final gesture = await tester.startGesture(
          tester.getCenter(row),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await gesture.up();
        await tester.pumpAndSettle();
      }

      final targetRow = rowFor(target);
      final activeRow = rowFor(current);
      final accent = accentTextColor(tester.element(targetRow));
      expect(markerColor(target), Colors.transparent);

      await secondaryClick(targetRow);
      expect(find.byKey(const ValueKey('context-menu')), findsOneWidget);
      expect(markerColor(target), accent);
      expect(workspace.chapter?.id, current.id);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(markerColor(target), Colors.transparent);
      expect(workspace.chapter?.id, current.id);

      await secondaryClick(activeRow);
      expect(find.byKey(const ValueKey('context-menu')), findsOneWidget);
      expect(markerColor(current), accent);
      expect(workspace.chapter?.id, current.id);
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('context-menu')), findsNothing);
      expect(markerColor(current), Colors.transparent);
      expect(workspace.chapter?.id, current.id);
      await finishWidget(tester, h);
    },
  );
}
