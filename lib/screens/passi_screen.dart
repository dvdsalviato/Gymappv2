import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/statistiche_passi.dart';
import '../salute/salute_servizio.dart';
import '../theme/app_theme.dart';
import '../widgets/card_passi.dart' show formatPassi;
import 'salute_screen.dart';

/// Passi: oggi, la settimana, il mese, le ultime 12 settimane.
class PassiScreen extends StatefulWidget {
  const PassiScreen({super.key});

  @override
  State<PassiScreen> createState() => _PassiScreenState();
}

class _PassiScreenState extends State<PassiScreen> {
  final _s = SaluteServizio.istanza;
  bool _loading = true;
  bool _collegato = false;
  int _obiettivo = 8000;
  int _periodo = 0; // 0 = 7 giorni, 1 = 30 giorni, 2 = 12 settimane
  List<(DateTime, int)> _giorni30 = [];
  List<(DateTime, int)> _settimane = [];

  static const _giorniSett = ['L', 'M', 'M', 'G', 'V', 'S', 'D'];
  static const _mesi = ['gen', 'feb', 'mar', 'apr', 'mag', 'giu', 'lug', 'ago', 'set', 'ott', 'nov', 'dic'];
  static const _giorniLunghi = ['lunedì', 'martedì', 'mercoledì', 'giovedì', 'venerdì', 'sabato', 'domenica'];

  @override
  void initState() {
    super.initState();
    _carica();
  }

  Future<void> _carica() async {
    setState(() => _loading = true);
    final collegato = await _s.collegato();
    final obiettivo = await _s.obiettivoPassi();
    final giorni = collegato ? await _s.passiGiorni(30) : const <(DateTime, int)>[];
    if (collegato) _s.aggiornaRecord(giorni);
    if (!mounted) return;
    setState(() {
      _collegato = collegato;
      _obiettivo = obiettivo;
      _giorni30 = giorni;
      _loading = false;
    });
  }

  Future<void> _caricaSettimane() async {
    if (_settimane.isNotEmpty) return;
    final s = await _s.passiSettimane(12);
    if (mounted) setState(() => _settimane = s);
  }

