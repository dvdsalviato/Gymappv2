import 'progressione.dart' show formatKg;
import 'tempo.dart';

/// Cardio: esercizi a tempo della categoria "Cardio". Nello storico il tempo
/// fatto va nelle "rep" (secondi, come ogni esercizio a tempo) e la distanza,
/// se inserita, nel "carico" (in km).

bool eCardio(String categoria) => categoria.trim().toLowerCase() == 'cardio';

/// MET indicativi (Compendium of Physical Activities) per stimare le calorie.
double metCardio(String nome) {
  final n = nome.toLowerCase();
  if (n.contains('sprint') || n.contains('assault') || n.contains('battle') || n.contains('burpee')) return 10;
  if (n.contains('corda') || n.contains('corsa')) return 9.8;
  if (n.contains('stair') || n.contains('stepper') || n.contains('ski')) return 9;
  if (n.contains('tapis')) return 8;
  if (n.contains('vogatore') || n.contains('cyclette') || n.contains('ciclismo') || n.contains('nuoto')) return 7;
  if (n.contains('jumping')) return 8;
  if (n.contains('inclinata') || n.contains('veloce')) return 5.5;
  if (n.contains('ellittica')) return 5;
  if (n.contains('camminata')) return 3.5;
  return 6;
}

/// Calorie stimate: MET × peso (kg) × ore.
int kcalCardio(String nome, int secondi, double pesoKg) =>
    (metCardio(nome) * (pesoKg > 0 ? pesoKg : 75) * secondi / 3600).round();

/// L'esercizio ha senso con la distanza (tapis, cyclette, corsa...)?
bool cardioConDistanza(String nome) {
  final n = nome.toLowerCase();
  return !(n.contains('corda') ||
      n.contains('battle') ||
      n.contains('burpee') ||
      n.contains('jumping') ||
      n.contains('stair') ||
      n.contains('stepper'));
}

String formatKm(double km) => '${formatKg(double.parse(km.toStringAsFixed(2)))} km';

/// "20:00 · 3,2 km · 9,6 km/h" (distanza e velocità solo se c'è la distanza).
String testoCardio(int secondi, double km) {
  final parti = [formattaDurata(secondi)];
  if (km > 0) {
    parti.add(formatKm(km));
    if (secondi > 0) {
      final v = km / (secondi / 3600);
      parti.add('${v.toStringAsFixed(1).replaceAll('.', ',')} km/h');
    }
  }
  return parti.join(' · ');
}
