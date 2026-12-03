import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/catalogo_esercizi.dart';
import '../data/classificatore.dart';
import '../data/tempo.dart';
import '../db/database_helper.dart';
import '../models/esercizio.dart';
import '../models/scheda.dart';
import '../services/gemini_service.dart';
import '../theme/app_theme.dart';
import 'assistente_screen.dart';

/// Una scheda letta dalla foto, ancora da confermare.
class _SchedaLetta {
  final TextEditingController nome;
  final List<Esercizio> esercizi;
  _SchedaLetta(String n, this.esercizi) : nome = TextEditingController(text: n);
}

/// Fotografa la scheda di carta del personal trainer: Gemini la legge e
/// Gymapp la trasforma in schede vere (anche più giorni dallo stesso foglio).
class SchedaDaFotoScreen extends StatefulWidget {
  const SchedaDaFotoScreen({super.key});

  @override
  State<SchedaDaFotoScreen> createState() => _SchedaDaFotoScreenState();
}

class _SchedaDaFotoScreenState extends State<SchedaDaFotoScreen> {
  String? _apiKey;
  bool _caricamentoChiave = true;
  final List<Uint8List> _foto = [];
  bool _leggendo = false;
  String? _errore;
  List<_SchedaLetta>? _schede;

  @override
  void initState() {
    super.initState();
    _leggiChiave();
  }

  @override
  void dispose() {
    for (final s in _schede ?? const <_SchedaLetta>[]) {
      s.nome.dispose();
    }
    super.dispose();
  }

