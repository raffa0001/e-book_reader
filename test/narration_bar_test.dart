import 'package:ebooks/features/audio/tiny_voca/narration_controller.dart';
import 'package:ebooks/features/reader/narration_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('play is disabled while preparing, close always works', (
    WidgetTester tester,
  ) async {
    int plays = 0;
    int closes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NarrationBar(
            status: NarrationStatus.preparing,
            words: const <SpokenWord>[],
            current: -1,
            onPlayPause: () => plays++,
            onPrevious: () {},
            onNext: () {},
            onSettings: () {},
            onClose: () => closes++,
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Play'));
    await tester.tap(find.byTooltip('Stop reading'));
    expect(plays, 0);
    expect(closes, 1);
  });
}
