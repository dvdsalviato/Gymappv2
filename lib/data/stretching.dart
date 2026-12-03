/// Stretching di fine allenamento: allungamenti statici per i muscoli lavorati.

class Allungamento {
  final String nome;
  final String come;
  final int secondi;

  /// Da fare su entrambi i lati: il tempo vale per lato.
  final bool perLato;
  const Allungamento(this.nome, this.come, {this.secondi = 30, this.perLato = false});

  int get durataTotale => perLato ? secondi * 2 : secondi;
}

/// Per ogni muscolo (id della mappa muscolare) gli allungamenti, dal più utile.
const Map<String, List<Allungamento>> allungamenti = {
  'pettorali': [
    Allungamento('Pettorali al muro', 'Avambraccio appoggiato allo stipite a 90°, ruota il busto dalla parte opposta finché senti tirare il petto.', perLato: true),
    Allungamento('Mani dietro la schiena', 'Intreccia le dita dietro la schiena, braccia tese, apri il petto e solleva piano le mani.'),
  ],
  'deltoidi': [
    Allungamento('Spalla incrociata', 'Porta il braccio teso davanti al petto e tiralo verso di te con l\'altra mano, spalla bassa.', perLato: true),
    Allungamento('Deltoide posteriore', 'Abbraccia te stesso, mani sulle scapole, e spingi i gomiti in avanti respirando lento.'),
  ],
  'bicipiti': [
    Allungamento('Bicipite al muro', 'Palmo sul muro all\'altezza della spalla, braccio teso, ruota lentamente il busto dall\'altra parte.', perLato: true),
  ],
  'tricipiti': [
    Allungamento('Tricipite sopra la testa', 'Mano dietro la nuca, con l\'altra mano spingi piano il gomito verso il basso.', perLato: true),
  ],
  'addominali': [
    Allungamento('Cobra', 'A pancia in giù, mani sotto le spalle, distendi le braccia sollevando il petto, bacino a terra.'),
  ],
  'trapezio': [
    Allungamento('Collo laterale', 'Inclina la testa verso la spalla, la mano dello stesso lato accompagna senza tirare. Spalla opposta bassa.', perLato: true),
  ],
  'dorsali': [
    Allungamento('Posizione del bambino', 'In ginocchio, siediti sui talloni e allunga le braccia avanti a terra il più lontano possibile.'),
    Allungamento('Dorsale in piedi', 'Afferra un appoggio con una mano, spingi il bacino indietro e lateralmente sentendo il fianco allungarsi.', perLato: true),
  ],
  'lombari': [
    Allungamento('Ginocchia al petto', 'Sdraiato sulla schiena, abbraccia le ginocchia e portale al petto, lombari ben appoggiate.'),
    Allungamento('Torsione da sdraiato', 'Sdraiato, porta un ginocchio sul lato opposto tenendo le spalle a terra, sguardo dall\'altra parte.', perLato: true),
  ],
  'glutei': [
    Allungamento('Figura 4', 'Sdraiato, caviglia sul ginocchio opposto, tira verso il petto la coscia sotto.', perLato: true),
  ],
  'quadricipiti': [
    Allungamento('Quadricipite in piedi', 'In piedi, afferra la caviglia e porta il tallone al gluteo, ginocchia vicine e bacino in avanti.', perLato: true),
    Allungamento('Affondo basso', 'Ginocchio dietro a terra, spingi il bacino in avanti: senti allungare la coscia davanti e l\'anca.', perLato: true),
  ],
  'femorali': [
    Allungamento('Femorali da seduto', 'Seduto a gambe tese, schiena dritta, piegati in avanti dall\'anca verso le punte dei piedi.'),
    Allungamento('Femorale a una gamba', 'Tallone su un rialzo, gamba tesa, schiena dritta: inclinati in avanti dall\'anca.', perLato: true),
  ],
  'polpacci': [
    Allungamento('Polpaccio al muro', 'Mani al muro, una gamba indietro tesa con il tallone a terra, piega il ginocchio davanti.', perLato: true),
  ],
};

/// Routine di circa [minutiMassimi] minuti per i muscoli lavorati, dal più
/// allenato. Se i muscoli sono pochi si aggiunge il secondo allungamento.
List<Allungamento> routineStretching(List<String> muscoliInOrdine, {int minutiMassimi = 6}) {
  final limite = minutiMassimi * 60;
  final scelti = <Allungamento>[];
  var totale = 0;
  bool aggiungi(Allungamento a) {
    if (scelti.contains(a) || totale + a.durataTotale > limite) return false;
    scelti.add(a);
    totale += a.durataTotale;
    return true;
  }

  final muscoli = muscoliInOrdine.where(allungamenti.containsKey).toList();
  for (final m in muscoli) {
    aggiungi(allungamenti[m]!.first);
  }
  for (final m in muscoli) {
    final lista = allungamenti[m]!;
    if (lista.length > 1) aggiungi(lista[1]);
  }
  // Sempre qualcosa per la schiena bassa, se c'è tempo.
  if (scelti.isNotEmpty) aggiungi(allungamenti['lombari']!.first);
  if (scelti.isEmpty) {
    for (final m in ['quadricipiti', 'femorali', 'pettorali', 'dorsali', 'lombari']) {
      aggiungi(allungamenti[m]!.first);
    }
  }
  return scelti;
}
