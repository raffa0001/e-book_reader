import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:onnxruntime/onnxruntime.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'synthesis.dart';

/// Loads the int8 tiny-voca ONNX model and runs inference off the UI isolate.
///
/// The asset is copied to app-private storage once (onnxruntime needs a real
/// file path); subsequent launches reuse it. Inference uses `runAsync`, so a
/// 24 kHz chunk never blocks rendering or the scroll gesture.
class TinyVocaEngine {
  TinyVocaEngine({this.modelFile, this.options});

  final File? modelFile;
  final OrtSessionOptions? options;

  OrtSession? _session;
  Future<void>? _initFuture;

  bool get isReady => _session != null;

  Future<void> initialize() {
    final OrtSession? session = _session;
    if (session != null) {
      return Future<void>.value();
    }
    final Future<void>? pending = _initFuture;
    if (pending != null) {
      return pending;
    }
    final Future<void> future = _init();
    _initFuture = future;
    return future.whenComplete(() => _initFuture = null);
  }

  Future<void> _init() async {
    OrtEnv.instance.init();
    final File file = modelFile ?? await _materializeAsset();
    final OrtSessionOptions? given = options;
    // Creating the session reads and optimizes the whole model: off the UI
    // isolate, then adopted here by address.
    _session = given != null
        ? OrtSession.fromFile(file, given)
        : OrtSession.fromAddress(await _createSession(file.path));
  }

  static Future<int> _createSession(String path) => Isolate.run(() {
    OrtEnv.instance.init();
    final OrtSessionOptions opts = OrtSessionOptions()
      ..setIntraOpNumThreads(2)
      ..setSessionGraphOptimizationLevel(GraphOptimizationLevel.ortEnableAll);
    try {
      return OrtSession.fromFile(File(path), opts).address;
    } finally {
      opts.release();
    }
  });

  Future<File> _materializeAsset() async {
    final Directory dir =
        await getApplicationSupportDirectory(); // app-private, survives SAF
    final File target = File(p.join(dir.path, 'tiny_voca', 'model.onnx'));
    const String asset = 'assets/tiny_voca/model.onnx';
    final ByteData data = await rootBundle.load(asset);
    final int wanted = data.lengthInBytes;
    if (target.existsSync() && target.lengthSync() == wanted) {
      return target;
    }
    await target.parent.create(recursive: true);
    await target.writeAsBytes(
      data.buffer.asUint8List(data.offsetInBytes, wanted),
      flush: true,
    );
    return target;
  }

  /// Synthesize one chunk of phonemes. `voice` is the integer index from
  /// [TinyVocaVoice]; `speed` is clamped to the model's usable 0.7-1.5 range.
  Future<SynthesisResult> synthesize(
    PhonemeInput input, {
    required TinyVocaVoice voice,
    double speed = 1.0,
    double pitchShift = 0.0,
    double pitchRange = 1.0,
  }) async {
    await initialize();
    final OrtSession session = _session!;
    if (input.ids.isEmpty) {
      return SynthesisResult(audio: Float32List(0), durations: <int>[]);
    }
    final double safeSpeed = speed.clamp(0.7, 1.5).toDouble();

    final List<OrtValue> inputs = <OrtValue>[
      OrtValueTensor.createTensorWithDataList(Int64List.fromList(input.ids), [
        1,
        input.ids.length,
      ]),
      OrtValueTensor.createTensorWithDataList(
        Int64List.fromList(input.stress),
        [1, input.stress.length],
      ),
      OrtValueTensor.createTensorWithDataList(
        Int64List.fromList(<int>[voice.voiceIndex]),
        [1],
      ),
      OrtValueTensor.createTensorWithDataList(
        Float32List.fromList(<double>[safeSpeed]),
        [1],
      ),
      OrtValueTensor.createTensorWithDataList(
        Float32List.fromList(<double>[pitchShift]),
        [1],
      ),
      OrtValueTensor.createTensorWithDataList(
        Float32List.fromList(<double>[pitchRange]),
        [1],
      ),
    ];
    final OrtRunOptions runOptions = OrtRunOptions();
    try {
      final List<OrtValue?>? maybeOutputs = await session.runAsync(
        runOptions,
        <String, OrtValue>{
          'tokens': inputs[0],
          'stress': inputs[1],
          'voice': inputs[2],
          'speed': inputs[3],
          'pitch_shift': inputs[4],
          'pitch_range': inputs[5],
        },
      );
      final List<OrtValue?> outputs = maybeOutputs ?? <OrtValue?>[];
      final List<String> names = session.outputNames;
      final OrtValue? audioValue = outputs[names.indexOf('audio')];
      final OrtValue? durationValue = outputs[names.indexOf('durations')];
      if (audioValue == null || durationValue == null) {
        throw StateError('tiny-voca returned no audio/durations');
      }
      final List<double> flatAudio = _flatten<double>(audioValue.value);
      final List<int> durations = _flatten<int>(durationValue.value)
          .map((v) => (v as num).round())
          .toList();
      final SynthesisResult result = SynthesisResult(
        audio: Float32List.fromList(flatAudio),
        durations: durations,
      );
      for (final OrtValue? out in outputs) {
        out?.release();
      }
      return result;
    } finally {
      runOptions.release();
      for (final OrtValue input in inputs) {
        input.release();
      }
    }
  }

  static List<T> _flatten<T>(dynamic value) {
    final List<T> out = <T>[];
    void rec(dynamic x) {
      if (x is List) {
        for (final e in x) {
          rec(e);
        }
      } else if (x != null) {
        out.add(x as T);
      }
    }

    rec(value);
    return out;
  }

  void dispose() {
    _session?.release();
    _session = null;
    OrtEnv.instance.release();
  }
}
