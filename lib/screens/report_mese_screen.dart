import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/progressione.dart' show formatKg;
import '../data/report_mese.dart';
import '../db/database_helper.dart';
import '../salute/salute_servizio.dart';
import '../theme/app_theme.dart';
import '../widgets/card_passi.dart' show formatPassi;
import 'mappa_muscolare_screen.dart';

/// Carica dal database tutto quello che serve al report di un mese.
Future<ReportMese> caricaReport(int anno, int mese) async {
  final db = DatabaseHelper.instance;
  final righe = await db.getSerieReport();
  final serie = <SerieReport>[];
  for (final r in righe) {
    final data = DateTime.tryParse('${r['data']}');
    if (data == null) continue;
    serie.add(SerieReport(
      '${r['nome']}',
      '${r['categoria'] ?? ''}',
      (r['a_tempo'] as num?)?.toInt() == 1,
      (r['carico'] as num?)?.toDouble() ?? 0,
      (r['rep'] as num?)?.toInt() ?? 0,
      data,
    ));
  }
  final presenze = await db.getGiorniPresenza();
  final pesi = <(DateTime, double)>[];
  for (final p in await db.getPesi()) {
    final d = DateTime.tryParse('${p['data']}');
    if (d != null) pesi.add((d, (p['peso_kg'] as num).toDouble()));
  }
  final inizio = DateTime(anno, mese);
  var fine = DateTime(anno, mese + 1);
  if (fine.isAfter(DateTime.now())) fine = DateTime.now();
  final passi = await SaluteServizio.istanza.passiTra(inizio, fine);
  final giorni = fine.difference(inizio).inHours / 24;
  return costruisciReport(
    anno: anno,
    mese: mese,
    serie: serie,
    presenze: presenze,
    pesi: pesi,
    passi: passi,
    giorniPassi: giorni.ceil(),
  );
}

/// Report del mese: com'è andato, cosa è migliorato, cosa manca.
class ReportMeseScreen extends StatefulWidget {
  final int anno;
  final int mese;
  const ReportMeseScreen({super.key, required this.anno, required this.mese});

  /// Il mese appena finito (il report "pronto").
  factory ReportMeseScreen.mesePassato() {
    final ora = DateTime.now();
    final m = DateTime(ora.year, ora.month - 1);
    return ReportMeseScreen(anno: m.year, mese: m.month);
  }

  @override
  State<ReportMeseScreen> createState() => _ReportMeseScreenState();
}

