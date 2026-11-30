import 'dart:math' as math;

import 'macchinari.dart';
import 'progressione.dart';

/// Piano di oggi: per ogni esercizio della scheda, il carico e le ripetizioni
/// da fare, calcolati dallo storico (doppia progressione, stalli, scarico,
/// stima su un macchinario nuovo).

/// Una serie passata, come arriva dal database.
class SeriePassata {
  final DateTime data;
  final int numero;
  final double carico;
  final int rep;
  const SeriePassata(this.data, this.numero, this.carico, this.rep);
}

/// Un allenamento passato di un esercizio: le serie fatte quel giorno.
class SessionePassata {
  final DateTime data;
  final List<SeriePassata> serie;
  SessionePassata(this.data, this.serie);

  double get caricoTop => serie.fold(0.0, (m, s) => math.max(m, s.carico));

  /// Miglior massimale stimato (Epley) della sessione.
  double get migliore => serie.fold(0.0, (m, s) => math.max(m, massimaleStimato(s.carico, s.rep)));

  /// Ripetizioni fatte con il carico più alto (la serie peggiore a quel carico).
  int get repMinimeAlTop {
    final top = caricoTop;
    final al = serie.where((s) => s.carico >= top - 0.01).map((s) => s.rep);
    return al.isEmpty ? 0 : al.reduce(math.min);
  }

  String get descrizione => serie.map((s) => '${formatKg(s.carico)}×${s.rep}').join('  ');
}

double massimaleStimato(double carico, int rep) => rep <= 0 ? 0 : carico * (1 + math.min(rep, 15) / 30);

enum StatoPiano { sali, mantieni, scarico, riparti, riduci, nuovo, stima, tempo }

class PianoEsercizio {
  final StatoPiano stato;

  /// Carico da usare oggi (0 = da trovare).
  final double carico;
  final int rep;
  final String titolo;
  final String testo;

  /// L'ultima volta, in breve ("80×8  80×7  80×6").
  final String? ultimaVolta;

  /// Se completi il piano batti il tuo record (massimale stimato).
  final bool possibileRecord;

  const PianoEsercizio({
    required this.stato,
    required this.carico,
    required this.rep,
    required this.titolo,
    required this.testo,
    this.ultimaVolta,
    this.possibileRecord = false,
  });

  /// Stati in cui il piano cambia il carico rispetto alla regola semplice
  /// "stessa serie dell'ultima volta": in allenamento hanno la precedenza.
  bool get prevale => stato == StatoPiano.scarico || stato == StatoPiano.riparti || stato == StatoPiano.stima;

  String get etichetta {
    switch (stato) {
      case StatoPiano.sali:
        return 'SALI';
      case StatoPiano.mantieni:
        return 'CONFERMA';
      case StatoPiano.scarico:
        return 'SCARICO';
      case StatoPiano.riparti:
        return 'RIPARTI';
      case StatoPiano.riduci:
        return 'SCENDI';
      case StatoPiano.nuovo:
        return 'NUOVO';
      case StatoPiano.stima:
        return 'STIMA';
      case StatoPiano.tempo:
        return 'TEMPO';
    }
  }
}

/// Raggruppa le serie in allenamenti: serie a meno di 3 ore l'una
/// dall'altra appartengono allo stesso allenamento. Restituisce dal più
/// recente al più vecchio; in ogni allenamento resta l'ultima serie
/// registrata per ogni numero di serie.
List<SessionePassata> raggruppaSessioni(List<SeriePassata> serie) {
  final ordinate = [...serie.where((s) => s.carico > 0 && s.rep > 0)]..sort((a, b) => b.data.compareTo(a.data));
  final sessioni = <SessionePassata>[];
  DateTime? ultimo;
  var corrente = <int, SeriePassata>{};
  void chiudi() {
    if (corrente.isEmpty) return;
    final lista = corrente.values.toList()..sort((a, b) => a.numero.compareTo(b.numero));
    sessioni.add(SessionePassata(lista.map((s) => s.data).reduce((a, b) => a.isAfter(b) ? a : b), lista));
    corrente = {};
  }

  for (final s in ordinate) {
    if (ultimo != null && ultimo.difference(s.data).inMinutes > 180) chiudi();
    // Si scorre all'indietro: la prima vista per un numero è l'ultima registrata.
    corrente.putIfAbsent(s.numero, () => s);
    ultimo = s.data;
  }
  chiudi();
  return sessioni;
}

