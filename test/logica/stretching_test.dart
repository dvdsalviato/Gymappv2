import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp_v2/data/muscoli.dart';
import 'package:gymapp_v2/data/stretching.dart';

void main() {
  test('ogni muscolo della mappa ha almeno un allungamento', () {
    for (final m in muscoli) {
      expect(allungamenti[m.id], isNotNull, reason: m.id);
    }
  });

  test('la routine resta nel tempo e parte dai muscoli lavorati', () {
    final r = routineStretching(['pettorali', 'tricipiti', 'deltoidi']);
    expect(r.first.nome, 'Pettorali al muro');
    expect(r.fold<int>(0, (t, a) => t + a.durataTotale), lessThanOrEqualTo(6 * 60));
  });

  test('senza muscoli: routine generale', () {
    expect(routineStretching(const []), isNotEmpty);
  });
}
