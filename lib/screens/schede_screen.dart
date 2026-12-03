import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../widgets/dialogo_azioni.dart';
import 'archivio_screen.dart';
import 'crea_scheda_ai_screen.dart';
import 'scheda_da_foto_screen.dart';
import 'programmi_screen.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../db/database_helper.dart';
import '../models/esercizio.dart';
import '../models/scheda.dart';
import '../services/condivisione_scheda.dart';
import '../services/promemoria.dart';
import '../state/sessione_allenamento.dart';
import '../theme/app_theme.dart';
import 'scanner_qr_screen.dart';
import 'scheda_dettaglio_screen.dart';
import 'workout_screen.dart';
import '../widgets/scelta_modalita.dart';

class SchedeScreen extends StatefulWidget {
  const SchedeScreen({super.key});

  @override
  State<SchedeScreen> createState() => _SchedeScreenState();
}

class _SchedeScreenState extends State<SchedeScreen> {
  List<Scheda> _schede = [];
  Map<int, int> _conteggioEsercizi = {};
  Map<int, DateTime> _ultime = {};
  int _archiviate = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _carica();
  }

  Future<void> _carica() async {
    setState(() => _loading = true);
    final lista = await DatabaseHelper.instance.getSchede();
    final conteggi = await DatabaseHelper.instance.contaEserciziPerScheda();
    final ultime = await DatabaseHelper.instance.getUltimaSessionePerScheda();
    final archiviate = (await DatabaseHelper.instance.getSchede(archiviate: true)).length;
    if (!mounted) return;
    setState(() {
      _archiviate = archiviate;
      _schede = lista;
      _conteggioEsercizi = conteggi;
      _ultime = ultime;
      _loading = false;
    });
  }

  Future<void> _nuovaScheda() async {
    final controller = TextEditingController();
    final nome = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Nuova scheda'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Nome scheda'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Crea'),
          ),
        ],
      ),
    );
    if (nome == null || nome.isEmpty) return;
    await DatabaseHelper.instance.insertScheda(
      Scheda(nome: nome, dataCreazione: DateTime.now().toIso8601String()),
    );
    _carica();
  }

  /// Trascinamento finito: aggiorna subito la lista e salva il nuovo ordine.
  Future<void> _spostaScheda(int vecchio, int nuovo) async {
    if (nuovo > vecchio) nuovo--;
    if (nuovo == vecchio) return;
    setState(() {
      final s = _schede.removeAt(vecchio);
      _schede.insert(nuovo, s);
    });
    await DatabaseHelper.instance.aggiornaOrdineSchede(
      _schede.where((s) => s.id != null).map((s) => s.id!).toList(),
    );
  }

  /// Elimina una scheda (lo storico resta). Se è già stata usata si propone
  /// anche di archiviarla, per poterla riprendere.
  Future<void> _eliminaScheda(Scheda scheda) async {
    if (scheda.id == null) return;
    final serie = await DatabaseHelper.instance.contaSerieScheda(scheda.id!);
    if (!mounted) return;
    final scelta = await mostraDialogoAzioni<String>(
      context,
      titolo: 'Eliminare "${scheda.nome}"?',
      messaggio: serie == 0
          ? 'Verranno eliminati anche tutti i suoi esercizi.'
          : 'La scheda sparisce, ma le $serie serie già fatte restano: record, grafici e '
              'calendario non si perdono.\n\nSe pensi di riprenderla, archiviala: la ripristini quando vuoi.',
      chiudibile: true,
      azioni: [
        if (serie > 0)
          const AzioneDialogo('Archivia', Icons.archive_outlined, 'archivia', stile: StileAzione.primaria),
        const AzioneDialogo('Elimina', Icons.delete_outline, 'elimina', stile: StileAzione.pericolo),
        const AzioneDialogo('Annulla', Icons.arrow_back, 'annulla'),
      ],
    );
    if (scelta == 'archivia') {
      await _archiviaScheda(scheda);
    } else if (scelta == 'elimina') {
      await DatabaseHelper.instance.deleteScheda(scheda.id!);
      _carica();
    }
  }

  /// Archivia la scheda: sparisce dall'elenco, lo storico resta.
  Future<void> _archiviaScheda(Scheda scheda) async {
    if (scheda.id == null) return;
    await DatabaseHelper.instance.archiviaScheda(scheda.id!);
    await _carica();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('"${scheda.nome}" archiviata: storico e record restano'),
        action: SnackBarAction(
          label: 'ANNULLA',
          textColor: Colors.black,
          onPressed: () async {
            await DatabaseHelper.instance.archiviaScheda(scheda.id!, archivia: false);
            if (mounted) _carica();
          },
        ),
      ),
    );
  }

  Future<void> _apriArchivio() async {
    final cambiato = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const ArchivioScreen()),
    );
    if (cambiato == true) await _carica();
  }

  Future<void> _apriProgrammi() async {
    final aggiunto = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const ProgrammiScreen()),
    );
    if (aggiunto == true) await _carica();
  }

  /// Tocco sulla scheda: si apre il dettaglio, da cui si può modificare,
  /// duplicare, condividere, eliminare o iniziare l'allenamento.
  Future<void> _apriDettaglio(Scheda scheda) async {
    final azione = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => SchedaDettaglioScreen(scheda: scheda)),
    );
    await _carica();
    if (!mounted) return;
    // Usa la scheda ricaricata: nell'editor potrebbe essere stata rinominata.
    for (final s in _schede) {
      if (s.id == scheda.id) scheda = s;
    }
    if (azione == 'inizia') {
      await _iniziaAllenamento(scheda);
    } else if (azione == 'condividi') {
      await _condividiScheda(scheda);
    } else if (azione == 'elimina') {
      await _eliminaScheda(scheda);
    } else if (azione == 'archivia') {
      await _archiviaScheda(scheda);
    } else if (azione == 'duplicata') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Scheda duplicata: la trovi in fondo all\'elenco')),
      );
    }
  }

  Future<void> _iniziaAllenamento(Scheda scheda) async {
    if (scheda.id == null) return;
    final esercizi = await DatabaseHelper.instance.getEsercizi(scheda.id!);
    if (esercizi.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Aggiungi almeno un esercizio a questa scheda')),
        );
      }
      return;
    }
    // C'è già un allenamento in pausa: chiedi prima di sostituirlo.
    final inPausa = GestoreSessione.inPausa;
    if (inPausa != null) {
      if (!mounted) return;
      final scelta = await mostraDialogoAzioni<String>(
        context,
        titolo: 'Hai già un allenamento in corso',
        messaggio:
            '"${inPausa.nomeScheda}" è in pausa. Vuoi riprenderlo oppure interromperlo per iniziare "${scheda.nome}"?',
        chiudibile: true,
        azioni: const [
          AzioneDialogo('Riprendi', Icons.play_arrow, 'riprendi', stile: StileAzione.primaria),
          AzioneDialogo('Interrompi e inizia', Icons.stop_circle_outlined, 'nuovo', stile: StileAzione.pericolo),
          AzioneDialogo('Annulla', Icons.arrow_back, 'annulla'),
        ],
      );
      if (scelta == 'riprendi') {
        await _riprendiAllenamento();
        return;
      }
      if (scelta != 'nuovo') return;
    }
    GestoreSessione.inPausa = null;
    if (mounted) {
      await avviaAllenamento(context, esercizi: esercizi, nomeScheda: scheda.nome);
      Promemoria.ripianifica();
      if (mounted) setState(() {});
    }
  }

  Future<void> _riprendiAllenamento() async {
    final sessione = GestoreSessione.inPausa;
    if (sessione == null) return;
    GestoreSessione.inPausa = null;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WorkoutScreen(
          esercizi: sessione.coda.map((v) => v.esercizio).toList(),
          nomeScheda: sessione.nomeScheda,
          ripresaDa: sessione,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _condividiScheda(Scheda scheda) async {
    if (scheda.id == null) return;
    final esercizi = await DatabaseHelper.instance.getEsercizi(scheda.id!);
    if (esercizi.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Aggiungi almeno un esercizio prima di condividere')),
        );
      }
      return;
    }
    final testo = codificaScheda(scheda.nome, esercizi);
    if (testo.length > 2000) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Scheda troppo grande per un QR: prova a dividerla in più schede')),
        );
      }
      return;
    }
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Condividi "${scheda.nome}"'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Fai inquadrare questo QR dall\'altra persona, dalla voce "Importa da QR"',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: 240,
              height: 240,
              child: QrImageView(data: testo, size: 240),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Chiudi')),
        ],
      ),
    );
  }

  Future<void> _creaConAi() async {
    final creata = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CreaSchedaAiScreen()),
    );
    if (creata == true) await _carica();
  }

  Future<void> _daFoto() async {
    final creata = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const SchedaDaFotoScreen()),
    );
    if (creata == true) await _carica();
  }

  Future<void> _importaDaQr() async {
    final testo = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const ScannerQrScreen()),
    );
    if (testo == null) return;

    final importata = decodificaScheda(testo);
    if (importata == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('QR non valido: non sembra una scheda Gymapp')),
        );
      }
      return;
    }

    final nuovaSchedaId = await DatabaseHelper.instance.insertScheda(
      Scheda(nome: importata.nome, dataCreazione: DateTime.now().toIso8601String()),
    );
    for (final e in importata.esercizi) {
      await DatabaseHelper.instance.insertEsercizio(
        Esercizio(
          schedaId: nuovaSchedaId,
          nome: e.nome,
          ordine: e.ordine,
          serieTotali: e.serieTotali,
          repTarget: e.repTarget,
          riposoSecondi: e.riposoSecondi,
          categoria: e.categoria,
          note: e.note,
          aTempo: e.aTempo,
        ),
      );
    }
    await _carica();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Scheda "${importata.nome}" importata')),
      );
    }
  }

  Future<void> _scartaPausa() async {
    final conferma = await mostraDialogoAzioni<bool>(
      context,
      titolo: 'Interrompere l\'allenamento in pausa?',
      messaggio: 'Non potrai più riprenderlo. Le serie già registrate restano nello storico.',
      chiudibile: true,
      azioni: const [
        AzioneDialogo('Annulla', Icons.arrow_back, false, stile: StileAzione.primaria),
        AzioneDialogo('Interrompi', Icons.stop_circle_outlined, true, stile: StileAzione.pericolo),
      ],
    );
    if (conferma != true) return;
    GestoreSessione.inPausa = null;
    GestoreSessione.inizioAllenamento = null;
    if (mounted) setState(() {});
  }

  Widget _bannerPausa() {
    final sessione = GestoreSessione.inPausa!;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.accento.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.accento, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.pause_circle_outline, color: AppColors.accento),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Allenamento in pausa',
                  style: TextStyle(fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: 'Annulla',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: _scartaPausa,
                icon: const Icon(Icons.close, size: 20),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 34, top: 2),
            child: Text(
              sessione.nomeScheda,
              style: TextStyle(color: Colors.grey.shade600),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _riprendiAllenamento,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Riprendi allenamento'),
            ),
          ),
        ],
      ),
    );
  }

  /// Primo avvio (nessuna scheda): spiega da dove partire.
  Widget _benvenuto() {
    return Center(
      child: SingleChildScrollView(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: pannello(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.fitness_center, color: AppColors.accento, size: 36),
              const SizedBox(height: 12),
              Text('Da dove cominciare?', style: GoogleFonts.oswald(fontSize: 26, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(
                'Scegli un programma pronto adatto a te (da 2 a 5 giorni a settimana, in palestra o a casa): '
                'lo trovi tra le tue schede e puoi modificarlo come vuoi. '
                'Oppure crea la tua prima scheda da zero, o importane una da QR.',
                style: TextStyle(color: Colors.grey.shade500, height: 1.4),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _apriProgrammi,
                icon: const Icon(Icons.auto_stories_outlined),
                label: const Text('Scegli un programma'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('SCHEDE', style: GoogleFonts.oswald(fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: 1)),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_archiviate > 0)
                      IconButton(
                        onPressed: _apriArchivio,
                        tooltip: 'Archivio ($_archiviate)',
                        icon: Badge(
                          label: Text('$_archiviate'),
                          backgroundColor: AppColors.accento,
                          textColor: Colors.black,
                          child: const Icon(Icons.archive_outlined),
                        ),
                      ),
                    IconButton(
                      onPressed: _importaDaQr,
                      icon: const Icon(Icons.qr_code_scanner),
                      tooltip: 'Importa scheda da QR',
                    ),
                  ],
                ),
              ],
            ),
            Text(
              _schede.length > 1
                  ? 'Tieni premuta una scheda per spostarla'
                  : 'Le tue schede di allenamento',
              style: TextStyle(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 20),
            if (GestoreSessione.inPausa != null) _bannerPausa(),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _schede.isEmpty
                      ? _benvenuto()
                      // Tieni premuta una scheda e trascinala per cambiarne la posizione.
                      : ReorderableListView.builder(
                          itemCount: _schede.length,
                          onReorder: _spostaScheda,
                          // Durante il trascinamento la card si ingrandisce leggermente.
                          proxyDecorator: (child, _, animazione) => AnimatedBuilder(
                            animation: animazione,
                            builder: (_, figlio) => Transform.scale(
                              scale: 1 + 0.04 * Curves.easeOut.transform(animazione.value),
                              child: figlio,
                            ),
                            child: Material(color: Colors.transparent, child: child),
                          ),
                          itemBuilder: (context, index) {
                            final s = _schede[index];
                            final n = _conteggioEsercizi[s.id] ?? 0;
                            return Padding(
                              key: ValueKey('scheda_${s.id}'),
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _CardScheda(
                                nome: s.nome,
                                numeroEsercizi: n,
                                ultimo: s.id == null ? null : _ultime[s.id!],
                                onInizia: () => _iniziaAllenamento(s),
                                onApri: () => _apriDettaglio(s),
                              ),
                            );
                          },
                        ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _nuovaScheda,
              icon: const Icon(Icons.add),
              label: const Text('Nuova scheda'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _apriProgrammi,
                    icon: const Icon(Icons.auto_stories_outlined),
                    label: const Text('Programmi'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                      foregroundColor: AppColors.accento,
                      side: BorderSide(color: AppColors.accento.withValues(alpha: 0.7)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _creaConAi,
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Con AI'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                      foregroundColor: AppColors.accento,
                      side: BorderSide(color: AppColors.accento.withValues(alpha: 0.7)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _daFoto,
              icon: const Icon(Icons.document_scanner_outlined),
              label: const Text('Fotografa la scheda del trainer'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                foregroundColor: AppColors.accento,
                side: BorderSide(color: AppColors.accento.withValues(alpha: 0.7)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "oggi", "ieri", "3 giorni fa"... per l'ultimo allenamento di una scheda.
String _quandoTesto(DateTime? d) {
  if (d == null) return 'mai fatta';
  final oggi = DateTime.now();
  final giorni = DateTime(oggi.year, oggi.month, oggi.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (giorni <= 0) return 'fatta oggi';
  if (giorni == 1) return 'fatta ieri';
  if (giorni < 14) return 'fatta $giorni giorni fa';
  if (giorni < 60) return 'fatta ${giorni ~/ 7} settimane fa';
  return 'fatta ${giorni ~/ 30} mesi fa';
}

/// Card compatta: tasto play a sinistra, nome e numero di esercizi accanto.
/// Il tocco sulla card apre il dettaglio della scheda.
class _CardScheda extends StatelessWidget {
  final String nome;
  final int numeroEsercizi;
  final DateTime? ultimo;
  final VoidCallback onInizia;
  final VoidCallback onApri;

  const _CardScheda({
    required this.nome,
    required this.numeroEsercizi,
    required this.ultimo,
    required this.onInizia,
    required this.onApri,
  });

  @override
  Widget build(BuildContext context) {
    final scuro = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: coloreSuperficie(context),
      borderRadius: BorderRadius.circular(raggioPannello),
      child: InkWell(
        onTap: onApri,
        borderRadius: BorderRadius.circular(raggioPannello),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(raggioPannello),
            border: Border.all(color: scuro ? Colors.white.withValues(alpha: 0.06) : Colors.transparent),
          ),
          child: Row(
            children: [
              InkWell(
                onTap: onInizia,
                customBorder: const CircleBorder(),
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: AppColors.accento, shape: BoxShape.circle),
                  child: const Icon(Icons.play_arrow_rounded, color: Colors.black, size: 32),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nome,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.oswald(fontSize: 22, fontWeight: FontWeight.w700, height: 1.15),
                    ),
                    Text(
                      '${numeroEsercizi == 1 ? '1 esercizio' : '$numeroEsercizi esercizi'} · ${_quandoTesto(ultimo)}',
                      style: TextStyle(color: Colors.grey.shade500, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: Colors.grey.shade500),
            ],
          ),
        ),
      ),
    );
  }
}
