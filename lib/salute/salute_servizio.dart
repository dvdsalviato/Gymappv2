import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/medaglie.dart' show registraRecordPassi;
import '../data/statistiche_passi.dart';
import '../db/database_helper.dart';
import '../services/widget_passi.dart';
import 'salute_stub.dart' if (dart.library.io) 'salute_android.dart';

/// Collegamento con Health Connect: passi (telefono + orologio), peso dalla
/// bilancia smart e allenamenti salvati. Sul web non c'è.
class SaluteServizio {
  SaluteServizio._();
  static final SaluteServizio istanza = SaluteServizio._();

  final SalutePiattaforma _p = SalutePiattaforma();

  static const chiaveCollegato = 'salute_collegato';
  static const chiaveImportaPeso = 'salute_importa_peso';
  static const chiaveScriviAllenamenti = 'salute_scrivi_allenamenti';
  static const chiaveObiettivoPassi = 'salute_obiettivo_passi';
  static const _chiaveUltimoPeso = 'salute_ultimo_peso';

  /// Cambia quando il collegamento viene attivato o tolto (per aggiornare la Home).
  final ValueNotifier<int> cambiato = ValueNotifier(0);

  bool get supportato => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> disponibile() async => supportato && await _p.disponibile();
  Future<bool> daInstallare() async => supportato && await _p.daInstallare();
  Future<void> installa() => _p.installa();

