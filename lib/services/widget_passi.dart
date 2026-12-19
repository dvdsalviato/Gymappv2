import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../theme/app_theme.dart';

/// Aggiorna il widget "Passi" della schermata Home di Android con i dati
/// appena letti dall'app. Sul web e sugli altri sistemi non fa niente.
class WidgetPassi {
  WidgetPassi._();

  static bool get _supportato => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static String _migliaia(int n) {
    final t = n.toString();
    final b = StringBuffer();
    for (var i = 0; i < t.length; i++) {
      if (i > 0 && (t.length - i) % 3 == 0) b.write('.');
      b.write(t[i]);
    }
    return b.toString();
  }

  /// [passi] null = Health Connect non collegato.
  static Future<void> aggiorna({required int? passi, required int obiettivo}) async {
    if (!_supportato) return;
    try {
      final ora = DateTime.now();
      final perc = passi == null || obiettivo <= 0 ? 0 : (passi * 100 ~/ obiettivo).clamp(0, 100);
      final colore = AppColors.accento.toARGB32() & 0xFFFFFF;
      await HomeWidget.saveWidgetData<String>('passi_testo', passi == null ? '—' : _migliaia(passi));
      await HomeWidget.saveWidgetData<String>(
        'passi_sotto',
        passi == null
            ? 'Collega i passi in GymApp'
            : (passi >= obiettivo ? 'Obiettivo raggiunto!' : 'obiettivo ${_migliaia(obiettivo)}'),
      );
      await HomeWidget.saveWidgetData<String>('passi_perc', '$perc');
      await HomeWidget.saveWidgetData<String>(
        'passi_ora',
        passi == null ? '' : 'agg. ${ora.hour.toString().padLeft(2, '0')}:${ora.minute.toString().padLeft(2, '0')}',
      );
      await HomeWidget.saveWidgetData<String>('accento', '#${colore.toRadixString(16).padLeft(6, '0')}');
      await HomeWidget.updateWidget(androidName: 'PassiWidget');
    } catch (_) {
      // Widget non aggiunto o plugin assente (orologio): nessun problema.
    }
  }
}
