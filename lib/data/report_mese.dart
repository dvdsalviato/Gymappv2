import 'dart:math' as math;

import 'muscoli.dart';

/// Report di un mese: presenze, volume, record, muscoli, confronto col mese prima.

class SerieReport {
  final String nome;
  final String categoria;
  final bool aTempo;
  final double carico;
  final int rep;
  final DateTime data;
  const SerieReport(this.nome, this.categoria, this.aTempo, this.carico, this.rep, this.data);

  double get volume => aTempo ? 0 : carico * rep;
  double get massimale => rep <= 0 ? 0 : carico * (1 + math.min(rep, 15) / 30);
}

class RecordMese {
  final String nome;
  final double carico;
  final int rep;

  /// Miglioramento del massimale stimato rispetto al record precedente, in %.
  final double miglioramento;
  const RecordMese(this.nome, this.carico, this.rep, this.miglioramento);
}

class NumeriMese {
  final int allenamenti;
  final int serie;
  final double volume;
  const NumeriMese(this.allenamenti, this.serie, this.volume);
}

class ReportMese {
  final int anno;
  final int mese;
  final NumeriMese numeri;
  final NumeriMese prima;
  final List<RecordMese> record;

  /// Serie per muscolo (id della mappa) nel mese.
  final Map<String, int> seriePerMuscolo;

  /// Muscoli principali mai allenati nel mese.
  final List<String> trascurati;

  /// Esercizio con più serie.
  final String? preferito;
  final int seriePreferito;

  /// Settimane del mese con almeno un allenamento / settimane del mese.
  final int settimaneAttive;
  final int settimaneTotali;

  final double? pesoInizio;
  final double? pesoFine;
  final int? passi;
  final int giorniPassi;

  const ReportMese({
    required this.anno,
    required this.mese,
    required this.numeri,
    required this.prima,
    required this.record,
    required this.seriePerMuscolo,
    required this.trascurati,
    required this.preferito,
    required this.seriePreferito,
    required this.settimaneAttive,
    required this.settimaneTotali,
    this.pesoInizio,
    this.pesoFine,
    this.passi,
    this.giorniPassi = 0,
  });

  bool get vuoto => numeri.serie == 0 && numeri.allenamenti == 0;

  static double? variazione(num ora, num prima) => prima <= 0 ? null : (ora - prima) / prima * 100;
}

const nomiMesi = [
  'Gennaio', 'Febbraio', 'Marzo', 'Aprile', 'Maggio', 'Giugno',
  'Luglio', 'Agosto', 'Settembre', 'Ottobre', 'Novembre', 'Dicembre',
];

/// Costruisce il report del mese [mese]/[anno].
///
/// [serie]: tutte le serie registrate (servono anche quelle prima per i record).
/// [presenze]: i giorni con un allenamento. [pesi]: (data, kg).
ReportMese costruisciReport({
  required int anno,
  required int mese,
  required List<SerieReport> serie,
  required Set<DateTime> presenze,
  List<(DateTime, double)> pesi = const [],
  int? passi,
  int giorniPassi = 0,
}) {
  final inizio = DateTime(anno, mese);
  final fine = DateTime(anno, mese + 1);
  final inizioPrima = DateTime(anno, mese - 1);

  bool nel(DateTime d, DateTime a, DateTime b) => !d.isBefore(a) && d.isBefore(b);

  NumeriMese numeri(DateTime a, DateTime b) {
    final s = serie.where((x) => nel(x.data, a, b)).toList();
    final giorniSerie = {for (final x in s) DateTime(x.data.year, x.data.month, x.data.day)};
    final giorni = {...presenze.where((d) => nel(d, a, b)), ...giorniSerie};
    return NumeriMese(giorni.length, s.length, s.fold(0.0, (t, x) => t + x.volume));
  }

  final delMese = serie.where((x) => nel(x.data, inizio, fine)).toList();

  // Record: miglior massimale del mese oltre il migliore di sempre prima del mese.
  final migliorePrima = <String, double>{};
  for (final x in serie) {
    if (x.aTempo || x.carico <= 0 || !x.data.isBefore(inizio)) continue;
    final k = x.nome.toLowerCase();
    migliorePrima[k] = math.max(migliorePrima[k] ?? 0, x.massimale);
  }
  final miglioriMese = <String, SerieReport>{};
  for (final x in delMese) {
    if (x.aTempo || x.carico <= 0) continue;
    final k = x.nome.toLowerCase();
    final att = miglioriMese[k];
    if (att == null || x.massimale > att.massimale) miglioriMese[k] = x;
  }
  final record = <RecordMese>[];
  miglioriMese.forEach((k, x) {
    final p = migliorePrima[k];
    if (p == null || p <= 0) return; // prima volta: non è un record
    if (x.massimale > p * 1.001) record.add(RecordMese(x.nome, x.carico, x.rep, (x.massimale - p) / p * 100));
  });
  record.sort((a, b) => b.miglioramento.compareTo(a.miglioramento));

  // Muscoli.
  final perMuscolo = <String, int>{};
  final perEsercizio = <String, int>{};
  final nomiEsercizi = <String, String>{};
  for (final x in delMese) {
    final id = muscoloDi(x.nome, x.categoria);
    if (id != null) perMuscolo[id] = (perMuscolo[id] ?? 0) + 1;
    final k = x.nome.toLowerCase();
    perEsercizio[k] = (perEsercizio[k] ?? 0) + 1;
    nomiEsercizi.putIfAbsent(k, () => x.nome);
  }
  const principali = ['pettorali', 'dorsali', 'deltoidi', 'quadricipiti', 'femorali', 'glutei', 'bicipiti', 'tricipiti'];
  final trascurati = delMese.isEmpty
      ? <String>[]
      : [
          for (final m in muscoli)
            if (principali.contains(m.id) && (perMuscolo[m.id] ?? 0) == 0) m.nome,
        ];
  String? preferito;
  var seriePreferito = 0;
  perEsercizio.forEach((k, n) {
    if (n > seriePreferito) {
      seriePreferito = n;
      preferito = nomiEsercizi[k];
    }
  });

  // Settimane (da lunedì) che toccano il mese.
  final giorniAllenati = {
    ...presenze.where((d) => nel(d, inizio, fine)),
    for (final x in delMese) DateTime(x.data.year, x.data.month, x.data.day),
  };
  DateTime lunedi(DateTime d) => DateTime(d.year, d.month, d.day).subtract(Duration(days: d.weekday - 1));
  final settimane = <DateTime>{};
  for (var d = inizio; d.isBefore(fine); d = DateTime(d.year, d.month, d.day + 1)) {
    settimane.add(lunedi(d));
  }
  final attive = {for (final d in giorniAllenati) lunedi(d)};

  // Peso: prima e ultima pesata del mese.
  final pesiMese = pesi.where((p) => nel(p.$1, inizio, fine)).toList()..sort((a, b) => a.$1.compareTo(b.$1));

  return ReportMese(
    anno: inizio.year,
    mese: inizio.month,
    numeri: numeri(inizio, fine),
    prima: numeri(inizioPrima, inizio),
    record: record,
    seriePerMuscolo: perMuscolo,
    trascurati: trascurati,
    preferito: preferito,
    seriePreferito: seriePreferito,
    settimaneAttive: attive.length,
    settimaneTotali: settimane.length,
    pesoInizio: pesiMese.isEmpty ? null : pesiMese.first.$2,
    pesoFine: pesiMese.length < 2 ? null : pesiMese.last.$2,
    passi: passi,
    giorniPassi: giorniPassi,
  );
}
