import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp_v2/data/abbonamento.dart';

void main() {
  final presenze = {DateTime(2026, 11, 3, 18), DateTime(2026, 11, 5), DateTime(2026, 11, 10), DateTime(2026, 10, 30)};

  test('a scadenza: allenamenti, costo per allenamento, avviso a 5 giorni', () {
    final a = Abbonamento(aIngressi: false, inizio: DateTime(2026, 11, 1), scadenza: DateTime(2026, 11, 30), costo: 45);
    final s = statoAbbonamento(a, presenze, oggi: DateTime(2026, 11, 25));
    expect(s.allenamenti, 3);
    expect(s.costoPerAllenamento, 15);
    expect(s.giorniRimasti, 5);
    expect(s.avviso, contains('5 giorni'));
  });

  test('scaduto', () {
    final a = Abbonamento(aIngressi: false, inizio: DateTime(2026, 10, 1), scadenza: DateTime(2026, 10, 31));
    final s = statoAbbonamento(a, presenze, oggi: DateTime(2026, 11, 3));
    expect(s.scaduto, isTrue);
  });

  test('a ingressi', () {
    final a = Abbonamento(aIngressi: true, inizio: DateTime(2026, 11, 1), costo: 50, ingressi: 5);
    final s = statoAbbonamento(a, presenze, oggi: DateTime(2026, 11, 12));
    expect(s.ingressiRimasti, 2);
    expect(s.costoPerAllenamento, 10);
    expect(s.avviso, isNotNull);
  });

  test('codifica e decodifica', () {
    final a = Abbonamento(aIngressi: true, inizio: DateTime(2026, 11, 1), costo: 50, ingressi: 10);
    final b = Abbonamento.decodifica(a.codifica())!;
    expect(b.aIngressi, isTrue);
    expect(b.ingressi, 10);
    expect(b.costo, 50);
  });
}
