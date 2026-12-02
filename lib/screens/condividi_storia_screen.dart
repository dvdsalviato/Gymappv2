import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';

import '../data/muscoli.dart';
import '../data/progressione.dart' show formatKg;
import '../models/riepilogo.dart';
import '../theme/app_theme.dart';
import 'mappa_muscolare_screen.dart';

/// Card in formato storia (9:16) da condividere su Instagram, TikTok, WhatsApp.
class CondividiStoriaScreen extends StatefulWidget {
  final RiepilogoSessione riepilogo;
  const CondividiStoriaScreen({super.key, required this.riepilogo});

  @override
  State<CondividiStoriaScreen> createState() => _CondividiStoriaScreenState();
}

class _CondividiStoriaScreenState extends State<CondividiStoriaScreen> {
  final GlobalKey _chiave = GlobalKey();
  int _stile = 0; // 0 scuro, 1 colore, 2 chiaro
  bool _invio = false;

  static const _mesi = [
    'gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno',
    'luglio', 'agosto', 'settembre', 'ottobre', 'novembre', 'dicembre',
  ];

  Future<void> _condividi() async {
    setState(() => _invio = true);
    try {
      final oggetto = _chiave.currentContext?.findRenderObject();
      if (oggetto is! RenderRepaintBoundary) return;
      // 360x640 logici × 3 = 1080x1920, il formato delle storie.
      final immagine = await oggetto.toImage(pixelRatio: 3);
      final dati = await immagine.toByteData(format: ui.ImageByteFormat.png);
      if (dati == null) return;
      await Share.shareXFiles(
        [XFile.fromData(dati.buffer.asUint8List(), name: 'gymapp_storia.png', mimeType: 'image/png')],
        text: '${widget.riepilogo.nomeScheda} fatto 💪 #Gymapp',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Non riesco a creare l\'immagine, riprova')),
        );
      }
    } finally {
      if (mounted) setState(() => _invio = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Condividi')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                child: FittedBox(
                  child: RepaintBoundary(
                    key: _chiave,
                    child: _CardStoria(r: widget.riepilogo, stile: _stile, mesi: _mesi),
                  ),
                ),
              ),
            ),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Scuro')),
                ButtonSegment(value: 1, label: Text('Colore')),
                ButtonSegment(value: 2, label: Text('Chiaro')),
              ],
              selected: {_stile},
              onSelectionChanged: (s) => setState(() => _stile = s.first),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: FilledButton.icon(
                onPressed: _invio ? null : _condividi,
                icon: const Icon(Icons.ios_share),
                label: const Text('Condividi la storia'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardStoria extends StatelessWidget {
  final RiepilogoSessione r;
  final int stile;
  final List<String> mesi;
  const _CardStoria({required this.r, required this.stile, required this.mesi});

  String get _durata {
    final m = r.durata.inMinutes;
    return m >= 60 ? '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}' : '$m min';
  }

  String get _volume {
    final v = r.volume;
    if (v >= 10000) return '${(v / 1000).toStringAsFixed(1).replaceAll('.', ',')} t';
    return '${v.round()} kg';
  }

  @override
  Widget build(BuildContext context) {
    final accento = AppColors.accento;
    final suColore = stile == 1;
    final chiaro = stile == 2;
    final fondo = suColore ? accento : (chiaro ? const Color(0xFFF4F4F1) : const Color(0xFF0A0A0C));
    final testo = suColore || chiaro ? const Color(0xFF0A0A0C) : Colors.white;
    final secondario = testo.withValues(alpha: 0.6);
    final evidenza = suColore ? const Color(0xFF0A0A0C) : (chiaro ? Color.lerp(accento, Colors.black, 0.35)! : accento);
    final oggi = DateTime.now();

    final volumi = <String, int>{};
    for (final e in r.esercizi) {
      final id = muscoloDi(e.nome, e.categoria);
      if (id != null) volumi[id] = 10;
    }
    final migliori = [...r.esercizi.where((e) => !e.aTempo && e.caricoMax > 0)]
      ..sort((a, b) {
        if (a.record != b.record) return a.record ? -1 : 1;
        return b.caricoMax.compareTo(a.caricoMax);
      });

    Widget numero(String valore, String etichetta) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(valore,
                  maxLines: 1,
                  style: GoogleFonts.oswald(color: testo, fontSize: 30, fontWeight: FontWeight.w700, height: 1)),
              const SizedBox(height: 2),
              Text(etichetta,
                  style: TextStyle(color: secondario, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.4)),
            ],
          ),
        );

    return Container(
      width: 360,
      height: 640,
      color: fondo,
      padding: const EdgeInsets.fromLTRB(28, 34, 28, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('GYMAPP',
                  style: GoogleFonts.oswald(color: evidenza, fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 3)),
              const Spacer(),
              Text('${oggi.day} ${mesi[oggi.month - 1]}',
                  style: TextStyle(color: secondario, fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 26),
          Text('ALLENAMENTO COMPLETATO',
              style: TextStyle(color: secondario, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 2)),
          const SizedBox(height: 4),
          Text(
            r.nomeScheda.toUpperCase(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.oswald(color: testo, fontSize: 44, fontWeight: FontWeight.w700, height: 1.02),
          ),
          const SizedBox(height: 22),
          Row(children: [numero(_durata, 'DURATA'), numero(_volume, 'VOLUME')]),
          const SizedBox(height: 16),
          Row(children: [
            numero('${r.serie}', 'SERIE'),
            numero(r.record > 0 ? '${r.record} 🏆' : '${r.esercizi.length}', r.record > 0 ? 'RECORD' : 'ESERCIZI'),
          ]),
          const SizedBox(height: 18),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 104, child: CorpoMuscoliCompatto(volumi: volumi)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final e in migliori.take(5))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.nome,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: secondario, fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                              Text(
                                '${formatKg(e.caricoMax)} kg${e.record ? '  🏆' : ''}',
                                style: GoogleFonts.oswald(
                                  color: e.record ? evidenza : testo,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(height: 1, color: testo.withValues(alpha: 0.12)),
          const SizedBox(height: 10),
          Text('Allenato con Gymapp · gymapp27.web.app',
              style: TextStyle(color: secondario, fontSize: 11, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
