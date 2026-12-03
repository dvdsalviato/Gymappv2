import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:vibration/vibration.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../data/stretching.dart';
import '../theme/app_theme.dart';

/// Stretching guidato: un allungamento alla volta, con il timer e il cambio lato.
class StretchingScreen extends StatefulWidget {
  /// Id dei muscoli lavorati, dal più allenato.
  final List<String> muscoli;
  const StretchingScreen({super.key, required this.muscoli});

  @override
  State<StretchingScreen> createState() => _StretchingScreenState();
}

class _StretchingScreenState extends State<StretchingScreen> {
  late final List<Allungamento> _routine = routineStretching(widget.muscoli);
  int _indice = 0;
  int _rimasti = 0;
  bool _secondoLato = false;
  bool _inPausa = false;
  bool _finito = false;
  Timer? _timer;

  Allungamento get _corrente => _routine[_indice];

  @override
  void initState() {
    super.initState();
    try {
      WakelockPlus.enable();
    } catch (_) {}
    _avvia();
  }

  @override
  void dispose() {
    _timer?.cancel();
    try {
      WakelockPlus.disable();
    } catch (_) {}
    super.dispose();
  }

  void _vibra() {
    if (kIsWeb) return;
    try {
      Vibration.vibrate(duration: 300);
    } catch (_) {}
  }

  void _avvia() {
    _timer?.cancel();
    setState(() => _rimasti = _corrente.secondi);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_inPausa || !mounted) return;
      if (_rimasti > 1) {
        setState(() => _rimasti--);
        return;
      }
      _vibra();
      if (_corrente.perLato && !_secondoLato) {
        setState(() {
          _secondoLato = true;
          _rimasti = _corrente.secondi;
        });
        return;
      }
      _prossimo();
    });
  }

  void _prossimo() {
    _timer?.cancel();
    if (_indice >= _routine.length - 1) {
      setState(() => _finito = true);
      return;
    }
    setState(() {
      _indice++;
      _secondoLato = false;
    });
    _avvia();
  }

  void _precedente() {
    if (_indice == 0) return;
    setState(() {
      _indice--;
      _secondoLato = false;
    });
    _avvia();
  }

  int get _secondiTotali => _routine.fold(0, (t, a) => t + a.durataTotale);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Stretching')),
      body: SafeArea(child: _finito ? _fine() : _esercizio()),
    );
  }

  Widget _fine() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.self_improvement, size: 72, color: AppColors.accento),
            const SizedBox(height: 14),
            Text('FATTO!', style: GoogleFonts.oswald(fontSize: 34, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('${(_secondiTotali / 60).round()} minuti di stretching. I muscoli ringraziano.',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade500)),
            const SizedBox(height: 24),
            FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Chiudi')),
          ],
        ),
      ),
    );
  }

  Widget _esercizio() {
    final a = _corrente;
    final progresso = a.secondi <= 0 ? 0.0 : 1 - _rimasti / a.secondi;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        children: [
          Row(
            children: [
              Text('${_indice + 1} di ${_routine.length}',
                  style: TextStyle(color: Colors.grey.shade500, fontWeight: FontWeight.w700)),
              const Spacer(),
              Text('circa ${(_secondiTotali / 60).round()} min',
                  style: TextStyle(color: Colors.grey.shade500)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: (_indice + (a.perLato && _secondoLato ? 0.5 : 0)) / _routine.length,
              minHeight: 5,
              color: AppColors.accento,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
            ),
          ),
          const Spacer(),
          Text(a.nome.toUpperCase(),
              textAlign: TextAlign.center, style: GoogleFonts.oswald(fontSize: 30, fontWeight: FontWeight.w700)),
          if (a.perLato) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.accento.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(_secondoLato ? 'LATO SINISTRO' : 'LATO DESTRO',
                  style: TextStyle(color: AppColors.accento, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
            ),
          ],
          const SizedBox(height: 14),
          Text(a.come,
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.45)),
          const SizedBox(height: 28),
          SizedBox(
            width: 170,
            height: 170,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: progresso,
                    strokeWidth: 10,
                    strokeCap: StrokeCap.round,
                    color: AppColors.accento,
                    backgroundColor: Colors.white.withValues(alpha: 0.07),
                  ),
                ),
                Text('$_rimasti', style: GoogleFonts.oswald(fontSize: 56, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text('Respira lento, senza molleggiare.', style: TextStyle(color: Colors.grey.shade500)),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                iconSize: 34,
                onPressed: _indice == 0 ? null : _precedente,
                icon: const Icon(Icons.skip_previous),
              ),
              const SizedBox(width: 16),
              IconButton.filled(
                iconSize: 40,
                onPressed: () => setState(() => _inPausa = !_inPausa),
                icon: Icon(_inPausa ? Icons.play_arrow : Icons.pause),
              ),
              const SizedBox(width: 16),
              IconButton(iconSize: 34, onPressed: _prossimo, icon: const Icon(Icons.skip_next)),
            ],
          ),
        ],
      ),
    );
  }
}
