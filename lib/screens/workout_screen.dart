import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../data/cardio.dart';
import '../data/muscoli.dart';
import '../data/piano_carichi.dart';
import '../data/progressione.dart';
import '../data/superset.dart';
import '../data/tempo.dart';
import '../models/riepilogo.dart';
import '../services/notifica_allenamento.dart';
import '../amici/backup_servizio.dart';
import '../services/orologio_sync.dart';
import '../salute/salute_servizio.dart';
import '../services/piano_oggi.dart';
import '../services/video_tecnica.dart';
import 'condividi_storia_screen.dart';
import 'stretching_screen.dart';
import 'package:vibration/vibration.dart';
import '../db/database_helper.dart';
import '../models/esercizio.dart';
import '../models/storico.dart';
import '../state/sessione_allenamento.dart';
import '../theme/app_theme.dart';
import '../widgets/animazione_esercizio.dart';
import '../widgets/riscaldamento.dart';
import '../widgets/tabella_sessione.dart';
import '../widgets/campo_numero.dart';
import '../widgets/dialogo_azioni.dart';
import '../widgets/selettore_catalogo.dart';
import '../data/classificatore.dart' show normalizzaNome;
import '../data/statistiche.dart';

class WorkoutScreen extends StatefulWidget {
  final List<Esercizio> esercizi;
  final String nomeScheda;
  final SessioneAllenamentoInPausa? ripresaDa;

  const WorkoutScreen({
    super.key,
    required this.esercizi,
    required this.nomeScheda,
    this.ripresaDa,
  });

  @override
  State<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends State<WorkoutScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late List<VoceCoda> _coda;
  FaseAllenamento _fase = FaseAllenamento.pronto;
  bool _sessioneRegistrata = false;

  // Indice usato solo nella schermata "pronto" per sfogliare gli esercizi
  // in coda con le frecce avanti/indietro, senza cambiare quale sia
  // davvero l'esercizio attivo finché non si preme "Vai".
  int _cursore = 0;

  /// Vero quando l'allenamento finisce davvero (completato o interrotto da
  /// te): solo allora si cancella lo stato salvato per riprenderlo.
  bool _fineVoluta = false;
  // Durante il riposo: quale degli esercizi rimasti è stato scelto come prossimo (1 = il successivo in scheda).
  int _sceltaRiposo = 1;

  StoricoEntry? _ultimoStorico;
  StoricoEntry? _recordPersonale;
  List<StoricoEntry> _ultimaVolta = [];
  PianoEsercizio? _piano;
  bool _caricamentoUltimo = true;
  RiepilogoSessione? _riepilogo;
  final GlobalKey _chiaveRiepilogo = GlobalKey();

  // Countdown del riposo: l'anello è guidato da un AnimationController (si
  // muove a ogni fotogramma, quindi è fluido); la fine è decisa da un timer
  // sull'ora esatta di scadenza, che funziona anche a schermo spento.
  late final AnimationController _riposoCtrl;
  Timer? _timerFine;
  // Controllo di sicurezza: se lo scatto del timer arriva in ritardo, la fine si rileva comunque dall'orologio.
  Timer? _vigilanza;
  DateTime? _fineRiposo;
  int _ultimoSecondoMostrato = -1;
  bool _dialogPausa = false;
  String _firmaNotifica = '';
  // Ultimo contenuto della notifica, per aggiornare solo la barra ogni secondo.
  String _notificaTitolo = '';
  String _notificaTesto = '';
  DateTime? _notificaFinoA;
  bool _notificaSaltabile = false;
  int _ultimoSecondoNotifica = -1;
  int _secondiRimanenti = 0;
  int _secondiTotali = 0;

  double _caricoInserito = 0;
  int _repInseriti = 0;

  Esercizio? _prossimoEsercizio;
  int _prossimaSerieNumero = 1;
  List<StoricoEntry> _prossimaUltimaVolta = [];
  bool _allenamentoTerminaDopoRiposo = false;

  Esercizio get _esercizioCorrente => _coda.first.esercizio;
  int get _numeroSerie => _coda.first.numeroSerie;

