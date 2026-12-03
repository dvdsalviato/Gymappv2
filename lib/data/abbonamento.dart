import 'dart:convert';

/// Abbonamento della palestra: a scadenza (mensile, annuale...) o a ingressi.
class Abbonamento {
  final bool aIngressi;
  final DateTime inizio;

  /// Fine dell'abbonamento (per quelli a ingressi è facoltativa).
  final DateTime? scadenza;
  final double costo;

  /// Ingressi acquistati (solo per quelli a ingressi).
  final int ingressi;

  const Abbonamento({
    required this.aIngressi,
    required this.inizio,
    this.scadenza,
    this.costo = 0,
    this.ingressi = 0,
  });

  Map<String, dynamic> toJson() => {
        'aIngressi': aIngressi,
        'inizio': inizio.toIso8601String(),
        'scadenza': scadenza?.toIso8601String(),
        'costo': costo,
        'ingressi': ingressi,
      };

  String codifica() => jsonEncode(toJson());

  static Abbonamento? decodifica(String? testo) {
    if (testo == null || testo.isEmpty) return null;
    try {
      final j = jsonDecode(testo) as Map<String, dynamic>;
      final inizio = DateTime.tryParse('${j['inizio']}');
      if (inizio == null) return null;
      return Abbonamento(
        aIngressi: j['aIngressi'] == true,
        inizio: inizio,
        scadenza: j['scadenza'] == null ? null : DateTime.tryParse('${j['scadenza']}'),
        costo: (j['costo'] as num?)?.toDouble() ?? 0,
        ingressi: (j['ingressi'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }
}

class StatoAbbonamento {
  /// Allenamenti fatti dall'inizio dell'abbonamento (fino alla scadenza).
  final int allenamenti;

  /// Giorni alla scadenza (negativi se scaduto, null se non c'è scadenza).
  final int? giorniRimasti;

  /// Ingressi rimasti (solo abbonamenti a ingressi).
  final int? ingressiRimasti;

  /// Quanto ti è costato finora ogni allenamento (null senza costo o allenamenti).
  final double? costoPerAllenamento;

  /// Avviso da mostrare in Home (null se va tutto bene).
  final String? avviso;

  const StatoAbbonamento({
    required this.allenamenti,
    required this.giorniRimasti,
    required this.ingressiRimasti,
    required this.costoPerAllenamento,
    required this.avviso,
  });

  bool get scaduto => (giorniRimasti != null && giorniRimasti! < 0) || (ingressiRimasti != null && ingressiRimasti! <= 0);
}

DateTime _giorno(DateTime d) => DateTime(d.year, d.month, d.day);

StatoAbbonamento statoAbbonamento(Abbonamento a, Set<DateTime> presenze, {DateTime? oggi}) {
  final adesso = _giorno(oggi ?? DateTime.now());
  final inizio = _giorno(a.inizio);
  final fine = a.scadenza == null ? null : _giorno(a.scadenza!);
  final fatti = presenze
      .map(_giorno)
      .where((d) => !d.isBefore(inizio) && (fine == null || !d.isAfter(fine)) && !d.isAfter(adesso))
      .toSet()
      .length;
  final giorni = fine?.difference(adesso).inDays;
  final rimasti = a.aIngressi && a.ingressi > 0 ? a.ingressi - fatti : null;

  // Abbonamento a ingressi: il costo di ogni ingresso è fisso. A scadenza: quanto ti costa ogni volta che ci vai.
  double? costo;
  if (a.costo > 0) {
    if (a.aIngressi && a.ingressi > 0) {
      costo = a.costo / a.ingressi;
    } else if (fatti > 0) {
      costo = a.costo / fatti;
    }
  }

  String? avviso;
  if (giorni != null && giorni < 0) {
    avviso = 'Abbonamento scaduto da ${-giorni} ${giorni == -1 ? 'giorno' : 'giorni'}';
  } else if (rimasti != null && rimasti <= 0) {
    avviso = 'Ingressi finiti: è ora di rinnovare';
  } else if (giorni != null && giorni <= 7) {
    avviso = giorni == 0
        ? 'L\'abbonamento scade oggi'
        : 'L\'abbonamento scade tra $giorni ${giorni == 1 ? 'giorno' : 'giorni'}';
  } else if (rimasti != null && rimasti <= 2) {
    avviso = rimasti == 1 ? 'Ti resta 1 ingresso' : 'Ti restano $rimasti ingressi';
  }

  return StatoAbbonamento(
    allenamenti: fatti,
    giorniRimasti: giorni,
    ingressiRimasti: rimasti,
    costoPerAllenamento: costo,
    avviso: avviso,
  );
}