  Future<void> _leggiChiave() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _apiKey = prefs.getString('gemini_api_key');
      _caricamentoChiave = false;
    });
  }

  Future<void> _aggiungiFoto(ImageSource fonte) async {
    try {
      final scelta = await ImagePicker().pickImage(source: fonte, maxWidth: 2200, imageQuality: 85);
      if (scelta == null) return;
      final dati = await scelta.readAsBytes();
      if (!mounted) return;
      setState(() {
        _foto.add(dati);
        _errore = null;
      });
    } catch (e) {
      if (mounted) setState(() => _errore = 'Non riesco ad aprire la fotocamera: $e');
    }
  }

  String _istruzioni() {
    final nomi = catalogoEsercizi.map((e) => e.nome).join('; ');
    return [
      'Sei un personal trainer. Ricevi la foto di una scheda di allenamento scritta su carta o stampata, '
          'anche a mano, in italiano.',
      'Trascrivila FEDELMENTE: non inventare esercizi, non cambiare serie, ripetizioni o recuperi.',
      'Se il foglio contiene più giorni (es. Giorno A/B/C, Lunedì/Mercoledì, Push/Pull), crea una scheda per ogni giorno.',
      'Rispondi SOLO con JSON valido, senza markdown, in questa forma:',
      '{"schede": [{"nome": "Giorno A", "esercizi": [{"nome": "...", "serie": 4, "rep": 10, "riposo": 90, "nota": "..."}]}]}',
      'Regole:',
      '- "nome" dell\'esercizio: se corrisponde chiaramente a uno di questo elenco usa ESATTAMENTE quel nome, '
          'altrimenti scrivilo come sul foglio con la prima lettera maiuscola. Elenco: $nomi',
      '- Scritture tipo "4x10" significano 4 serie da 10. Per piramidi (12-10-8) usa le rep della prima serie e metti '
          'lo schema completo in "nota".',
      '- "riposo" in secondi (1\' = 60, 1\'30" = 90); se non è indicato usa 90.',
      '- Esercizi a tempo (plank, cardio): "tempo": true e "durata" in secondi al posto di "rep".',
      '- Carichi, tecniche (superserie, stripping, TUT) e indicazioni del trainer vanno in "nota" (massimo 80 caratteri).',
      '- Se la foto non è una scheda di allenamento rispondi {"schede": []}.',
    ].join('\n');
  }

  EsercizioCatalogo? _trovaNelCatalogo(String nome) {
    final n = nome.trim().toLowerCase();
    for (final e in catalogoEsercizi) {
      if (e.nome.toLowerCase() == n) return e;
    }
    return null;
  }

  int _intLimitato(dynamic v, int min, int max, int predefinito) {
    final n = v is num ? v.round() : int.tryParse('$v');
    if (n == null) return predefinito;
    return n.clamp(min, max);
  }

  Map<String, dynamic>? _estraiJson(String testo) {
    final inizio = testo.indexOf('{');
    final fine = testo.lastIndexOf('}');
    if (inizio < 0 || fine <= inizio) return null;
    try {
      return jsonDecode(testo.substring(inizio, fine + 1)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  List<Esercizio> _esercizi(List voci) {
    final esercizi = <Esercizio>[];
    for (final v in voci) {
      if (v is! Map) continue;
      final nomeGrezzo = '${v['nome'] ?? ''}'.trim();
      if (nomeGrezzo.isEmpty) continue;
      final cat = _trovaNelCatalogo(nomeGrezzo);
      final nota = '${v['nota'] ?? ''}'.trim();
      final predefinita = (cat != null && cat.durataSecondi > 0) ? cat.durataSecondi : 0;
      final aTempo = v['tempo'] == true || (predefinita > 0 && v['rep'] == null);
      final durata = _intLimitato(v['durata'], 5, 7200, predefinita > 0 ? predefinita : 60);
      esercizi.add(Esercizio(
        schedaId: -1,
        nome: cat?.nome ?? nomeGrezzo,
        ordine: esercizi.length,
        serieTotali: _intLimitato(v['serie'], 1, 10, 3),
        repTarget: aTempo ? durata : _intLimitato(v['rep'], 1, 100, 10),
        aTempo: aTempo,
        riposoSecondi: _intLimitato(v['riposo'], 0, 600, 90),
        categoria: cat?.categoria ?? classificaEsercizio(nomeGrezzo) ?? 'Altro',
        note: nota.isEmpty ? null : (nota.length > 120 ? nota.substring(0, 120) : nota),
      ));
    }
    return esercizi;
  }

  Future<void> _leggi() async {
    final chiave = _apiKey;
    if (chiave == null || _foto.isEmpty) return;
    setState(() {
      _leggendo = true;
      _errore = null;
    });
    try {
      final risposta = await GeminiService.generaRisposta(
        apiKey: chiave,
        cronologia: [
          {
            'ruolo': 'user',
            'testo': _foto.length == 1
                ? 'Ecco la mia scheda: trascrivila.'
                : 'Ecco le ${_foto.length} foto della mia scheda (sono pagine dello stesso foglio): trascrivila.',
          },
        ],
        istruzioniSistema: _istruzioni(),
        immagini: [for (final f in _foto) (dati: f, mime: 'image/jpeg')],
      );
      final json = _estraiJson(risposta);
      final voci = json?['schede'];
      if (voci is! List) throw Exception('Non sono riuscito a leggere la scheda. Riprova con una foto più nitida.');
      final schede = <_SchedaLetta>[];
      for (final v in voci) {
        if (v is! Map) continue;
        final esercizi = _esercizi(v['esercizi'] is List ? v['esercizi'] as List : const []);
        if (esercizi.isEmpty) continue;
        final nome = '${v['nome'] ?? ''}'.trim();
        schede.add(_SchedaLetta(nome.isEmpty ? 'Scheda ${schede.length + 1}' : nome, esercizi));
      }
      if (schede.isEmpty) {
        throw Exception('Nella foto non vedo esercizi. Inquadra tutto il foglio, dritto e con buona luce.');
      }
      if (!mounted) return;
      setState(() {
        _schede = schede;
        _leggendo = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errore = e.toString().replaceFirst('Exception: ', '');
        _leggendo = false;
      });
    }
  }

  Future<void> _importa() async {
    final schede = _schede;
    if (schede == null) return;
    final db = DatabaseHelper.instance;
    var n = 0;
    for (final s in schede) {
      if (s.esercizi.isEmpty) continue;
      final nome = s.nome.text.trim().isEmpty ? 'Scheda dal foglio' : s.nome.text.trim();
      final id = await db.insertScheda(Scheda(nome: nome, dataCreazione: DateTime.now().toIso8601String()));
      for (var i = 0; i < s.esercizi.length; i++) {
        final e = s.esercizi[i];
        await db.insertEsercizio(Esercizio(
          schedaId: id,
          nome: e.nome,
          ordine: i,
          serieTotali: e.serieTotali,
          repTarget: e.repTarget,
          riposoSecondi: e.riposoSecondi,
          categoria: e.categoria,
          note: e.note,
          aTempo: e.aTempo,
        ));
      }
      n++;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(n == 1 ? 'Scheda importata' : '$n schede importate')),
    );
    Navigator.pop(context, true);
  }

  Widget _scegliFoto() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Text('LA SCHEDA DEL TUO TRAINER', style: GoogleFonts.oswald(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(
          'Fotografa il foglio, anche scritto a mano: Gymapp lo legge e crea le schede. '
          'Se ci sono più giorni, ne crea una per giorno.',
          style: TextStyle(color: Colors.grey.shade500, height: 1.4),
        ),
        const SizedBox(height: 18),
        if (_foto.isNotEmpty)
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _foto.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(_foto[i], height: 150, width: 110, fit: BoxFit.cover, cacheWidth: 330),
                  ),
                  Positioned(
                    right: 2,
                    top: 2,
                    child: IconButton.filledTonal(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _foto.removeAt(i)),
                      icon: const Icon(Icons.close, size: 16),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (_foto.isNotEmpty) const SizedBox(height: 14),
        Row(
          children: [
            if (!kIsWeb) ...[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _leggendo ? null : () => _aggiungiFoto(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(_foto.isEmpty ? 'Scatta' : 'Altra pagina'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _leggendo ? null : () => _aggiungiFoto(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Dalla galleria'),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (_errore != null)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(_errore!, style: const TextStyle(fontSize: 13)),
          ),
        FilledButton.icon(
          onPressed: _foto.isEmpty || _leggendo ? null : _leggi,
          icon: _leggendo
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
              : const Icon(Icons.document_scanner_outlined),
          label: Text(_leggendo ? 'Sto leggendo la scheda...' : 'Leggi la scheda'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
        ),
        const SizedBox(height: 12),
        Text(
          'Consiglio: foglio dritto, tutto inquadrato, senza riflessi. La foto viene inviata a Google Gemini '
          'solo per leggerla.',
          style: TextStyle(color: Colors.grey.shade600, fontSize: 12, height: 1.4),
        ),
      ],
    );
  }

  Widget _anteprima(List<_SchedaLetta> schede) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Text(
          schede.length == 1 ? 'Ecco la scheda: controlla e importa.' : 'Ho trovato ${schede.length} schede: controlla e importa.',
          style: TextStyle(color: Colors.grey.shade500),
        ),
        for (final s in schede) ...[
          const SizedBox(height: 18),
          TextField(
            controller: s.nome,
            style: GoogleFonts.oswald(fontSize: 22, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(labelText: 'Nome della scheda', isDense: true),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < s.esercizi.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
              decoration: pannello(context),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.esercizi[i].nome, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          '${s.esercizi[i].serieTotali} × ${s.esercizi[i].aTempo ? formattaDurata(s.esercizi[i].repTarget) : '${s.esercizi[i].repTarget}'}'
                          ' · riposo ${s.esercizi[i].riposoSecondi}s',
                          style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                        ),
                        if (s.esercizi[i].note != null)
                          Text(s.esercizi[i].note!,
                              style: TextStyle(color: Colors.grey.shade600, fontSize: 12, fontStyle: FontStyle.italic)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Togli',
                    onPressed: () => setState(() => s.esercizi.removeAt(i)),
                    icon: Icon(Icons.close, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _importa,
          icon: const Icon(Icons.download_done),
          label: Text(schede.length == 1 ? 'Importa la scheda' : 'Importa le ${schede.length} schede'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
        ),
        const SizedBox(height: 10),
        Text('Potrai sempre modificarle dopo, come ogni scheda.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
        TextButton(
          onPressed: () => setState(() => _schede = null),
          child: const Text('Rifai la foto'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget corpo;
    if (_caricamentoChiave) {
      corpo = const Center(child: CircularProgressIndicator());
    } else if (_apiKey == null) {
      corpo = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.key, size: 48, color: AppColors.accento),
              const SizedBox(height: 14),
              Text('Serve la chiave Gemini', style: GoogleFonts.oswald(fontSize: 24, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text('La stessa dell\'Assistente AI: inseriscila lì una volta sola e torna qui.',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade500)),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => const AssistenteScreen()));
                  _leggiChiave();
                },
                child: const Text('Apri Assistente AI'),
              ),
            ],
          ),
        ),
      );
    } else if (_schede != null) {
      corpo = _anteprima(_schede!);
    } else {
      corpo = _scegliFoto();
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Scheda dalla foto')),
      body: SafeArea(child: corpo),
    );
  }
}
