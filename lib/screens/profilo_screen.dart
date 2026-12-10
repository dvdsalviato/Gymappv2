import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'abbonamento_screen.dart';
import 'account_screen.dart';
import '../services/aggiornamenti.dart';
import '../db/database_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/campo_numero.dart';
import '../widgets/sezione_dati_backup.dart';
import '../widgets/banner_app_android.dart';
import 'peso_screen.dart';
import '../widgets/card_promemoria.dart';
import '../widgets/scelta_colore.dart';
import '../widgets/scelta_modalita.dart';

class ProfiloScreen extends StatefulWidget {
  /// Se true la schermata non ha una propria barra in alto (è una scheda
  /// della barra principale).
  final bool incorporata;
  final VoidCallback? onSalvato;

  const ProfiloScreen({super.key, this.incorporata = false, this.onSalvato});

  @override
  State<ProfiloScreen> createState() => _ProfiloScreenState();
}

class _ProfiloScreenState extends State<ProfiloScreen> {
  bool _loading = true;
  late TextEditingController _nomeCtrl;

  double _altezzaIniziale = 175;
  double? _pesoAttuale;
  int _sezione = 0; // 0 = dati personali, 1 = peso
  int _versione = 0; // cambia quando profilo o peso vengono aggiornati
  double _etaIniziale = 30;

  String? _sesso;
  String? _obiettivo;

  final _altezzaKey = GlobalKey<CampoNumeroState>();
  final _etaKey = GlobalKey<CampoNumeroState>();

  static const _opzioniSesso = ['Uomo', 'Donna', 'Altro'];
  static const _opzioniObiettivo = ['Dimagrimento', 'Massa muscolare', 'Mantenimento', 'Forza'];

  @override
  void initState() {
    super.initState();
    _nomeCtrl = TextEditingController();
    _carica();
  }

  @override
  void dispose() {
    _nomeCtrl.dispose();
    super.dispose();
  }

  Future<void> _carica() async {
    final profilo = await DatabaseHelper.instance.getProfilo();
    if (profilo != null) {
      _nomeCtrl.text = (profilo['nome'] as String?) ?? '';
      _altezzaIniziale = (profilo['altezza_cm'] as num?)?.toDouble() ?? _altezzaIniziale;
      _pesoAttuale = (profilo['peso_kg'] as num?)?.toDouble();
      _etaIniziale = (profilo['eta'] as num?)?.toDouble() ?? _etaIniziale;
      _sesso = profilo['sesso'] as String?;
      _obiettivo = profilo['obiettivo'] as String?;
    }
    setState(() => _loading = false);
  }

  /// Rilegge solo il peso (dopo una registrazione o un'eliminazione nella
  /// sezione Peso), senza toccare ciò che stai modificando nei dati.
  Future<void> _ricaricaPeso() async {
    final profilo = await DatabaseHelper.instance.getProfilo();
    if (!mounted) return;
    setState(() {
      _pesoAttuale = (profilo?['peso_kg'] as num?)?.toDouble();
      _versione++;
    });
  }

  Future<void> _salva() async {
    // Si parte dal profilo salvato così il peso (che si gestisce nella
    // sezione Peso) non viene mai sovrascritto da qui.
    final attuale = await DatabaseHelper.instance.getProfilo() ?? {};
    await DatabaseHelper.instance.salvaProfilo({
      ...attuale,
      'nome': _nomeCtrl.text.trim(),
      'altezza_cm': (_altezzaKey.currentState?.valore ?? _altezzaIniziale).round(),
      'eta': (_etaKey.currentState?.valore ?? _etaIniziale).round(),
      'sesso': _sesso,
      'obiettivo': _obiettivo,
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profilo salvato')),
      );
      widget.onSalvato?.call();
      setState(() => _versione++);
    }
  }

  Widget _selettoreTesto(String titolo, List<String> opzioni, String? selezionata, ValueChanged<String> onSeleziona) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titolo, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: opzioni.map((o) {
            final selezionato = o == selezionata;
            return GestureDetector(
              onTap: () => onSeleziona(o),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: selezionato ? AppColors.accento.withValues(alpha: 0.15) : coloreChip(context),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selezionato ? AppColors.accento : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Text(o),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  /// Il peso si registra e si guarda nella sezione "Peso": qui è solo un riepilogo.
  Widget _cardPesoAttuale() {
    final peso = _pesoAttuale;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
      decoration: pannello(context),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PESO ATTUALE',
                  style: TextStyle(
                    color: Colors.grey.shade500,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  peso == null ? '--' : '${peso.toStringAsFixed(1).replaceAll('.', ',')} kg',
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => setState(() => _sezione = 1),
            child: const Text('Registra'),
          ),
        ],
      ),
    );
  }

