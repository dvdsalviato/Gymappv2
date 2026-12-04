import 'package:flutter/material.dart';
import '../data/piano_carichi.dart';
import '../data/tempo.dart';
import '../db/database_helper.dart';
import '../models/esercizio.dart';
import '../models/scheda.dart';
import '../services/pdf_scheda.dart';
import '../services/piano_oggi.dart';
import '../theme/app_theme.dart';
import '../widgets/animazione_esercizio.dart';
import 'scheda_editor_screen.dart';

/// Dettaglio di una scheda: elenco degli esercizi in sola lettura, con la
/// matita per modificarla e i pulsanti per duplicarla, condividerla,
/// eliminarla o iniziare l'allenamento.
///
/// Chiude restituendo l'azione scelta ('inizia', 'condividi', 'elimina',
/// 'duplicata'): se ne occupa la schermata Schede.
class SchedaDettaglioScreen extends StatefulWidget {
  final Scheda scheda;
  const SchedaDettaglioScreen({super.key, required this.scheda});

  @override
  State<SchedaDettaglioScreen> createState() => _SchedaDettaglioScreenState();
}

class _SchedaDettaglioScreenState extends State<SchedaDettaglioScreen> {
  List<Esercizio> _esercizi = [];
  Map<int, PianoEsercizio> _piani = {};
  bool _loading = true;
  late String _nome = widget.scheda.nome;

  @override
  void initState() {
    super.initState();
    _carica();
  }

