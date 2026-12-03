import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../salute/salute_servizio.dart';
import '../screens/passi_screen.dart';
import '../screens/salute_screen.dart';
import '../theme/app_theme.dart';

String formatPassi(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

/// Passi di oggi (telefono + orologio, via Health Connect) con gli ultimi 7 giorni.
/// Se Health Connect non è collegato mostra un invito, che si può chiudere.
class CardPassi extends StatefulWidget {
  const CardPassi({super.key});

  @override
  State<CardPassi> createState() => _CardPassiState();
}

class _CardPassiState extends State<CardPassi> with WidgetsBindingObserver {
  static const _chiaveInvitoChiuso = 'salute_invito_chiuso';
  final _s = SaluteServizio.istanza;
  bool _pronto = false;
  bool _collegato = false;
  bool _invitoChiuso = false;
  int _obiettivo = 8000;
  List<(DateTime, int)> _giorni = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _s.cambiato.addListener(_carica);
    _carica();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _s.cambiato.removeListener(_carica);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _carica();
  }

  Future<void> _carica() async {
    if (!_s.supportato) return;
    final prefs = await SharedPreferences.getInstance();
    final collegato = await _s.collegato();
    final obiettivo = await _s.obiettivoPassi();
    final giorni = collegato ? await _s.passiGiorni(7) : const <(DateTime, int)>[];
    if (collegato) {
      _s.importaPesi();
      _aggiornaRecord();
    }
    if (!mounted) return;
    setState(() {
      _pronto = true;
      _collegato = collegato;
      _invitoChiuso = prefs.getBool(_chiaveInvitoChiuso) ?? false;
      _obiettivo = obiettivo;
      _giorni = giorni;
    });
  }

  /// Una volta per ora: legge 30 giorni per i record delle medaglie (km nel mese, giorni di fila).
  static DateTime? _ultimoRecord;
  Future<void> _aggiornaRecord() async {
    final ora = DateTime.now();
    if (_ultimoRecord != null && ora.difference(_ultimoRecord!).inMinutes < 60) return;
    _ultimoRecord = ora;
    _s.aggiornaRecord(await _s.passiGiorni(30));
  }

  Future<void> _apri() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _collegato ? const PassiScreen() : const SaluteScreen()),
    );
    _carica();
  }

  Future<void> _chiudiInvito() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_chiaveInvitoChiuso, true);
    if (mounted) setState(() => _invitoChiuso = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_s.supportato || !_pronto) return const SizedBox.shrink();
    if (!_collegato) {
      if (_invitoChiuso) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
          decoration: pannello(context),
          child: Row(
            children: [
              Icon(Icons.directions_walk, color: AppColors.accento, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  onTap: _apri,
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Passi di telefono e orologio', style: TextStyle(fontWeight: FontWeight.w700)),
                      SizedBox(height: 2),
                      Text('Collega Health Connect: passi, peso dalla bilancia e allenamenti in un posto solo.',
                          style: TextStyle(fontSize: 12, height: 1.3)),
                    ],
                  ),
                ),
              ),
              TextButton(onPressed: _apri, child: const Text('Collega')),
              IconButton(
                tooltip: 'Nascondi',
                onPressed: _chiudiInvito,
                icon: Icon(Icons.close, size: 18, color: Colors.grey.shade500),
              ),
            ],
          ),
        ),
      );
    }

    final oggi = _giorni.isEmpty ? 0 : _giorni.last.$2;
    final progresso = _obiettivo <= 0 ? 0.0 : (oggi / _obiettivo).clamp(0.0, 1.0);
    final massimo = math.max(_obiettivo, _giorni.fold<int>(0, (m, g) => math.max(m, g.$2)));
    const lettere = ['L', 'M', 'M', 'G', 'V', 'S', 'D'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: InkWell(
        borderRadius: BorderRadius.circular(raggioPannello),
        onTap: _apri,
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          decoration: pannello(context),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.directions_walk, size: 18, color: AppColors.accento),
                        const SizedBox(width: 6),
                        Text('PASSI OGGI',
                            style: TextStyle(
                                color: Colors.grey.shade500,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                                letterSpacing: 1.3)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(formatPassi(oggi),
                        style: GoogleFonts.oswald(fontSize: 34, fontWeight: FontWeight.w700, height: 1.05)),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: progresso,
                        minHeight: 6,
                        color: AppColors.accento,
                        backgroundColor: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      oggi >= _obiettivo
                          ? 'Obiettivo di ${formatPassi(_obiettivo)} raggiunto 🎉'
                          : 'Mancano ${formatPassi(_obiettivo - oggi)} a ${formatPassi(_obiettivo)}',
                      style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              SizedBox(
                height: 78,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final (giorno, n) in _giorni)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2.5),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Container(
                              width: 9,
                              height: massimo <= 0 ? 2 : math.max(2, 58 * n / massimo).toDouble(),
                              decoration: BoxDecoration(
                                color: n >= _obiettivo
                                    ? AppColors.accento
                                    : AppColors.accento.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(lettere[giorno.weekday - 1],
                                style: TextStyle(color: Colors.grey.shade600, fontSize: 10)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
