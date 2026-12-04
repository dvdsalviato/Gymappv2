import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:google_fonts/google_fonts.dart';
import 'theme_controller.dart';

/// Un colore dell'app: variante per il tema scuro e per quello chiaro.
/// Le varianti chiare sono scure abbastanza da leggersi sul bianco e da
/// reggere il testo nero sopra (contrasto ≥ 4:1 in entrambi i casi).
class ColoreApp {
  final String nome;
  final Color scuro;
  final Color chiaro;
  const ColoreApp(this.nome, this.scuro, this.chiaro);
}

const List<ColoreApp> paletteApp = [
  ColoreApp('Lime', Color(0xFFA3E635), Color(0xFF5B8C13)),
  ColoreApp('Verde fluo', Color(0xFF39FF14), Color(0xFF1E8F0A)),
  ColoreApp('Menta', Color(0xFF34D399), Color(0xFF0E8A5F)),
  ColoreApp('Azzurro', Color(0xFF38BDF8), Color(0xFF0B7AB8)),
  ColoreApp('Arancio', Color(0xFFFB923C), Color(0xFFD35400)),
];

/// Colori in più dello stile Acciaio (dopo l'indice del personalizzato, per
/// non cambiare il significato delle scelte già salvate).
const List<ColoreApp> paletteExtra = [
  ColoreApp('Arancio segnale', Color(0xFFFF7A3D), Color(0xFFC2410C)),
  ColoreApp('Cobalto', Color(0xFF6C93FF), Color(0xFF2F55D4)),
  ColoreApp('Rosso', Color(0xFFFF5A5F), Color(0xFFC81E2B)),
  ColoreApp('Viola', Color(0xFFB48CFF), Color(0xFF6D3FD8)),
];

/// Primo indice dei colori extra.
const int indiceExtra = 6;

/// Indice che indica "colore scelto con il cerchio".
const int indiceColorePersonalizzato = 5;

ColoreApp get coloreAppAttuale {
  final i = ThemeController.colore.value;
  if (i == indiceColorePersonalizzato) return coloreDaBase(Color(ThemeController.personalizzato.value));
  if (i >= indiceExtra && i < indiceExtra + paletteExtra.length) return paletteExtra[i - indiceExtra];
  return paletteApp[(i >= 0 && i < paletteApp.length) ? i : 0];
}

