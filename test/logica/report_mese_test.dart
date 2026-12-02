import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp_v2/data/report_mese.dart';

SerieReport s(String nome, double kg, int rep, DateTime d) => SerieReport(nome, 'Petto', false, kg, rep, d);

void main() {
  final serie = [
    s('Panca piana', 80.0, 8, DateTime(2026, 10, 5, 18)),
    s('Panca piana', 80.0, 8, DateTime(2026, 10, 12, 18)),
    s('Panca piana', 85.0, 8, DateTime(2026, 11, 3, 18)),
    s('Panca piana', 85.0, 7, DateTime(2026, 11, 3, 18, 5)),
    s('Croci ai cavi', 15.0, 12, DateTime(2026, 11, 10, 18)),
  ];

  test('numeri del mese e del mese prima', () {
    final r = costruisciReport(anno: 2026, mese: 11, serie: serie, presenze: {DateTime(2026, 11, 3), DateTime(2026, 11, 10)});
    expect(r.numeri.allenamenti, 2);
    expect(r.numeri.serie, 3);
    expect(r.prima.allenamenti, 2);
    expect(r.prima.serie, 2);
    expect(r.numeri.volume, closeTo(85 * 8 + 85 * 7 + 15 * 12, 0.01));
  });

  test('record solo se migliori uno storico precedente', () {
    final r = costruisciReport(anno: 2026, mese: 11, serie: serie, presenze: const {});
    expect(r.record.length, 1);
    expect(r.record.first.nome, 'Panca piana');
    expect(r.record.first.carico, 85);
  });

  test('mese vuoto', () {
    final r = costruisciReport(anno: 2026, mese: 12, serie: serie, presenze: const {});
    expect(r.vuoto, isTrue);
    expect(r.trascurati, isEmpty);
  });

  test('esercizio preferito', () {
    final r = costruisciReport(anno: 2026, mese: 11, serie: serie, presenze: const {});
    expect(r.preferito, 'Panca piana');
    expect(r.seriePreferito, 2);
  });
}