  @override
  void initState() {
    super.initState();
    _riposoCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 1))
      ..addListener(_onTickRiposo);
    NotificaAllenamento.onAzione = _gestisciAzione;
    OrologioSync.onMessaggio = _gestisciMessaggioOrologio;
    OrologioSync.avvia();
    WidgetsBinding.instance.addObserver(this);
    _vigilanza = Timer.periodic(const Duration(milliseconds: 500), (_) {
      _controllaFineRiposo();
      _aggiornaBarraNotifica();
    });
    if (widget.ripresaDa != null) {
      GestoreSessione.inizioAllenamento ??= DateTime.now();
      _coda = List.of(widget.ripresaDa!.coda);
      _fase = widget.ripresaDa!.fase;
      if (_fase == FaseAllenamento.riposo) {
        _secondiTotali = widget.ripresaDa!.secondiTotali;
        _secondiRimanenti = widget.ripresaDa!.secondiRimanenti;
      }
    } else {
      GestoreSessione.inizioAllenamento = DateTime.now();
      _coda = raggruppaSuperset(widget.esercizi.map((e) => VoceCoda(e, 1)).toList());
    }
    _caricaUltimoStorico();
    if (_fase == FaseAllenamento.riposo) {
      _preparaProssima();
      _avviaTimerRiposo();
    }
    _sincronizzaNotifica();
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _sincronizzaNotifica();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState stato) {
    // Tornando nell'app dopo un po' il recupero può essere già finito: si va avanti subito.
    if (stato == AppLifecycleState.resumed) _controllaFineRiposo();
    // L'app va in secondo piano o sta per essere chiusa: salva subito, così
    // anche se il sistema la termina l'allenamento si riprende al prossimo avvio.
    if (stato == AppLifecycleState.paused || stato == AppLifecycleState.hidden || stato == AppLifecycleState.detached) {
      _salvaSuDisco();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vigilanza?.cancel();
    NotificaAllenamento.onAzione = null;
    OrologioSync.onMessaggio = null;
    OrologioSync.invia({'attivo': false});
    _fermaTimerRiposo(sincronizza: false);
    _riposoCtrl.dispose();
    NotificaAllenamento.chiudi();
    if (_fineVoluta || _fase == FaseAllenamento.completato || _coda.isEmpty) {
      GestoreSessione.inizioAllenamento = null;
      GestoreSessione.cancellaSalvata();
    } else if (GestoreSessione.inPausa == null) {
      // Chiusa senza passare da "Pausa" o "Interrompi" (per sbaglio): non si
      // butta via niente, la Home propone di riprenderlo.
      final inRiposo = _fase == FaseAllenamento.riposo;
      GestoreSessione.inPausa = SessioneAllenamentoInPausa(
        coda: _coda,
        nomeScheda: widget.nomeScheda,
        fase: inRiposo ? FaseAllenamento.riposo : FaseAllenamento.pronto,
        secondiRimanenti: inRiposo ? _secondiRimanenti : 0,
        secondiTotali: inRiposo ? _secondiTotali : 0,
      );
      GestoreSessione.salva(GestoreSessione.inPausa!);
    }
    super.dispose();
  }

  /// Carica ultima serie e record personale per un esercizio specifico
  /// (usato sia per l'esercizio attivo, sia mentre si sfogliano gli altri
  /// con le frecce nella schermata "pronto").
  Future<void> _caricaDatiPer(Esercizio esercizio) async {
    setState(() => _caricamentoUltimo = true);
    final esercizioId = esercizio.id;
    StoricoEntry? ultimo;
    StoricoEntry? record;
    List<StoricoEntry> ultimaVolta = [];
    PianoEsercizio? piano;
    if (esercizioId != null) {
      try {
        piano = (await calcolaPianoScheda([esercizio], prima: GestoreSessione.inizioAllenamento))[esercizioId];
      } catch (_) {}
      ultimo = await DatabaseHelper.instance.getUltimoStorico(esercizioId);
      record = await DatabaseHelper.instance.getRecordPersonale(esercizioId);
      ultimaVolta = await DatabaseHelper.instance.getSerieUltimaVolta(
        esercizioId,
        prima: GestoreSessione.inizioAllenamento,
      );
    }
    if (!mounted) return;
    setState(() {
      _ultimaVolta = ultimaVolta;
      _ultimoStorico = ultimo;
      _recordPersonale = record;
      _caricamentoUltimo = false;
      _piano = piano;
      _caricoInserito = ultimo?.carico ?? 0;
      _repInseriti = ultimo?.rep ?? 0;
      // Scarico, ripartenza o macchinario nuovo: si parte già dal carico giusto.
      if (piano != null && piano.prevale && piano.carico > 0) _caricoInserito = piano.carico;
    });
  }

  Future<void> _caricaUltimoStorico() => _caricaDatiPer(_esercizioCorrente);

  void _cambiaCursore(int delta) {
    final nuovo = (_cursore + delta).clamp(0, _coda.length - 1);
    if (nuovo == _cursore) return;
    setState(() => _cursore = nuovo);
    _caricaDatiPer(_coda[_cursore].esercizio);
  }

  /// Fai un altro esercizio al posto di quello previsto (macchina occupata,
  /// fastidio, voglia di cambiare). Solo per oggi, oppure anche nella scheda.
  Future<void> _sostituisci(int indice) async {
    if (indice < 0 || indice >= _coda.length) return;
    final voce = _coda[indice];
    final originale = voce.esercizio;
    final scelto = await mostraCatalogoEsercizi(context);
    if (scelto == null || !mounted) return;
    if (normalizzaNome(scelto.nome) == normalizzaNome(originale.nome)) return;
    final dove = await mostraDialogoAzioni<String>(
      context,
      titolo: 'Al posto di ${originale.nome}',
      messaggio: 'Farai ${scelto.nome}, con le stesse serie e lo stesso recupero.',
      chiudibile: true,
      azioni: const [
        AzioneDialogo('Solo per oggi', Icons.today, 'oggi', stile: StileAzione.primaria),
        AzioneDialogo('Anche nella scheda', Icons.edit_note, 'scheda'),
      ],
    );
    if (dove == null || !mounted) return;
    Esercizio nuovo;
    if (dove == 'scheda' && originale.id != null) {
      final durata = scelto.durataSecondi;
      final aggiornato = Esercizio(
        id: originale.id,
        schedaId: originale.schedaId,
        nome: scelto.nome,
        ordine: originale.ordine,
        serieTotali: originale.serieTotali,
        repTarget: durata > 0 ? durata : (originale.aTempo ? 10 : originale.repTarget),
        riposoSecondi: originale.riposoSecondi,
        note: null,
        categoria: scelto.categoria,
        aTempo: durata > 0,
        supersetId: originale.supersetId,
      );
      final id = await DatabaseHelper.instance.separaEsercizio(aggiornato);
      nuovo = Esercizio.fromMap({...aggiornato.toMap(), 'id': id});
    } else {
      final s = await DatabaseHelper.instance.esercizioSostitutivo(
        originale,
        scelto.nome,
        scelto.categoria,
        scelto.durataSecondi,
      );
      // In memoria resta nello stesso superset, così l'alternanza non cambia.
      nuovo = Esercizio.fromMap({...s.toMap(), 'superset': originale.supersetId});
    }
    if (!mounted) return;
    setState(() => _coda[indice] = VoceCoda(nuovo, voce.numeroSerie));
    await _caricaDatiPer(nuovo);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(dove == 'scheda' ? '${nuovo.nome} ora è nella scheda' : 'Oggi fai ${nuovo.nome}')),
      );
    }
  }

  void _premiVai() {
    if (_cursore != 0) {
      final voce = _coda.removeAt(_cursore);
      _coda.insert(0, voce);
    }
    _cursore = 0;
    final aTempo = _coda.first.esercizio.aTempo;
    setState(() {
      _fase = FaseAllenamento.inCorso;
      if (aTempo) {
        _secondiTotali = _coda.first.esercizio.repTarget;
        _secondiRimanenti = _secondiTotali;
      }
    });
    if (aTempo) _avviaTimerRiposo();
  }

  Future<void> _premiFineSerie() async {
    final risultato = await showModalBottomSheet<Map<String, num>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RegistraSerieSheet(
        caricoIniziale: _caricoInserito,
        repIniziali: _repInseriti,
        consiglio: _calcolaConsiglio(_esercizioCorrente, _numeroSerie),
      ),
    );
    if (risultato == null) return;
    await _registraSerie((risultato['carico'] ?? 0).toDouble(), (risultato['rep'] ?? 0).toInt());
  }

  bool _registrando = false;

  /// Registra la serie (da pannello sul telefono o dall'orologio).
  Future<void> _registraSerie(double carico, int rep) async {
    if (_registrando || _fase != FaseAllenamento.inCorso) return;
    _registrando = true;
    try {
      await _registraSerieInterna(carico, rep);
    } finally {
      _registrando = false;
    }
  }

  Future<void> _registraSerieInterna(double carico, int rep) async {
    final recordPrecedente = _recordPersonale;

    final esercizioId = _esercizioCorrente.id;
    if (esercizioId != null) {
      await DatabaseHelper.instance.insertStorico(
        StoricoEntry(
          esercizioId: esercizioId,
          serieNumero: _numeroSerie,
          carico: carico,
          rep: rep,
          data: DateTime.now().toIso8601String(),
        ),
      );
    }
    _caricoInserito = carico;
    _repInseriti = rep;

    final nuovoRecord = carico > 0 && (recordPrecedente == null || carico > recordPrecedente.carico);
    if (nuovoRecord) contaRecord();
    if (nuovoRecord && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('🏆 Nuovo record personale: $carico kg!')),
      );
    }

    _preparaProssima();

    // Nel superset il recupero c'è solo a fine giro, non tra un esercizio e l'altro.
    final riposo = transizioneSuperset(_coda) ? 0 : _esercizioCorrente.riposoSecondi;
    if (riposo <= 0) {
      _avanza();
      return;
    }

    setState(() {
      _fase = FaseAllenamento.riposo;
      _secondiTotali = riposo;
      _secondiRimanenti = riposo;
    });
    _avviaTimerRiposo();
  }

  double _secondiResiduiPrecisi() {
    final fine = _fineRiposo;
    if (fine == null) return _secondiRimanenti.toDouble();
    final ms = fine.difference(DateTime.now()).inMilliseconds;
    return ms <= 0 ? 0.0 : ms / 1000.0;
  }

  /// Il countdown segue l'orologio, ma lo scatto del timer può arrivare in
  /// ritardo (app in secondo piano, schermo spento). Qui si confronta l'ora
  /// con la fine prevista e, se è passata, si chiude il recupero subito.
  void _controllaFineRiposo() {
    final fine = _fineRiposo;
    if (fine == null || !mounted) return;
    if (DateTime.now().isBefore(fine)) return;
    if (_fase == FaseAllenamento.riposo || (_fase == FaseAllenamento.inCorso && _esercizioCorrente.aTempo)) {
      _fineRiposoTerminato();
    }
  }

  /// Fa avanzare la barra della notifica una volta al secondo (funziona anche
  /// a schermo spento: lo chiama il timer di controllo, non l'animazione).
  void _aggiornaBarraNotifica() {
    final finoA = _notificaFinoA;
    if (!mounted || finoA == null || _dialogPausa || _secondiTotali <= 0) return;
    if (_fase != FaseAllenamento.riposo && _fase != FaseAllenamento.inCorso) return;
    final rimanenti = _secondiResiduiPrecisi().ceil();
    if (rimanenti == _ultimoSecondoNotifica || rimanenti < 0) return;
    _ultimoSecondoNotifica = rimanenti;
    NotificaAllenamento.aggiorna(
      titolo: _notificaTitolo,
      testo: _notificaTesto,
      finoA: finoA,
      saltabile: _notificaSaltabile,
      progresso: _secondiTotali - rimanenti,
      totale: _secondiTotali,
    );
  }

  void _onTickRiposo() {
    _controllaFineRiposo();
    final s = _secondiResiduiPrecisi().ceil();
    if (s != _ultimoSecondoMostrato) {
      _ultimoSecondoMostrato = s;
      if (s > 0 && s <= 3 && (_fase == FaseAllenamento.riposo || _fase == FaseAllenamento.inCorso)) {
        HapticFeedback.lightImpact();
      }
    }
  }

  void _avviaTimerRiposo() {
    _fermaTimerRiposo(sincronizza: false);
    final totaleMs = _secondiTotali * 1000;
    var rimanentiMs = _secondiRimanenti * 1000;
    if (rimanentiMs > totaleMs) rimanentiMs = totaleMs;
    if (rimanentiMs < 0) rimanentiMs = 0;
    _fineRiposo = DateTime.now().add(Duration(milliseconds: rimanentiMs));
    _ultimoSecondoMostrato = -1;
    if (totaleMs > 0) {
      _riposoCtrl.duration = Duration(milliseconds: totaleMs);
      _riposoCtrl.forward(from: 1 - rimanentiMs / totaleMs);
    }
    _timerFine = Timer(Duration(milliseconds: rimanentiMs), _fineRiposoTerminato);
    _sincronizzaNotifica();
  }

  void _fermaTimerRiposo({bool sincronizza = true}) {
    _timerFine?.cancel();
    _timerFine = null;
    _riposoCtrl.stop();
    _fineRiposo = null;
    if (sincronizza) _sincronizzaNotifica();
  }

  void _vibraFine() {
    if (!kIsWeb) Vibration.hasVibrator().then((haVibrazione) {
      if (haVibrazione == true) {
        Vibration.vibrate(duration: 1000);
      }
    });
  }

  /// Scade il countdown: fine del riposo oppure fine di un esercizio a tempo.
  void _fineRiposoTerminato() {
    _fermaTimerRiposo(sincronizza: false);
    if (!mounted) return;
    if (_fase == FaseAllenamento.riposo) {
      _vibraFine();
      _avanza();
    } else if (_fase == FaseAllenamento.inCorso && _esercizioCorrente.aTempo) {
      _vibraFine();
      _completaSerieATempo(_secondiTotali);
    }
  }

  /// Cardio finito: distanza percorsa (facoltativa) e calorie stimate.
  Future<double?> _chiediDistanza(String nome, int secondi) async {
    final profilo = await DatabaseHelper.instance.getProfilo();
    final peso = (profilo?['peso_kg'] as num?)?.toDouble() ?? 0;
    if (!mounted) return null;
    final ctrl = TextEditingController();
    final km = await showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(stileAcciaio ? nome : nome.toUpperCase(), style: fontTitolo(fontSize: 22, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  '${formattaDurata(secondi)} · circa ${kcalCardio(nome, secondi, peso)} kcal',
                  style: TextStyle(color: AppColors.accento, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Distanza (facoltativa)',
                    suffixText: 'km',
                    hintText: 'la leggi sul display della macchina',
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    final v = double.tryParse(ctrl.text.trim().replaceAll(',', '.'));
                    Navigator.pop(ctx, v != null && v > 0 && v < 300 ? v : 0.0);
                  },
                  child: const Text('Salva'),
                ),
                TextButton(onPressed: () => Navigator.pop(ctx, 0.0), child: const Text('Salta')),
              ],
            ),
          ),
        ),
      ),
    );
    ctrl.dispose();
    return km;
  }

  /// Registra una serie a tempo (nello storico il tempo fatto va nelle "rep")
  /// e passa al riposo, come per una serie normale.
  Future<void> _completaSerieATempo(int secondiFatti) async {
    final esercizioId = _esercizioCorrente.id;
    // Cardio: si chiede la distanza (facoltativa), che finisce nel "carico" in km.
    var km = 0.0;
    if (eCardio(_esercizioCorrente.categoria) && cardioConDistanza(_esercizioCorrente.nome)) {
      km = await _chiediDistanza(_esercizioCorrente.nome, secondiFatti) ?? 0;
    }
    if (esercizioId != null) {
      await DatabaseHelper.instance.insertStorico(
        StoricoEntry(
          esercizioId: esercizioId,
          serieNumero: _numeroSerie,
          carico: km,
          rep: secondiFatti,
          data: DateTime.now().toIso8601String(),
        ),
      );
    }
    if (!mounted) return;
    _caricoInserito = 0;
    _repInseriti = secondiFatti;
    _preparaProssima();

    final riposo = transizioneSuperset(_coda) ? 0 : _esercizioCorrente.riposoSecondi;
    if (riposo <= 0) {
      _avanza();
      return;
    }
    setState(() {
      _fase = FaseAllenamento.riposo;
      _secondiTotali = riposo;
      _secondiRimanenti = riposo;
    });
    _avviaTimerRiposo();
  }

  void _terminaPrima() {
    final fatti = _secondiTotali - _secondiResiduiPrecisi().ceil();
    _fermaTimerRiposo(sincronizza: false);
    _completaSerieATempo(fatti < 1 ? 1 : fatti);
  }

  /// Salva lo stato dell'allenamento, così se l'app si chiude si può riprendere.
  void _salvaSuDisco() {
    if (_coda.isEmpty || _fase == FaseAllenamento.completato) return;
    final inRiposo = _fase == FaseAllenamento.riposo;
    GestoreSessione.salva(
      SessioneAllenamentoInPausa(
        coda: _coda,
        nomeScheda: widget.nomeScheda,
        fase: inRiposo ? FaseAllenamento.riposo : FaseAllenamento.pronto,
        secondiRimanenti: inRiposo ? _secondiResiduiPrecisi().ceil() : 0,
        secondiTotali: inRiposo ? _secondiTotali : 0,
      ),
    );
  }

  /// Messaggi dall'orologio: comandi semplici o registrazione di una serie.
  void _gestisciMessaggioOrologio(Map<String, dynamic> m) {
    final azione = m['azione'];
    if (azione is! String) return;
    if (azione == 'registra') {
      if (!mounted || _dialogPausa || _fase != FaseAllenamento.inCorso || _esercizioCorrente.aTempo) return;
      final c = m['carico'];
      final r = m['rep'];
      if (c is num && r is num) {
        _registraSerie(c.toDouble() < 0 ? 0 : c.toDouble(), r.toInt() < 0 ? 0 : r.toInt());
      }
      return;
    }
    _gestisciAzione(azione);
  }

  /// Comandi che arrivano dalla notifica o dall'orologio.
  void _gestisciAzione(String azione) {
    if (!mounted || _dialogPausa) return;
    if (azione == NotificaAllenamento.azioneSaltaRiposo && _fase == FaseAllenamento.riposo) {
      _saltaRiposo();
    } else if (azione == 'vai' && _fase == FaseAllenamento.pronto) {
      _premiVai();
    }
  }

  /// Tiene allineata la notifica fissa (e l'orologio) con quello che stai facendo.
  void _sincronizzaNotifica() {
    if (!mounted) return;
    String titolo;
    String testo;
    DateTime? finoA;
    var saltabile = false;

    if (_fase == FaseAllenamento.completato || _coda.isEmpty) {
      if (_firmaNotifica != 'fine') {
        _firmaNotifica = 'fine';
        NotificaAllenamento.chiudi();
        OrologioSync.invia({'attivo': false});
        GestoreSessione.cancellaSalvata();
      }
      return;
    }
    if (_dialogPausa) {
      titolo = 'Allenamento in pausa';
      testo = widget.nomeScheda;
    } else if (_fase == FaseAllenamento.riposo) {
      final p = _prossimoEsercizio;
      titolo = 'Riposo';
      testo = p == null
          ? 'Ultimo recupero, poi hai finito!'
          : 'Poi: ${p.nome} · serie $_prossimaSerieNumero di ${p.serieTotali}';
      finoA = _fineRiposo;
      saltabile = true;
    } else if (_fase == FaseAllenamento.inCorso) {
      final e = _esercizioCorrente;
      titolo = e.nome;
      if (e.aTempo) {
        testo = 'Serie $_numeroSerie di ${e.serieTotali} · ${formattaDurata(e.repTarget)}';
        finoA = _fineRiposo;
      } else {
        testo = 'Serie $_numeroSerie di ${e.serieTotali} · obiettivo ${e.repTarget} reps';
      }
    } else {
      final v = _coda[_cursore < _coda.length ? _cursore : 0];
      titolo = widget.nomeScheda;
      testo = 'Prossimo: ${v.esercizio.nome} · serie ${v.numeroSerie} di ${v.esercizio.serieTotali}';
    }
    final firma = '$_fase|$titolo|$testo|${finoA?.millisecondsSinceEpoch}|$saltabile';
    if (firma == _firmaNotifica) return;
    _firmaNotifica = firma;
    _notificaTitolo = titolo;
    _notificaTesto = testo;
    _notificaFinoA = finoA;
    _notificaSaltabile = saltabile;
    _ultimoSecondoNotifica = -1;
    NotificaAllenamento.aggiorna(
      titolo: titolo,
      testo: testo,
      finoA: finoA,
      saltabile: saltabile,
      progresso: finoA == null ? null : _secondiTotali - _secondiResiduiPrecisi().ceil(),
      totale: finoA == null ? null : _secondiTotali,
    );
    _salvaSuDisco();

    final String faseOrologio;
    if (_dialogPausa) {
      faseOrologio = 'pausa';
    } else if (_fase == FaseAllenamento.riposo) {
      faseOrologio = 'riposo';
    } else if (_fase == FaseAllenamento.inCorso) {
      faseOrologio = 'inCorso';
    } else {
      faseOrologio = 'pronto';
    }
    var restMs = 0;
    if (finoA != null) {
      restMs = finoA.difference(DateTime.now()).inMilliseconds;
      if (restMs < 0) restMs = 0;
    }
    var puoRegistrare = false;
    var consiglioKg = 0.0;
    if (faseOrologio == 'inCorso' && !_esercizioCorrente.aTempo) {
      puoRegistrare = true;
      consiglioKg = _calcolaConsiglio(_esercizioCorrente, _numeroSerie)?.carico ?? 0.0;
    }
    OrologioSync.invia({
      'attivo': true,
      'fase': faseOrologio,
      'registra': puoRegistrare,
      'carico': _caricoInserito,
      'rep': _repInseriti,
      'consiglio': consiglioKg,
      'titolo': titolo,
      'testo': testo,
      'restMs': restMs,
      'totaleMs': finoA == null ? 0 : _secondiTotali * 1000,
      'saltabile': saltabile,
      'vai': faseOrologio == 'pronto',
    });
  }

  void _preparaProssima() {
    _sceltaRiposo = 1;
    final voceCorrente = _coda.first;
    final compagno = compagnoSuperset(_coda);
    final ultimaSerieEsercizio = voceCorrente.numeroSerie >= voceCorrente.esercizio.serieTotali;

    if (compagno != null) {
      _prossimoEsercizio = compagno.esercizio;
      _prossimaSerieNumero = compagno.numeroSerie;
    } else if (ultimaSerieEsercizio) {
      if (_coda.length > 1) {
        _prossimoEsercizio = _coda[1].esercizio;
        _prossimaSerieNumero = _coda[1].numeroSerie;
      } else {
        _allenamentoTerminaDopoRiposo = true;
        _prossimoEsercizio = null;
        return;
      }
    } else {
      _prossimoEsercizio = voceCorrente.esercizio;
      _prossimaSerieNumero = voceCorrente.numeroSerie + 1;
    }
    _allenamentoTerminaDopoRiposo = false;
    _caricaProssimoStorico();
  }

  Future<void> _caricaProssimoStorico() async {
    final id = _prossimoEsercizio?.id;
    if (id == null) {
      _prossimaUltimaVolta = [];
      return;
    }
    final serie = await DatabaseHelper.instance.getSerieUltimaVolta(
      id,
      prima: GestoreSessione.inizioAllenamento,
    );
    if (mounted) {
      setState(() => _prossimaUltimaVolta = serie);
    }
  }

  /// Vero se, finita questa serie, si passa a un altro esercizio e ce n'è più di uno tra cui scegliere.
  bool get _puoiScegliereProssimo =>
      _coda.length > 2 &&
      _coda.first.numeroSerie >= _coda.first.esercizio.serieTotali &&
      compagnoSuperset(_coda) == null;

  /// Frecce durante il recupero: cambiano l'esercizio che verrà dopo (utile se la macchina è occupata).
  void _cambiaProssimo(int delta) {
    if (_coda.length < 2) return;
    final nuovo = (_sceltaRiposo + delta).clamp(1, _coda.length - 1);
    if (nuovo == _sceltaRiposo) return;
    setState(() {
      _sceltaRiposo = nuovo;
      _prossimoEsercizio = _coda[nuovo].esercizio;
      _prossimaSerieNumero = _coda[nuovo].numeroSerie;
    });
    _caricaProssimoStorico();
  }

  void _saltaRiposo() {
    _fermaTimerRiposo(sincronizza: false);
    _avanza();
  }

  Future<void> _avanza() async {
    final voceCorrente = _coda.first;
    final esercizioPrecedente = voceCorrente.esercizio;
    final ultimaSerieEsercizio = voceCorrente.numeroSerie >= voceCorrente.esercizio.serieTotali;
    // Da calcolare prima di toccare la coda: chi tocca dopo nel superset.
    final compagno = compagnoSuperset(_coda);

    // Se durante il riposo hai scelto un altro esercizio, lo metto subito dopo quello appena finito.
    if (compagno == null && ultimaSerieEsercizio && _sceltaRiposo > 1 && _sceltaRiposo < _coda.length) {
      final scelta = _coda.removeAt(_sceltaRiposo);
      _coda.insert(1, scelta);
    }
    _sceltaRiposo = 1;

    // Esce l'esercizio se era l'ultima serie, altrimenti passa alla successiva;
    // nel superset il compagno passa in testa.
    avanzaCoda(_coda, compagno);

    if (_coda.isEmpty) {
      _fineVoluta = true;
      if (!_sessioneRegistrata) {
        _sessioneRegistrata = true;
        await DatabaseHelper.instance.insertSessione(widget.esercizi.first.schedaId);
        final inizio = GestoreSessione.inizioAllenamento;
        if (inizio != null) SaluteServizio.istanza.salvaAllenamento(inizio, DateTime.now(), widget.nomeScheda);
      }
      await _caricaRiepilogo();
      BackupServizio.istanza.backupAutomatico();
      if (!mounted) return;
      setState(() => _fase = FaseAllenamento.completato);
      return;
    }

    // Stesso esercizio (prossima serie) -> parte in automatico come prima.
    // Esercizio diverso -> torna sulla schermata "pronto", dove ci sono
    // anche le frecce per sfogliare gli esercizi rimasti.
    final stessoEsercizio = identical(_coda.first.esercizio, esercizioPrecedente);
    final proxATempo = _coda.first.esercizio.aTempo;
    // Anche il passaggio al compagno del superset parte da solo (tranne se è a tempo: lì serve "Vai").
    final partiSubito = stessoEsercizio || (compagno != null && !proxATempo);
    final avviaATempo = partiSubito && proxATempo;

    setState(() {
      _cursore = 0;
      _fase = partiSubito ? FaseAllenamento.inCorso : FaseAllenamento.pronto;
      if (avviaATempo) {
        _secondiTotali = _coda.first.esercizio.repTarget;
        _secondiRimanenti = _secondiTotali;
      }
    });
    if (avviaATempo) _avviaTimerRiposo();
    await _caricaUltimoStorico();
  }

  Future<void> _mettiInPausa() async {
    if (_fase == FaseAllenamento.riposo || (_fase == FaseAllenamento.inCorso && _esercizioCorrente.aTempo)) {
      _secondiRimanenti = _secondiResiduiPrecisi().ceil();
    }
    _dialogPausa = true;
    _fermaTimerRiposo();
    final scelta = await mostraDialogoAzioni<String>(
      context,
      titolo: 'Allenamento in pausa',
      messaggio: 'Cosa vuoi fare?',
      azioni: const [
        AzioneDialogo('Riprendi', Icons.play_arrow, 'riprendi', stile: StileAzione.primaria),
        AzioneDialogo('Pausa ed esci', Icons.pause_circle_outline, 'home'),
        AzioneDialogo('Interrompi', Icons.stop_circle_outlined, 'interrompi', stile: StileAzione.pericolo),
      ],
    );

    if (scelta == 'interrompi') {
      final conferma = await mostraDialogoAzioni<String>(
        context,
        titolo: 'Interrompere l\'allenamento?',
        messaggio:
            'L\'allenamento verrà chiuso senza poterlo riprendere. Le serie già registrate possono restare nello storico oppure essere eliminate ora.',
        azioni: const [
          AzioneDialogo('Annulla', Icons.arrow_back, 'annulla', stile: StileAzione.primaria),
          AzioneDialogo('Interrompi e tieni le serie', Icons.stop_circle_outlined, 'tieni'),
          AzioneDialogo('Interrompi ed elimina le serie', Icons.delete_outline, 'elimina', stile: StileAzione.pericolo),
        ],
      );
      if (conferma == null || conferma == 'annulla') {
        // Ripensamento: torna al dialogo della pausa.
        _dialogPausa = false;
        if (mounted) await _mettiInPausa();
        return;
      }
      _dialogPausa = false;
      _fineVoluta = true;
      final inizio = GestoreSessione.inizioAllenamento;
      if (conferma == 'elimina') {
        if (inizio != null) await DatabaseHelper.instance.eliminaDaData(inizio);
      } else if (inizio != null && !_sessioneRegistrata && await DatabaseHelper.instance.contaSerieDa(inizio) > 0) {
        // Tieni le serie = l'allenamento conta: la scheda risulta fatta oggi.
        _sessioneRegistrata = true;
        await DatabaseHelper.instance.insertSessione(widget.esercizi.first.schedaId);
        SaluteServizio.istanza.salvaAllenamento(inizio, DateTime.now(), widget.nomeScheda);
        BackupServizio.istanza.backupAutomatico();
      }
      GestoreSessione.inPausa = null;
      if (mounted) Navigator.pop(context);
      return;
    }

    _dialogPausa = false;
    if (scelta == 'home') {
      final fasePausata = _fase == FaseAllenamento.riposo ? FaseAllenamento.riposo : FaseAllenamento.pronto;
      GestoreSessione.inPausa = SessioneAllenamentoInPausa(
        coda: _coda,
        nomeScheda: widget.nomeScheda,
        fase: fasePausata,
        secondiRimanenti: fasePausata == FaseAllenamento.riposo ? _secondiRimanenti : 0,
        secondiTotali: fasePausata == FaseAllenamento.riposo ? _secondiTotali : 0,
      );
      await GestoreSessione.salva(GestoreSessione.inPausa!);
      if (mounted) Navigator.pop(context);
    } else if (scelta == 'riprendi' &&
        (_fase == FaseAllenamento.riposo || (_fase == FaseAllenamento.inCorso && _esercizioCorrente.aTempo))) {
      // Il countdown era stato fermato per mostrare il dialogo: lo
      // rimettiamo in moto da dove si trovava.
      _avviaTimerRiposo();
    } else {
      _sincronizzaNotifica();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _mettiInPausa();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Allenamento'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Esci dall\'allenamento',
            onPressed: _mettiInPausa,
          ),
          actions: [
            if (VideoTecnica.supportato && _coda.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.videocam_outlined),
                tooltip: 'Registra la tecnica',
                onPressed: _registraVideo,
              ),
            IconButton(
              icon: const Icon(Icons.table_rows_outlined),
              tooltip: 'Serie della sessione',
              onPressed: _apriTabella,
            ),
            IconButton(
              icon: const Icon(Icons.pause),
              tooltip: 'Metti in pausa',
              onPressed: _mettiInPausa,
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: _buildContenuto(),
          ),
        ),
      ),
    );
  }

  /// Video della tecnica per l'esercizio che stai facendo (o che stai guardando).
  Future<void> _registraVideo() async {
    if (_coda.isEmpty) return;
    final e = _fase == FaseAllenamento.inCorso ? _esercizioCorrente : _coda[_cursore < _coda.length ? _cursore : 0].esercizio;
    try {
      final ok = await VideoTecnica.registra(e.nome);
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Video salvato: lo rivedi nello storico di ${e.nome}')),
        );
      }
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Video non registrato: $err')));
      }
    }
  }

  /// Tabella di tutte le serie fatte finora, da correggere al volo.
  Future<void> _apriTabella() async {
    final inizio = GestoreSessione.inizioAllenamento;
    if (inizio == null) return;
    final cambiato = await mostraTabellaSessione(context, inizio: inizio, esercizi: widget.esercizi);
    if (cambiato && mounted && _coda.isNotEmpty) {
      await _caricaUltimoStorico();
      if (mounted) setState(() {});
    }
  }

  Widget _suggerimento(String testo) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: coloreChip(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        testo,
        style: TextStyle(
          color: Theme.of(context).brightness == Brightness.dark ? Colors.grey.shade400 : Colors.grey.shade700,
          fontStyle: FontStyle.italic,
        ),
      ),
    );
  }

  Widget _buildContenuto() {
    switch (_fase) {
      case FaseAllenamento.completato:
        return _buildCompletato();
      case FaseAllenamento.riposo:
        return _buildRiposo();
      case FaseAllenamento.inCorso:
        return _buildInCorso();
      case FaseAllenamento.pronto:
        return _buildPronto();
    }
  }

  /// Anello che scende in modo fluido (riposo ed esercizi a tempo).
  Widget _anelloCountdown({required String etichetta, bool orologio = false, double dimensione = 200}) {
    return SizedBox(
      width: dimensione,
      height: dimensione,
      child: AnimatedBuilder(
        animation: _riposoCtrl,
        builder: (context, _) {
          final residuo = _secondiResiduiPrecisi();
          final progresso = _secondiTotali == 0 ? 0.0 : (residuo / _secondiTotali).clamp(0.0, 1.0);
          final secondi = residuo.ceil();
          final testo = orologio ? formattaOrologio(secondi) : '$secondi';
          return Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: dimensione,
                height: dimensione,
                child: CircularProgressIndicator(
                  value: progresso.toDouble(),
                  strokeWidth: stileAcciaio ? 5 : 10,
                  strokeCap: StrokeCap.round,
                  backgroundColor: coloreChip(context),
                  valueColor: AlwaysStoppedAnimation(AppColors.accento),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Text(
                      testo,
                      key: ValueKey<String>(testo),
                      style: fontTitolo(fontSize: orologio ? 54 : 60, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(etichetta, style: TextStyle(color: Colors.grey.shade600)),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _iconaEsercizio({IconData icona = Icons.fitness_center}) {
    return Center(
      child: Container(
        width: 130,
        height: 130,
        decoration: BoxDecoration(color: coloreChip(context), shape: BoxShape.circle),
        child: Icon(icona, size: 56, color: AppColors.accento),
      ),
    );
  }

  Widget _buildPronto() {
    final voce = _coda[_cursore];
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _suggerimento('Pronto? Premi VAI quando parti con la serie!'),
          const SizedBox(height: 20),
          _hero('${voce.esercizio.supersetId != 0 ? 'SUPERSET · ' : ''}SERIE ${voce.numeroSerie} DI ${voce.esercizio.serieTotali}', voce.esercizio.nome, voce.esercizio.note),
          const SizedBox(height: 20),
          AnimazioneEsercizio(
            nomeEsercizio: voce.esercizio.nome,
            segnaposto: _iconaEsercizio(icona: voce.esercizio.aTempo ? Icons.timer_outlined : Icons.fitness_center),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _chip(voce.esercizio.aTempo
                  ? 'Durata ${formattaDurata(voce.esercizio.repTarget)}'
                  : 'Obiettivo ${voce.esercizio.repTarget} reps'),
              if (_caricamentoUltimo)
                const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              else ...[
                if (_recordPersonale != null && !voce.esercizio.aTempo)
                  _chip('🏆 Record: ${_recordPersonale!.carico} kg'),
              ],
            ],
          ),
          const SizedBox(height: 16),
          _ultimaVoltaCard(_ultimaVolta, voce.numeroSerie, aTempo: voce.esercizio.aTempo),
          ..._consiglioWidget(voce.esercizio, voce.numeroSerie),
          ..._riscaldamentoWidget(voce.esercizio, voce.numeroSerie),
          const SizedBox(height: 32),
          FilledButton.icon(
            onPressed: _premiVai,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Vai'),
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: () => _sostituisci(_cursore),
              icon: const Icon(Icons.swap_horiz),
              label: const Text('Sostituisci esercizio'),
            ),
          ),
          if (_coda.length > 1) ...[
            const SizedBox(height: 20),
            Text(
              'Esercizio ${_cursore + 1} di ${_coda.length}',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: _cursore > 0 ? () => _cambiaCursore(-1) : null,
                  icon: const Icon(Icons.chevron_left, size: 34),
                  tooltip: 'Esercizio precedente',
                ),
                const SizedBox(width: 24),
                IconButton(
                  onPressed: _cursore < _coda.length - 1 ? () => _cambiaCursore(1) : null,
                  icon: const Icon(Icons.chevron_right, size: 34),
                  tooltip: 'Esercizio successivo',
                ),
              ],
            ),
          ],
          const SizedBox(height: 60),
        ],
      ),
    );
  }

  Widget _buildInCorso() {
    final e = _esercizioCorrente;
    final aTempo = e.aTempo;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                _hero('${e.supersetId != 0 ? 'SUPERSET · ' : ''}SERIE $_numeroSerie DI ${e.serieTotali}', e.nome, e.note),
                const SizedBox(height: 16),
                if (aTempo)
                  Center(child: _anelloCountdown(etichetta: 'rimanenti', orologio: true, dimensione: 220))
                else
                  AnimazioneEsercizio(nomeEsercizio: e.nome, segnaposto: _iconaEsercizio()),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _chip(aTempo ? 'Durata ${formattaDurata(e.repTarget)}' : 'Obiettivo ${e.repTarget} reps'),
                    if (!aTempo && _recordPersonale != null) _chip('🏆 Record: ${_recordPersonale!.carico} kg'),
                  ],
                ),
                const SizedBox(height: 14),
                _ultimaVoltaCard(_ultimaVolta, _numeroSerie, aTempo: aTempo),
                ..._consiglioWidget(e, _numeroSerie),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        // Il pulsante resta sempre visibile in basso, senza scorrere.
        if (aTempo)
          OutlinedButton.icon(
            onPressed: _terminaPrima,
            icon: const Icon(Icons.stop_circle_outlined),
            label: const Text('Termina ora'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
            ),
          )
        else
          FilledButton.icon(
            onPressed: _premiFineSerie,
            icon: const Icon(Icons.check),
            label: const Text('Fine serie'),
          ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildRiposo() {
    return SingleChildScrollView(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _suggerimento('Bel lavoro! Recupera le energie, si riparte tra poco.'),
          const SizedBox(height: 20),
          const Text(
            'RIPOSO',
            style: TextStyle(
              color: Colors.grey,
              fontWeight: FontWeight.bold,
              fontSize: 16,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 20),
          Center(child: _anelloCountdown(etichetta: 'secondi')),
          const SizedBox(height: 24),
          if (_prossimoEsercizio != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: coloreCard(context),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  Text(
                    'PROSSIMA SERIE',
                    style: TextStyle(
                      color: AppColors.accento,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _prossimoEsercizio!.nome,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  // Come si esegue: lo ripassi mentre recuperi.
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: AnimazioneEsercizio(
                      nomeEsercizio: _prossimoEsercizio!.nome,
                      segnaposto: const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _prossimoEsercizio!.aTempo
                        ? 'Serie $_prossimaSerieNumero di ${_prossimoEsercizio!.serieTotali} · ${formattaDurata(_prossimoEsercizio!.repTarget)}'
                        : 'Serie $_prossimaSerieNumero di ${_prossimoEsercizio!.serieTotali} · Obiettivo ${_prossimoEsercizio!.repTarget} reps',
                    style: TextStyle(color: Colors.grey.shade600),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  _ultimaVoltaCard(
                    _prossimaUltimaVolta,
                    _prossimaSerieNumero,
                    compatta: true,
                    aTempo: _prossimoEsercizio?.aTempo ?? false,
                  ),
                  if (_puoiScegliereProssimo) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Prossimo esercizio $_sceltaRiposo di ${_coda.length - 1}',
                      style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          onPressed: _sceltaRiposo > 1 ? () => _cambiaProssimo(-1) : null,
                          icon: const Icon(Icons.chevron_left, size: 34),
                          tooltip: 'Esercizio precedente',
                        ),
                        const SizedBox(width: 24),
                        IconButton(
                          onPressed: _sceltaRiposo < _coda.length - 1 ? () => _cambiaProssimo(1) : null,
                          icon: const Icon(Icons.chevron_right, size: 34),
                          tooltip: 'Esercizio successivo',
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: _saltaRiposo,
            child: const Text('Salta riposo'),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Future<void> _caricaRiepilogo() async {
    final inizio = GestoreSessione.inizioAllenamento ?? DateTime.now().subtract(const Duration(hours: 2));
    try {
      final righe = await DatabaseHelper.instance.getEserciziDaData(inizio);
      final esercizi = righe.map((r) {
        final max = (r['carico_max'] as num).toDouble();
        final prima = (r['record_prima'] as num?)?.toDouble();
        return EsercizioRiepilogo(
          r['nome'] as String,
          r['categoria'] as String,
          r['serie'] as int,
          max,
          (r['volume'] as num?)?.toDouble() ?? 0,
          prima != null && max > prima,
          aTempo: (r['a_tempo'] as int?) == 1,
          secondi: (r['rep_tot'] as num?)?.toInt() ?? 0,
          volumePrima: (r['volume_prima'] as num?)?.toDouble(),
        );
      }).toList();
      _riepilogo = RiepilogoSessione(widget.nomeScheda, DateTime.now().difference(inizio), esercizi);
    } catch (_) {
      _riepilogo = null;
    }
  }

  /// Carico consigliato per la serie che stai per fare.
  Suggerimento? _calcolaConsiglio(Esercizio esercizio, int numeroSerie) {
    if (esercizio.aTempo) return null;
    final target = esercizio.repTarget;
    if (numeroSerie > 1 && _caricoInserito > 0 && identical(esercizio, _coda.first.esercizio)) {
      // Nello stesso allenamento il carico non sale: si mantiene o si scende.
      return suggerisciCarico(_caricoInserito, _repInseriti, target, nome: esercizio.nome, consentiAumento: false);
    }
    // Scarico dopo uno stallo, ripartenza o primo giorno su un macchinario: decide il piano.
    final piano = _piano;
    if (piano != null && piano.prevale && piano.carico > 0) {
      return Suggerimento(piano.carico, piano.testo, piano.stato == StatoPiano.riparti);
    }
    // Si sale solo se l'ultima volta hai raggiunto il target in tutte le serie.
    final tutteComplete = _ultimaVolta.isNotEmpty && _ultimaVolta.every((s) => s.rep >= target);
    for (final s in _ultimaVolta) {
      if (s.serieNumero == numeroSerie) {
        return suggerisciCarico(s.carico, s.rep, target, nome: esercizio.nome, consentiAumento: tutteComplete);
      }
    }
    return null;
  }

  /// Prima serie di un esercizio con carico: serie di avvicinamento e dischi.
  List<Widget> _riscaldamentoWidget(Esercizio esercizio, int numeroSerie) {
    if (numeroSerie != 1 || esercizio.aTempo) return [];
    final c = _calcolaConsiglio(esercizio, numeroSerie);
    if (c == null || c.carico <= 0) return [];
    return [CardRiscaldamento(carico: c.carico)];
  }

  List<Widget> _consiglioWidget(Esercizio esercizio, int numeroSerie) {
    final c = _calcolaConsiglio(esercizio, numeroSerie);
    if (c == null) return [];
    return [
      const SizedBox(height: 10),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.accento.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.accento.withValues(alpha: 0.5)),
        ),
        child: Row(
          children: [
            Icon(c.aumento ? Icons.trending_up : Icons.lightbulb_outline, color: AppColors.accento, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Consigliato: ${formatKg(c.carico)} kg',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(c.testo, style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    ];
  }

  String _durataTesto(Duration d) {
    String due(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    return h > 0 ? '$h:${due(m)}:${due(s)}' : '${due(m)}:${due(s)}';
  }

  String _volumeTesto(double v) {
    final n = v.round().toString();
    final conPunti = n.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => '.');
    return '$conPunti kg';
  }

  Future<void> _copiaRiepilogo(RiepilogoSessione r) async {
    final righe = <String>[
      'Gymapp - ${r.nomeScheda}',
      'Durata ${_durataTesto(r.durata)} · ${r.serie} serie · ${_volumeTesto(r.volume)}',
      if (r.record > 0) 'Record battuti: ${r.record}',
      if (r.muscoliLavorati.isNotEmpty) 'Muscoli: ${r.muscoliLavorati.join(', ')}',
      '',
      for (final e in r.esercizi)
        '- ${e.nome}: ${_dettaglioRiepilogo(e)}${e.record ? ' (record)' : ''}',
      '',
      'Do it better 💪',
    ];
    await Clipboard.setData(ClipboardData(text: righe.join('\n')));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Riepilogo copiato: incollalo dove vuoi')),
      );
    }
  }

  String _dettaglioRiepilogo(EsercizioRiepilogo e) {
    if (e.aTempo) {
      final km = eCardio(e.categoria) && e.caricoMax > 0 ? ' · ${formatKm(e.caricoMax)}' : '';
      return '${e.serie} serie · ${formattaDurata(e.secondi)}$km';
    }
    return '${e.serie} serie · ${formatKg(e.caricoMax)} kg';
  }

  Widget _statRiepilogo(String valore, String etichetta) {
    return Expanded(
      child: Column(
        children: [
          Text(valore, style: fontTitolo(fontSize: 24, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(etichetta, style: TextStyle(color: Colors.grey.shade500, fontSize: 11, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  /// Fascia "volume rispetto all'ultima volta".
  Widget _bandaConfronto(double variazione) {
    final su = variazione >= 0;
    final colore = su ? AppColors.accento : Colors.orange.shade300;
    final testo = variazione.abs() < 1
        ? 'Stesso volume dell\'ultima volta'
        : '${su ? '+' : '−'}${variazione.abs().toStringAsFixed(0)}% di volume rispetto all\'ultima volta';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colore.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(su ? Icons.trending_up : Icons.trending_down, color: colore, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(testo, style: TextStyle(color: colore, fontWeight: FontWeight.w700))),
        ],
      ),
    );
  }

  /// Fotografa la card del riepilogo e la condivide come immagine.
  Future<void> _condividiImmagine(RiepilogoSessione r) async {
    try {
      final oggetto = _chiaveRiepilogo.currentContext?.findRenderObject();
      if (oggetto is! RenderRepaintBoundary) return;
      final immagine = await oggetto.toImage(pixelRatio: 3);
      final dati = await immagine.toByteData(format: ui.ImageByteFormat.png);
      if (dati == null) return;
      await Share.shareXFiles(
        [XFile.fromData(dati.buffer.asUint8List(), name: 'gymapp_allenamento.png', mimeType: 'image/png')],
        text: 'Allenamento ${r.nomeScheda} completato 💪 #Gymapp',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Non riesco a creare l\'immagine: usa "Copia testo"')),
      );
    }
  }

  Widget _cardRiepilogo(RiepilogoSessione r) {
    final muscoliLavorati = r.muscoliLavorati;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: coloreSuperficie(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.accento.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset('assets/logo.png', width: 48, height: 48, fit: BoxFit.cover),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ALLENAMENTO COMPLETATO',
                      style: TextStyle(color: AppColors.accento, fontWeight: FontWeight.w700, fontSize: 11, letterSpacing: 1.3),
                    ),
                    Text(
                      r.nomeScheda,
                      style: fontTitolo(fontSize: 24, fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              _statRiepilogo(_durataTesto(r.durata), 'DURATA'),
              _statRiepilogo('${r.serie}', 'SERIE'),
              _statRiepilogo(_volumeTesto(r.volume), 'VOLUME'),
              _statRiepilogo('${r.record}', 'RECORD'),
            ],
          ),
          if (r.variazioneVolume != null) ...[
            const SizedBox(height: 16),
            _bandaConfronto(r.variazioneVolume!),
          ],
          if (muscoliLavorati.isNotEmpty) ...[
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in muscoliLavorati)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.accento.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(m, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          const SizedBox(height: 14),
          for (final e in r.esercizi)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(child: Text(e.nome, style: const TextStyle(fontWeight: FontWeight.w600))),
                  Text(
                    _dettaglioRiepilogo(e),
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
                  ),
                  if (e.variazione != null && e.variazione!.abs() >= 1)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Icon(
                        e.variazione! > 0 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                        size: 16,
                        color: e.variazione! > 0 ? AppColors.accento : Colors.orange.shade300,
                      ),
                    ),
                  if (e.record) const Padding(padding: EdgeInsets.only(left: 6), child: Text('🏆')),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCompletato() {
    final r = _riepilogo;
    if (r == null || r.esercizi.isEmpty) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _suggerimento('Grande, allenamento completato! Sei una macchina 💪'),
          const SizedBox(height: 24),
          Icon(Icons.check_circle, color: AppColors.accento, size: 72),
          const SizedBox(height: 16),
          const Text(
            'Allenamento completato!',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 32),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Torna alla scheda'),
          ),
        ],
      );
    }
    return SingleChildScrollView(
      child: Column(
        children: [
          _suggerimento('Grande, allenamento completato! Sei una macchina 💪'),
          const SizedBox(height: 16),
          RepaintBoundary(key: _chiaveRiepilogo, child: _cardRiepilogo(r)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => CondividiStoriaScreen(riepilogo: r)),
                  ),
                  icon: const Icon(Icons.ios_share),
                  label: const Text('Storia'),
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
                  onPressed: () => _copiaRiepilogo(r),
                  icon: const Icon(Icons.copy),
                  label: const Text('Copia testo'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => StretchingScreen(muscoli: _muscoliLavorati(r))),
            ),
            icon: const Icon(Icons.self_improvement),
            label: const Text('Stretching guidato (5 min)'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
              foregroundColor: AppColors.accento,
              side: BorderSide(color: AppColors.accento.withValues(alpha: 0.7)),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Torna alla scheda'),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  /// Muscoli lavorati oggi, dal più allenato (per lo stretching).
  List<String> _muscoliLavorati(RiepilogoSessione r) {
    final serie = <String, int>{};
    for (final e in r.esercizi) {
      final id = muscoloDi(e.nome, e.categoria);
      if (id != null) serie[id] = (serie[id] ?? 0) + e.serie;
    }
    return (serie.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).map((e) => e.key).toList();
  }

  Widget _hero(String serie, String nome, String? note) {
    // Acciaio: card scura "in evidenza"; Classico: blocco pieno del colore.
    final acciaio = stileAcciaio;
    final testo = acciaio ? Theme.of(context).colorScheme.onSurface : Colors.black;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: acciaio
          ? pannelloEvidenza(context)
          : BoxDecoration(
              color: AppColors.accento,
              borderRadius: BorderRadius.circular(28),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            serie,
            style: TextStyle(
              color: acciaio ? AppColors.accento : Colors.black87,
              fontWeight: FontWeight.w700,
              fontSize: acciaio ? 12.5 : 14,
              letterSpacing: acciaio ? 2.2 : 1.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            nome,
            style: fontTitolo(
              color: testo,
              fontSize: 30,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
          if (note != null && note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '📝 $note',
              style: TextStyle(color: acciaio ? AppColors.grigioAcciaio : Colors.black87, fontStyle: FontStyle.italic),
            ),
          ],
        ],
      ),
    );
  }

  String _numeroBreve(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  String _dataBreve(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return '';
    const giorni = ['lun', 'mar', 'mer', 'gio', 'ven', 'sab', 'dom'];
    return '${giorni[d.weekday - 1]} ${d.day}/${d.month}';
  }

  /// Riquadro con TUTTE le serie dell'ultima volta in cui hai fatto questo
  /// esercizio; la serie che stai per fare (o che stai facendo) è evidenziata.
  Widget _ultimaVoltaCard(List<StoricoEntry> serie, int serieCorrente, {bool compatta = false, bool aTempo = false}) {
    if (_caricamentoUltimo && !compatta) return const SizedBox.shrink();

    final sfondo = compatta ? coloreChip(context) : coloreSuperficie(context);

    if (serie.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: sfondo, borderRadius: BorderRadius.circular(20)),
        child: Row(
          mainAxisAlignment: compatta ? MainAxisAlignment.center : MainAxisAlignment.start,
          children: [
            Icon(Icons.trending_up, color: AppColors.accento, size: 20),
            const SizedBox(width: 10),
            Text(
              'Prima volta con questo esercizio',
              style: TextStyle(color: Colors.grey.shade500, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
    }

    StoricoEntry? questa;
    for (final s in serie) {
      if (s.serieNumero == serieCorrente) questa = s;
    }
    final altre = serie.where((s) => s.serieNumero != serieCorrente).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(color: sfondo, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ULTIMA VOLTA · ${_dataBreve(serie.first.data)}',
            style: TextStyle(
              color: Colors.grey.shade500,
              fontWeight: FontWeight.w700,
              fontSize: 12,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          if (questa != null)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'Serie ${questa.serieNumero}',
                  style: TextStyle(color: AppColors.accento, fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(width: 12),
                Text(
                  aTempo
                      ? (questa.carico > 0 ? testoCardio(questa.rep, questa.carico) : formattaDurata(questa.rep))
                      : '${_numeroBreve(questa.carico)} kg × ${questa.rep}',
                  style: fontTitolo(fontSize: 28, fontWeight: FontWeight.w700),
                ),
              ],
            )
          else
            Text(
              'Serie $serieCorrente: non l\'hai fatta l\'ultima volta',
              style: TextStyle(color: Colors.grey.shade500, fontWeight: FontWeight.w600),
            ),
          if (altre.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                for (final s in altre)
                  Text(
                    aTempo
                        ? 'Serie ${s.serieNumero}: ${formattaDurata(s.rep)}'
                        : 'Serie ${s.serieNumero}: ${_numeroBreve(s.carico)} kg × ${s.rep}',
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(String testo) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: coloreChip(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(testo, style: const TextStyle(fontWeight: FontWeight.w600)),
    );
  }
}

class _RegistraSerieSheet extends StatefulWidget {
  final double caricoIniziale;
  final int repIniziali;
  final Suggerimento? consiglio;

  const _RegistraSerieSheet({
    required this.caricoIniziale,
    required this.repIniziali,
    this.consiglio,
  });

  @override
  State<_RegistraSerieSheet> createState() => _RegistraSerieSheetState();
}

class _RegistraSerieSheetState extends State<_RegistraSerieSheet> {
  final _caricoKey = GlobalKey<CampoNumeroState>();
  final _repKey = GlobalKey<CampoNumeroState>();

  void _conferma() {
    final carico = _caricoKey.currentState?.valore ?? 0;
    final rep = _repKey.currentState?.valore ?? 0;
    Navigator.pop(context, {'carico': carico, 'rep': rep});
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        // Sopra la tastiera, oppure sopra i tasti/barra di navigazione Android.
        bottom: (MediaQuery.of(context).viewInsets.bottom > MediaQuery.of(context).viewPadding.bottom
                ? MediaQuery.of(context).viewInsets.bottom
                : MediaQuery.of(context).viewPadding.bottom) +
            28,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Registra la serie', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(
            'Trascina su/giù, usa le frecce o tocca due volte il numero per scriverlo',
            style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
          ),
          if (widget.consiglio != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
              decoration: BoxDecoration(
                color: AppColors.accento.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.accento.withValues(alpha: 0.6)),
              ),
              child: Row(
                children: [
                  Icon(Icons.lightbulb_outline, color: AppColors.accento, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.consiglio!.testo,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _caricoKey.currentState?.imposta(widget.consiglio!.carico),
                    child: Text('Usa ${formatKg(widget.consiglio!.carico)}'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              CampoNumero(
                key: _caricoKey,
                etichetta: 'Carico (kg)',
                valoreIniziale: widget.caricoIniziale,
                step: 0.5,
                decimali: true,
              ),
              CampoNumero(
                key: _repKey,
                etichetta: 'Reps',
                valoreIniziale: widget.repIniziali.toDouble(),
                step: 1,
              ),
            ],
          ),
          const SizedBox(height: 28),
          FilledButton.icon(
            onPressed: _conferma,
            icon: const Icon(Icons.check),
            label: const Text('Conferma serie'),
          ),
        ],
      ),
    );
  }
}
