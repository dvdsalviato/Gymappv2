import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../db/database_helper.dart';
import '../theme/app_theme.dart';

/// Le misure che si possono registrare (chiave nel database → nome).
const Map<String, String> tipiMisura = {
  'vita': 'Vita',
  'fianchi': 'Fianchi',
  'petto': 'Petto',
  'spalle': 'Spalle',
  'braccio': 'Braccio',
  'coscia': 'Coscia',
  'polpaccio': 'Polpaccio',
  'grasso': 'Massa grassa',
};

String unitaMisura(String tipo) => tipo == 'grasso' ? '%' : 'cm';

/// Per vita, fianchi e massa grassa scendere è un buon segno; per il resto salire.
bool menoEMeglio(String tipo) => tipo == 'vita' || tipo == 'fianchi' || tipo == 'grasso';

String _fmt(double v) => (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1)).replaceAll('.', ',');

const _mesi = ['gen', 'feb', 'mar', 'apr', 'mag', 'giu', 'lug', 'ago', 'set', 'ott', 'nov', 'dic'];
String _data(DateTime d) => '${d.day} ${_mesi[d.month - 1]} ${d.year}';

/// Misure e foto del corpo: il cambiamento che la bilancia non vede.
class CorpoScreen extends StatefulWidget {
  const CorpoScreen({super.key});

  @override
  State<CorpoScreen> createState() => _CorpoScreenState();
}

