import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:record/record.dart';

void main() {
  runApp(const NotasVozApp());
}

class NotasVozApp extends StatelessWidget {
  const NotasVozApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Notas de Voz',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final AudioRecorder _rec = AudioRecorder(); // paquete 'record'
  final AudioPlayer _player = AudioPlayer();  // paquete 'just_audio'
  bool _isRecording = false;
  int _seconds = 0;
  Timer? _timer;
  Directory? _recDir;
  List<FileSystemEntity> _files = [];

  @override
  void initState() {
    super.initState();
    _initDirs();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _player.dispose();
    _rec.dispose();
    super.dispose();
  }

  Future<void> _initDirs() async {
    final app = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(app.path, 'recordings'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    setState(() {
      _recDir = dir;
    });
    _refreshFiles();
  }

  Future<void> _refreshFiles() async {
    if (_recDir == null) return;
    final all = _recDir!.listSync().whereType<File>().toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    setState(() => _files = all);
  }

  Future<void> _startRecording() async {
    // Chequea/solicita permiso de micrófono
    final ok = await _rec.hasPermission();
    if (!ok) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Permiso de micrófono denegado')),
        );
      }
      return;
    }

    final fileName =
        'rec_${DateTime.now().toIso8601String().replaceAll(":", "-")}.m4a';
    final path = p.join(_recDir!.path, fileName);

    await _rec.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc, // calidad/tamaño razonables
        bitRate: 96000,
        sampleRate: 16000,
      ),
      path: path,
    );

    setState(() {
      _isRecording = true;
      _seconds = 0;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _seconds++);
    });
  }

  Future<void> _stopRecording() async {
    _timer?.cancel();
    final savedPath = await _rec.stop(); // devuelve la ruta del archivo
    setState(() => _isRecording = false);
    if (savedPath != null) {
      await _refreshFiles();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Guardado: ${p.basename(savedPath)}')),
        );
      }
    }
  }

  String _fmt(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _play(File f) async {
    await _player.setFilePath(f.path);
    _player.play();
  }

  Future<void> _share(File f) async {
    // share_plus tiene un método sencillo, pero como no lo usamos aún,
    // dejamos el placeholder para activarlo luego.
    // await Share.shareXFiles([XFile(f.path)], text: 'Mi nota de voz');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Compartir: lo activamos en el siguiente paso')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final canRecord = _recDir != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notas de Voz'),
        centerTitle: true,
      ),
      body: Column(
        children: [
          const SizedBox(height: 16),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(
                    _isRecording ? Icons.mic : Icons.mic_none,
                    size: 64,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _isRecording ? 'Grabando...' : 'Listo para grabar',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isRecording ? _fmt(_seconds) : '00:00',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: !canRecord
                        ? null
                        : _isRecording
                            ? _stopRecording
                            : _startRecording,
                    icon: Icon(_isRecording ? Icons.stop : Icons.fiber_manual_record),
                    label: Text(_isRecording ? 'Detener' : 'Grabar'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => _refreshFiles(),
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _files.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final f = _files[i] as File;
                  final name = p.basename(f.path);
                  final ts = f.lastModifiedSync();
                  final sizeKb = (f.lengthSync() / 1024).toStringAsFixed(0);
                  return ListTile(
                    leading: const Icon(Icons.graphic_eq),
                    title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${ts.toLocal()}  ·  ${sizeKb}KB'),
                    onTap: () => _play(f),
                    trailing: IconButton(
                      icon: const Icon(Icons.share),
                      onPressed: () => _share(f),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
