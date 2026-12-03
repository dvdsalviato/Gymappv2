import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp_v2/data/statistiche_passi.dart';

void main() {
  final giorni = [
    (DateTime(2026, 12, 1), 9000),
    (DateTime(2026, 12, 2), 4000),
    (DateTime(2026, 12, 3), 10000),
    (DateTime(2026, 12, 4), 12000),
    (DateTime(2026, 12, 5), 3000), // oggi, in corso
  ];

  test('media senza oggi, migliore, obiettivi', () {
    final s = calcolaStatistichePassi(giorni, 8000);
    expect(s.media, (9000 + 4000 + 10000 + 12000) ~/ 4);
    expect(s.passiMigliore, 12000);
    expect(s.giornoMigliore, DateTime(2026, 12, 4));
    expect(s.giorniObiettivo, 3);
    expect(s.totale, 38000);
  });

  test('serie: oggi non ancora raggiunto non la interrompe', () {
    expect(calcolaStatistichePassi(giorni, 8000).serieAttuale, 2);
  });

  test('lista vuota', () {
    expect(calcolaStatistichePassi(const [], 8000).media, 0);
  });

  test('record per le medaglie', () {
    final r = recordPassi(giorni, 8000);
    expect(r.giorno, 12000);
    expect(r.fila, 2);
    expect(r.kmMese, 28); // 38.000 passi × 0,75 m
  });
}