  Future<void> _carica() async {
    final lista = await DatabaseHelper.instance.getEsercizi(widget.scheda.id!);
    Map<int, PianoEsercizio> piani = {};
    try {
      piani = await calcolaPianoScheda(lista);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _esercizi = lista;
      _piani = piani;
      _loading = false;
    });
  }

  Future<void> _modifica() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SchedaEditorScreen(scheda: widget.scheda)),
    );
    // Il nome potrebbe essere cambiato nell'editor.
    final schede = await DatabaseHelper.instance.getSchede();
    for (final s in schede) {
      if (s.id == widget.scheda.id) _nome = s.nome;
    }
    await _carica();
  }

  Future<void> _duplica() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Duplicare la scheda?'),
        content: Text(
          'Verrà creata una copia di "$_nome" con gli stessi esercizi. Lo storico non viene copiato.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annulla')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
            child: const Text('Duplica'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await DatabaseHelper.instance.duplicaScheda(widget.scheda.id!);
    if (!mounted) return;
    Navigator.pop(context, 'duplicata');
  }

  /// Durata stimata: per ogni serie il tempo di esecuzione (circa 3 secondi a
  /// ripetizione, o la durata se è a tempo) più il recupero, e un minuto per
  /// passare da un esercizio all'altro.
  int _minutiStimati() {
    var secondi = 0;
    for (final e in _esercizi) {
      final esecuzione = e.aTempo ? e.repTarget : e.repTarget * 3;
      secondi += e.serieTotali * (esecuzione + e.riposoSecondi) + 60;
    }
    final minuti = (secondi / 60).round();
    return minuti < 10 ? minuti : ((minuti + 2) ~/ 5) * 5;
  }

  Widget _tessera(String valore, String etichetta) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(color: coloreCard(context), borderRadius: BorderRadius.circular(18)),
        child: Column(
          children: [
            Text(valore, style: fontTitolo(fontSize: 24, fontWeight: FontWeight.w700, height: 1.1)),
            const SizedBox(height: 2),
            Text(etichetta, style: TextStyle(color: Colors.grey.shade500, fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  /// Riepilogo in alto: numeri principali e muscoli allenati.
  Widget _riepilogo() {
    final serieTotali = _esercizi.fold<int>(0, (a, e) => a + e.serieTotali);
    final perGruppo = <String, int>{};
    for (final e in _esercizi) {
      perGruppo[e.categoria] = (perGruppo[e.categoria] ?? 0) + e.serieTotali;
    }
    final gruppi = perGruppo.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _tessera('${_esercizi.length}', 'esercizi'),
              const SizedBox(width: 8),
              _tessera('$serieTotali', 'serie'),
              const SizedBox(width: 8),
              _tessera('~${_minutiStimati()}', 'minuti'),
            ],
          ),
          if (gruppi.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final g in gruppi)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.accento.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${g.key} · ${g.value} serie',
                      style: TextStyle(color: AppColors.accento, fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Color _colorePiano(StatoPiano s) {
    switch (s) {
      case StatoPiano.sali:
      case StatoPiano.riparti:
        return AppColors.accento;
      case StatoPiano.scarico:
      case StatoPiano.riduci:
        return const Color(0xFFFFB020);
      case StatoPiano.stima:
        return stileAcciaio ? tintaAccento(0.6, sfondo: Colors.white) : const Color(0xFF5AC8FA);
      default:
        return Colors.grey.shade400;
    }
  }

  bool _creandoPdf = false;

  Future<void> _pdf() async {
    if (_creandoPdf || _esercizi.isEmpty) return;
    _creandoPdf = true;
    try {
      await condividiPdfScheda(widget.scheda.nome, _esercizi, _piani);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF non creato: $e')));
      }
    } finally {
      _creandoPdf = false;
    }
  }

  /// Intestazione: cosa ti aspetta oggi.
  Widget _cardPiano() {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.accento.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.accento.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.trending_up, color: AppColors.accento, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('PIANO DI OGGI',
                    style: TextStyle(color: AppColors.accento, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1.3)),
                const SizedBox(height: 4),
                Text(riepilogoPiano(_piani.values), style: const TextStyle(fontWeight: FontWeight.w600, height: 1.3)),
                const SizedBox(height: 2),
                Text('Calcolato dai tuoi ultimi allenamenti: tocca un esercizio per il perché.',
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _rigaPiano(PianoEsercizio p) {
    final colore = _colorePiano(p.stato);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _spiegaPiano(p),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(color: colore.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(8)),
            child: Text(p.etichetta,
                style: TextStyle(color: colore, fontWeight: FontWeight.w800, fontSize: 10, letterSpacing: 1)),
          ),
          Text(p.titolo, style: TextStyle(color: colore, fontWeight: FontWeight.w700, fontSize: 13)),
          if (p.possibileRecord) const Icon(Icons.emoji_events, color: Color(0xFFFFC83D), size: 16),
        ],
      ),
    );
  }

  void _spiegaPiano(PianoEsercizio p) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.titolo, style: fontTitolo(fontSize: 26, fontWeight: FontWeight.w700, color: _colorePiano(p.stato))),
              const SizedBox(height: 8),
              Text(p.testo, style: const TextStyle(fontSize: 15, height: 1.4)),
              if (p.ultimaVolta != null) ...[
                const SizedBox(height: 12),
                Text('Ultima volta: ${p.ultimaVolta}', style: TextStyle(color: Colors.grey.shade500)),
              ],
              if (p.possibileRecord) ...[
                const SizedBox(height: 12),
                const Text('🏆 Se completi il piano fai il tuo nuovo record su questo esercizio.',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _riposo(int s) => (s >= 120 && s % 60 == 0) ? '${s ~/ 60} min' : '$s s';

  Widget _riga(int indice, Esercizio e) {
    final obiettivo = e.aTempo ? '${e.serieTotali} × ${formattaDurata(e.repTarget)}' : '${e.serieTotali} × ${e.repTarget}';
    final note = e.note?.trim() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
      decoration: stileAcciaio
          ? pannello(context)
          : BoxDecoration(color: coloreCard(context), borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          // Acciaio: barretta con la tinta del gruppo muscolare.
          if (stileAcciaio) ...[
            Container(
              width: 4,
              height: 44,
              decoration: BoxDecoration(color: tintaCategoria(e.categoria), borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(width: 10),
          ],
          MiniaturaEsercizio(nomeEsercizio: e.nome, numero: indice + 1, aTempo: e.aTempo),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (e.supersetId != 0)
                  Text(
                    'SUPERSET',
                    style: TextStyle(color: AppColors.accento, fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 1.3),
                  ),
                Text(e.nome, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                const SizedBox(height: 2),
                Text(e.categoria, style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                if (_piani[e.id] case final p? when p.stato != StatoPiano.tempo) ...[
                  const SizedBox(height: 6),
                  _rigaPiano(p),
                ],
                if (note.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(note, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(obiettivo, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text('riposo ${_riposo(e.riposoSecondi)}', style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_nome),
        actions: [
          IconButton(tooltip: 'Modifica', icon: const Icon(Icons.edit_outlined), onPressed: _modifica),
          IconButton(tooltip: 'Duplica', icon: const Icon(Icons.content_copy_outlined), onPressed: _duplica),
          IconButton(tooltip: 'Scheda in PDF', icon: const Icon(Icons.picture_as_pdf_outlined), onPressed: _pdf),
          PopupMenuButton<String>(
            onSelected: (v) => Navigator.pop(context, v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'condividi', child: Text('Condividi come QR')),
              PopupMenuItem(value: 'archivia', child: Text('Archivia scheda')),
              PopupMenuItem(value: 'elimina', child: Text('Elimina scheda')),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: _esercizi.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Text(
                              'Nessun esercizio in questa scheda.\nTocca la matita per aggiungerne.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey.shade600),
                            ),
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                          children: [
                            _riepilogo(),
                            if (_piani.values.any((p) => p.stato != StatoPiano.tempo && p.stato != StatoPiano.nuovo))
                              _cardPiano(),
                            for (var i = 0; i < _esercizi.length; i++) _riga(i, _esercizi[i]),
                          ],
                        ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: FilledButton.icon(
                      onPressed: _esercizi.isEmpty ? null : () => Navigator.pop(context, 'inizia'),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Inizia allenamento'),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
