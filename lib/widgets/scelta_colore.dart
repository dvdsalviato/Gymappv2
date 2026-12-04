import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';
import 'ruota_colori.dart';

/// Scelta del colore principale dell'app.
class SceltaColore extends StatelessWidget {
  const SceltaColore({super.key});

  @override
  Widget build(BuildContext context) {
    final scuro = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: pannello(context),
      child: ValueListenableBuilder<int>(
        valueListenable: ThemeController.colore,
        builder: (context, scelto, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Grafica', style: fontTitolo(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            ValueListenableBuilder<String>(
              valueListenable: ThemeController.stile,
              builder: (context, stile, _) => SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'acciaio', label: Text('Acciaio'), icon: Icon(Icons.auto_awesome_outlined)),
                    ButtonSegment(value: 'classico', label: Text('Classica'), icon: Icon(Icons.history)),
                  ],
                  selected: {stile == 'classico' ? 'classico' : 'acciaio'},
                  onSelectionChanged: (v) => ThemeController.cambiaStile(v.first),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text('Colore dell\'app', style: fontTitolo(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
              coloreAppAttuale.nome,
              style: TextStyle(color: Colors.grey.shade500),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final (i, c) in [
                  for (var k = 0; k < paletteApp.length; k++) (k, paletteApp[k]),
                  for (var k = 0; k < paletteExtra.length; k++) (indiceExtra + k, paletteExtra[k]),
                ])
                  Semantics(
                    label: c.nome,
                    button: true,
                    selected: i == scelto,
                    child: GestureDetector(
                      onTap: () => ThemeController.cambiaColore(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: scuro ? c.scuro : c.chiaro,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: i == scelto ? (scuro ? Colors.white : Colors.black) : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: i == scelto ? const Icon(Icons.check, color: Colors.black) : null,
                      ),
                    ),
                  ),
                // Colore libero: il cerchio dei colori.
                Semantics(
                  label: 'Colore personalizzato',
                  button: true,
                  selected: scelto == indiceColorePersonalizzato,
                  child: GestureDetector(
                    onTap: () => mostraRuotaColori(context),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: scelto == indiceColorePersonalizzato
                            ? null
                            : const SweepGradient(colors: [
                                Color(0xFFFF0000),
                                Color(0xFFFFFF00),
                                Color(0xFF00FF00),
                                Color(0xFF00FFFF),
                                Color(0xFF0000FF),
                                Color(0xFFFF00FF),
                                Color(0xFFFF0000),
                              ]),
                        color: scelto == indiceColorePersonalizzato ? AppColors.accento : null,
                        border: Border.all(
                          color: scelto == indiceColorePersonalizzato
                              ? (scuro ? Colors.white : Colors.black)
                              : Colors.transparent,
                          width: 3,
                        ),
                      ),
                      child: Icon(
                        scelto == indiceColorePersonalizzato ? Icons.colorize : Icons.add,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
