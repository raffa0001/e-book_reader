import 'dart:typed_data';

/// Wraps mono float32 samples in a 16-bit PCM WAV container that audioplayers
/// accepts as a byte source. The model emits values in roughly [-1, 1].
Uint8List encodeWav(Float32List samples, int sampleRate) {
  final int dataBytes = samples.length * 2;
  final Uint8List wav = Uint8List(44 + dataBytes);
  final ByteData b = ByteData.view(wav.buffer);
  void text(int offset, String s) {
    for (int i = 0; i < s.length; i++) {
      wav[offset + i] = s.codeUnitAt(i);
    }
  }

  text(0, 'RIFF');
  b.setUint32(4, 36 + dataBytes, Endian.little);
  text(8, 'WAVE');
  text(12, 'fmt ');
  b.setUint32(16, 16, Endian.little); // PCM chunk size
  b.setUint16(20, 1, Endian.little); // PCM format
  b.setUint16(22, 1, Endian.little); // mono
  b.setUint32(24, sampleRate, Endian.little);
  b.setUint32(28, sampleRate * 2, Endian.little); // byte rate
  b.setUint16(32, 2, Endian.little); // block align
  b.setUint16(34, 16, Endian.little); // bits per sample
  text(36, 'data');
  b.setUint32(40, dataBytes, Endian.little);

  int o = 44;
  for (final double s in samples) {
    final double clamped = s < -1 ? -1 : (s > 1 ? 1 : s);
    b.setInt16(o, (clamped * 32767).round(), Endian.little);
    o += 2;
  }
  return wav;
}
