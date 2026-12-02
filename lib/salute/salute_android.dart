import 'package:health/health.dart';

/// Health Connect (Android): passi di telefono e orologio, peso dalla
/// bilancia smart, allenamenti salvati.
class SalutePiattaforma {
  final Health _h = Health();
  bool _configurato = false;

  static const _tipi = [HealthDataType.STEPS, HealthDataType.WEIGHT, HealthDataType.WORKOUT];
  static const _permessi = [HealthDataAccess.READ, HealthDataAccess.READ, HealthDataAccess.READ_WRITE];

  Future<void> _prepara() async {
    if (_configurato) return;
    await _h.configure();
    _configurato = true;
  }

  Future<bool> disponibile() async {
    try {
      await _prepara();
      return await _h.getHealthConnectSdkStatus() == HealthConnectSdkStatus.sdkAvailable;
    } catch (_) {
      return false;
    }
  }

  Future<bool> daInstallare() async {
    try {
      await _prepara();
      final s = await _h.getHealthConnectSdkStatus();
      return s == HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired ||
          s == HealthConnectSdkStatus.sdkUnavailable;
    } catch (_) {
      return false;
    }
  }

  Future<void> installa() async {
    await _prepara();
    await _h.installHealthConnect();
  }

  Future<bool> autorizza() async {
    await _prepara();
    return await _h.requestAuthorization(_tipi, permissions: _permessi);
  }

  Future<bool> autorizzato() async {
    try {
      await _prepara();
      // I passi sono il minimo indispensabile.
      return await _h.hasPermissions([HealthDataType.STEPS], permissions: [HealthDataAccess.READ]) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<int?> passi(DateTime da, DateTime a) async {
    await _prepara();
    return await _h.getTotalStepsInInterval(da, a);
  }

  Future<List<(DateTime, double)>> pesi(DateTime da) async {
    await _prepara();
    final punti = await _h.getHealthDataFromTypes(
      types: const [HealthDataType.WEIGHT],
      startTime: da,
      endTime: DateTime.now(),
    );
    final risultato = <(DateTime, double)>[];
    for (final p in punti) {
      final v = p.value;
      if (v is NumericHealthValue) risultato.add((p.dateFrom, v.numericValue.toDouble()));
    }
    return risultato;
  }

  Future<bool> scriviAllenamento(DateTime inizio, DateTime fine, String titolo) async {
    await _prepara();
    return await _h.writeWorkoutData(
      activityType: HealthWorkoutActivityType.STRENGTH_TRAINING,
      start: inizio,
      end: fine,
      title: titolo,
    );
  }
}