/// Calcola il piano di oggi per un esercizio.
///
/// [storico]: serie passate di questo esercizio (stesso nome, quindi stesso
/// macchinario). [altriMacchinari]: serie dello stesso esercizio su altri
/// macchinari, per stimare il carico la prima volta su una macchina nuova.
PianoEsercizio pianoEsercizio({
  required String nome,
  required int repTarget,
  required int serieTotali,
  bool aTempo = false,
  required List<SeriePassata> storico,
  Map<String, List<SeriePassata>> altriMacchinari = const {},
}) {
  if (aTempo) {
    return PianoEsercizio(
      stato: StatoPiano.tempo,
      carico: 0,
      rep: repTarget,
      titolo: '$serieTotali × ${repTarget}s',
      testo: 'Esercizio a tempo: tieni la durata prevista.',
    );
  }
  final sessioni = raggruppaSessioni(storico);

  if (sessioni.isEmpty) {
    // Prima volta su questo macchinario: stima dagli altri.
    final stima = _stimaDaAltri(nome, repTarget, altriMacchinari);
    if (stima != null) return stima;
    return PianoEsercizio(
      stato: StatoPiano.nuovo,
      carico: 0,
      rep: repTarget,
      titolo: '$serieTotali × $repTarget',
      testo: 'Prima volta: trova un carico con cui fai $repTarget ripetizioni pulite, lasciandone 1-2 in canna.',
    );
  }

  final ultima = sessioni.first;
  final top = ultima.caricoTop;
  final recordPrima = sessioni.skip(1).fold(0.0, (m, s) => math.max(m, s.migliore));
  final ultimaVolta = ultima.descrizione;

  PianoEsercizio piano(StatoPiano stato, double carico, String titolo, String testo) {
    final c = carico > 0 ? carico : top;
    final record = recordPrima > 0 && massimaleStimato(c, repTarget) > math.max(recordPrima, ultima.migliore) + 0.01;
    return PianoEsercizio(
      stato: stato,
      carico: c,
      rep: repTarget,
      titolo: titolo,
      testo: testo,
      ultimaVolta: ultimaVolta,
      possibileRecord: record,
    );
  }

  // 1) Dopo una settimana di scarico (carico calato di almeno il 7% rispetto
  //    a prima) si torna al carico di prima.
  if (sessioni.length >= 2) {
    final prima = sessioni[1].caricoTop;
    if (top <= prima * 0.93 && _eraInStallo(sessioni.skip(1).toList())) {
      return piano(
        StatoPiano.riparti,
        prima,
        '${formatKg(prima)} kg × $repTarget',
        'Scarico fatto: oggi torni a ${formatKg(prima)} kg, con energie fresche per superare lo stallo.',
      );
    }
  }

  // Come in allenamento: si sale solo se tutte le serie hanno raggiunto il target.
  final completate = ultima.serie.every((s) => s.rep >= repTarget);

  // 2) Target raggiunto in tutte le serie: si sale.
  if (completate) {
    final inc = incrementoCarico(top, nome);
    final nuovo = top + inc;
    return piano(
      StatoPiano.sali,
      nuovo,
      '${formatKg(nuovo)} kg × $repTarget',
      'L\'ultima volta hai chiuso tutte le serie a ${formatKg(top)} kg: oggi +${formatKg(inc)} kg.',
    );
  }

  // 3) Stallo: da 3 allenamenti nessun miglioramento.
  if (_eraInStallo(sessioni)) {
    final ridotto = caricoRidotto(top, nome);
    if (ridotto < top) {
      return piano(
        StatoPiano.scarico,
        ridotto,
        '${formatKg(ridotto)} kg × $repTarget',
        'Fermo da 3 allenamenti: oggi scarico a ${formatKg(ridotto)} kg (circa −10%), poi si riparte più forti.',
      );
    }
  }

  // 4) Troppo pesante: meno della metà delle ripetizioni.
  final repTop = ultima.repMinimeAlTop;
  if (repTop < (repTarget / 2).ceil()) {
    final ridotto = caricoRidotto(top, nome);
    if (ridotto < top) {
      return piano(
        StatoPiano.riduci,
        ridotto,
        '${formatKg(ridotto)} kg × $repTarget',
        'Solo $repTop ripetizioni a ${formatKg(top)} kg: scendi a ${formatKg(ridotto)} kg e costruisci le ripetizioni.',
      );
    }
  }

  // 5) Altrimenti si conferma il carico e si cerca una ripetizione in più.
  final mancano = math.max(1, repTarget - repTop);
  return piano(
    StatoPiano.mantieni,
    top,
    '${formatKg(top)} kg × $repTarget',
    mancano == 1
        ? 'Stesso carico: ti manca una ripetizione per salire. Prendila!'
        : 'Stesso carico: punta ad almeno una ripetizione in più per serie (te ne mancano $mancano).',
  );
}

