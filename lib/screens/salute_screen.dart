import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../salute/salute_servizio.dart';
import '../theme/app_theme.dart';
import '../widgets/card_passi.dart';

/// Collegamento con Health Connect: passi, peso dalla bilancia, allenamenti.
class SaluteScreen extends StatefulWidget {
  const SaluteScreen({super.key});

  @override
  State<SaluteScreen> createState() => _SaluteScreenState();
}

class _SaluteScreenState extends State<SaluteScreen> {
  final _s = SaluteServizio.istanza;
  bool _loading = true;
  bool _disponibile = false;
  bool _daInstallare = false;
  bool _collegato = false;
  bool _importaPeso = true;
  bool _scriviAllenamenti = true;
  int _obiettivo = 8000;
  bool _occupato = false;

  @override
  void initState() {
    super.initState();
    _carica();
  }

  Future<void> _carica() async {
    final disponibile = await _s.disponibile();
    final daInstallare = disponibile ? false : await _s.daInstallare();
    final collegato = await _s.collegato();
    final peso = await _s.opzione(SaluteServizio.chiaveImportaPeso);
    final allenamenti = await _s.opzione(SaluteServizio.chiaveScriviAllenamenti);
    final obiettivo = await _s.obiettivoPassi();
    if (!mounted) return;
    setState(() {
      _disponibile = disponibile;
      _daInstallare = daInstallare;
      _collegato = collegato;
      _importaPeso = peso;
      _scriviAllenamenti = allenamenti;
      _obiettivo = obiettivo;
      _loading = false;
    });
  }

  Future<void> _collega() async {
    setState(() => _occupato = true);
    final ok = await _s.collega();
    if (!mounted) return;
    setState(() => _occupato = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? 'Collegato! I passi arrivano da telefono e orologio.'
          : 'Permessi non concessi: serve almeno quello dei passi.'),
    ));
    await _carica();
  }

  Future<void> _installa() async {
    await _s.installa();
  }

  Widget _riga(IconData icona, String titolo, String testo) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icona, color: AppColors.accento, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titolo, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(testo, style: TextStyle(color: Colors.grey.shade500, fontSize: 13, height: 1.3)),
                ],
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Health Connect')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                if (_collegato) ...[
                  const CardPassi(),
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                    decoration: pannello(context),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('OBIETTIVO PASSI',
                            style: TextStyle(
                                color: Colors.grey.shade500,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                                letterSpacing: 1.3)),
                        Text(formatPassi(_obiettivo),
                            style: GoogleFonts.oswald(fontSize: 28, fontWeight: FontWeight.w700)),
                        Slider(
                          value: _obiettivo.toDouble(),
                          min: 3000,
                          max: 20000,
                          divisions: 34,
                          label: formatPassi(_obiettivo),
                          onChanged: (v) => setState(() => _obiettivo = v.round()),
                          onChangeEnd: (v) => _s.impostaObiettivoPassi(v.round()),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: pannello(context),
                    child: Column(
                      children: [
                        SwitchListTile(
                          value: _importaPeso,
                          title: const Text('Peso dalla bilancia'),
                          subtitle: const Text('Le pesate della bilancia smart entrano da sole nel tuo peso'),
                          onChanged: (v) async {
                            setState(() => _importaPeso = v);
                            await _s.impostaOpzione(SaluteServizio.chiaveImportaPeso, v);
                            if (v) await _s.importaPesi();
                          },
                        ),
                        SwitchListTile(
                          value: _scriviAllenamenti,
                          title: const Text('Salva gli allenamenti'),
                          subtitle: const Text('Ogni allenamento finito compare anche in Health Connect, '
                              'Google Fit, Samsung Health…'),
                          onChanged: (v) async {
                            setState(() => _scriviAllenamenti = v);
                            await _s.impostaOpzione(SaluteServizio.chiaveScriviAllenamenti, v);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Passi dell\'orologio: arrivano se l\'app dell\'orologio (Samsung Health, Fitbit, '
                    'Google Fit, Garmin…) è collegata a Health Connect. Si controlla dalle impostazioni '
                    'di Health Connect sul telefono.',
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 12, height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () async {
                      await _s.scollega();
                      await _carica();
                    },
                    child: const Text('Scollega Health Connect'),
                  ),
                ] else ...[
                  Text('UN POSTO SOLO PER TUTTO',
                      style: GoogleFonts.oswald(fontSize: 26, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(
                    'Health Connect è l\'archivio salute di Android: Gymapp ci legge e ci scrive con il tuo permesso.',
                    style: TextStyle(color: Colors.grey.shade500, height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  _riga(Icons.directions_walk, 'Passi di telefono e orologio',
                      'Il contapassi del telefono e quello dell\'orologio, senza contarli due volte.'),
                  _riga(Icons.monitor_weight_outlined, 'Peso dalla bilancia smart',
                      'Le pesate arrivano da sole nel grafico del peso.'),
                  _riga(Icons.fitness_center, 'Allenamenti salvati',
                      'Ogni allenamento di Gymapp compare anche nelle altre app di salute.'),
                  const SizedBox(height: 10),
                  if (_disponibile)
                    FilledButton.icon(
                      onPressed: _occupato ? null : _collega,
                      icon: const Icon(Icons.link),
                      label: const Text('Collega Health Connect'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                    )
                  else if (_daInstallare)
                    FilledButton.icon(
                      onPressed: _installa,
                      icon: const Icon(Icons.download),
                      label: const Text('Installa Health Connect'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                    )
                  else
                    Text('Health Connect non è disponibile su questo dispositivo.',
                        style: TextStyle(color: Colors.grey.shade500)),
                ],
              ],
            ),
    );
  }
}