double _contrasto(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Da un colore qualsiasi ricava le due varianti leggibili:
/// - tema scuro: schiarito finché il testo nero sopra si legge bene;
/// - tema chiaro: la luminosità che si legge sia sul bianco sia col testo nero.
ColoreApp coloreDaBase(Color base) {
  final hsl = HSLColor.fromColor(base);
  Color conLuce(double l) => hsl.withLightness(math.min(1.0, math.max(0.0, l))).toColor();

  var scuro = conLuce(hsl.lightness);
  for (var l = hsl.lightness; l <= 0.96; l += 0.02) {
    scuro = conLuce(l);
    if (_contrasto(scuro, Colors.black) >= 8 && _contrasto(scuro, const Color(0xFF151519)) >= 6) break;
  }

  var chiaro = conLuce(0.35);
  var migliore = 0.0;
  for (var l = 0.15; l <= 0.65; l += 0.01) {
    final c = conLuce(l);
    final m = math.min(_contrasto(c, Colors.white), _contrasto(c, Colors.black));
    if (m > migliore) {
      migliore = m;
      chiaro = c;
    }
  }
  return ColoreApp('Personalizzato', scuro, chiaro);
}

class AppColors {
  static const background = Color(0xFFF2F2F5);
  static const card = Colors.white;

  /// Verde fluo del tema scuro.
  static const neon = Color(0xFF39FF14);

  /// Verde più profondo per il tema chiaro: il fluo su bianco non si leggeva
  /// (contrasto 1,4:1), questo arriva a 4,2:1 e regge il testo nero sopra.
  static const verdeChiaro = Color(0xFF1E8F0A);

  /// Colore principale dell'app: quello scelto, adattato al tema attivo.
  static Color get accento => ThemeController.modalita.value == ThemeMode.light
      ? coloreAppAttuale.chiaro
      : coloreAppAttuale.scuro;
  static const grigioChip = Color(0xFFEDEDF0);

  static Color get backgroundScuro => stileAcciaio ? const Color(0xFF0F1011) : const Color(0xFF0A0A0C);
  static Color get cardScuro => stileAcciaio ? const Color(0xFF17181B) : const Color(0xFF151519);
  static Color get grigioChipScuro => stileAcciaio ? const Color(0xFF222428) : const Color(0xFF212126);

  /// Testo secondario e filo dei separatori dello stile Acciaio.
  static const grigioAcciaio = Color(0xFF7A7C81);
  static const filoAcciaio = Color(0xFF232529);
}

/// Stile grafico attivo: Acciaio (nuovo) o Classico.
bool get stileAcciaio => ThemeController.stile.value != 'classico';

/// Sfumatura dell'accento verso lo sfondo (1 = colore pieno, 0 = sfondo):
/// l'identità di Acciaio sta nelle tinte dello stesso colore.
Color tintaAccento(double quanto, {Color? sfondo}) =>
    Color.lerp(sfondo ?? AppColors.backgroundScuro, AppColors.accento, quanto.clamp(0.0, 1.0))!;

/// Tinta dell'accento per gruppo muscolare: stesso colore, intensità diverse.
Color tintaCategoria(String categoria) {
  const intensita = {
    'petto': 1.0,
    'spalle': 0.78,
    'schiena': 0.6,
    'dorso': 0.6,
    'gambe': 0.46,
    'glutei': 0.46,
    'bicipiti': 0.34,
    'tricipiti': 0.34,
    'braccia': 0.34,
    'core': 0.24,
    'addominali': 0.24,
    'cardio': 0.18,
  };
  return tintaAccento(intensita[categoria.trim().toLowerCase()] ?? 0.4, sfondo: AppColors.cardScuro);
}

/// Titoli grandi: in Classico restano in maiuscolo, in Acciaio diventano
/// "Come una frase" (più leggeri da leggere).
String testoTitolo(String testo) {
  if (!stileAcciaio) return testo;
  final t = testo.toLowerCase();
  return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
}

/// Font dei titoli. Classico: Oswald. Acciaio: Barlow, leggero sui numeri e
/// titoli grandi, deciso sulle etichette piccole.
TextStyle fontTitolo({
  TextStyle? textStyle,
  Color? color,
  double? fontSize,
  FontWeight? fontWeight,
  double? letterSpacing,
  double? height,
  FontStyle? fontStyle,
}) {
  if (!stileAcciaio) {
    return GoogleFonts.oswald(
      textStyle: textStyle,
      color: color,
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      height: height,
      fontStyle: fontStyle,
    );
  }
  final dimensione = fontSize ?? textStyle?.fontSize ?? 16;
  FontWeight peso;
  double? spaziatura = letterSpacing;
  if (dimensione >= 34) {
    peso = FontWeight.w300;
    spaziatura = -dimensione * 0.025;
  } else if (dimensione >= 22) {
    peso = FontWeight.w400;
    spaziatura = (letterSpacing ?? 0) > 1.2 ? letterSpacing : -0.3;
  } else {
    final p = (fontWeight ?? textStyle?.fontWeight ?? FontWeight.w600).value;
    peso = p >= 600 ? FontWeight.w700 : FontWeight.w600;
    // Spaziatura larga solo per le etichette in maiuscolo; i bottoni restano compatti.
    if (letterSpacing != null && letterSpacing < 1.4) spaziatura = 0.2;
  }
  return GoogleFonts.barlow(
    textStyle: textStyle,
    color: color,
    fontSize: fontSize,
    fontWeight: peso,
    letterSpacing: spaziatura,
    height: height,
    fontStyle: fontStyle,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

Color coloreCard(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? AppColors.cardScuro : AppColors.card;

Color coloreChip(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? AppColors.grigioChipScuro : AppColors.grigioChip;

/// Colore delle card "rialzate" (un grigio-nero leggermente più chiaro dello sfondo).
Color coloreSuperficie(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? (stileAcciaio ? const Color(0xFF1C1D21) : const Color(0xFF1E1E24))
    : Colors.white;

/// Raggio degli angoli dei pannelli: squadrati il giusto, non "a bolla".
const double raggioPannello = 16;

/// Fondo dei pannelli: leggera sfumatura (luce dall'alto a sinistra) e un
/// filo di bordo, invece del riquadro piatto molto arrotondato.
BoxDecoration pannello(BuildContext context, {double raggio = raggioPannello, Color? bordo}) {
  final scuro = Theme.of(context).brightness == Brightness.dark;
  if (stileAcciaio) {
    // Acciaio: piatto, grafite, un filo di bordo. Niente sfumature.
    return BoxDecoration(
      borderRadius: BorderRadius.circular(raggio + 4),
      color: scuro ? AppColors.cardScuro : Colors.white,
      border: Border.all(
        color: bordo ?? (scuro ? Colors.white.withValues(alpha: 0.055) : Colors.black.withValues(alpha: 0.07)),
      ),
    );
  }
  return BoxDecoration(
    borderRadius: BorderRadius.circular(raggio),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: scuro
          ? const [Color(0xFF1F1F26), Color(0xFF15151A)]
          : const [Colors.white, Color(0xFFF8F8FA)],
    ),
    border: Border.all(
      color: bordo ?? (scuro ? Colors.white.withValues(alpha: 0.07) : Colors.black.withValues(alpha: 0.07)),
    ),
  );
}

/// Pannello "in evidenza" di Acciaio: velatura dell'accento, bordo dell'accento
/// e un anello decorativo nell'angolo. Nello stile classico è un pannello normale.
BoxDecoration pannelloEvidenza(BuildContext context) {
  if (!stileAcciaio) return pannello(context, bordo: AppColors.accento.withValues(alpha: 0.5));
  final scuro = Theme.of(context).brightness == Brightness.dark;
  final base = scuro ? AppColors.cardScuro : Colors.white;
  return BoxDecoration(
    borderRadius: BorderRadius.circular(raggioPannello + 8),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color.lerp(base, AppColors.accento, 0.2)!, base],
      stops: const [0, 0.7],
    ),
    border: Border.all(color: AppColors.accento.withValues(alpha: 0.42), width: 1.2),
  );
}

/// Anello decorativo nell'angolo dei pannelli in evidenza (solo Acciaio).
class AnelloDecorativo extends StatelessWidget {
  const AnelloDecorativo({super.key});

  @override
  Widget build(BuildContext context) {
    if (!stileAcciaio) return const SizedBox.shrink();
    return Positioned(
      right: -50,
      top: -50,
      child: IgnorePointer(
        child: Container(
          width: 190,
          height: 190,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.accento.withValues(alpha: 0.13), width: 26),
          ),
        ),
      ),
    );
  }
}

/// Titolo di sezione: tacca colorata + testo spaziato in maiuscolo.
class TitoloSezione extends StatelessWidget {
  final String testo;
  final Widget? azione;
  final EdgeInsetsGeometry padding;
  const TitoloSezione(this.testo, {super.key, this.azione, this.padding = const EdgeInsets.only(bottom: 10)});

  @override
  Widget build(BuildContext context) {
    if (stileAcciaio) {
      return Padding(
        padding: padding,
        child: Row(
          children: [
            Expanded(
              child: Text(
                testo.toUpperCase(),
                style: GoogleFonts.barlow(
                  color: AppColors.grigioAcciaio,
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                  letterSpacing: 2.6,
                ),
              ),
            ),
            if (azione != null) azione!,
          ],
        ),
      );
    }
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Container(width: 3, height: 13, color: AppColors.accento),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              testo.toUpperCase(),
              style: GoogleFonts.oswald(
                color: Colors.grey.shade500,
                fontWeight: FontWeight.w600,
                fontSize: 13,
                letterSpacing: 1.6,
              ),
            ),
          ),
          if (azione != null) azione!,
        ],
      ),
    );
  }
}

