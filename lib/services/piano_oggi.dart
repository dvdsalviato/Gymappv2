import '../data/macchinari.dart';
import '../data/piano_carichi.dart';
import '../db/database_helper.dart';
import '../models/esercizio.dart';

/// Calcola il piano di oggi per gli esercizi di una scheda (chiave: id esercizio).
/// [prima]: inizio dell'allenamento in corso, le cui serie non contano.
Future<Map<int, PianoEsercizio>> calcolaPianoScheda(List<Esercizio> esercizi, {DateTime? prima}) async {
  final righe = await DatabaseHelper.instance.getSeriePerPiano();
  final perNome = <String, List<SeriePassata>>{};
  final nomiOriginali = <String, String>{};
  for (final r in righe) {
    final nome = (r['nome'] as String?) ?? '';
    final data = DateTime.tryParse((r['data'] as String?) ?? '');
    if (nome.isEmpty || data == null) continue;
    if (prima != null && !data.isBefore(prima)) continue;
    final chiave = nome.trim().toLowerCase();
    nomiOriginali.putIfAbsent(chiave, () => nome.trim());
    perNome.putIfAbsent(chiave, () => []).add(SeriePassata(
          data,
          (r['serie_numero'] as num?)?.toInt() ?? 1,
          (r['carico'] as num?)?.toDouble() ?? 0,
          (r['rep'] as num?)?.toInt() ?? 0,
        ));
  }

  String base(String nome) => separaMacchinario(nome).base.toLowerCase();

  final piani = <int, PianoEsercizio>{};
  for (final e in esercizi) {
    final id = e.id;
    if (id == null) continue;
    final chiave = e.nome.trim().toLowerCase();
    final mio = base(e.nome);
    final altri = <String, List<SeriePassata>>{};
    perNome.forEach((k, serie) {
      if (k != chiave && base(nomiOriginali[k] ?? k) == mio) altri[nomiOriginali[k] ?? k] = serie;
    });
    piani[id] = pianoEsercizio(
      nome: e.nome,
      repTarget: e.repTarget,
      serieTotali: e.serieTotali,
      aTempo: e.aTempo,
      storico: perNome[chiave] ?? const [],
      altriMacchinari: altri,
    );
  }
  return piani;
}