/// Vero se le ultime 3 sessioni non hanno migliorato il massimale stimato
/// rispetto a quelle prima (servono almeno 4 sessioni).
bool _eraInStallo(List<SessionePassata> sessioni) {
  if (sessioni.length < 4) return false;
  final recenti = sessioni.take(3);
  final primaDi = sessioni.skip(3).take(6);
  final migliorePrima = primaDi.fold(0.0, (m, s) => math.max(m, s.migliore));
  final miglioreRecente = recenti.fold(0.0, (m, s) => math.max(m, s.migliore));
  // Le 3 sessioni recenti allo stesso carico o quasi: è stallo, non scarico.
  final carichi = recenti.map((s) => s.caricoTop).toList();
  final stabile = carichi.reduce(math.max) - carichi.reduce(math.min) <= carichi.first * 0.06;
  return stabile && miglioreRecente <= migliorePrima * 1.005;
}

/// Prima volta su un macchinario: parte dall'85% del carico di lavoro usato
/// sul macchinario più recente, perché resistenze e leve cambiano.
PianoEsercizio? _stimaDaAltri(String nome, int repTarget, Map<String, List<SeriePassata>> altri) {
  String? sorgente;
  SessionePassata? ultima;
  altri.forEach((nomeAltro, serie) {
    final s = raggruppaSessioni(serie);
    if (s.isEmpty) return;
    if (ultima == null || s.first.data.isAfter(ultima!.data)) {
      ultima = s.first;
      sorgente = nomeAltro;
    }
  });
  final u = ultima;
  if (u == null || sorgente == null) return null;
  // Carico equivalente per le ripetizioni di oggi, poi l'85%.
  final massimale = u.migliore;
  final equivalente = massimale / (1 + math.min(repTarget, 15) / 30);
  final stima = math.max(passoCarico(nome), arrotondaCarico(equivalente * 0.85, nome));
  final macchinaAltra = separaMacchinario(sorgente!).macchinario ?? 'senza marca';
  final macchinaQui = separaMacchinario(nome).macchinario ?? 'questo attrezzo';
  return PianoEsercizio(
    stato: StatoPiano.stima,
    carico: stima,
    rep: repTarget,
    titolo: '~${formatKg(stima)} kg × $repTarget',
    testo: 'Prima volta su $macchinaQui: parti da circa ${formatKg(stima)} kg '
        '(stima prudente da ${u.descrizione} su $macchinaAltra) e regola dalla seconda serie.',
    ultimaVolta: null,
  );
}

/// Riepilogo del piano di una scheda (per l'intestazione).
String riepilogoPiano(Iterable<PianoEsercizio> piani) {
  final sali = piani.where((p) => p.stato == StatoPiano.sali).length;
  final scarichi = piani.where((p) => p.stato == StatoPiano.scarico).length;
  final record = piani.where((p) => p.possibileRecord).length;
  final parti = <String>[
    if (sali > 0) '$sali ${sali == 1 ? 'aumento' : 'aumenti'}',
    if (record > 0) '$record ${record == 1 ? 'record possibile' : 'record possibili'}',
    if (scarichi > 0) '$scarichi ${scarichi == 1 ? 'scarico' : 'scarichi'}',
  ];
  return parti.isEmpty ? 'Conferma i carichi e cerca una ripetizione in più.' : 'Oggi: ${parti.join(' · ')}.';
}