const _transizioniFluide = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: CupertinoPageTransitionsBuilder(),
    TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
  },
);

TextTheme _testi(Color colore, Brightness b) {
  final base = ThemeData(brightness: b)
      .textTheme
      .apply(bodyColor: colore, displayColor: colore);
  final corpo = GoogleFonts.barlowTextTheme(base);
  return corpo.copyWith(
    headlineSmall: fontTitolo(
        textStyle: corpo.headlineSmall, fontWeight: FontWeight.bold),
    titleLarge: fontTitolo(
        textStyle: corpo.titleLarge, fontWeight: FontWeight.w600, letterSpacing: 0.6),
    titleMedium: fontTitolo(
        textStyle: corpo.titleMedium, fontWeight: FontWeight.w500, letterSpacing: 0.4),
    labelLarge: fontTitolo(
        textStyle: corpo.labelLarge, fontWeight: FontWeight.w500, letterSpacing: 0.8),
  );
}

BorderRadius get _raggioBottoni => BorderRadius.circular(stileAcciaio ? 14 : 12);

ThemeData _costruisci({
  required Brightness b,
  required Color sfondo,
  required Color card,
  required Color chip,
  required Color testo,
  required Color hint,
  required double opacitaIndicatore,
  required Color superficie,
}) {
  final testi = _testi(testo, b);
  final accento = b == Brightness.dark ? coloreAppAttuale.scuro : coloreAppAttuale.chiaro;
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    scaffoldBackgroundColor: sfondo,
    pageTransitionsTheme: _transizioniFluide,
    colorScheme: ColorScheme.fromSeed(
      seedColor: accento,
      brightness: b,
      primary: accento,
      onPrimary: Colors.black,
      surface: card,
    ),
    textTheme: testi,
    appBarTheme: AppBarTheme(
      backgroundColor: sfondo,
      foregroundColor: testo,
      elevation: 0,
      // Niente velatura colorata quando il contenuto scorre sotto la barra.
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: fontTitolo(
          fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: testo),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(stileAcciaio ? 22 : 16)),
      titleTextStyle: fontTitolo(
          fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: 0.4, color: testo),
      contentTextStyle: GoogleFonts.barlow(fontSize: 15, height: 1.4, color: testo.withValues(alpha: 0.8)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: GoogleFonts.barlow(fontSize: 15, fontWeight: FontWeight.w600, color: testo),
    ),
    cardTheme: CardThemeData(
      color: card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(raggioPannello)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accento,
        textStyle: fontTitolo(fontSize: 16, fontWeight: FontWeight.w500, letterSpacing: 0.6),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: _raggioBottoni),
        side: BorderSide(color: testo.withValues(alpha: stileAcciaio ? 0.14 : 0.16)),
        textStyle: fontTitolo(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: _raggioBottoni),
        selectedBackgroundColor: stileAcciaio ? accento.withValues(alpha: 0.16) : null,
        selectedForegroundColor: stileAcciaio ? accento : null,
        side: stileAcciaio ? BorderSide(color: testo.withValues(alpha: 0.12)) : null,
      ),
    ),
    dividerTheme: DividerThemeData(color: testo.withValues(alpha: stileAcciaio ? 0.07 : 0.08), thickness: 1),
    listTileTheme: stileAcciaio
        ? ListTileThemeData(
            titleTextStyle: GoogleFonts.barlow(fontSize: 16, fontWeight: FontWeight.w600, color: testo),
            subtitleTextStyle: GoogleFonts.barlow(fontSize: 13.5, color: AppColors.grigioAcciaio),
            iconColor: AppColors.grigioAcciaio,
          )
        : null,
    chipTheme: stileAcciaio
        ? ChipThemeData(
            backgroundColor: chip,
            selectedColor: accento.withValues(alpha: 0.18),
            side: BorderSide.none,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            labelStyle: GoogleFonts.barlow(fontSize: 14, fontWeight: FontWeight.w600, color: testo),
          )
        : null,
    sliderTheme: stileAcciaio
        ? SliderThemeData(
            activeTrackColor: accento,
            inactiveTrackColor: testo.withValues(alpha: 0.1),
            thumbColor: accento,
            overlayColor: accento.withValues(alpha: 0.12),
          )
        : null,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accento,
        foregroundColor: stileAcciaio ? const Color(0xFF101113) : Colors.black,
        minimumSize: const Size.fromHeight(56),
        shape: RoundedRectangleBorder(borderRadius: _raggioBottoni),
        textStyle: fontTitolo(
            fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: 1),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: chip,
      hintStyle: TextStyle(color: hint),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: stileAcciaio
          ? OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: accento.withValues(alpha: 0.7), width: 1.2),
            )
          : null,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: stileAcciaio ? sfondo : card,
      indicatorColor: accento.withValues(alpha: stileAcciaio ? 0.14 : opacitaIndicatore),
      surfaceTintColor: Colors.transparent,
      iconTheme: stileAcciaio
          ? WidgetStateProperty.resolveWith(
              (s) => IconThemeData(color: s.contains(WidgetState.selected) ? accento : AppColors.grigioAcciaio),
            )
          : null,
      labelTextStyle: WidgetStateProperty.all(
        fontTitolo(
            fontSize: 13, fontWeight: FontWeight.w500, letterSpacing: 0.6, color: testo),
      ),
    ),
    drawerTheme: DrawerThemeData(backgroundColor: card),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: stileAcciaio ? superficie : card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: stileAcciaio ? true : null,
      dragHandleColor: stileAcciaio ? testo.withValues(alpha: 0.2) : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(stileAcciaio ? 26 : 20)),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accento,
      foregroundColor: Colors.black,
      shape: CircleBorder(),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      // Acciaio: avviso grafite con il filo dell'accento; Classico: pieno colore.
      backgroundColor: stileAcciaio && b == Brightness.dark ? const Color(0xFF26282C) : accento,
      contentTextStyle: stileAcciaio && b == Brightness.dark
          ? GoogleFonts.barlow(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15)
          : const TextStyle(color: Colors.black, fontWeight: FontWeight.w600),
      actionTextColor: accento,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(stileAcciaio ? 14 : 10),
        side: stileAcciaio && b == Brightness.dark
            ? BorderSide(color: accento.withValues(alpha: 0.35))
            : BorderSide.none,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: accento),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.black : null,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? accento : null,
      ),
    ),
  );
}

ThemeData buildLightTheme() => _costruisci(
      b: Brightness.light,
      sfondo: AppColors.background,
      card: AppColors.card,
      chip: AppColors.grigioChip,
      testo: Colors.black,
      hint: Colors.grey.shade400,
      opacitaIndicatore: 0.35,
      superficie: Colors.white,
    );

ThemeData buildDarkTheme() => _costruisci(
      b: Brightness.dark,
      sfondo: AppColors.backgroundScuro,
      card: AppColors.cardScuro,
      chip: AppColors.grigioChipScuro,
      testo: stileAcciaio ? const Color(0xFFECECE9) : Colors.white,
      hint: Colors.grey.shade600,
      opacitaIndicatore: 0.25,
      superficie: stileAcciaio ? const Color(0xFF1C1D21) : const Color(0xFF1E1E24),
    );