  /// Vero se l'utente ha collegato Health Connect e il permesso dei passi c'è ancora.
  Future<bool> collegato() async {
    if (!supportato) return false;
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(chiaveCollegato) ?? false)) return false;
    return _p.autorizzato();
  }

  /// Chiede i permessi. Restituisce true se almeno i passi sono leggibili.
  Future<bool> collega() async {
    if (!supportato) return false;
    try {
      await _p.autorizza();
    } catch (_) {}
    final ok = await _p.autorizzato();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(chiaveCollegato, ok);
    cambiato.value++;
    if (ok) await importaPesi();
    return ok;
  }

  Future<void> scollega() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(chiaveCollegato, false);
    cambiato.value++;
  }

  Future<int> obiettivoPassi() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(chiaveObiettivoPassi) ?? 8000;
  }

  Future<void> impostaObiettivoPassi(int v) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(chiaveObiettivoPassi, v);
    cambiato.value++;
  }

  Future<bool> opzione(String chiave) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(chiave) ?? true;
  }

  Future<void> impostaOpzione(String chiave, bool v) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(chiave, v);
  }

  /// Passi di oggi (null se non collegato o non leggibili).
  Future<int?> passiOggi() async {
    if (!await collegato()) {
      if (supportato) WidgetPassi.aggiorna(passi: null, obiettivo: await obiettivoPassi());
      return null;
    }
    final ora = DateTime.now();
    try {
      final p = await _p.passi(DateTime(ora.year, ora.month, ora.day), ora);
      WidgetPassi.aggiorna(passi: p, obiettivo: await obiettivoPassi());
      return p;
    } catch (_) {
      return null;
    }
  }

  /// Passi degli ultimi [giorni] giorni, dal più vecchio a oggi.
  Future<List<(DateTime, int)>> passiGiorni(int giorni) async {
    if (!await collegato()) return const [];
    final ora = DateTime.now();
    final oggi = DateTime(ora.year, ora.month, ora.day);
    final risultato = <(DateTime, int)>[];
    for (var i = giorni - 1; i >= 0; i--) {
      final inizio = DateTime(oggi.year, oggi.month, oggi.day - i);
      final fine = i == 0 ? ora : DateTime(inizio.year, inizio.month, inizio.day + 1);
      int n = 0;
      try {
        n = await _p.passi(inizio, fine) ?? 0;
      } catch (_) {}
      risultato.add((inizio, n));
    }
    return risultato;
  }

  /// Aggiorna i record dei passi per le medaglie a partire dagli ultimi giorni letti.
  Future<void> aggiornaRecord(List<(DateTime, int)> giorni) async {
    if (giorni.isEmpty) return;
    final r = recordPassi(giorni, await obiettivoPassi());
    await registraRecordPassi(giorno: r.giorno, fila: r.fila, kmMese: r.kmMese);
  }

  /// Passi per settimana (da lunedì) delle ultime [settimane], dalla più vecchia.
  Future<List<(DateTime, int)>> passiSettimane(int settimane) async {
    if (!await collegato()) return const [];
    final ora = DateTime.now();
    final lunedi = DateTime(ora.year, ora.month, ora.day).subtract(Duration(days: ora.weekday - 1));
    final risultato = <(DateTime, int)>[];
    for (var i = settimane - 1; i >= 0; i--) {
      final inizio = DateTime(lunedi.year, lunedi.month, lunedi.day - 7 * i);
      final fine = i == 0 ? ora : DateTime(inizio.year, inizio.month, inizio.day + 7);
      int n = 0;
      try {
        n = await _p.passi(inizio, fine) ?? 0;
      } catch (_) {}
      risultato.add((inizio, n));
    }
    return risultato;
  }

  /// Passi totali in un periodo (per il report del mese).
  Future<int?> passiTra(DateTime da, DateTime a) async {
    if (!await collegato()) return null;
    try {
      return await _p.passi(da, a);
    } catch (_) {
      return null;
    }
  }

  /// Porta in Gymapp i pesi della bilancia arrivati dopo l'ultima importazione.
  /// Restituisce quanti ne ha aggiunti.
  Future<int> importaPesi() async {
    if (!await collegato() || !await opzione(chiaveImportaPeso)) return 0;
    final prefs = await SharedPreferences.getInstance();
    final ultimo = DateTime.fromMillisecondsSinceEpoch(
      prefs.getInt(_chiaveUltimoPeso) ?? DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch,
    );
    List<(DateTime, double)> pesi;
    try {
      pesi = await _p.pesi(ultimo.add(const Duration(seconds: 1)));
    } catch (_) {
      return 0;
    }
    if (pesi.isEmpty) return 0;
    final db = DatabaseHelper.instance;
    final esistenti = await db.getPesi();
    bool giaPresente(DateTime d, double kg) => esistenti.any((m) {
          final dm = DateTime.tryParse('${m['data']}');
          return dm != null &&
              dm.difference(d).inMinutes.abs() <= 10 &&
              ((m['peso_kg'] as num).toDouble() - kg).abs() < 0.05;
        });
    var aggiunti = 0;
    var piuRecente = ultimo;
    pesi.sort((a, b) => a.$1.compareTo(b.$1));
    for (final (data, kg) in pesi) {
      if (kg < 20 || kg > 400) continue;
      if (data.isAfter(piuRecente)) piuRecente = data;
      if (giaPresente(data, kg)) continue;
      await db.insertPeso(double.parse(kg.toStringAsFixed(1)), data);
      aggiunti++;
    }
    await prefs.setInt(_chiaveUltimoPeso, piuRecente.millisecondsSinceEpoch);
    if (aggiunti > 0) {
      // Il profilo segue l'ultimo peso.
      final tutti = await db.getPesi();
      final p = await db.getProfilo() ?? {};
      await db.salvaProfilo({...p, 'peso_kg': (tutti.last['peso_kg'] as num).toDouble()});
    }
    return aggiunti;
  }

  /// Salva in Health Connect l'allenamento appena finito.
  Future<void> salvaAllenamento(DateTime inizio, DateTime fine, String titolo) async {
    if (fine.difference(inizio).inMinutes < 3) return;
    if (!await collegato() || !await opzione(chiaveScriviAllenamenti)) return;
    try {
      await _p.scriviAllenamento(inizio, fine, 'Gymapp · $titolo');
    } catch (_) {}
  }
}