  Widget _sezioneDati() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const TitoloSezione('Il tuo profilo'),
        TextField(
          controller: _nomeCtrl,
          decoration: const InputDecoration(
            labelText: 'Nome',
            hintText: 'es. Davide',
          ),
        ),
        const SizedBox(height: 16),
        _cardPesoAttuale(),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            CampoNumero(
              key: _altezzaKey,
              etichetta: 'Altezza (cm)',
              valoreIniziale: _altezzaIniziale,
              step: 1,
            ),
            CampoNumero(
              key: _etaKey,
              etichetta: 'Età',
              valoreIniziale: _etaIniziale,
              step: 1,
            ),
          ],
        ),
        const SizedBox(height: 28),
        _selettoreTesto('Sesso', _opzioniSesso, _sesso, (v) => setState(() => _sesso = v)),
        _selettoreTesto(
          'Obiettivo',
          _opzioniObiettivo,
          _obiettivo,
          (v) => setState(() => _obiettivo = v),
        ),
        FilledButton.icon(
          onPressed: _salva,
          icon: const Icon(Icons.check),
          label: const Text('Salva profilo'),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  /// Account, backup e aggiornamenti: un elenco sobrio in fondo, i dettagli
  /// tecnici stanno nelle rispettive pagine.
  Widget _elencoAccount() {
    final righe = <Widget>[
      _riga(
        Icons.card_membership_outlined,
        'Abbonamento palestra',
        'Scadenza, ingressi e costo per allenamento',
        () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AbbonamentoScreen())),
      ),
      _riga(
        Icons.cloud_sync_outlined,
        'Account Google e sincronizzazione',
        'Stessi dati su tutti i dispositivi',
        () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountScreen())),
      ),
      _riga(
        Icons.folder_open_outlined,
        'Backup su file e importazione',
        'Esporta, ripristina, CSV da Strong e Hevy',
        () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('Backup e importazione')),
              body: const SingleChildScrollView(
                padding: EdgeInsets.all(20),
                child: SezioneDatiBackup(),
              ),
            ),
          ),
        ),
      ),
      // Solo nella webapp aperta da Android: l'APK su iPhone e computer non serve.
      if (webappSuAndroid)
        _riga(
          Icons.android,
          "Scarica l'app per Android",
          'Passi, notifiche e aggiornamenti dal telefono',
          () => mostraScaricaAppAndroid(context),
        ),
      // Nel browser la webapp si aggiorna da sola.
      if (!kIsWeb)
        _riga(
          Icons.system_update_outlined,
          'Aggiorna app',
          buildInstallata == 0 ? 'Cerca una versione nuova' : 'Versione installata: build $buildInstallata',
          () => mostraAggiornaApp(context),
        ),
    ];
    return Container(
      decoration: pannello(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < righe.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 56),
            righe[i],
          ],
        ],
      ),
    );
  }

  Widget _riga(IconData icona, String titolo, String sottotitolo, VoidCallback onTap) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
          child: Row(
            children: [
              Icon(icona, color: AppColors.accento, size: 22),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titolo, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(sottotitolo, style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: Colors.grey.shade600),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final corpo = _loading
        ? const Center(child: CircularProgressIndicator())
        : SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 0, label: Text('Dati'), icon: Icon(Icons.person_outline)),
                        ButtonSegment(value: 1, label: Text('Peso'), icon: Icon(Icons.monitor_weight_outlined)),
                      ],
                      selected: {_sezione},
                      onSelectionChanged: (s) => setState(() => _sezione = s.first),
                      style: SegmentedButton.styleFrom(
                        selectedBackgroundColor: AppColors.accento,
                        selectedForegroundColor: Colors.black,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  // Le due sezioni restano entrambe vive: cambiando scheda non
                  // perdi quello che stavi modificando.
                  Offstage(
                    offstage: _sezione != 0,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sezioneDati(),
                        const TitoloSezione('App', padding: EdgeInsets.only(top: 8, bottom: 10)),
                        const SceltaColore(),
                        const SizedBox(height: 12),
                        const InterruttoreTabella(),
                        const SizedBox(height: 12),
                        const CardPromemoria(),
                        const TitoloSezione('Account e dati', padding: EdgeInsets.only(top: 22, bottom: 10)),
                        _elencoAccount(),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                  Offstage(
                    offstage: _sezione != 1,
                    child: PesoScreen(incorporato: true, onCambiato: _ricaricaPeso),
                  ),
                ],
              ),
            ),
          );
    if (widget.incorporata) return corpo;
    return Scaffold(
      appBar: AppBar(title: const Text('Il mio profilo')),
      body: corpo,
    );
  }
}
