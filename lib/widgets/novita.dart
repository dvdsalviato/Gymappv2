import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_theme.dart';

/// Versione di cui si mostrano le novità. A ogni aggiornamento si cambiano
/// versione ed elenco: si vedono SOLO le novità di questa versione.
const String versioneNovita = '4.2';
const String _chiave = 'novita_viste';

class _Novita {
  final IconData icona;
  final String titolo;
  final String testo;
  const _Novita(this.icona, this.titolo, this.testo);
}

const List<_Novita> _elenco = [
  _Novita(Icons.document_scanner_outlined, 'Scheda dalla foto',
      'In Schede → "Fotografa la scheda del trainer": scatta il foglio, anche scritto a mano, e Gymapp crea le schede '
          '(una per ogni giorno).'),
  _Novita(Icons.directions_run, 'Cardio con distanza e calorie',
      'Tapis roulant, cyclette, ellittica e corsa: a fine tempo inserisci i km e vedi velocità media e calorie stimate.'),
  _Novita(Icons.videocam_outlined, 'Video della tecnica',
      'Durante l\'allenamento tocca la videocamera in alto: rivedi la serie al rallentatore nello storico dell\'esercizio.'),
  _Novita(Icons.self_improvement, 'Stretching guidato',
      'A fine allenamento 5 minuti di allungamenti scelti per i muscoli che hai lavorato, con timer e cambio lato.'),
  _Novita(Icons.card_membership_outlined, 'Abbonamento palestra',
      'In Profilo: scadenza o ingressi, avviso prima che scada e quanto ti costa davvero ogni allenamento.'),
  _Novita(Icons.picture_as_pdf_outlined, 'Scheda in PDF',
      'Dal dettaglio di una scheda: PDF da stampare o mandare al trainer, con i carichi consigliati e le colonne per 4 settimane.'),
  _Novita(Icons.directions_walk, 'Passi e medaglie',
      'Nuova schermata Passi (da Home o Progressi) con 7 e 30 giorni, 12 settimane e statistiche, più 6 medaglie dedicate.'),
];

/// Mostra le novità una sola volta per versione. [primoAvvio] true: chi
/// installa ora l'app non vede le novità (non ha niente da confrontare).
Future<void> mostraNovitaSeServe(BuildContext context, {required bool primoAvvio}) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getString(_chiave) == versioneNovita) return;
  await prefs.setString(_chiave, versioneNovita);
  if (primoAvvio || !context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (ctx, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 24),
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'GYMAPP $versioneNovita',
            style: TextStyle(color: AppColors.accento, fontWeight: FontWeight.w800, letterSpacing: 1.6),
          ),
          Text('Le novità', style: GoogleFonts.oswald(fontSize: 34, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          for (final n in _elenco)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.accento.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(n.icona, color: AppColors.accento, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(n.titolo, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                        const SizedBox(height: 2),
                        Text(n.testo, style: TextStyle(color: Colors.grey.shade500, height: 1.35)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Andiamo'),
          ),
        ],
      ),
    ),
  );
}
