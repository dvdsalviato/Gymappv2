import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:vibration/vibration.dart';

import '../theme/app_theme.dart';
import '../widgets/riscaldamento.dart' show dischiPerLato;
import 'progressi_screen.dart' show massimaleStimato;

/// Piccoli strumenti da palestra: dischi da caricare, massimale stimato e
/// timer libero per il recupero.
class StrumentiScreen extends StatelessWidget {
  const StrumentiScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Strumenti'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.album_outlined), text: 'Dischi'),
              Tab(icon: Icon(Icons.trending_up), text: 'Massimale'),
              Tab(icon: Icon(Icons.timer_outlined), text: 'Timer'),
            ],
          ),
        ),
        body: const TabBarView(children: [_Dischi(), _Massimale(), _Timer()]),
      ),
    );
  }
}

String _kg(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '').replaceAll('.', ',');

/// Valore con − e + (tieni premuto il numero per scriverlo).
class _Passo extends StatelessWidget {
  final String etichetta;
  final double valore;
  final double passo;
  final double minimo;
  final String unita;
  final ValueChanged<double> cambia;

  const _Passo({
    required this.etichetta,
    required this.valore,
    required this.passo,
    required this.cambia,
    this.minimo = 0,
    this.unita = '',
  });

  Future<void> _scrivi(BuildContext context) async {
    final ctrl = TextEditingController(text: _kg(valore));
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(etichetta),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(suffixText: unita),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annulla')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, double.tryParse(ctrl.text.replaceAll(',', '.'))),
            child: const Text('Ok'),
          ),
        ],
      ),
    );
    if (v != null && v >= minimo) cambia(v);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: pannello(context),
      child: Column(
        children: [
          Text(etichetta, style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
          Row(
            children: [
              IconButton(
                onPressed: valore - passo >= minimo ? () => cambia(valore - passo) : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: () => _scrivi(context),
                  child: Text(
                    '${_kg(valore)}$unita',
                    textAlign: TextAlign.center,
                    style: fontTitolo(fontSize: 30, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              IconButton(onPressed: () => cambia(valore + passo), icon: const Icon(Icons.add_circle_outline)),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Dischi
// ---------------------------------------------------------------------------

class _Dischi extends StatefulWidget {
  const _Dischi();

  @override
  State<_Dischi> createState() => _DischiState();
}

class _DischiState extends State<_Dischi> {
  double _totale = 60;
  double _bilanciere = 20;

  static final _colori = <double, Color>{
    25.0: Color(0xFFE5484D),
    20.0: Color(0xFF3E7BFA),
    15.0: Color(0xFFF5C451),
    10.0: Color(0xFF46A758),
    5.0: Color(0xFFECEDEE),
    2.5: Color(0xFF8B8D98),
    1.25: Color(0xFF6E6F78),
  };

  @override
  Widget build(BuildContext context) {
    final (dischi, manca) = dischiPerLato(_totale, _bilanciere);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _Passo(
          etichetta: 'Peso totale',
          valore: _totale,
          passo: 2.5,
          minimo: 0,
          unita: ' kg',
          cambia: (v) => setState(() => _totale = v),
        ),
        const SizedBox(height: 14),
        Text('Bilanciere', style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            for (final b in const [20.0, 15.0, 10.0, 0.0])
              ChoiceChip(
                label: Text(b == 0 ? 'Nessuno' : '${_kg(b)} kg'),
                selected: _bilanciere == b,
                onSelected: (_) => setState(() => _bilanciere = b),
              ),
          ],
        ),
        const SizedBox(height: 22),
        Text('PER OGNI LATO', style: TextStyle(color: AppColors.accento, fontWeight: FontWeight.w700, letterSpacing: 1.2, fontSize: 12)),
        const SizedBox(height: 10),
        if (_totale <= _bilanciere)
          Text('Basta il bilanciere.', style: TextStyle(color: Colors.grey.shade400))
        else ...[
          // Il bilanciere visto di lato, con i dischi in ordine di carico.
          SizedBox(
            height: 130,
            child: Row(
              children: [
                Container(width: 40, height: 14, color: Colors.grey.shade600),
                Container(width: 10, height: 40, color: Colors.grey.shade500),
                for (final d in dischi)
                  Container(
                    width: 16 + d * 0.6,
                    height: 40 + d * 3.4,
                    margin: const EdgeInsets.only(left: 2),
                    decoration: BoxDecoration(color: _colori[d] ?? Colors.grey, borderRadius: BorderRadius.circular(4)),
                  ),
                Expanded(child: Container(height: 14, color: Colors.grey.shade700)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in _raggruppa(dischi).entries)
                Chip(
                  avatar: CircleAvatar(backgroundColor: _colori[e.key] ?? Colors.grey, radius: 8),
                  label: Text('${e.value} × ${_kg(e.key)} kg'),
                ),
            ],
          ),
          if (manca > 0) ...[
            const SizedBox(height: 10),
            Text('Con i dischi standard arrivi a ${_kg(_totale - manca)} kg (mancano ${_kg(manca)} kg).',
                style: TextStyle(color: Colors.orange.shade300)),
          ],
        ],
      ],
    );
  }

  Map<double, int> _raggruppa(List<double> dischi) {
    final m = <double, int>{};
    for (final d in dischi) {
      m[d] = (m[d] ?? 0) + 1;
    }
    return m;
  }
}

// ---------------------------------------------------------------------------
// Massimale
// ---------------------------------------------------------------------------

class _Massimale extends StatefulWidget {
  const _Massimale();

  @override
  State<_Massimale> createState() => _MassimaleState();
}

class _MassimaleState extends State<_Massimale> {
  double _carico = 60;
  double _rep = 8;

  /// Ripetizioni indicative per ogni percentuale del massimale.
  static const _tabella = [(100, 1), (95, 2), (90, 4), (85, 6), (80, 8), (75, 10), (70, 12), (65, 15), (60, 18)];

  @override
  Widget build(BuildContext context) {
    final max = massimaleStimato(_carico, _rep.round());
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            Expanded(
              child: _Passo(
                etichetta: 'Carico',
                valore: _carico,
                passo: 2.5,
                unita: ' kg',
                cambia: (v) => setState(() => _carico = v),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Passo(
                etichetta: 'Ripetizioni',
                valore: _rep,
                passo: 1,
                minimo: 1,
                cambia: (v) => setState(() => _rep = v.roundToDouble().clamp(1, 30)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: pannelloEvidenza(context),
          child: Column(
            children: [
              Text('MASSIMALE STIMATO', style: TextStyle(color: AppColors.accento, fontWeight: FontWeight.w700, letterSpacing: 1.2, fontSize: 12)),
              const SizedBox(height: 4),
              Text('${_kg((max * 2).round() / 2)} kg', style: fontTitolo(fontSize: 44, fontWeight: FontWeight.w700)),
              Text('Il peso che alzeresti per 1 ripetizione', style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
            ],
          ),
        ),
        const SizedBox(height: 18),
        for (final (perc, rep) in _tabella)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                SizedBox(width: 56, child: Text('$perc%', style: const TextStyle(fontWeight: FontWeight.w700))),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: perc / 100,
                      minHeight: 8,
                      color: tintaAccento(perc / 100),
                      backgroundColor: Colors.white10,
                    ),
                  ),
                ),
                SizedBox(width: 90, child: Text('${_kg(perc == 100 ? (max * 2).round() / 2 : (max * perc / 100 / 2.5).round() * 2.5)} kg', textAlign: TextAlign.right)),
                SizedBox(width: 60, child: Text('~$rep rep', textAlign: TextAlign.right, style: TextStyle(color: Colors.grey.shade500, fontSize: 12))),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Text('Stima con la formula di Epley: più ripetizioni fai, meno è precisa (sopra le 12 prendila come indicazione).',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Timer
// ---------------------------------------------------------------------------

class _Timer extends StatefulWidget {
  const _Timer();

  @override
  State<_Timer> createState() => _TimerState();
}

class _TimerState extends State<_Timer> with AutomaticKeepAliveClientMixin {
  int _totale = 90;
  DateTime? _fine;
  int _rimastiInPausa = 90;
  Timer? _tick;

  @override
  bool get wantKeepAlive => true;

  int get _rimasti {
    final f = _fine;
    if (f == null) return _rimastiInPausa;
    final r = f.difference(DateTime.now()).inMilliseconds;
    return r <= 0 ? 0 : (r / 1000).ceil();
  }

  void _scegli(int s) {
    _tick?.cancel();
    setState(() {
      _totale = s;
      _fine = null;
      _rimastiInPausa = s;
    });
  }

  void _avvia() {
    _fine = DateTime.now().add(Duration(seconds: _rimastiInPausa <= 0 ? _totale : _rimastiInPausa));
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      if (_rimasti <= 0) {
        _tick?.cancel();
        setState(() {
          _fine = null;
          _rimastiInPausa = 0;
        });
        if (!kIsWeb) {
          Vibration.hasVibrator().then((ok) {
            if (ok == true) Vibration.vibrate(pattern: const [0, 400, 200, 400, 200, 600]);
          });
        }
      } else {
        setState(() {});
      }
    });
    setState(() {});
  }

  void _pausa() {
    _rimastiInPausa = _rimasti;
    _fine = null;
    _tick?.cancel();
    setState(() {});
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final r = _rimasti;
    final inCorso = _fine != null;
    final testo = '${r ~/ 60}:${(r % 60).toString().padLeft(2, '0')}';
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final s in const [30, 60, 90, 120, 180, 240])
              ChoiceChip(
                label: Text(s < 60 ? '$s s' : '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}'),
                selected: _totale == s,
                onSelected: (_) => _scegli(s),
              ),
          ],
        ),
        const SizedBox(height: 30),
        Center(
          child: SizedBox(
            width: 230,
            height: 230,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: _totale == 0 ? 0 : r / _totale,
                    strokeWidth: 10,
                    color: AppColors.accento,
                    backgroundColor: Colors.white10,
                  ),
                ),
                Text(r == 0 ? 'Vai!' : testo, style: fontTitolo(fontSize: 56, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 30),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _scegli(_totale),
                icon: const Icon(Icons.restart_alt),
                label: const Text('Azzera'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: inCorso ? _pausa : _avvia,
                icon: Icon(inCorso ? Icons.pause : Icons.play_arrow),
                label: Text(inCorso ? 'Pausa' : (r == 0 ? 'Ancora' : 'Avvia')),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text('Per il recupero tra le serie, fuori da un allenamento guidato. Vibra quando finisce.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
      ],
    );
  }
}
