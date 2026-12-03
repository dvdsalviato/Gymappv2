import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../db/database_helper.dart';

/// Video della tecnica: si registrano con la fotocamera e restano nella
/// memoria dell'app (non vanno nel cloud). Solo nell'app Android.
class VideoTecnica {
  static bool get supportato => !kIsWeb;

  /// Registra un video per [esercizio]. Restituisce true se è stato salvato.
  static Future<bool> registra(String esercizio) async {
    final video = await ImagePicker().pickVideo(
      source: ImageSource.camera,
      maxDuration: const Duration(seconds: 90),
    );
    if (video == null) return false;
    final base = await getApplicationDocumentsDirectory();
    final cartella = Directory(p.join(base.path, 'video_tecnica'));
    await cartella.create(recursive: true);
    final estensione = p.extension(video.path).isEmpty ? '.mp4' : p.extension(video.path);
    final destinazione = p.join(cartella.path, 'video_${DateTime.now().millisecondsSinceEpoch}$estensione');
    await video.saveTo(destinazione);
    try {
      await File(video.path).delete();
    } catch (_) {}
    await DatabaseHelper.instance.insertVideoTecnica(esercizio, destinazione, DateTime.now());
    return true;
  }

  static Future<void> elimina(Map<String, dynamic> video) async {
    try {
      await File('${video['percorso']}').delete();
    } catch (_) {}
    await DatabaseHelper.instance.deleteVideoTecnica((video['id'] as num).toInt());
  }

  static bool esiste(Map<String, dynamic> video) {
    try {
      return File('${video['percorso']}').existsSync();
    } catch (_) {
      return false;
    }
  }
}
