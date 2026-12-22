import 'package:ebooks/features/audio/tiny_voca/narration_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sentence skip math', () {
    test('sentenceStarts accumulates word counts from zero', () {
      expect(
        NarrationController.sentenceStarts(<int>[2, 3, 1]),
        <int>[0, 2, 5],
      );
    });

    test('sentenceStarts of an empty utterance is empty', () {
      expect(NarrationController.sentenceStarts(<int>[]), isEmpty);
    });
  });
}