class _ReportMeseScreenState extends State<ReportMeseScreen> {
  late DateTime _mese;
  ReportMese? _r;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _mese = DateTime(widget.anno, widget.mese);
    _carica();
  }

  Future<void> _carica() async {
    setState(() => _loading = true);
    ReportMese? r;
    try {
      r = await caricaReport(_mese.year, _mese.month);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _r = r;
      _loading = false;
    });
  }

  void _sposta(int delta) {
    final nuovo = DateTime(_mese.year, _mese.month + delta);
    final ora = DateTime.now();
    if (nuovo.isAfter(DateTime(ora.year, ora.month))) return;
    _mese = nuovo;
    _carica();
  }

  String _volume(double v) =>
      v >= 10000 ? '${(v / 1000).toStringAsFixed(1).replaceAll('.', ',')} t' : '${v.round()} kg';

  Widget _confronto(num ora, num prima) {
    final v = ReportMese.variazione(ora, prima);
    if (v == null || v.abs() < 1) return const SizedBox(height: 16);
    final su = v > 0;
    return Text(
      '${su ? '▲' : '▼'} ${v.abs().toStringAsFixed(0)}% sul mese prima',
      style: TextStyle(
        color: su ? AppColors.accento : Colors.orange.shade400,
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _numero(String valore, String etichetta, Widget confronto) => Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: pannello(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(etichetta,
                  style: TextStyle(
                      color: Colors.grey.shade500, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.3)),
              const SizedBox(height: 2),
              Text(valore, style: GoogleFonts.oswald(fontSize: 26, fontWeight: FontWeight.w700)),
              confronto,
            ],
          ),
        ),
      );

  Widget _card(String titolo, Widget figlio) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        decoration: pannello(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [TitoloSezione(titolo, padding: const EdgeInsets.only(bottom: 10)), figlio],
        ),
      );

  /// Una frase che riassume il mese.
  String _frase(ReportMese r) {
    final n = r.numeri.allenamenti;
    final p = r.prima.allenamenti;
    if (n == 0) return 'Mese di pausa. Il prossimo si riparte!';
    if (r.record.length >= 3) return 'Mese da record: ${r.record.length} esercizi più forti di sempre.';
    if (p > 0 && n > p) return 'Più costante del mese prima: $n allenamenti contro $p.';
    if (r.settimaneAttive == r.settimaneTotali) return 'Neanche una settimana saltata. Costanza vera.';
    if (r.record.isNotEmpty) return 'Sei più forte: ${r.record.length} record battuti.';
    return '$n allenamenti questo mese. Avanti così.';
  }

  @override
  Widget build(BuildContext context) {
    final ora = DateTime.now();
    final ultimo = _mese.year == ora.year && _mese.month == ora.month;
    return Scaffold(
      appBar: AppBar(title: const Text('Report del mese')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                IconButton(onPressed: () => _sposta(-1), icon: const Icon(Icons.chevron_left)),
                Expanded(
                  child: Text(
                    '${nomiMesi[_mese.month - 1]} ${_mese.year}'.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.oswald(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 1),
                  ),
                ),
                IconButton(
                  onPressed: ultimo ? null : () => _sposta(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _r == null
                    ? const Center(child: Text('Non riesco a calcolare il report.'))
                    : _contenuto(_r!, ultimo),
          ),
        ],
      ),
    );
  }

  Widget _contenuto(ReportMese r, bool inCorso) {
    // Serie medie a settimana, così i colori sono quelli della mappa settimanale.
    final volumi = {for (final e in r.seriePerMuscolo.entries) e.key: (e.value / 4).ceil()};
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      children: [
        Text(_frase(r), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.35)),
        if (inCorso)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Mese in corso: i numeri crescono fino alla fine del mese.',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
          ),
        const SizedBox(height: 14),
        Row(children: [
          _numero('${r.numeri.allenamenti}', 'ALLENAMENTI', _confronto(r.numeri.allenamenti, r.prima.allenamenti)),
          const SizedBox(width: 10),
          _numero(_volume(r.numeri.volume), 'VOLUME', _confronto(r.numeri.volume, r.prima.volume)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          _numero('${r.numeri.serie}', 'SERIE', _confronto(r.numeri.serie, r.prima.serie)),
          const SizedBox(width: 10),
          _numero('${r.settimaneAttive}/${r.settimaneTotali}', 'SETTIMANE ATTIVE', const SizedBox(height: 16)),
        ]),
        if (r.passi != null && r.passi! > 0) ...[
          const SizedBox(height: 10),
          Row(children: [
            _numero(formatPassi(r.passi!), 'PASSI', const SizedBox(height: 16)),
            const SizedBox(width: 10),
            _numero(formatPassi(r.giorniPassi > 0 ? r.passi! ~/ r.giorniPassi : 0), 'MEDIA AL GIORNO',
                const SizedBox(height: 16)),
          ]),
        ],
        _card(
          'Record del mese',
          r.record.isEmpty
              ? Text('Nessun record questo mese: il piano di oggi ti dice quando provarci.',
                  style: TextStyle(color: Colors.grey.shade500))
              : Column(
                  children: [
                    for (final rec in r.record.take(6))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            const Text('🏆 '),
                            Expanded(
                              child: Text(rec.nome,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                            ),
                            Text('${formatKg(rec.carico)} kg × ${rec.rep}',
                                style: GoogleFonts.oswald(fontSize: 17, fontWeight: FontWeight.w700)),
                            const SizedBox(width: 8),
                            Text('+${rec.miglioramento.toStringAsFixed(0)}%',
                                style: TextStyle(color: AppColors.accento, fontWeight: FontWeight.w800, fontSize: 12)),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        if (r.seriePerMuscolo.isNotEmpty)
          _card(
            'Muscoli lavorati',
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 240),
                    child: CorpoMuscoliCompatto(volumi: volumi),
                  ),
                ),
                if (r.trascurati.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text('Mai allenati questo mese: ${r.trascurati.join(', ')}.',
                      style: TextStyle(color: Colors.orange.shade400, fontWeight: FontWeight.w600)),
                ],
                if (r.preferito != null) ...[
                  const SizedBox(height: 8),
                  Text('Il tuo esercizio del mese: ${r.preferito} (${r.seriePreferito} serie).',
                      style: TextStyle(color: Colors.grey.shade500)),
                ],
              ],
            ),
          ),
        if (r.pesoInizio != null && r.pesoFine != null)
          _card(
            'Peso',
            Row(
              children: [
                Text('${formatKg(r.pesoInizio!)} → ${formatKg(r.pesoFine!)} kg',
                    style: GoogleFonts.oswald(fontSize: 22, fontWeight: FontWeight.w700)),
                const SizedBox(width: 10),
                Text(
                  '${r.pesoFine! >= r.pesoInizio! ? '+' : '−'}${formatKg((r.pesoFine! - r.pesoInizio!).abs())} kg',
                  style: TextStyle(color: Colors.grey.shade500, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
