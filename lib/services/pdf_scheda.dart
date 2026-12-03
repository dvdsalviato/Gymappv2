import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../data/piano_carichi.dart';
import '../data/progressione.dart' show formatKg;
import '../data/tempo.dart';
import '../models/esercizio.dart';

const _mesi = ['gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno', 'luglio', 'agosto', 'settembre',
  'ottobre', 'novembre', 'dicembre'];

/// Scheda in PDF (A4): esercizi, serie, recuperi, carico di oggi e quattro
/// colonne vuote per scrivere i carichi delle prossime settimane.
Future<Uint8List> creaPdfScheda(String nome, List<Esercizio> esercizi, Map<int, PianoEsercizio> piani) async {
  final normale = pw.Font.ttf(await rootBundle.load('assets/google_fonts/Barlow-Regular.ttf'));
  final grassetto = pw.Font.ttf(await rootBundle.load('assets/google_fonts/Barlow-Bold.ttf'));
  final titolo = pw.Font.ttf(await rootBundle.load('assets/google_fonts/Oswald-Bold.ttf'));
  final verde = PdfColor.fromInt(0xFF5B8C13);
  final grigio = PdfColor.fromInt(0xFF6B6B6B);
  final oggi = DateTime.now();

  String serieRep(Esercizio e) {
    if (e.aTempo) return '${e.serieTotali} × ${formattaDurata(e.repTarget)}';
    return '${e.serieTotali} × ${e.repTarget}';
  }

  String carico(Esercizio e) {
    final p = piani[e.id];
    if (e.aTempo || p == null || p.carico <= 0) return '';
    return '${formatKg(p.carico)} kg';
  }

  pw.Widget cella(String testo, {bool bold = false, PdfColor? colore, pw.TextAlign allinea = pw.TextAlign.left}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        child: pw.Text(testo,
            textAlign: allinea,
            style: pw.TextStyle(font: bold ? grassetto : normale, fontSize: 10, color: colore)),
      );

  final doc = pw.Document(title: nome, author: 'Gymapp');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 36),
      theme: pw.ThemeData.withFont(base: normale, bold: grassetto),
      footer: (ctx) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('Creata con Gymapp · gymapp27.web.app', style: pw.TextStyle(fontSize: 8, color: grigio)),
          pw.Text('${ctx.pageNumber}/${ctx.pagesCount}', style: pw.TextStyle(fontSize: 8, color: grigio)),
        ],
      ),
      build: (ctx) => [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(
              child: pw.Text(nome.toUpperCase(), style: pw.TextStyle(font: titolo, fontSize: 26)),
            ),
            pw.Text('GYMAPP', style: pw.TextStyle(font: titolo, fontSize: 14, color: verde, letterSpacing: 2)),
          ],
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          '${esercizi.length} esercizi · ${oggi.day} ${_mesi[oggi.month - 1]} ${oggi.year}',
          style: pw.TextStyle(fontSize: 10, color: grigio),
        ),
        pw.SizedBox(height: 14),
        pw.Table(
          border: pw.TableBorder(
            horizontalInside: pw.BorderSide(color: PdfColor.fromInt(0xFFDDDDDD), width: 0.6),
            bottom: pw.BorderSide(color: PdfColor.fromInt(0xFFDDDDDD), width: 0.6),
          ),
          columnWidths: const {
            0: pw.FixedColumnWidth(18),
            1: pw.FlexColumnWidth(4),
            2: pw.FixedColumnWidth(54),
            3: pw.FixedColumnWidth(44),
            4: pw.FixedColumnWidth(50),
            5: pw.FixedColumnWidth(40),
            6: pw.FixedColumnWidth(40),
            7: pw.FixedColumnWidth(40),
            8: pw.FixedColumnWidth(40),
          },
          children: [
            pw.TableRow(
              decoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFF161618)),
              children: [
                for (final t in ['#', 'ESERCIZIO', 'SERIE', 'RECUP.', 'OGGI', 'SETT. 1', 'SETT. 2', 'SETT. 3', 'SETT. 4'])
                  cella(t, bold: true, colore: PdfColors.white),
              ],
            ),
            for (var i = 0; i < esercizi.length; i++)
              pw.TableRow(
                verticalAlignment: pw.TableCellVerticalAlignment.middle,
                children: [
                  cella('${i + 1}', colore: grigio),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(esercizi[i].nome, style: pw.TextStyle(font: grassetto, fontSize: 11)),
                        if ((esercizi[i].note ?? '').trim().isNotEmpty)
                          pw.Text(esercizi[i].note!.trim(), style: pw.TextStyle(fontSize: 8.5, color: grigio)),
                      ],
                    ),
                  ),
                  cella(serieRep(esercizi[i]), bold: true),
                  cella(esercizi[i].riposoSecondi > 0 ? formattaDurata(esercizi[i].riposoSecondi) : '—'),
                  cella(carico(esercizi[i]), bold: true, colore: verde),
                  cella(''),
                  cella(''),
                  cella(''),
                  cella(''),
                ],
              ),
          ],
        ),
        pw.SizedBox(height: 12),
        pw.Text(
          '"Oggi" è il carico consigliato da Gymapp in base ai tuoi ultimi allenamenti. '
          'Nelle colonne delle settimane annota i carichi usati.',
          style: pw.TextStyle(fontSize: 8.5, color: grigio),
        ),
      ],
    ),
  );
  return doc.save();
}

/// Crea il PDF e apre la condivisione (WhatsApp, email, stampa, Drive...).
Future<void> condividiPdfScheda(String nome, List<Esercizio> esercizi, Map<int, PianoEsercizio> piani) async {
  final dati = await creaPdfScheda(nome, esercizi, piani);
  final file = nome.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim().replaceAll(' ', '_');
  await Share.shareXFiles(
    [XFile.fromData(Uint8List.fromList(dati), name: '${file.isEmpty ? 'scheda' : file}.pdf', mimeType: 'application/pdf')],
    text: 'Scheda $nome',
  );
}
