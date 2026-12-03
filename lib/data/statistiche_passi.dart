/// Numeri sui passi: media, giorno migliore, obiettivi raggiunti, serie di giorni.
class StatistichePassi {
  final int media;
  final int totale;
  final DateTime? giornoMigliore;
  final int passiMigliore;
  final int giorniObiettivo;

  /// Giorni consecutivi (fino a ieri, più oggi se già raggiunto) sopra l'obiettivo.
  final int serieAttuale;

  const StatistichePassi({
    required this.media,
    required this.totale,
    required this.giornoMigliore,
    required this.passiMigliore,
    required this.giorniObiettivo,
    required this.serieAttuale,
  });
}

/// [giorni]: (giorno, passi) dal più vecchio a oggi; l'ultimo è oggi (ancora in corso).
StatistichePassi calcolaStatistichePassi(List<(DateTime, int)> giorni, int obiettivo) {
  if (giorni.isEmpty) {
    return const StatistichePassi(
        media: 0, totale: 0, giornoMigliore: null, passiMigliore: 0, giorniObiettivo: 0, serieAttuale: 0);
  }
  final totale = giorni.fold<int>(0, (t, g) => t + g.$2);
  // La media non conta oggi (è a metà) e i giorni a zero (telefono spento, dati mancanti).
  final completi = giorni.take(giorni.length - 1).where((g) => g.$2 > 0).toList();
  final media = completi.isEmpty ? giorni.last.$2 : completi.fold<int>(0, (t, g) => t + g.$2) ~/ completi.length;
  var migliore = giorni.first;
  for (final g in giorni) {
    if (g.$2 > migliore.$2) migliore = g;
  }
  final raggiunti = giorni.where((g) => g.$2 >= obiettivo).length;
  var serie = giorni.last.$2 >= obiettivo ? 1 : 0;
  for (var i = giorni.length - 2; i >= 0; i--) {
    if (giorni[i].$2 >= obiettivo) {
      serie++;
    } else {
      break;
    }
  }
  return StatistichePassi(
    media: media,
    totale: totale,
    giornoMigliore: migliore.$2 > 0 ? migliore.$1 : null,
    passiMigliore: migliore.$2,
    giorniObiettivo: raggiunti,
    serieAttuale: serie,
  );
}

/// Stima della distanza: passo medio di 0,75 m.
double kmDaPassi(int passi) => passi * 0.75 / 1000;

/// Stima delle calorie: circa 0,04 kcal per passo.
int kcalDaPassi(int passi) => (passi * 0.04).round();

/// Migliori risultati sui passi in un periodo (per le medaglie).
class RecordPassi {
  final int giorno;
  final int fila;
  final int kmMese;
  const RecordPassi(this.giorno, this.fila, this.kmMese);
}

/// [giorni]: (giorno, passi) dal più vecchio a oggi, giorni consecutivi.
RecordPassi recordPassi(List<(DateTime, int)> giorni, int obiettivo) {
  var massimo = 0;
  var fila = 0;
  var filaMax = 0;
  final perMese = <int, int>{};
  for (final (d, n) in giorni) {
    if (n > massimo) massimo = n;
    if (n >= obiettivo && obiettivo > 0) {
      fila++;
      if (fila > filaMax) filaMax = fila;
    } else {
      fila = 0;
    }
    final chiave = d.year * 12 + d.month;
    perMese[chiave] = (perMese[chiave] ?? 0) + n;
  }
  final passiMese = perMese.values.fold<int>(0, (m, v) => v > m ? v : m);
  return RecordPassi(massimo, filaMax, kmDaPassi(passiMese).floor());
}
