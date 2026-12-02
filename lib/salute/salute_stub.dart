/// Sul web Health Connect non esiste: tutto risulta non disponibile.
class SalutePiattaforma {
  Future<bool> disponibile() async => false;
  Future<bool> daInstallare() async => false;
  Future<void> installa() async {}
  Future<bool> autorizza() async => false;
  Future<bool> autorizzato() async => false;
  Future<int?> passi(DateTime da, DateTime a) async => null;
  Future<List<(DateTime, double)>> pesi(DateTime da) async => const [];
  Future<bool> scriviAllenamento(DateTime inizio, DateTime fine, String titolo) async => false;
}
