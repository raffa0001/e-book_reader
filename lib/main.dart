// Spike: prove flutter_readium opens and renders an EPUB on Android.
// Opens the generated assets/spike/reading_room.epub. Replace with the real
// library/reader app in Phase 1.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

// Spike uses flutter/material; the project-wide switch to material_ui
// (the Flutter 3.50 template default) happens in Phase 1.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_readium/flutter_readium.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SpikeApp());
}

class SpikeApp extends StatelessWidget {
  const SpikeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'E-Books (readium spike)',
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF8B5E3C),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        brightness: ui.Brightness.dark,
        colorSchemeSeed: const Color(0xFF8B5E3C),
        useMaterial3: true,
      ),
      home: const ReaderScreen(),
    );
  }
}

class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key});

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  final _readium = FlutterReadium();
  Publication? _publication;
  Object? _error;
  String _status = 'copying spike EPUB…';

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      // Readium wants a file URL; assets must be copied out of the bundle.
      final bytes = await rootBundle.load('assets/spike/reading_room.epub');
      final dir = await Directory.systemTemp.createTemp('ebooks_spike');
      final file = File('${dir.path}/reading_room.epub')
        ..writeAsBytesSync(bytes.buffer.asUint8List());
      _status = 'opening ${file.path}…';
      final publication = await _readium.openPublication(file.path);
      if (!mounted) {
        await _readium.closePublication();
        return;
      }
      setState(() => _publication = publication);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    unawaited(_readium.closePublication());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: SelectableText(
            'READIUM SPIKE ERROR\n$_error',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      );
    }
    if (_publication == null) {
      return Center(child: Text(_status));
    }
    return ReadiumReaderWidget(publication: _publication!);
  }
}
