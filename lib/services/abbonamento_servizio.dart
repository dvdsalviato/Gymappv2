import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/abbonamento.dart';
import '../db/database_helper.dart';
import 'notifica_allenamento.dart';
import 'promemoria.dart';

/// Abbonamento della palestra: salvato sul telefono, con promemoria della scadenza.
class AbbonamentoServizio {
  static const chiave = 'abbonamento_palestra';
  static const _idNotifica = 7300;

  static Future<Abbonamento?> carica() async {
    final prefs = await SharedPreferences.getInstance();
    return Abbonamento.decodifica(prefs.getString(chiave));
  }

  static Future<void> salva(Abbonamento? a) async {
    final prefs = await SharedPreferences.getInstance();
    if (a == null) {
      await prefs.remove(chiave);
    } else {
      await prefs.setString(chiave, a.codifica());
    }
    await _pianificaPromemoria(a);
  }

  static Future<StatoAbbonamento?> stato() async {
    final a = await carica();
    if (a == null) return null;
    final presenze = await DatabaseHelper.instance.getGiorniPresenza();
    return statoAbbonamento(a, presenze);
  }

  /// Notifica 3 giorni prima della scadenza, alle 10.
  static Future<void> _pianificaPromemoria(Abbonamento? a) async {
    if (kIsWeb) return;
    try {
      final plugin = await NotificaAllenamento.plugin();
      await plugin.cancel(id: _idNotifica);
      final fine = a?.scadenza;
      if (fine == null) return;
      Promemoria.preparaFuso();
      final quando = tz.TZDateTime(tz.local, fine.year, fine.month, fine.day - 3, 10);
      if (quando.isBefore(tz.TZDateTime.now(tz.local))) return;
      await plugin.zonedSchedule(
        id: _idNotifica,
        title: 'Abbonamento in scadenza',
        body: 'Il tuo abbonamento in palestra scade tra 3 giorni: ricordati di rinnovarlo.',
        scheduledDate: quando,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'gymapp_abbonamento',
            'Abbonamento palestra',
            channelDescription: 'Ti avvisa quando l\'abbonamento sta per scadere',
            icon: 'ic_stat_gym',
            color: Color(0xFF39FF14),
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('Promemoria abbonamento non pianificato: $e');
    }
  }
}
