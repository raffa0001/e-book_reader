import 'dart:async';

import 'package:ebooks/features/audio/tiny_voca/narration_controller.dart';
import 'package:ebooks/features/audio/tiny_voca/synthesis.dart';
import 'package:ebooks/features/reader/read_aloud_sheet.dart';
import 'package:ebooks/features/reader/tiny_voca_sheet.dart';
import 'package:flutter_readium/flutter_readium.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'one read aloud sheet switches engines and stops system speech',
    (WidgetTester tester) async {
      final NarrationController narration = NarrationController();
      addTearDown(narration.dispose);
      int systemStops = 0;

      Future<void> noop() async {}
      Future<void> countSystemStop() async {
        systemStops++;
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReadAloudSheet(
              initialVoices: const <ReaderTTSVoice>[],
              loadVoices: () async => const <ReaderTTSVoice>[],
              bookLanguage: 'en',
              voiceId: null,
              systemSpeed: 1,
              follow: true,
              systemEnabled: false,
              systemState: TimebasedState.none,
              stateStream: const Stream<ReadiumTimebasedState>.empty(),
              onPlay: noop,
              onPause: noop,
              onResume: noop,
              onStopSystem: countSystemStop,
              onPrevious: noop,
              onNext: noop,
              onSelectVoice: (ReaderTTSVoice voice) async {},
              onSystemSpeedChanged: (double speed) async {},
              onFollowChanged: (bool follow) async {},
              narration: narration,
              text: 'A sentence.',
              tinyVoice: TinyVocaVoice.f2,
              tinySpeed: 1,
              onTinyVoiceChanged: (TinyVocaVoice voice) async {},
              onTinySpeedChanged: (double speed) async {},
              onError: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Read aloud'), findsOneWidget);
      expect(find.text('Phone voices'), findsOneWidget);
      expect(find.text('On-device voices'), findsOneWidget);
      expect(find.byType(OnDeviceVoiceControls), findsNothing);

      await tester.tap(find.text('On-device voices'));
      await tester.pump();

      expect(find.byType(OnDeviceVoiceControls), findsOneWidget);
      expect(systemStops, 1);
    },
  );
}
