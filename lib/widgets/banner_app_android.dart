import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';

/// Link fisso all'APK dell'ultima versione (la build lo pubblica sempre
/// con questo nome nella release "latest").
const String urlApkAndroid = 'https://github.com/dvdsalviato/gymappv2/releases/latest/download/gymapp.apk';

/// Vero solo per la webapp aperta da un telefono o tablet Android:
/// su iPhone, iPad e computer l'APK non si installa, quindi non lo proponiamo.
bool get webappSuAndroid => kIsWeb && defaultTargetPlatform == TargetPlatform.android;

const _chiaveChiuso = 'banner_app_android_chiuso';

/// Spiega cosa succede prima di scaricare (installazione e dati), poi
/// apre il download nel browser.
Future<void> mostraScaricaAppAndroid(BuildContext context) async {
  final vai = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text("Scarica l'app per Android"),
      content: const SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('È la stessa GymApp, installata sul telefono: in più ha i passi dal telefono o '
                "dall'orologio, le notifiche durante l'allenamento e si aggiorna dall'app stessa."),
            SizedBox(height: 14),
            Text('Come si installa', style: TextStyle(fontWeight: FontWeight.w700)),
            SizedBox(height: 4),
            Text('1. Si scarica il file gymapp.apk.\n'
                '2. Aprilo: Android chiede di consentire l\'installazione dal browser, è normale per le '
                'app scaricate fuori dal Play Store.\n'
                '3. Installa e apri GymApp.'),
            SizedBox(height: 14),
            Text('I tuoi dati', style: TextStyle(fontWeight: FontWeight.w700)),
            SizedBox(height: 4),
            Text("L'app parte vuota: i dati della webapp restano in questo browser. Per portarli con te "
                'accedi con Google qui (Profilo › Account Google e sincronizzazione) e poi con lo '
                "stesso account nell'app, oppure usa Profilo › Backup su file."),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annulla')),
        FilledButton.icon(
          onPressed: () => Navigator.pop(ctx, true),
          icon: const Icon(Icons.download),
          label: const Text('Scarica'),
        ),
      ],
    ),
  );
  if (vai != true) return;
  final ok = await launchUrl(Uri.parse(urlApkAndroid), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Non riesco ad aprire il download. Riprova dal browser.')),
    );
  }
}

/// Banner in Home, solo nella webapp su Android; si può chiudere per sempre.
class BannerAppAndroid extends StatefulWidget {
  const BannerAppAndroid({super.key});

  @override
  State<BannerAppAndroid> createState() => _BannerAppAndroidState();
}

class _BannerAppAndroidState extends State<BannerAppAndroid> {
  bool _mostra = false;

  @override
  void initState() {
    super.initState();
    if (webappSuAndroid) _controlla();
  }

  Future<void> _controlla() async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_chiaveChiuso) ?? false) && mounted) setState(() => _mostra = true);
  }

  Future<void> _chiudi() async {
    setState(() => _mostra = false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_chiaveChiuso, true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_mostra) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
        decoration: pannello(context, bordo: AppColors.accento.withValues(alpha: 0.5)),
        child: Row(
          children: [
            Icon(Icons.android, color: AppColors.accento, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Usi Android? C'è anche l'app", style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('Passi, notifiche e aggiornamenti dal telefono',
                      style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                ],
              ),
            ),
            TextButton(onPressed: () => mostraScaricaAppAndroid(context), child: const Text('Scarica')),
            IconButton(
              tooltip: 'Non mostrare più',
              icon: Icon(Icons.close, size: 18, color: Colors.grey.shade500),
              onPressed: _chiudi,
            ),
          ],
        ),
      ),
    );
  }
}