  Future<void> _impostazioni() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const SaluteScreen()));
    _settimane = [];
    _carica();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Passi'),
        actions: [
          IconButton(tooltip: 'Health Connect', onPressed: _impostazioni, icon: const Icon(Icons.tune)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : !_collegato
              ? _nonCollegato()
              : RefreshIndicator(
                  onRefresh: () async {
                    _settimane = [];
                    await _carica();
                  },
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                    children: [
                      _oggi(),
                      const SizedBox(height: 18),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 0, label: Text('7 giorni')),
                          ButtonSegment(value: 1, label: Text('30 giorni')),
                          ButtonSegment(value: 2, label: Text('12 sett.')),
                        ],
                        selected: {_periodo},
                        onSelectionChanged: (v) {
                          setState(() => _periodo = v.first);
                          if (_periodo == 2) _caricaSettimane();
                        },
                      ),
                      const SizedBox(height: 14),
                      _grafico(),
                      const SizedBox(height: 14),
                      if (_periodo != 2) _statistiche(),
                      const SizedBox(height: 18),
                      Text(
                        'Distanza e calorie sono stime (passo medio 75 cm). I passi arrivano da Health Connect: '
                        'telefono e orologio insieme, senza contarli due volte.',
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 12, height: 1.4),
                      ),
                    ],
                  ),
                ),
    );
  }

  Widget _nonCollegato() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.directions_walk, size: 56, color: AppColors.accento),
            const SizedBox(height: 14),
            Text('PASSI DI TELEFONO E OROLOGIO',
                textAlign: TextAlign.center, style: GoogleFonts.oswald(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              _s.supportato
                  ? 'Collega Health Connect per vedere qui i passi di ogni giorno.'
                  : 'I passi sono disponibili nell\'app Android.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade500, height: 1.4),
            ),
            if (_s.supportato) ...[
              const SizedBox(height: 18),
              FilledButton.icon(onPressed: _impostazioni, icon: const Icon(Icons.link), label: const Text('Collega')),
            ],
          ],
        ),
      ),
    );
  }

  Widget _oggi() {
    final oggi = _giorni30.isEmpty ? 0 : _giorni30.last.$2;
    final progresso = _obiettivo <= 0 ? 0.0 : (oggi / _obiettivo).clamp(0.0, 1.0);
    final km = kmDaPassi(oggi);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: pannello(context),
      child: Row(
        children: [
          SizedBox(
            width: 132,
            height: 132,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: progresso,
                    strokeWidth: 11,
                    strokeCap: StrokeCap.round,
                    color: AppColors.accento,
                    backgroundColor: Colors.white.withValues(alpha: 0.07),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(formatPassi(oggi),
                        style: GoogleFonts.oswald(fontSize: 28, fontWeight: FontWeight.w700, height: 1)),
                    Text('di ${formatPassi(_obiettivo)}', style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('OGGI',
                    style: TextStyle(
                        color: Colors.grey.shade500, fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 1.3)),
                const SizedBox(height: 6),
                _dato(Icons.route, '${km.toStringAsFixed(1).replaceAll('.', ',')} km'),
                _dato(Icons.local_fire_department_outlined, '${kcalDaPassi(oggi)} kcal'),
                _dato(
                  oggi >= _obiettivo ? Icons.check_circle : Icons.flag_outlined,
                  oggi >= _obiettivo ? 'Obiettivo raggiunto' : 'Mancano ${formatPassi(_obiettivo - oggi)}',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dato(IconData icona, String testo) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            Icon(icona, size: 18, color: AppColors.accento),
            const SizedBox(width: 8),
            Expanded(child: Text(testo, style: const TextStyle(fontWeight: FontWeight.w600))),
          ],
        ),
      );

  List<(DateTime, int)> get _datiPeriodo => _periodo == 0
      ? _giorni30.skip(math.max(0, _giorni30.length - 7)).toList()
      : _periodo == 1
          ? _giorni30
          : _settimane;

  String _etichetta(DateTime d, int i, int n) {
    if (_periodo == 0) return _giorniSett[d.weekday - 1];
    if (_periodo == 1) return (i % 5 == 0 || i == n - 1) ? '${d.day}' : '';
    return i % 3 == 0 || i == n - 1 ? '${d.day} ${_mesi[d.month - 1]}' : '';
  }

  Widget _grafico() {
    final dati = _datiPeriodo;
    if (_periodo == 2 && dati.isEmpty) {
      return const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
    }
    final settimanale = _periodo == 2;
    // Per le settimane si confronta la media al giorno con l'obiettivo.
    int valore((DateTime, int) g) {
      if (!settimanale) return g.$2;
      final oggi = DateTime.now();
      final giorni = math.max(1, math.min(7, DateTime(oggi.year, oggi.month, oggi.day).difference(g.$1).inDays + 1));
      return g.$2 ~/ giorni;
    }

    final massimo = math.max(_obiettivo, dati.fold<int>(0, (m, g) => math.max(m, valore(g))));
    final larghezza = _periodo == 1 ? 6.0 : (_periodo == 2 ? 14.0 : 24.0);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 10),
      decoration: pannello(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (settimanale)
            Padding(
              padding: const EdgeInsets.only(bottom: 8, left: 4),
              child: Text('Media al giorno per settimana',
                  style: TextStyle(color: Colors.grey.shade500, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          SizedBox(
            height: 180,
            child: Stack(
              children: [
                // Linea dell'obiettivo.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 18 + 150 * _obiettivo / massimo,
                  child: Container(height: 1, color: AppColors.accento.withValues(alpha: 0.4)),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < dati.length; i++)
                      Tooltip(
                        message: '${dati[i].$1.day} ${_mesi[dati[i].$1.month - 1]}: ${formatPassi(valore(dati[i]))}',
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (_periodo == 0)
                              SizedBox(
                                width: larghezza,
                                height: 13,
                                child: OverflowBox(
                                  maxWidth: 48,
                                  child: Text(
                                valore(dati[i]) >= 1000
                                    ? '${(valore(dati[i]) / 1000).toStringAsFixed(1).replaceAll('.', ',')}k'
                                    : '${valore(dati[i])}',
                                  style: TextStyle(color: Colors.grey.shade500, fontSize: 10),
                                  softWrap: false,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Container(
                              width: larghezza,
                              height: math.max(2, 150 * valore(dati[i]) / massimo - (_periodo == 0 ? 14 : 0)).toDouble(),
                              decoration: BoxDecoration(
                                color: valore(dati[i]) >= _obiettivo
                                    ? AppColors.accento
                                    : AppColors.accento.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(height: 4),
                            // L'etichetta può essere più larga della barra senza allargare la colonna.
                            SizedBox(
                              width: larghezza,
                              height: 14,
                              child: OverflowBox(
                                maxWidth: 48,
                                child: Text(_etichetta(dati[i].$1, i, dati.length),
                                    softWrap: false,
                                    style: TextStyle(color: Colors.grey.shade600, fontSize: 10)),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statistiche() {
    final st = calcolaStatistichePassi(_datiPeriodo, _obiettivo);
    final migliore = st.giornoMigliore;
    Widget cella(String valore, String etichetta) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: pannello(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(etichetta,
                    style: TextStyle(
                        color: Colors.grey.shade500, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                const SizedBox(height: 2),
                Text(valore,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.oswald(fontSize: 22, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        );
    return Column(
      children: [
        Row(children: [
          cella(formatPassi(st.media), 'MEDIA AL GIORNO'),
          const SizedBox(width: 10),
          cella('${st.giorniObiettivo}/${_datiPeriodo.length}', 'GIORNI A OBIETTIVO'),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          cella(
            migliore == null ? '—' : formatPassi(st.passiMigliore),
            migliore == null ? 'GIORNO MIGLIORE' : 'MIGLIORE · ${_giorniLunghi[migliore.weekday - 1].toUpperCase()} ${migliore.day}',
          ),
          const SizedBox(width: 10),
          cella(st.serieAttuale > 0 ? '${st.serieAttuale} 🔥' : '0', 'GIORNI DI FILA'),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          cella(formatPassi(st.totale), 'TOTALE'),
          const SizedBox(width: 10),
          cella('${kmDaPassi(st.totale).toStringAsFixed(0)} km', 'DISTANZA'),
        ]),
      ],
    );
  }
}
