import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/abbonamento.dart';
import '../db/database_helper.dart';
import '../services/abbonamento_servizio.dart';
import '../theme/app_theme.dart';

const _mesi = ['gen', 'feb', 'mar', 'apr', 'mag', 'giu', 'lug', 'ago', 'set', 'ott', 'nov', 'dic'];
String _data(DateTime d) => '${d.day} ${_mesi[d.month - 1]} ${d.year}';
String _euro(double v) => '${v.toStringAsFixed(2).replaceAll('.', ',')} €';

/// Abbonamento della palestra: scadenza, ingressi e quanto ti costa ogni allenamento.
class AbbonamentoScreen extends StatefulWidget {
  const AbbonamentoScreen({super.key});

  @override
  State<AbbonamentoScreen> createState() => _AbbonamentoScreenState();
}

class _AbbonamentoScreenState extends State<AbbonamentoScreen> {
  bool _loading = true;
  bool _modifica = false;
  Abbonamento? _a;
  StatoAbbonamento? _stato;

  // Modulo
  bool _aIngressi = false;
  DateTime _inizio = DateTime.now();
  DateTime? _scadenza;
  final _costo = TextEditingController();
  final _ingressi = TextEditingController();

  @override
  void initState() {
    super.initState();
    _carica();
  }

  @override
  void dispose() {
    _costo.dispose();
    _ingressi.dispose();
    super.dispose();
  }

  Future<void> _carica() async {
    final a = await AbbonamentoServizio.carica();
    StatoAbbonamento? stato;
    if (a != null) stato = statoAbbonamento(a, await DatabaseHelper.instance.getGiorniPresenza());
    if (!mounted) return;
    setState(() {
      _a = a;
      _stato = stato;
      _modifica = a == null;
      _loading = false;
      if (a != null) _riempiModulo(a);
    });
  }

  void _riempiModulo(Abbonamento a) {
    _aIngressi = a.aIngressi;
    _inizio = a.inizio;
    _scadenza = a.scadenza;
    _costo.text = a.costo > 0 ? a.costo.toStringAsFixed(a.costo == a.costo.roundToDouble() ? 0 : 2) : '';
    _ingressi.text = a.ingressi > 0 ? '${a.ingressi}' : '';
  }

  Future<DateTime?> _scegliData(DateTime iniziale) => showDatePicker(
        context: context,
        initialDate: iniziale,
        firstDate: DateTime(2020),
        lastDate: DateTime(2035),
        helpText: 'Scegli la data',
        cancelText: 'Annulla',
        confirmText: 'OK',
      );

  void _durataRapida(int mesi) {
    setState(() => _scadenza = DateTime(_inizio.year, _inizio.month + mesi, _inizio.day - 1));
  }

  Future<void> _salva() async {
    final costo = double.tryParse(_costo.text.trim().replaceAll(',', '.')) ?? 0;
    final ingressi = int.tryParse(_ingressi.text.trim()) ?? 0;
    if (!_aIngressi && _scadenza == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Indica la data di scadenza')));
      return;
    }
    if (_aIngressi && ingressi <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Indica quanti ingressi hai')));
      return;
    }
    await AbbonamentoServizio.salva(Abbonamento(
      aIngressi: _aIngressi,
      inizio: _inizio,
      scadenza: _scadenza,
      costo: costo,
      ingressi: _aIngressi ? ingressi : 0,
    ));
    await _carica();
  }

