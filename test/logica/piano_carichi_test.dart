import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp_v2/data/piano_carichi.dart';

/// Un allenamento il giorno [giorno] con le serie (carico, rep).
List<SeriePassata> sessione(int giorno, List<(double, int)> serie) => [
      for (var i = 0; i < serie.length; i++)
        SeriePassata(DateTime(2026, 3, giorno, 18, i * 3), i + 1, serie[i].$1, serie[i].$2),
    ];

void main() {
  test('raggruppa le serie per allenamento', () {
    final s = raggruppaSessioni([...sessione(1, [(80.0, 8), (80.0, 8)]), ...sessione(4, [(82.5, 6)])]);
    expect(s.length, 2);
    expect(s.first.caricoTop, 82.5);
  });

  test('senza storico: esercizio nuovo', () {
    final p = pianoEsercizio(nome: 'Panca piana', repTarget: 8, serieTotali: 3, storico: const []);
    expect(p.stato, StatoPiano.nuovo);
  });

  test('tutte le serie al target: si sale', () {
    final p = pianoEsercizio(
      nome: 'Panca piana',
      repTarget: 8,
      serieTotali: 3,
      storico: sessione(10, [(80.0, 8), (80.0, 8), (80.0, 8)]),
    );
    expect(p.stato, StatoPiano.sali);
    expect(p.carico, greaterThan(80));
  });

  test('target mancato di poco: si conferma il carico', () {
    final p = pianoEsercizio(
      nome: 'Panca piana',
      repTarget: 8,
      serieTotali: 3,
      storico: sessione(10, [(80.0, 8), (80.0, 7), (80.0, 6)]),
    );
    expect(p.stato, StatoPiano.mantieni);
    expect(p.carico, 80);
  });

  final stallo = [
    ...sessione(1, [(80.0, 7), (80.0, 7)]),
    ...sessione(4, [(80.0, 7), (80.0, 6)]),
    ...sessione(7, [(80.0, 7), (80.0, 6)]),
    ...sessione(10, [(80.0, 7), (80.0, 6)]),
  ];

  test('fermo da 3 allenamenti: scarico', () {
    final p = pianoEsercizio(nome: 'Panca piana', repTarget: 8, serieTotali: 2, storico: stallo);
    expect(p.stato, StatoPiano.scarico);
    expect(p.carico, lessThan(80));
  });

  test('dopo lo scarico si torna al carico di prima', () {
    final p = pianoEsercizio(
      nome: 'Panca piana',
      repTarget: 8,
      serieTotali: 2,
      storico: [...stallo, ...sessione(13, [(72.5, 8), (72.5, 8)])],
    );
    expect(p.stato, StatoPiano.riparti);
    expect(p.carico, 80);
  });

  test('macchinario nuovo: stima prudente dagli altri', () {
    final p = pianoEsercizio(
      nome: 'Lat machine · Panatta',
      repTarget: 10,
      serieTotali: 3,
      storico: const [],
      altriMacchinari: {'Lat machine · Technogym': sessione(10, [(70.0, 10), (70.0, 10)])},
    );
    expect(p.stato, StatoPiano.stima);
    expect(p.carico, closeTo(60, 0.6));
  });
}
