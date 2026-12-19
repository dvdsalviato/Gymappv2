import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:sqflite/sqflite.dart';
// Il pacchetto web si importa solo quando si compila per il browser.
import 'fabbrica_stub.dart' if (dart.library.js_interop) 'fabbrica_web.dart';
import 'package:path/path.dart';
import '../models/scheda.dart';
import '../models/esercizio.dart';
import '../models/storico.dart';
import '../data/classificatore.dart';
import '../data/csv_allenamenti.dart';

class DatabaseHelper {
  DatabaseHelper._privateConstructor();
  static final DatabaseHelper instance = DatabaseHelper._privateConstructor();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final String path;
    if (kIsWeb) {
      // Nel browser: SQLite in WebAssembly, i dati restano nel browser.
      impostaDatabaseWeb();
      path = 'scheda_palestra.db';
    } else {
      path = join(await getDatabasesPath(), 'scheda_palestra.db');
    }
    return await openDatabase(
      path,
      version: 6,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onOpen: (db) async {
        await db.execute(
          'CREATE TABLE IF NOT EXISTS peso_storico ('
          'id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'peso_kg REAL NOT NULL, '
          'data TEXT NOT NULL)',
        );
        // Misure del corpo (vita, braccia...): una riga per misura registrata.
        await db.execute(
          'CREATE TABLE IF NOT EXISTS misure ('
          'id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'tipo TEXT NOT NULL, '
          'valore REAL NOT NULL, '
          'data TEXT NOT NULL)',
        );
        // Video della tecnica: il file resta nella memoria dell'app, qui solo il percorso.
        await db.execute(
          'CREATE TABLE IF NOT EXISTS video_tecnica ('
          'id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'esercizio TEXT NOT NULL, '
          'data TEXT NOT NULL, '
          'percorso TEXT NOT NULL, '
          'nota TEXT)',
        );
        // Foto dei progressi: restano su questo dispositivo (non vanno nel cloud).
        await db.execute(
          'CREATE TABLE IF NOT EXISTS foto_progressi ('
          'id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'data TEXT NOT NULL, '
          'dati BLOB NOT NULL, '
          'nota TEXT)',
        );
        // Diario alimentare: una riga per ogni alimento mangiato, con i valori già calcolati.
        await db.execute(
          'CREATE TABLE IF NOT EXISTS diario_alimenti ('
          'id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'data TEXT NOT NULL, '
          'pasto TEXT NOT NULL, '
          'nome TEXT NOT NULL, '
          'quantita REAL NOT NULL, '
          'kcal REAL NOT NULL, '
          'proteine REAL NOT NULL, '
          'carboidrati REAL NOT NULL, '
          'grassi REAL NOT NULL, '
          'stima INTEGER NOT NULL DEFAULT 0)',
        );
        // Esercizi a tempo: colonna aggiunta senza toccare i dati esistenti.
        final colonne = await db.rawQuery('PRAGMA table_info(esercizi)');
        final haATempo = colonne.any((c) => c['name'] == 'a_tempo');
        if (!haATempo) {
          await db.execute('ALTER TABLE esercizi ADD COLUMN a_tempo INTEGER NOT NULL DEFAULT 0');
        }
        // Superset: stessa idea, colonna aggiunta senza toccare i dati.
        final haSuperset = colonne.any((c) => c['name'] == 'superset');
        if (!haSuperset) {
          await db.execute('ALTER TABLE esercizi ADD COLUMN superset INTEGER NOT NULL DEFAULT 0');
        }
        // Ordine personalizzato delle schede: colonna aggiunta senza toccare i dati
        // (0 per quelle esistenti, che restano nell'ordine di creazione).
        final colonneSchede = await db.rawQuery('PRAGMA table_info(schede)');
        if (!colonneSchede.any((c) => c['name'] == 'ordine')) {
          await db.execute('ALTER TABLE schede ADD COLUMN ordine INTEGER NOT NULL DEFAULT 0');
        }
        // Archivio: una scheda archiviata sparisce dalla lista ma conserva lo storico.
        if (!colonneSchede.any((c) => c['name'] == 'archiviata')) {
          await db.execute('ALTER TABLE schede ADD COLUMN archiviata INTEGER NOT NULL DEFAULT 0');
        }
        // Gymapp 3: catalogo degli esercizi (ogni esercizio esiste una volta sola)
        // ed esercizi "rimossi" che restano solo per non perdere lo storico.
        await db.execute(
          'CREATE TABLE IF NOT EXISTS catalogo ('
          'id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'nome TEXT NOT NULL, '
          'chiave TEXT NOT NULL UNIQUE, '
          'categoria TEXT NOT NULL DEFAULT \'Altro\', '
          'a_tempo INTEGER NOT NULL DEFAULT 0)',
        );
        final colonneEsercizi = await db.rawQuery('PRAGMA table_info(esercizi)');
        if (!colonneEsercizi.any((c) => c['name'] == 'catalogo_id')) {
          await db.execute('ALTER TABLE esercizi ADD COLUMN catalogo_id INTEGER');
        }
        if (!colonneEsercizi.any((c) => c['name'] == 'rimosso')) {
          await db.execute('ALTER TABLE esercizi ADD COLUMN rimosso INTEGER NOT NULL DEFAULT 0');
        }
        await _collegaCatalogo(db);
        // Foto o GIF caricate da te per gli esercizi (chiave = nome normalizzato).
        await db.execute(
          'CREATE TABLE IF NOT EXISTS immagini_utente ('
          'chiave TEXT PRIMARY KEY, '
          'dati BLOB NOT NULL, '
          'tipo TEXT)',
        );
      },
      onCreate: _onCreate,
      // Nessuna cancellazione: le modifiche allo schema vanno fatte in modo
      // additivo (come per a_tempo in onOpen) per non perdere schede e storico.
      onUpgrade: (db, oldVersion, newVersion) async {},
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE schede (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL,
        data_creazione TEXT NOT NULL,
        ordine INTEGER NOT NULL DEFAULT 0,
        archiviata INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE esercizi (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        scheda_id INTEGER NOT NULL,
        nome TEXT NOT NULL,
        ordine INTEGER NOT NULL,
        serie_totali INTEGER NOT NULL,
        rep_target INTEGER NOT NULL,
        riposo_secondi INTEGER NOT NULL,
        note TEXT,
        categoria TEXT NOT NULL DEFAULT 'Altro',
        FOREIGN KEY (scheda_id) REFERENCES schede (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE storico (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        esercizio_id INTEGER NOT NULL,
        serie_numero INTEGER NOT NULL,
        carico REAL NOT NULL,
        rep INTEGER NOT NULL,
        data TEXT NOT NULL,
        FOREIGN KEY (esercizio_id) REFERENCES esercizi (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE sessioni (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        scheda_id INTEGER NOT NULL,
        data TEXT NOT NULL,
        FOREIGN KEY (scheda_id) REFERENCES schede (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE profilo (
        id INTEGER PRIMARY KEY,
        nome TEXT,
        altezza_cm INTEGER,
        peso_kg REAL,
        massa_grassa_percento REAL,
        eta INTEGER,
        sesso TEXT,
        obiettivo TEXT
      )
    ''');
  }

  // ---- SCHEDE ----

  /// Posizione per una scheda nuova: in fondo alla lista.
  Future<int> _prossimoOrdine(DatabaseExecutor db) async {
    final r = await db.rawQuery('SELECT COALESCE(MAX(ordine), 0) + 1 AS n FROM schede');
    return (r.first['n'] as num).toInt();
  }

  Future<int> insertScheda(Scheda scheda) async {
    final db = await database;
    final map = scheda.toMap()..remove('id');
    map['ordine'] = await _prossimoOrdine(db);
    return await db.insert('schede', map);
  }

  /// Salva il nuovo ordine delle schede (lista di id dalla prima all'ultima).
  Future<void> aggiornaOrdineSchede(List<int> ids) async {
    final db = await database;
    await db.transaction((txn) async {
      for (var i = 0; i < ids.length; i++) {
        await txn.update('schede', {'ordine': i + 1}, where: 'id = ?', whereArgs: [ids[i]]);
      }
    });
  }

  /// Sposta una scheda nell'archivio (o la ripristina, in fondo alla lista).
  Future<void> archiviaScheda(int id, {bool archivia = true}) async {
    final db = await database;
    final valori = <String, Object?>{'archiviata': archivia ? 1 : 0};
    if (!archivia) valori['ordine'] = await _prossimoOrdine(db);
    await db.update('schede', valori, where: 'id = ?', whereArgs: [id]);
  }

  /// Cambia solo il nome di una scheda.
  Future<int> rinominaScheda(int id, String nome) async {
    final db = await database;
    return await db.update('schede', {'nome': nome}, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> updateScheda(Scheda scheda) async {
    final db = await database;
    return await db.update('schede', scheda.toMap(), where: 'id = ?', whereArgs: [scheda.id]);
  }

  /// Crea una scheda con i suoi esercizi in un colpo solo (per i programmi pronti).
  /// Se il nome esiste già aggiunge "(2)", "(3)"... Restituisce l'id della scheda.
  Future<int> creaSchedaDaModello(String nome, List<Map<String, Object?>> esercizi) async {
    final db = await database;
    return await db.transaction((txn) async {
      final esistenti = (await txn.query('schede', columns: ['nome'])).map((r) => r['nome'] as String).toSet();
      var nomeFinale = nome;
      var n = 2;
      while (esistenti.contains(nomeFinale)) {
        nomeFinale = '$nome ($n)';
        n++;
      }
      final id = await txn.insert('schede', {
        'nome': nomeFinale,
        'data_creazione': DateTime.now().toIso8601String(),
        'ordine': await _prossimoOrdine(txn),
      });
      var ordine = 0;
      for (final e in esercizi) {
        await txn.insert('esercizi', {
          'scheda_id': id,
          'nome': e['nome'],
          'ordine': ordine++,
          'serie_totali': e['serie'],
          'rep_target': e['rep'],
          'riposo_secondi': e['riposo'],
          'note': null,
          'categoria': e['categoria'] ?? 'Altro',
          'a_tempo': e['aTempo'] == true ? 1 : 0,
          'superset': e['superset'] ?? 0,
        });
      }
      await _collegaCatalogo(txn);
      return id;
    });
  }

  /// Crea una copia della scheda con tutti i suoi esercizi (lo storico non si copia).
  /// Restituisce l'id della nuova scheda, oppure -1 se la scheda non esiste.
  Future<int> duplicaScheda(int schedaId) async {
    final db = await database;
    return await db.transaction((txn) async {
      final righe = await txn.query('schede', where: 'id = ?', whereArgs: [schedaId]);
      if (righe.isEmpty) return -1;
      final esistenti = (await txn.query('schede', columns: ['nome'])).map((r) => r['nome'] as String).toSet();
      final base = righe.first['nome'] as String;
      var nome = '$base (copia)';
      var n = 2;
      while (esistenti.contains(nome)) {
        nome = '$base (copia $n)';
        n++;
      }
      final scheda = Map<String, Object?>.from(righe.first)
        ..remove('id')
        ..['nome'] = nome
        ..['data_creazione'] = DateTime.now().toIso8601String()
        ..['ordine'] = await _prossimoOrdine(txn);
      final nuovoId = await txn.insert('schede', scheda);
      final esercizi = await txn.query(
        'esercizi',
        where: 'scheda_id = ? AND rimosso = 0',
        whereArgs: [schedaId],
        orderBy: 'ordine ASC',
      );
      for (final e in esercizi) {
        final copia = Map<String, Object?>.from(e)
          ..remove('id')
          ..['scheda_id'] = nuovoId;
        await txn.insert('esercizi', copia);
      }
      return nuovoId;
    });
  }

  /// Elimina una scheda senza perdere lo storico: gli esercizi già fatti e le
  /// sessioni passano in una scheda nascosta ("Schede eliminate"), così record,
  /// grafici e calendario restano. Si cancellano solo gli esercizi mai fatti.
  Future<int> deleteScheda(int id) async {
    final db = await database;
    return await db.transaction((txn) async {
      final conStorico = await txn.rawQuery(
        'SELECT DISTINCT esercizi.id AS id FROM esercizi '
        'JOIN storico ON storico.esercizio_id = esercizi.id WHERE esercizi.scheda_id = ?',
        [id],
      );
      final sessioni = Sqflite.firstIntValue(
            await txn.rawQuery('SELECT COUNT(*) FROM sessioni WHERE scheda_id = ?', [id]),
          ) ??
          0;
      if (conStorico.isNotEmpty || sessioni > 0) {
        final deposito = await _schedaDeposito(txn);
        for (final r in conStorico) {
          await txn.update(
            'esercizi',
            {'scheda_id': deposito, 'rimosso': 1, 'superset': 0},
            where: 'id = ?',
            whereArgs: [r['id']],
          );
        }
        await txn.update('sessioni', {'scheda_id': deposito}, where: 'scheda_id = ?', whereArgs: [id]);
      }
      return await txn.delete('schede', where: 'id = ?', whereArgs: [id]);
    });
  }

  /// Scheda nascosta che custodisce lo storico delle schede eliminate
  /// (archiviata = 2: non compare né tra le schede né nell'archivio).
  Future<int> _schedaDeposito(DatabaseExecutor db) async {
    final trovata = await db.query('schede', where: 'archiviata = 2', limit: 1);
    if (trovata.isNotEmpty) return trovata.first['id'] as int;
    return await db.insert('schede', {
      'nome': 'Schede eliminate',
      'data_creazione': DateTime.now().toIso8601String(),
      'ordine': 0,
      'archiviata': 2,
    });
  }

  /// Schede attive (o, con [archiviate], quelle in archivio).
  Future<List<Scheda>> getSchede({bool archiviate = false}) async {
    final db = await database;
    final maps = await db.query(
      'schede',
      where: 'archiviata = ?',
      whereArgs: [archiviate ? 1 : 0],
      orderBy: 'ordine ASC, id ASC',
    );
    return maps.map((m) => Scheda.fromMap(m)).toList();
  }

  /// Numero di esercizi di ogni scheda, con una sola query.
  Future<Map<int, int>> contaEserciziPerScheda() async {
    final db = await database;
    final righe = await db.rawQuery(
      'SELECT scheda_id AS id, COUNT(*) AS c FROM esercizi WHERE rimosso = 0 GROUP BY scheda_id',
    );
    return {for (final r in righe) r['id'] as int: (r['c'] as num).toInt()};
  }

  /// Serie registrate nello storico per un esercizio (si perdono se lo elimini).
  Future<int> contaSerieEsercizio(int esercizioId) async {
    final db = await database;
    final r = await db.rawQuery('SELECT COUNT(*) AS c FROM storico WHERE esercizio_id = ?', [esercizioId]);
    return Sqflite.firstIntValue(r) ?? 0;
  }

  /// Serie registrate nello storico per tutti gli esercizi di una scheda.
  Future<int> contaSerieScheda(int schedaId) async {
    final db = await database;
    final r = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM storico JOIN esercizi ON esercizi.id = storico.esercizio_id WHERE esercizi.scheda_id = ?',
      [schedaId],
    );
    return Sqflite.firstIntValue(r) ?? 0;
  }

  Future<int> contaEsercizi(int schedaId) async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as c FROM esercizi WHERE scheda_id = ? AND rimosso = 0',
      [schedaId],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  // ---- ESERCIZI ----

  /// Nuovo esercizio: viene collegato al catalogo (se esiste già con un nome
  /// scritto in modo diverso si usa quello, così lo storico è unico).
  Future<int> insertEsercizio(Esercizio esercizio) async {
    final db = await database;
    return await db.transaction((txn) async {
      final voce = await _voceCatalogo(txn, esercizio.nome, esercizio.categoria, esercizio.aTempo);
      final map = esercizio.toMap()
        ..remove('id')
        ..['nome'] = voce.nome
        ..['catalogo_id'] = voce.id;
      return await txn.insert('esercizi', map);
    });
  }

  /// Salva le modifiche a un esercizio. Se cambia il nome, cambia nel catalogo:
  /// tutte le schede che lo usano prendono il nuovo nome e lo storico lo segue.
  /// Se il nuovo nome è quello di un altro esercizio, i due storici si uniscono.
  /// Restituisce quante altre schede sono state aggiornate.
  Future<int> updateEsercizio(Esercizio esercizio) async {
    final db = await database;
    return await db.transaction((txn) async {
      final righe = await txn.query('esercizi', where: 'id = ?', whereArgs: [esercizio.id]);
      if (righe.isEmpty) return 0;
      var catalogoId = righe.first['catalogo_id'] as int?;
      if (catalogoId == null) {
        catalogoId = (await _voceCatalogo(
          txn,
          righe.first['nome'] as String,
          (righe.first['categoria'] as String?) ?? 'Altro',
          (righe.first['a_tempo'] as int?) == 1,
        ))
            .id;
        await txn.update('esercizi', {'catalogo_id': catalogoId}, where: 'id = ?', whereArgs: [esercizio.id]);
      }
      final nuovaChiave = normalizzaNome(esercizio.nome);
      final altro = await txn.query('catalogo', where: 'chiave = ? AND id != ?', whereArgs: [nuovaChiave, catalogoId]);
      var nome = esercizio.nome.trim();
      if (altro.isNotEmpty) {
        // Stesso nome di un altro esercizio: si uniscono.
        final idAltro = altro.first['id'] as int;
        nome = altro.first['nome'] as String;
        await txn.update('esercizi', {'catalogo_id': idAltro}, where: 'catalogo_id = ?', whereArgs: [catalogoId]);
        await txn.delete('catalogo', where: 'id = ?', whereArgs: [catalogoId]);
        catalogoId = idAltro;
      } else {
        await txn.update('catalogo', {'nome': nome, 'chiave': nuovaChiave}, where: 'id = ?', whereArgs: [catalogoId]);
      }
      await txn.update(
        'catalogo',
        {'categoria': esercizio.categoria, 'a_tempo': esercizio.aTempo ? 1 : 0},
        where: 'id = ?',
        whereArgs: [catalogoId],
      );
      // Nome, gruppo muscolare e tipo valgono per l'esercizio ovunque sia usato.
      final altreSchede = await txn.update(
        'esercizi',
        {'nome': nome, 'categoria': esercizio.categoria, 'a_tempo': esercizio.aTempo ? 1 : 0},
        where: 'catalogo_id = ? AND id != ? AND rimosso = 0',
        whereArgs: [catalogoId, esercizio.id],
      );
      await txn.update(
        'esercizi',
        {'nome': nome, 'categoria': esercizio.categoria, 'a_tempo': esercizio.aTempo ? 1 : 0},
        where: 'catalogo_id = ? AND rimosso = 1',
        whereArgs: [catalogoId],
      );
      // Il superset si cambia solo con setSuperset: una modifica o un riordino
      // non lo deve mai azzerare per sbaglio.
      final campi = esercizio.toMap()
        ..remove('superset')
        ..['nome'] = nome
        ..['catalogo_id'] = catalogoId;
      await txn.update('esercizi', campi, where: 'id = ?', whereArgs: [esercizio.id]);
      return altreSchede;
    });
  }

  /// L'esercizio passa a un altro macchinario (o nome) ma le serie fatte finora
  /// restano al vecchio: nella scheda entra un esercizio nuovo con storico
  /// suo, il vecchio resta nascosto con il suo storico. Restituisce il nuovo id.
  Future<int> separaEsercizio(Esercizio aggiornato) async {
    final db = await database;
    return await db.transaction((txn) async {
      final righe = await txn.query('esercizi', where: 'id = ?', whereArgs: [aggiornato.id]);
      if (righe.isEmpty) return -1;
      final vecchio = righe.first;
      final voce = await _voceCatalogo(txn, aggiornato.nome, aggiornato.categoria, aggiornato.aTempo);
      final nuovo = aggiornato.toMap()
        ..remove('id')
        ..['nome'] = voce.nome
        ..['catalogo_id'] = voce.id
        ..['superset'] = vecchio['superset'] ?? 0;
      final id = await txn.insert('esercizi', nuovo);
      await txn.update('esercizi', {'rimosso': 1, 'superset': 0}, where: 'id = ?', whereArgs: [aggiornato.id]);
      return id;
    });
  }

  /// Esercizio da fare al posto di [originale] solo in questo allenamento:
  /// resta nascosto nella stessa scheda (non la modifica) ma ha uno storico
  /// suo, che si ritrova la prossima volta che lo sostituisci di nuovo.
  Future<Esercizio> esercizioSostitutivo(Esercizio originale, String nome, String categoria, int durataSecondi) async {
    final db = await database;
    final aTempo = durataSecondi > 0;
    return await db.transaction((txn) async {
      final voce = await _voceCatalogo(txn, nome, categoria, aTempo);
      final trovati = await txn.query(
        'esercizi',
        where: 'scheda_id = ? AND catalogo_id = ?',
        whereArgs: [originale.schedaId, voce.id],
        orderBy: 'rimosso ASC, id DESC',
        limit: 1,
      );
      if (trovati.isNotEmpty) return Esercizio.fromMap(trovati.first);
      final nuovo = Esercizio(
        schedaId: originale.schedaId,
        nome: voce.nome,
        ordine: originale.ordine,
        serieTotali: originale.serieTotali,
        repTarget: aTempo ? durataSecondi : (originale.aTempo ? 10 : originale.repTarget),
        riposoSecondi: originale.riposoSecondi,
        categoria: categoria,
        aTempo: aTempo,
      );
      final map = nuovo.toMap()
        ..remove('id')
        ..['catalogo_id'] = voce.id
        ..['rimosso'] = 1;
      final id = await txn.insert('esercizi', map);
      return Esercizio.fromMap({...nuovo.toMap(), 'id': id});
    });
  }

  /// Voce del catalogo per [nome] (creata se manca).
  Future<({int id, String nome})> _voceCatalogo(
    DatabaseExecutor db,
    String nome,
    String categoria,
    bool aTempo,
  ) async {
    final chiave = normalizzaNome(nome);
    final trovata = await db.query('catalogo', where: 'chiave = ?', whereArgs: [chiave], limit: 1);
    if (trovata.isNotEmpty) {
      return (id: trovata.first['id'] as int, nome: trovata.first['nome'] as String);
    }
    final id = await db.insert('catalogo', {
      'nome': nome.trim(),
      'chiave': chiave,
      'categoria': categoria,
      'a_tempo': aTempo ? 1 : 0,
    });
    return (id: id, nome: nome.trim());
  }

  /// Collega al catalogo gli esercizi che non lo sono ancora (dati vecchi,
  /// backup ripristinati, programmi pronti). I nomi scritti in modo diverso
  /// ("lat machine", "Lat Machine ") diventano un unico esercizio.
  Future<void> _collegaCatalogo(DatabaseExecutor db) async {
    final scollegati = await db.query(
      'esercizi',
      columns: ['id', 'nome', 'categoria', 'a_tempo'],
      where: 'catalogo_id IS NULL',
      orderBy: 'id DESC', // il nome scritto più di recente vince
    );
    if (scollegati.isEmpty) return;
    for (final r in scollegati) {
      final nome = r['nome'] as String;
      if (normalizzaNome(nome).isEmpty) continue;
      final voce = await _voceCatalogo(
        db,
        nome,
        (r['categoria'] as String?) ?? 'Altro',
        (r['a_tempo'] as int?) == 1,
      );
      await db.update(
        'esercizi',
        {'catalogo_id': voce.id, 'nome': voce.nome},
        where: 'id = ?',
        whereArgs: [r['id']],
      );
    }
  }

  /// Ricostruisce da zero il catalogo (dopo il ripristino di un backup).
  Future<void> ricostruisciCatalogo() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update('esercizi', {'catalogo_id': null});
      await txn.delete('catalogo');
      await _collegaCatalogo(txn);
    });
  }

  /// Cambia solo la posizione di un esercizio nella scheda.
  Future<void> aggiornaOrdineEsercizio(int id, int ordine) async {
    final db = await database;
    await db.update('esercizi', {'ordine': ordine}, where: 'id = ?', whereArgs: [id]);
  }

  /// Imposta il superset di un esercizio (0 = nessuno).
  Future<void> setSuperset(int esercizioId, int supersetId) async {
    final db = await database;
    await db.update('esercizi', {'superset': supersetId}, where: 'id = ?', whereArgs: [esercizioId]);
  }

  /// Toglie un esercizio dalla scheda. Se ha uno storico non si cancella:
  /// resta nascosto, così serie, record e grafici non si perdono.
  Future<int> deleteEsercizio(int id) async {
    final db = await database;
    final serie = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM storico WHERE esercizio_id = ?', [id]),
        ) ??
        0;
    if (serie > 0) {
      return await db.update('esercizi', {'rimosso': 1, 'superset': 0}, where: 'id = ?', whereArgs: [id]);
    }
    return await db.delete('esercizi', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Esercizio>> getEsercizi(int schedaId) async {
    final db = await database;
    final maps = await db.query(
      'esercizi',
      where: 'scheda_id = ? AND rimosso = 0',
      whereArgs: [schedaId],
      orderBy: 'ordine ASC',
    );
    return maps.map((m) => Esercizio.fromMap(m)).toList();
  }

  // ---- STORICO ----

  Future<int> insertStorico(StoricoEntry entry) async {
    final db = await database;
    final map = entry.toMap()..remove('id');
    return await db.insert('storico', map);
  }

  Future<StoricoEntry?> getUltimoStorico(int esercizioId) async {
    final db = await database;
    final maps = await db.query(
      'storico',
      where: 'esercizio_id = ?',
      whereArgs: [esercizioId],
      orderBy: 'id DESC',
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return StoricoEntry.fromMap(maps.first);
  }

  // ---- PESO CORPOREO ----

  Future<int> insertPeso(double kg, DateTime data) async {
    final db = await database;
    return await db.insert('peso_storico', {'peso_kg': kg, 'data': data.toIso8601String()});
  }

  Future<List<Map<String, dynamic>>> getPesi() async {
    final db = await database;
    return await db.query('peso_storico', orderBy: 'data ASC, id ASC');
  }

  Future<void> deletePeso(int id) async {
    final db = await database;
    await db.delete('peso_storico', where: 'id = ?', whereArgs: [id]);
  }

  /// Le serie dell'allenamento precedente in cui è stato fatto questo
  /// esercizio (prima dell'allenamento in corso), in ordine di serie.
  Future<List<StoricoEntry>> getSerieUltimaVolta(int esercizioId, {DateTime? prima}) async {
    final db = await database;
    // "Prima" = l'inizio dell'allenamento in corso: così si vede sempre
    // l'allenamento precedente, anche se lo ripeti più volte nello stesso giorno.
    final limite = (prima ?? DateTime.now()).toIso8601String();
    final ultima = await db.rawQuery(
      'SELECT MAX(data) AS d FROM storico WHERE esercizio_id = ? AND data < ?',
      [esercizioId, limite],
    );
    final fineTesto = ultima.isEmpty ? null : ultima.first['d'] as String?;
    if (fineTesto == null) return [];
    final fine = DateTime.tryParse(fineTesto);
    if (fine == null) return [];
    final inizioFinestra = fine.subtract(const Duration(hours: 3)).toIso8601String();
    final maps = await db.rawQuery(
      '''
      SELECT * FROM storico
      WHERE esercizio_id = ? AND data > ? AND data <= ?
      ORDER BY serie_numero ASC, id ASC
      ''',
      [esercizioId, inizioFinestra, fineTesto],
    );
    // Una sola riga per numero di serie (l'ultima registrata).
    final perSerie = <int, StoricoEntry>{};
    for (final m in maps) {
      final e = StoricoEntry.fromMap(m);
      perSerie[e.serieNumero] = e;
    }
    final lista = perSerie.values.toList();
    lista.sort((a, b) => a.serieNumero.compareTo(b.serieNumero));
    return lista;
  }

  // ---- VIDEO DELLA TECNICA ----

  Future<List<Map<String, dynamic>>> getVideoTecnica(String esercizio) async {
    final db = await database;
    return await db.query(
      'video_tecnica',
      where: 'LOWER(esercizio) = ?',
      whereArgs: [esercizio.trim().toLowerCase()],
      orderBy: 'data DESC',
    );
  }

  Future<void> insertVideoTecnica(String esercizio, String percorso, DateTime data, {String? nota}) async {
    final db = await database;
    await db.insert('video_tecnica', {
      'esercizio': esercizio.trim(),
      'percorso': percorso,
      'data': data.toIso8601String(),
      'nota': nota,
    });
  }

  Future<void> deleteVideoTecnica(int id) async {
    final db = await database;
    await db.delete('video_tecnica', where: 'id = ?', whereArgs: [id]);
  }

  // ---- MISURE E FOTO DEL CORPO ----

  Future<List<Map<String, dynamic>>> getMisure() async {
    final db = await database;
    return await db.query('misure', orderBy: 'data ASC, id ASC');
  }

  Future<void> insertMisure(Map<String, double> valori, DateTime data) async {
    final db = await database;
    final quando = data.toIso8601String();
    await db.transaction((txn) async {
      for (final e in valori.entries) {
        await txn.insert('misure', {'tipo': e.key, 'valore': e.value, 'data': quando});
      }
    });
  }

  Future<void> deleteMisura(int id) async {
    final db = await database;
    await db.delete('misure', where: 'id = ?', whereArgs: [id]);
  }

  /// Le foto senza i dati (per la lista), dalla più recente.
  Future<List<Map<String, dynamic>>> getFotoProgressi() async {
    final db = await database;
    return await db.query('foto_progressi', columns: ['id', 'data', 'nota'], orderBy: 'data DESC');
  }

  Future<Uint8List?> getDatiFoto(int id) async {
    final db = await database;
    final r = await db.query('foto_progressi', columns: ['dati'], where: 'id = ?', whereArgs: [id]);
    if (r.isEmpty) return null;
    final v = r.first['dati'];
    return v is Uint8List ? v : (v is List<int> ? Uint8List.fromList(v) : null);
  }

  Future<void> insertFoto(Uint8List dati, DateTime data, {String? nota}) async {
    final db = await database;
    await db.insert('foto_progressi', {'data': data.toIso8601String(), 'dati': dati, 'nota': nota});
  }

  Future<void> deleteFoto(int id) async {
    final db = await database;
    await db.delete('foto_progressi', where: 'id = ?', whereArgs: [id]);
  }

  static const List<String> _tabelleBackup = [
    'schede',
    'esercizi',
    'storico',
    'sessioni',
    'peso_storico',
    'profilo',
    'diario_alimenti',
    'misure',
  ];

  /// Tutte le righe di tutte le tabelle (per il backup).
  Future<Map<String, List<Map<String, dynamic>>>> esportaTutto() async {
    final db = await database;
    final risultato = <String, List<Map<String, dynamic>>>{};
    for (final t in _tabelleBackup) {
      final righe = await db.query(t);
      risultato[t] = righe.map((r) => Map<String, dynamic>.from(r)).toList();
    }
    return risultato;
  }

  /// Sostituisce tutti i dati con quelli di un backup.
  Future<void> importaTutto(Map<String, List<Map<String, dynamic>>> dati) async {
    final db = await database;
    await db.transaction((txn) async {
      for (final t in ['storico', 'sessioni', 'esercizi', 'schede', 'peso_storico', 'profilo']) {
        await txn.delete(t);
      }
      // Il diario alimentare si sostituisce solo se il backup lo contiene
      // (i backup più vecchi, o quelli sul cloud, non ce l'hanno).
      if (dati.containsKey('diario_alimenti')) await txn.delete('diario_alimenti');
      // Lo stesso per le misure (i backup prima della 4.1 non le hanno).
      if (dati.containsKey('misure')) await txn.delete('misure');
      for (final t in _tabelleBackup) {
        for (final riga in dati[t] ?? const <Map<String, dynamic>>[]) {
          await txn.insert(t, riga, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
    });
    // Gli id del catalogo del backup non valgono qui: si ricollega tutto per nome.
    await ricostruisciCatalogo();
  }

  /// Il carico massimo registrato per ogni esercizio (esclusi quelli a tempo).
  Future<List<Map<String, dynamic>>> getRecordPerEsercizio({int limite = 40}) async {
    final db = await database;
    return await db.rawQuery(
      """
      SELECT esercizi.nome AS nome, MAX(storico.carico) AS kg
      FROM storico
      JOIN esercizi ON esercizi.id = storico.esercizio_id
      WHERE esercizi.a_tempo = 0
      GROUP BY esercizi.nome
      HAVING MAX(storico.carico) > 0
      ORDER BY kg DESC
      LIMIT ?
      """,
      [limite],
    );
  }

  // ---- CATEGORIE ----

  /// Assegna la categoria agli esercizi rimasti "Altro" quando il nome li
  /// rende riconoscibili (es. "Hyperxtension" diventa Schiena). Tocca solo
  /// quelli in "Altro". Restituisce quanti ne ha aggiornati.
  Future<int> riclassificaAltro() async {
    final db = await database;
    final righe = await db.query(
      'esercizi',
      columns: ['id', 'nome'],
      where: 'categoria = ?',
      whereArgs: ['Altro'],
    );
    var aggiornati = 0;
    final batch = db.batch();
    for (final r in righe) {
      final c = classificaEsercizio(r['nome'] as String);
      if (c != null && c != 'Altro') {
        batch.update('esercizi', {'categoria': c}, where: 'id = ?', whereArgs: [r['id']]);
        aggiornati++;
      }
    }
    if (aggiornati > 0) await batch.commit(noResult: true);
    return aggiornati;
  }

  // ---- STATISTICHE ----

  /// Quanti esercizi diversi (per nome) hai già fatto almeno una volta.
  Future<int> getEserciziDistinti() async {
    final db = await database;
    final r = await db.rawQuery(
      'SELECT COUNT(DISTINCT esercizi.nome) AS c FROM storico JOIN esercizi ON esercizi.id = storico.esercizio_id',
    );
    return Sqflite.firstIntValue(r) ?? 0;
  }

  /// Giorno, nome e categoria di ogni esercizio fatto (una riga per giorno e esercizio).
  Future<List<Map<String, dynamic>>> getGiorniEsercizi() async {
    final db = await database;
    return await db.rawQuery(
      'SELECT DISTINCT substr(storico.data, 1, 10) AS giorno, esercizi.nome AS nome, esercizi.categoria AS categoria '
      'FROM storico JOIN esercizi ON esercizi.id = storico.esercizio_id',
    );
  }

  /// Chilogrammi totali sollevati (carico x ripetizioni).
  Future<double> getVolumeTotale() async {
    final db = await database;
    // Solo gli esercizi con i pesi: nel cardio il "carico" è la distanza.
    final r = await db.rawQuery(
      'SELECT COALESCE(SUM(storico.carico * storico.rep), 0) AS v FROM storico '
      'JOIN esercizi ON esercizi.id = storico.esercizio_id WHERE esercizi.a_tempo = 0',
    );
    return (r.first['v'] as num?)?.toDouble() ?? 0;
  }

  /// Giorni distinti con almeno una serie registrata tra le ore [da] e [a].
  Future<int> getGiorniConOra(int da, int a) async {
    final db = await database;
    final r = await db.rawQuery(
      'SELECT COUNT(DISTINCT substr(data, 1, 10)) AS c FROM storico '
      'WHERE CAST(substr(data, 12, 2) AS INTEGER) BETWEEN ? AND ?',
      [da, a],
    );
    return Sqflite.firstIntValue(r) ?? 0;
  }

  /// Serie a tempo registrate.
  Future<int> getSerieATempo() async {
    final db = await database;
    final r = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM storico JOIN esercizi ON esercizi.id = storico.esercizio_id WHERE esercizi.a_tempo = 1',
    );
    return Sqflite.firstIntValue(r) ?? 0;
  }

  // ---- ELIMINAZIONE DELLO STORICO ----

  Future<void> _pulisciSessioneGiorno(Database db, String giorno) async {
    final r = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM storico WHERE substr(data, 1, 10) = ?',
      [giorno],
    );
    if ((Sqflite.firstIntValue(r) ?? 0) == 0) {
      await db.delete('sessioni', where: 'substr(data, 1, 10) = ?', whereArgs: [giorno]);
    }
  }

  /// Elimina una singola serie dallo storico (e il giorno dal calendario se
  /// non restano altre serie quel giorno).
  Future<void> deleteStorico(int id) async {
    final db = await database;
    final righe = await db.query('storico', columns: ['data'], where: 'id = ?', whereArgs: [id]);
    await db.delete('storico', where: 'id = ?', whereArgs: [id]);
    if (righe.isNotEmpty) {
      await _pulisciSessioneGiorno(db, (righe.first['data'] as String).substring(0, 10));
    }
  }

  /// Elimina tutte le serie di un giorno (formato "aaaa-mm-gg") e la presenza
  /// nel calendario.
  Future<void> deleteStoricoGiorno(String giorno) async {
    final db = await database;
    await db.delete('storico', where: 'substr(data, 1, 10) = ?', whereArgs: [giorno]);
    await db.delete('sessioni', where: 'substr(data, 1, 10) = ?', whereArgs: [giorno]);
  }

  /// Elimina quello che è stato registrato da [inizio] in poi (un allenamento
  /// interrotto).
  Future<void> eliminaDaData(DateTime inizio) async {
    final db = await database;
    final iso = inizio.toIso8601String();
    await db.delete('storico', where: 'data >= ?', whereArgs: [iso]);
    await db.delete('sessioni', where: 'data >= ?', whereArgs: [iso]);
  }

  /// Numero totale di serie registrate.
  Future<int> getTotaleSerie() async {
    final db = await database;
    final r = await db.rawQuery('SELECT COUNT(*) AS c FROM storico');
    return Sqflite.firstIntValue(r) ?? 0;
  }

  /// Esercizi fatti da [inizio] in poi (l'allenamento appena concluso), con
  /// il massimo carico che avevi prima, per riconoscere i record.
  Future<List<Map<String, dynamic>>> getEserciziDaData(DateTime inizio) async {
    final db = await database;
    final iso = inizio.toIso8601String();
    return await db.rawQuery(
      '''
      SELECT esercizi.nome AS nome, esercizi.categoria AS categoria,
             COUNT(*) AS serie, MAX(storico.carico) AS carico_max,
             SUM(CASE WHEN esercizi.a_tempo = 1 THEN 0 ELSE storico.carico * storico.rep END) AS volume,
             MAX(esercizi.a_tempo) AS a_tempo, SUM(storico.rep) AS rep_tot,
             (SELECT MAX(s2.carico) FROM storico s2
                JOIN esercizi e2 ON e2.id = s2.esercizio_id
               WHERE e2.nome = esercizi.nome AND s2.data < ?) AS record_prima,
             -- volume dell'ultima volta che hai fatto lo stesso esercizio
             (SELECT SUM(CASE WHEN e3.a_tempo = 1 THEN 0 ELSE s3.carico * s3.rep END) FROM storico s3
                JOIN esercizi e3 ON e3.id = s3.esercizio_id
               WHERE e3.nome = esercizi.nome
                 AND substr(s3.data, 1, 10) = (
                   SELECT MAX(substr(s4.data, 1, 10)) FROM storico s4
                     JOIN esercizi e4 ON e4.id = s4.esercizio_id
                    WHERE e4.nome = esercizi.nome AND s4.data < ?)) AS volume_prima
      FROM storico
      JOIN esercizi ON esercizi.id = storico.esercizio_id
      WHERE storico.data >= ?
      GROUP BY esercizi.nome, esercizi.categoria
      ORDER BY MIN(storico.data) ASC
      ''',
      [iso, iso, iso],
    );
  }

  /// Esercizi fatti negli ultimi [giorni] giorni, con numero di serie e
  /// carico massimo (raggruppati per nome).
  Future<List<Map<String, dynamic>>> getEserciziRecenti({int giorni = 7}) async {
    final db = await database;
    final daData = DateTime.now().subtract(Duration(days: giorni)).toIso8601String();
    return await db.rawQuery(
      '''
      SELECT esercizi.nome AS nome, esercizi.categoria AS categoria,
             COUNT(*) AS serie, MAX(storico.carico) AS carico_max,
             MAX(esercizi.a_tempo) AS a_tempo, SUM(storico.rep) AS rep_tot
      FROM storico
      JOIN esercizi ON esercizi.id = storico.esercizio_id
      WHERE storico.data >= ?
      GROUP BY esercizi.nome, esercizi.categoria
      ORDER BY serie DESC
      ''',
      [daData],
    );
  }

  /// Il carico più alto mai registrato per questo esercizio (record personale).
  Future<StoricoEntry?> getRecordPersonale(int esercizioId) async {
    final db = await database;
    final maps = await db.query(
      'storico',
      where: 'esercizio_id = ?',
      whereArgs: [esercizioId],
      orderBy: 'carico DESC, rep DESC',
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return StoricoEntry.fromMap(maps.first);
  }

  // ---- DIARIO ALIMENTARE ----

  Future<void> insertVociDiario(List<Map<String, Object?>> voci) async {
    final db = await database;
    final batch = db.batch();
    for (final v in voci) {
      batch.insert('diario_alimenti', v);
    }
    await batch.commit(noResult: true);
  }

  /// Le voci di un giorno, nell'ordine in cui sono state inserite.
  Future<List<Map<String, dynamic>>> getDiarioGiorno(DateTime giorno) async {
    final db = await database;
    final chiave = giorno.toIso8601String().substring(0, 10);
    return await db.query(
      'diario_alimenti',
      where: 'substr(data, 1, 10) = ?',
      whereArgs: [chiave],
      orderBy: 'data ASC, id ASC',
    );
  }

  Future<void> updateVoceDiario(int id, Map<String, Object?> valori) async {
    final db = await database;
    await db.update('diario_alimenti', valori, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteVoceDiario(int id) async {
    final db = await database;
    await db.delete('diario_alimenti', where: 'id = ?', whereArgs: [id]);
  }

  /// Data dell'ultimo allenamento di ogni scheda (id scheda -> data).
  Future<Map<int, DateTime>> getUltimaSessionePerScheda() async {
    final db = await database;
    final righe = await db.rawQuery('SELECT scheda_id AS id, MAX(data) AS ultima FROM sessioni GROUP BY scheda_id');
    final mappa = <int, DateTime>{};
    for (final r in righe) {
      final d = DateTime.tryParse('${r['ultima']}');
      if (d != null) mappa[r['id'] as int] = d;
    }
    return mappa;
  }

  /// Importa allenamenti letti da un CSV. Ogni nome di allenamento diventa una
  /// scheda (se esiste già con lo stesso nome si riusa) e ogni esercizio viene
  /// creato se manca. Le serie già presenti non vengono duplicate, quindi si
  /// può importare lo stesso file più volte senza danni.
  Future<RisultatoImport> importaAllenamenti(List<RigaAllenamento> righe) async {
    final db = await database;
    var schedeNuove = 0;
    var eserciziNuovi = 0;
    var importate = 0;
    var doppioni = 0;

    await db.transaction((txn) async {
      final perScheda = <String, List<RigaAllenamento>>{};
      for (final r in righe) {
        perScheda.putIfAbsent(r.allenamento.isEmpty ? 'Importato' : r.allenamento, () => []).add(r);
      }

      for (final voce in perScheda.entries) {
        final rs = voce.value;
        final trovata = await txn.query('schede', where: 'nome = ?', whereArgs: [voce.key], limit: 1);
        final int schedaId;
        if (trovata.isNotEmpty) {
          schedaId = trovata.first['id'] as int;
        } else {
          schedaId = await txn.insert('schede', {
            'nome': voce.key,
            'data_creazione': DateTime.now().toIso8601String(),
            'ordine': await _prossimoOrdine(txn),
          });
          schedeNuove++;
        }

        final esistenti = await txn.query('esercizi', where: 'scheda_id = ? AND rimosso = 0', whereArgs: [schedaId]);
        final idPerNome = <String, int>{
          for (final e in esistenti) (e['nome'] as String).toLowerCase(): e['id'] as int,
        };
        var ordine = esistenti.length;

        // Gli esercizi nuovi, nell'ordine in cui compaiono nel file.
        final perEsercizio = <String, List<RigaAllenamento>>{};
        for (final r in rs) {
          perEsercizio.putIfAbsent(r.esercizio, () => []).add(r);
        }
        for (final e in perEsercizio.entries) {
          if (idPerNome.containsKey(e.key.toLowerCase())) continue;
          final serieEs = e.value;
          final aTempo = serieEs.first.aTempo;
          final perGiorno = <int, int>{};
          final frequenza = <int, int>{};
          for (final r in serieEs) {
            final k = r.data.millisecondsSinceEpoch;
            perGiorno[k] = (perGiorno[k] ?? 0) + 1;
            frequenza[r.rep] = (frequenza[r.rep] ?? 0) + 1;
          }
          var serieTotali = perGiorno.values.reduce((a, b) => a > b ? a : b);
          if (serieTotali > 8) serieTotali = 8;
          var repTarget = frequenza.entries.reduce((a, b) => b.value > a.value ? b : a).key;
          if (repTarget < 1) repTarget = aTempo ? 30 : 10;
          final id = await txn.insert('esercizi', {
            'scheda_id': schedaId,
            'nome': e.key,
            'ordine': ordine++,
            'serie_totali': serieTotali,
            'rep_target': repTarget,
            'riposo_secondi': 90,
            'note': null,
            'categoria': classificaEsercizio(e.key) ?? 'Altro',
            'a_tempo': aTempo ? 1 : 0,
            'superset': 0,
          });
          idPerNome[e.key.toLowerCase()] = id;
          eserciziNuovi++;
        }

        // Serie già presenti, per non duplicarle.
        final ids = idPerNome.values.toList();
        final presenti = <String>{};
        if (ids.isNotEmpty) {
          final segnaposto = List.filled(ids.length, '?').join(',');
          final gia = await txn.rawQuery(
            'SELECT esercizio_id, serie_numero, carico, rep, data FROM storico WHERE esercizio_id IN ($segnaposto)',
            ids,
          );
          for (final g in gia) {
            presenti.add('${g['esercizio_id']}|${g['data']}|${g['serie_numero']}|${(g['carico'] as num).toDouble()}|${g['rep']}');
          }
        }

        final batch = txn.batch();
        final progressivo = <int, int>{};
        final giorniConSessione = <String, DateTime>{};
        for (final r in rs) {
          final id = idPerNome[r.esercizio.toLowerCase()]!;
          final k = r.data.millisecondsSinceEpoch;
          final n = progressivo[k] ?? 0;
          progressivo[k] = n + 1;
          // Un secondo in più per ogni serie dello stesso allenamento: tiene l'ordine.
          final quando = r.data.add(Duration(seconds: n)).toIso8601String();
          final chiave = '$id|$quando|${r.serie}|${r.carico}|${r.rep}';
          if (presenti.contains(chiave)) {
            doppioni++;
            continue;
          }
          presenti.add(chiave);
          batch.insert('storico', {
            'esercizio_id': id,
            'serie_numero': r.serie,
            'carico': r.carico,
            'rep': r.rep,
            'data': quando,
          });
          importate++;
          final giorno = quando.substring(0, 10);
          final precedente = giorniConSessione[giorno];
          if (precedente == null || r.data.isBefore(precedente)) giorniConSessione[giorno] = r.data;
        }
        await batch.commit(noResult: true);

        // Una presenza nel calendario per ogni giorno importato.
        for (final g in giorniConSessione.entries) {
          final c = await txn.rawQuery(
            'SELECT COUNT(*) AS c FROM sessioni WHERE scheda_id = ? AND substr(data, 1, 10) = ?',
            [schedaId, g.key],
          );
          if (((c.first['c'] as num?) ?? 0) == 0) {
            await txn.insert('sessioni', {'scheda_id': schedaId, 'data': g.value.toIso8601String()});
          }
        }
      }
    });
    await _collegaCatalogo(db);
    return RisultatoImport(schedeNuove, eserciziNuovi, importate, doppioni);
  }

  /// Tutte le serie registrate, senza limite, con scheda, esercizio e categoria.
  Future<List<Map<String, dynamic>>> getStoricoCompleto() async {
    final db = await database;
    return await db.rawQuery('''
      SELECT storico.id AS id, storico.serie_numero AS serie_numero, storico.carico AS carico,
             storico.rep AS rep, storico.data AS data, esercizi.nome AS esercizio_nome,
             esercizi.a_tempo AS a_tempo, esercizi.categoria AS categoria, schede.nome AS scheda_nome
      FROM storico
      JOIN esercizi ON esercizi.id = storico.esercizio_id
      JOIN schede ON schede.id = esercizi.scheda_id
      ORDER BY storico.data DESC, storico.id DESC
    ''');
  }

  /// Tutte le serie di un esercizio (per nome, anche se è in più schede).
  Future<List<Map<String, dynamic>>> getStoricoEsercizio(String nome) async {
    final db = await database;
    return await db.rawQuery('''
      SELECT storico.id AS id, storico.serie_numero AS serie_numero, storico.carico AS carico,
             storico.rep AS rep, storico.data AS data, esercizi.nome AS esercizio_nome,
             esercizi.a_tempo AS a_tempo, esercizi.categoria AS categoria, schede.nome AS scheda_nome
      FROM storico
      JOIN esercizi ON esercizi.id = storico.esercizio_id
      JOIN schede ON schede.id = esercizi.scheda_id
      WHERE esercizi.nome = ? COLLATE NOCASE
      ORDER BY storico.data DESC, storico.id DESC
    ''', [nome]);
  }

  /// Corregge carico e ripetizioni (o durata) di una serie già registrata.
  /// Serie registrate da [inizio] in poi (l'allenamento in corso), in ordine.
  /// Tutte le serie con nome e categoria dell'esercizio (per il report del mese).
  Future<List<Map<String, dynamic>>> getSerieReport() async {
    final db = await database;
    return await db.rawQuery(
      '''
      SELECT esercizi.nome AS nome, esercizi.categoria AS categoria, esercizi.a_tempo AS a_tempo,
             storico.carico AS carico, storico.rep AS rep, storico.data AS data
      FROM storico
      JOIN esercizi ON esercizi.id = storico.esercizio_id
      ''',
    );
  }

  Future<List<Map<String, dynamic>>> getSerieDaData(DateTime inizio) async {
    final db = await database;
    return await db.rawQuery(
      '''
      SELECT storico.id AS id, storico.esercizio_id AS esercizio_id, storico.serie_numero AS serie_numero,
             storico.carico AS carico, storico.rep AS rep, esercizi.nome AS nome, esercizi.a_tempo AS a_tempo
      FROM storico
      JOIN esercizi ON esercizi.id = storico.esercizio_id
      WHERE storico.data >= ?
      ORDER BY storico.id ASC
      ''',
      [inizio.toIso8601String()],
    );
  }

  Future<void> updateStorico(int id, {required double carico, required int rep}) async {
    final db = await database;
    await db.update('storico', {'carico': carico, 'rep': rep}, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getStoricoConNome() async {
    final db = await database;
    return await db.rawQuery('''
      SELECT storico.*, esercizi.nome as esercizio_nome, schede.nome as scheda_nome, esercizi.a_tempo as a_tempo
      FROM storico
      JOIN esercizi ON esercizi.id = storico.esercizio_id
      JOIN schede ON schede.id = esercizi.scheda_id
      ORDER BY storico.id DESC
      LIMIT 300
    ''');
  }

  /// Le serie registrate da mezzanotte di oggi, usate dall'assistente AI
  /// per commentare l'allenamento appena fatto.
  Future<List<Map<String, dynamic>>> getStoricoOggi() async {
    final db = await database;
    final oggi = DateTime.now();
    final inizioGiorno = DateTime(oggi.year, oggi.month, oggi.day).toIso8601String();
    return await db.rawQuery(
      '''
      SELECT storico.*, esercizi.nome as esercizio_nome, schede.nome as scheda_nome, esercizi.a_tempo as a_tempo
      FROM storico
      JOIN esercizi ON esercizi.id = storico.esercizio_id
      JOIN schede ON schede.id = esercizi.scheda_id
      WHERE storico.data >= ?
      ORDER BY storico.id ASC
      ''',
      [inizioGiorno],
    );
  }

  /// Numero di serie fatte negli ultimi [giorni] giorni per ogni categoria
  /// muscolare (usato dalla mappa muscolare).
  Future<Map<String, int>> getVolumePerCategoria({int giorni = 7}) async {
    final db = await database;
    final daData = DateTime.now().subtract(Duration(days: giorni)).toIso8601String();
    final righe = await db.rawQuery(
      '''
      SELECT esercizi.categoria as categoria, COUNT(*) as conteggio
      FROM storico
      JOIN esercizi ON esercizi.id = storico.esercizio_id
      WHERE storico.data >= ?
      GROUP BY esercizi.categoria
      ''',
      [daData],
    );
    final risultato = <String, int>{};
    for (final r in righe) {
      risultato[r['categoria'] as String] = r['conteggio'] as int;
    }
    return risultato;
  }

  // ---- IMMAGINI CARICATE DA TE ----

  Future<void> salvaImmagineUtente(String chiave, Uint8List dati, String tipo) async {
    final db = await database;
    await db.insert(
      'immagini_utente',
      {'chiave': chiave, 'dati': dati, 'tipo': tipo},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> eliminaImmagineUtente(String chiave) async {
    final db = await database;
    await db.delete('immagini_utente', where: 'chiave = ?', whereArgs: [chiave]);
  }

  Future<Map<String, Uint8List>> tutteImmaginiUtente() async {
    final db = await database;
    final righe = await db.query('immagini_utente');
    final mappa = <String, Uint8List>{};
    for (final r in righe) {
      final dati = r['dati'];
      if (dati is Uint8List) {
        mappa[r['chiave'] as String] = dati;
      } else if (dati is List<int>) {
        mappa[r['chiave'] as String] = Uint8List.fromList(dati);
      }
    }
    return mappa;
  }

  /// Serie con carico (non a tempo), dalla più vecchia: servono a Progressi
  /// per massimali stimati e record.
  /// Serie con carico di tutti gli esercizi, con il numero di serie: servono
  /// al piano di oggi (progressione, stalli, stima su macchinari nuovi).
  Future<List<Map<String, dynamic>>> getSeriePerPiano() async {
    final db = await database;
    return await db.rawQuery(
      '''
      SELECT esercizi.nome AS nome, storico.serie_numero AS serie_numero,
             storico.carico AS carico, storico.rep AS rep, storico.data AS data
      FROM storico
      JOIN esercizi ON esercizi.id = storico.esercizio_id
      WHERE esercizi.a_tempo = 0 AND storico.carico > 0 AND storico.rep > 0
      ''',
    );
  }

  Future<List<Map<String, dynamic>>> getSerieForza() async {
    final db = await database;
    return await db.rawQuery(
      '''
      SELECT esercizi.nome AS nome, esercizi.categoria AS categoria,
             storico.carico AS carico, storico.rep AS rep, storico.data AS data
      FROM storico
      JOIN esercizi ON esercizi.id = storico.esercizio_id
      WHERE esercizi.a_tempo = 0 AND storico.carico > 0 AND storico.rep > 0
      ORDER BY storico.data ASC, storico.id ASC
      ''',
    );
  }

  /// Serie per gruppo muscolare in una finestra di giorni che finisce
  /// [finoAGiorniFa] giorni fa (0 = oggi). Serve per confrontare le settimane.
  Future<Map<String, int>> getSeriePerCategoriaTra({required int giorni, int finoAGiorniFa = 0}) async {
    final db = await database;
    final adesso = DateTime.now();
    final fine = adesso.subtract(Duration(days: finoAGiorniFa)).toIso8601String();
    final inizio = adesso.subtract(Duration(days: finoAGiorniFa + giorni)).toIso8601String();
    final righe = await db.rawQuery(
      '''
      SELECT esercizi.categoria AS categoria, COUNT(*) AS conteggio
      FROM storico
      JOIN esercizi ON esercizi.id = storico.esercizio_id
      WHERE storico.data >= ? AND storico.data < ?
      GROUP BY esercizi.categoria
      ''',
      [inizio, fine],
    );
    return {for (final r in righe) r['categoria'] as String: (r['conteggio'] as num).toInt()};
  }

  /// Serie previste da ogni scheda attiva, per gruppo muscolare (per il coach).
  Future<List<Map<String, int>>> getSeriePrevistePerScheda() async {
    final db = await database;
    final righe = await db.rawQuery(
      '''
      SELECT esercizi.scheda_id AS scheda, esercizi.categoria AS categoria, SUM(esercizi.serie_totali) AS serie
      FROM esercizi
      JOIN schede ON schede.id = esercizi.scheda_id
      WHERE schede.archiviata = 0 AND esercizi.rimosso = 0
      GROUP BY esercizi.scheda_id, esercizi.categoria
      ''',
    );
    final perScheda = <int, Map<String, int>>{};
    for (final r in righe) {
      perScheda.putIfAbsent(r['scheda'] as int, () => {})[(r['categoria'] as String?) ?? 'Altro'] =
          (r['serie'] as num).toInt();
    }
    return perScheda.values.toList();
  }

  /// Esercizi delle schede attive (nome e gruppo), per il coach.
  Future<List<Map<String, dynamic>>> getEserciziSchedeAttive() async {
    final db = await database;
    return await db.rawQuery(
      '''
      SELECT DISTINCT esercizi.nome AS nome, esercizi.categoria AS categoria
      FROM esercizi
      JOIN schede ON schede.id = esercizi.scheda_id
      WHERE schede.archiviata = 0 AND esercizi.rimosso = 0
      ''',
    );
  }

  // ---- SESSIONI (per il calendario presenze) ----

  /// Serie registrate da [inizio] in poi (per capire se un allenamento
  /// interrotto ha prodotto qualcosa da tenere).
  Future<int> contaSerieDa(DateTime inizio) async {
    final db = await database;
    final r = await db.rawQuery('SELECT COUNT(*) AS c FROM storico WHERE data >= ?', [inizio.toIso8601String()]);
    return Sqflite.firstIntValue(r) ?? 0;
  }

  /// Ricrea le sessioni mancanti: fino alla 4.3 interrompere un allenamento
  /// tenendo le serie non segnava la scheda come fatta. Per ogni giorno e
  /// scheda con serie ma senza sessione ne aggiunge una (all'ora dell'ultima
  /// serie). Restituisce quante ne ha aggiunte.
  Future<int> ricostruisciSessioniMancanti() async {
    final db = await database;
    final righe = await db.rawQuery('''
      SELECT e.scheda_id AS scheda, substr(s.data, 1, 10) AS giorno, MAX(s.data) AS ultima
      FROM storico s JOIN esercizi e ON e.id = s.esercizio_id
      GROUP BY e.scheda_id, substr(s.data, 1, 10)
    ''');
    var aggiunte = 0;
    await db.transaction((txn) async {
      for (final r in righe) {
        final scheda = r['scheda'] as int?;
        final giorno = r['giorno'] as String?;
        if (scheda == null || giorno == null) continue;
        final c = await txn.rawQuery(
          'SELECT COUNT(*) AS c FROM sessioni WHERE scheda_id = ? AND substr(data, 1, 10) = ?',
          [scheda, giorno],
        );
        if (((c.first['c'] as num?) ?? 0) == 0) {
          await txn.insert('sessioni', {'scheda_id': scheda, 'data': '${r['ultima']}'});
          aggiunte++;
        }
      }
    });
    return aggiunte;
  }

  Future<int> insertSessione(int schedaId) async {
    final db = await database;
    return await db.insert('sessioni', {
      'scheda_id': schedaId,
      'data': DateTime.now().toIso8601String(),
    });
  }

  Future<Set<DateTime>> getGiorniPresenza() async {
    final db = await database;
    final maps = await db.query('sessioni', columns: ['data']);
    return maps.map((m) {
      final d = DateTime.parse(m['data'] as String);
      return DateTime(d.year, d.month, d.day);
    }).toSet();
  }

  // ---- PROFILO ----

  Future<void> salvaProfilo(Map<String, dynamic> dati) async {
    final db = await database;
    final map = {...dati, 'id': 1};
    await db.insert('profilo', map, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, dynamic>?> getProfilo() async {
    final db = await database;
    final maps = await db.query('profilo', where: 'id = ?', whereArgs: [1]);
    if (maps.isEmpty) return null;
    return maps.first;
  }
}