class _CorpoScreenState extends State<CorpoScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _foto = [];

  /// tipo → registrazioni in ordine di data.
  Map<String, List<({int id, double valore, DateTime data})>> _misure = {};

  @override
  void initState() {
    super.initState();
    _carica();
  }

  Future<void> _carica() async {
    final db = DatabaseHelper.instance;
    final foto = await db.getFotoProgressi();
    final righe = await db.getMisure();
    final misure = <String, List<({int id, double valore, DateTime data})>>{};
    for (final r in righe) {
      final data = DateTime.tryParse('${r['data']}');
      if (data == null) continue;
      misure.putIfAbsent('${r['tipo']}', () => []).add(
            (id: (r['id'] as num).toInt(), valore: (r['valore'] as num).toDouble(), data: data),
          );
    }
    if (!mounted) return;
    setState(() {
      _foto = foto;
      _misure = misure;
      _loading = false;
    });
  }

  void _avviso(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  // ---- FOTO ----

  Future<void> _aggiungiFoto() async {
    final risultato = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (risultato == null || risultato.files.isEmpty) return;
    final dati = risultato.files.single.bytes;
    if (dati == null || dati.isEmpty) {
      _avviso('Non riesco a leggere la foto: riprova');
      return;
    }
    if (dati.length > 15 * 1024 * 1024) {
      _avviso('Foto troppo grande (massimo 15 MB)');
      return;
    }
    await DatabaseHelper.instance.insertFoto(dati, DateTime.now());
    await _carica();
    _avviso('Foto salvata. Resta solo su questo dispositivo.');
  }

  Future<void> _apriFoto(Map<String, dynamic> f) async {
    final id = (f['id'] as num).toInt();
    final dati = await DatabaseHelper.instance.getDatiFoto(id);
    if (dati == null || !mounted) return;
    final elimina = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _FotoIntera(dati: dati, titolo: _data(DateTime.parse('${f['data']}'))),
      ),
    );
    if (elimina == true) {
      await DatabaseHelper.instance.deleteFoto(id);
      await _carica();
    }
  }

  Future<void> _confronta() async {
    if (_foto.length < 2) return;
    // Di base: la più vecchia contro la più recente.
    var prima = _foto.last;
    var dopo = _foto.first;
    final db = DatabaseHelper.instance;
    final datiPrima = await db.getDatiFoto((prima['id'] as num).toInt());
    final datiDopo = await db.getDatiFoto((dopo['id'] as num).toInt());
    if (datiPrima == null || datiDopo == null || !mounted) return;
    final dPrima = DateTime.parse('${prima['data']}');
    final dDopo = DateTime.parse('${dopo['data']}');
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _Confronto(
          prima: datiPrima,
          dopo: datiDopo,
          dataPrima: dPrima,
          dataDopo: dDopo,
        ),
      ),
    );
  }

  Widget _cardFoto() {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: pannello(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TitoloSezione(
            'Foto progressi',
            padding: EdgeInsets.zero,
            azione: _foto.length >= 2
                ? TextButton.icon(
                    onPressed: _confronta,
                    icon: const Icon(Icons.compare, size: 18),
                    label: const Text('Prima / dopo'),
                  )
                : null,
          ),
          const SizedBox(height: 4),
          Text(
            'Stessa luce, stessa posa, ogni 2-4 settimane. Le foto restano solo su questo dispositivo.',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12, height: 1.3),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 132,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _aggiungiFoto,
                  child: Container(
                    width: 96,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.accento.withValues(alpha: 0.5)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_a_photo_outlined, color: AppColors.accento),
                        const SizedBox(height: 6),
                        Text('Aggiungi', style: TextStyle(color: AppColors.accento, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
                for (final f in _foto) ...[
                  const SizedBox(width: 10),
                  _Miniatura(foto: f, onTap: () => _apriFoto(f)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---- MISURE ----

  Future<void> _registraMisure() async {
    final controller = {for (final t in tipiMisura.keys) t: TextEditingController()};
    final valori = await showModalBottomSheet<Map<String, double>>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('REGISTRA MISURE', style: GoogleFonts.oswald(fontSize: 22, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('Compila solo quelle che vuoi. Misura sempre a riposo, al mattino.',
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                const SizedBox(height: 12),
                for (final e in tipiMisura.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextField(
                      controller: controller[e.key],
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: e.value,
                        suffixText: unitaMisura(e.key),
                        hintText: _misure[e.key]?.isNotEmpty == true
                            ? 'ultima: ${_fmt(_misure[e.key]!.last.valore)}'
                            : null,
                        isDense: true,
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                FilledButton(
                  onPressed: () {
                    final risultato = <String, double>{};
                    controller.forEach((tipo, c) {
                      final v = double.tryParse(c.text.trim().replaceAll(',', '.'));
                      if (v != null && v > 0 && v < 400) risultato[tipo] = v;
                    });
                    Navigator.pop(ctx, risultato);
                  },
                  child: const Text('Salva'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    for (final c in controller.values) {
      c.dispose();
    }
    if (valori == null || valori.isEmpty) return;
    await DatabaseHelper.instance.insertMisure(valori, DateTime.now());
    await _carica();
  }

  Widget _cardMisure() {
    final tipi = tipiMisura.keys.where((t) => _misure[t]?.isNotEmpty == true).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: pannello(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const TitoloSezione('Misure', padding: EdgeInsets.zero),
          const SizedBox(height: 4),
          Text(
            'Il confronto è con la prima misura registrata. Si sincronizzano con il tuo account.',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12, height: 1.3),
          ),
          const SizedBox(height: 10),
          if (tipi.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Nessuna misura ancora. Basta un metro da sarta.',
                  style: TextStyle(color: Colors.grey.shade500)),
            ),
          for (final t in tipi) _rigaMisura(t),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _registraMisure,
            icon: const Icon(Icons.straighten),
            label: const Text('Registra misure'),
          ),
        ],
      ),
    );
  }

  Widget _rigaMisura(String tipo) {
    final lista = _misure[tipo]!;
    final ultima = lista.last.valore;
    final delta = ultima - lista.first.valore;
    final buono = menoEMeglio(tipo) ? delta < 0 : delta > 0;
    final colore = delta.abs() < 0.05 ? Colors.grey.shade500 : (buono ? AppColors.accento : Colors.orange.shade400);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _dettaglioMisura(tipo),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Expanded(child: Text(tipiMisura[tipo]!, style: const TextStyle(fontWeight: FontWeight.w600))),
            if (lista.length > 1)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Text(
                  '${delta > 0 ? '+' : delta < 0 ? '−' : ''}${_fmt(delta.abs())} ${unitaMisura(tipo)}',
                  style: TextStyle(color: colore, fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
            Text('${_fmt(ultima)} ${unitaMisura(tipo)}',
                style: GoogleFonts.oswald(fontSize: 18, fontWeight: FontWeight.w700)),
            Icon(Icons.chevron_right, color: Colors.grey.shade500, size: 20),
          ],
        ),
      ),
    );
  }

  Future<void> _dettaglioMisura(String tipo) async {
    final lista = _misure[tipo]!;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            children: [
              Text(tipiMisura[tipo]!.toUpperCase(),
                  style: GoogleFonts.oswald(fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              if (lista.length >= 2) _grafico(lista),
              const SizedBox(height: 10),
              for (final m in lista.reversed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text('${_fmt(m.valore)} ${unitaMisura(tipo)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(_data(m.data)),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      await DatabaseHelper.instance.deleteMisura(m.id);
                      if (ctx.mounted) Navigator.pop(ctx);
                      await _carica();
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _grafico(List<({int id, double valore, DateTime data})> lista) {
    final valori = lista.map((m) => m.valore).toList();
    final minV = valori.reduce((a, b) => a < b ? a : b);
    final maxV = valori.reduce((a, b) => a > b ? a : b);
    return SizedBox(
      height: 180,
      child: LineChart(
        LineChartData(
          minY: (minV - 1).floorToDouble(),
          maxY: (maxV + 1).ceilToDouble(),
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          lineTouchData: const LineTouchData(enabled: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 34,
                getTitlesWidget: (v, meta) =>
                    Text(v.toStringAsFixed(0), style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
              ),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [for (var i = 0; i < lista.length; i++) FlSpot(i.toDouble(), lista[i].valore)],
              isCurved: true,
              color: AppColors.accento,
              barWidth: 3,
              belowBarData: BarAreaData(show: true, color: AppColors.accento.withValues(alpha: 0.12)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Misure e foto')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [_cardFoto(), _cardMisure()],
            ),
    );
  }
}

class _Miniatura extends StatefulWidget {
  final Map<String, dynamic> foto;
  final VoidCallback onTap;
  const _Miniatura({required this.foto, required this.onTap});

  @override
  State<_Miniatura> createState() => _MiniaturaState();
}

class _MiniaturaState extends State<_Miniatura> {
  Uint8List? _dati;

  @override
  void initState() {
    super.initState();
    DatabaseHelper.instance.getDatiFoto((widget.foto['id'] as num).toInt()).then((d) {
      if (mounted) setState(() => _dati = d);
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = DateTime.tryParse('${widget.foto['data']}');
    return GestureDetector(
      onTap: widget.onTap,
      child: SizedBox(
        width: 96,
        child: Column(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _dati == null
                    ? Container(color: Colors.white10)
                    : Image.memory(_dati!, fit: BoxFit.cover, width: 96, cacheWidth: 240),
              ),
            ),
            const SizedBox(height: 4),
            Text(data == null ? '' : '${data.day} ${_mesi[data.month - 1]}',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

class _FotoIntera extends StatelessWidget {
  final Uint8List dati;
  final String titolo;
  const _FotoIntera({required this.dati, required this.titolo});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(titolo),
        actions: [
          IconButton(
            tooltip: 'Elimina',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Eliminare questa foto?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annulla')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Elimina')),
                  ],
                ),
              );
              if (ok == true && context.mounted) Navigator.pop(context, true);
            },
          ),
        ],
      ),
      body: Center(child: InteractiveViewer(child: Image.memory(dati))),
    );
  }
}

class _Confronto extends StatelessWidget {
  final Uint8List prima;
  final Uint8List dopo;
  final DateTime dataPrima;
  final DateTime dataDopo;
  const _Confronto({required this.prima, required this.dopo, required this.dataPrima, required this.dataDopo});

  @override
  Widget build(BuildContext context) {
    final giorni = dataDopo.difference(dataPrima).inDays;
    Widget lato(Uint8List d, String etichetta, DateTime data) => Expanded(
          child: Column(
            children: [
              Text(etichetta, style: GoogleFonts.oswald(fontSize: 18, fontWeight: FontWeight.w700)),
              Text(_data(data), style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
              const SizedBox(height: 8),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(d, fit: BoxFit.cover, width: double.infinity),
                ),
              ),
            ],
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(giorni > 0 ? '$giorni giorni di lavoro' : 'Prima / dopo')),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        child: Row(
          children: [
            lato(prima, 'PRIMA', dataPrima),
            const SizedBox(width: 10),
            lato(dopo, 'DOPO', dataDopo),
          ],
        ),
      ),
    );
  }
}