  Future<void> _elimina() async {
    await AbbonamentoServizio.salva(null);
    _costo.clear();
    _ingressi.clear();
    _scadenza = null;
    _inizio = DateTime.now();
    await _carica();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Abbonamento palestra'),
        actions: [
          if (_a != null && !_modifica)
            IconButton(
              tooltip: 'Modifica',
              onPressed: () => setState(() => _modifica = true),
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                if (!_modifica && _a != null && _stato != null) _riepilogo(_a!, _stato!) else _modulo(),
              ],
            ),
    );
  }

  Widget _riepilogo(Abbonamento a, StatoAbbonamento s) {
    Widget cella(String valore, String etichetta) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: pannello(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(etichetta,
                    style: TextStyle(
                        color: Colors.grey.shade500, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                const SizedBox(height: 2),
                Text(valore, style: GoogleFonts.oswald(fontSize: 24, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        );
    final avviso = s.avviso;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (avviso != null)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.orange.shade400),
                const SizedBox(width: 10),
                Expanded(child: Text(avviso, style: const TextStyle(fontWeight: FontWeight.w700))),
              ],
            ),
          ),
        Text(a.aIngressi ? 'ABBONAMENTO A INGRESSI' : 'ABBONAMENTO A SCADENZA',
            style: GoogleFonts.oswald(fontSize: 22, fontWeight: FontWeight.w700)),
        Text(
          a.scadenza == null ? 'Dal ${_data(a.inizio)}' : 'Dal ${_data(a.inizio)} al ${_data(a.scadenza!)}',
          style: TextStyle(color: Colors.grey.shade500),
        ),
        const SizedBox(height: 14),
        Row(children: [
          cella('${s.allenamenti}', 'ALLENAMENTI FATTI'),
          const SizedBox(width: 10),
          if (s.ingressiRimasti != null)
            cella('${s.ingressiRimasti! < 0 ? 0 : s.ingressiRimasti}', 'INGRESSI RIMASTI')
          else
            cella(
              s.giorniRimasti == null ? '—' : (s.giorniRimasti! < 0 ? 'Scaduto' : '${s.giorniRimasti}'),
              'GIORNI ALLA SCADENZA',
            ),
        ]),
        if (s.costoPerAllenamento != null) ...[
          const SizedBox(height: 10),
          Row(children: [
            cella(_euro(s.costoPerAllenamento!), a.aIngressi ? 'COSTO A INGRESSO' : 'COSTO AD ALLENAMENTO'),
            const SizedBox(width: 10),
            cella(_euro(a.costo), 'PREZZO'),
          ]),
          if (!a.aIngressi)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Più ti alleni, meno ti costa ogni allenamento: il conto scende a ogni sessione.',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
              ),
            ),
        ],
        const SizedBox(height: 22),
        FilledButton.icon(
          onPressed: () => setState(() {
            _modifica = true;
            // Rinnovo: stesso tipo e prezzo, parte da domani della vecchia scadenza (o da oggi).
            final base = a.scadenza != null && a.scadenza!.isAfter(DateTime.now())
                ? a.scadenza!.add(const Duration(days: 1))
                : DateTime.now();
            final durata = a.scadenza?.difference(a.inizio);
            _inizio = base;
            _scadenza = durata == null ? null : base.add(durata);
          }),
          icon: const Icon(Icons.autorenew),
          label: const Text('Ho rinnovato'),
        ),
        TextButton(onPressed: _elimina, child: const Text('Togli abbonamento')),
      ],
    );
  }

  Widget _modulo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Tieni d\'occhio la scadenza e scopri quanto ti costa davvero ogni allenamento.',
            style: TextStyle(color: Colors.grey.shade500, height: 1.4)),
        const SizedBox(height: 16),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('A scadenza')),
            ButtonSegment(value: true, label: Text('A ingressi')),
          ],
          selected: {_aIngressi},
          onSelectionChanged: (v) => setState(() => _aIngressi = v.first),
        ),
        const SizedBox(height: 16),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event),
          title: const Text('Inizio'),
          trailing: Text(_data(_inizio), style: const TextStyle(fontWeight: FontWeight.w700)),
          onTap: () async {
            final d = await _scegliData(_inizio);
            if (d != null) setState(() => _inizio = d);
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_busy),
          title: Text(_aIngressi ? 'Scadenza (facoltativa)' : 'Scadenza'),
          trailing: Text(_scadenza == null ? 'Scegli' : _data(_scadenza!),
              style: TextStyle(fontWeight: FontWeight.w700, color: _scadenza == null ? AppColors.accento : null)),
          onTap: () async {
            final d = await _scegliData(_scadenza ?? _inizio.add(const Duration(days: 30)));
            if (d != null) setState(() => _scadenza = d);
          },
        ),
        if (!_aIngressi)
          Wrap(
            spacing: 8,
            children: [
              for (final (m, t) in [(1, '1 mese'), (3, '3 mesi'), (6, '6 mesi'), (12, '1 anno')])
                ActionChip(label: Text(t), onPressed: () => _durataRapida(m)),
            ],
          ),
        const SizedBox(height: 12),
        if (_aIngressi) ...[
          TextField(
            controller: _ingressi,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Numero di ingressi'),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _costo,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Prezzo (facoltativo)', suffixText: '€'),
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: _salva, child: const Text('Salva')),
        if (_a != null)
          TextButton(
            onPressed: () => setState(() {
              _modifica = false;
              _riempiModulo(_a!);
            }),
            child: const Text('Annulla'),
          ),
        const SizedBox(height: 8),
        Text('Ti avvisiamo 3 giorni prima della scadenza.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
      ],
    );
  }
}
