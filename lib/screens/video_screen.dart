import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Rivedi un video della tecnica: pausa, moviola (0,5× e 0,25×), ripetizione continua.
class VideoScreen extends StatefulWidget {
  final String percorso;
  final String titolo;
  const VideoScreen({super.key, required this.percorso, required this.titolo});

  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
  late final VideoPlayerController _c;
  bool _pronto = false;
  String? _errore;
  double _velocita = 1;

  @override
  void initState() {
    super.initState();
    _c = VideoPlayerController.file(File(widget.percorso));
    _c.initialize().then((_) {
      _c.setLooping(true);
      _c.play();
      if (mounted) setState(() => _pronto = true);
    }).catchError((Object e) {
      if (mounted) setState(() => _errore = 'Non riesco ad aprire il video.');
    });
    _c.addListener(_aggiorna);
  }

  void _aggiorna() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_aggiorna);
    _c.dispose();
    super.dispose();
  }

  void _cambiaVelocita() {
    final prossima = _velocita == 1 ? 0.5 : (_velocita == 0.5 ? 0.25 : 1.0);
    _c.setPlaybackSpeed(prossima);
    setState(() => _velocita = prossima);
  }

  String _tempo(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final durata = _c.value.duration;
    final posizione = _c.value.position;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: Text(widget.titolo)),
      body: SafeArea(
        child: _errore != null
            ? Center(child: Text(_errore!))
            : !_pronto
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _c.value.isPlaying ? _c.pause() : _c.play(),
                          child: Center(
                            child: AspectRatio(aspectRatio: _c.value.aspectRatio, child: VideoPlayer(_c)),
                          ),
                        ),
                      ),
                      Slider(
                        value: posizione.inMilliseconds.clamp(0, durata.inMilliseconds).toDouble(),
                        max: durata.inMilliseconds <= 0 ? 1 : durata.inMilliseconds.toDouble(),
                        onChanged: (v) => _c.seekTo(Duration(milliseconds: v.round())),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Row(
                          children: [
                            Text('${_tempo(posizione)} / ${_tempo(durata)}',
                                style: const TextStyle(color: Colors.white70)),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: _cambiaVelocita,
                              icon: const Icon(Icons.slow_motion_video),
                              label: Text(_velocita == 1 ? 'Normale' : '${_velocita.toString().replaceAll('.', ',')}×'),
                            ),
                            IconButton(
                              iconSize: 36,
                              onPressed: () => _c.value.isPlaying ? _c.pause() : _c.play(),
                              icon: Icon(_c.value.isPlaying ? Icons.pause_circle : Icons.play_circle),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
