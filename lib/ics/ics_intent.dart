// ============================================================================
// Réception des invitations calendrier (.ics) partagées DANS Kdenza :
// depuis Gmail / Outlook / Apple Mail, « Ouvrir avec Kdenza » ou « Partager >
// Kdenza » sur une invitation .ics importe directement les événements.
// 100 % local : le fichier est lu sur l'appareil, rien ne part sur le réseau.
// ============================================================================

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../log.dart';
import '../safe.dart';
import '../store.dart';
import 'ics.dart';
import '../i18n.dart';

/// Importe un contenu .ics brut dans le store. Renvoie le nombre d'événements
/// ajoutés (0 si déjà connus ou invalide — jamais d'exception).
Future<int> importIcsText(String raw) async {
  try {
    if (!raw.contains('BEGIN:VCALENDAR')) return 0;
    final parsed = parseIcs(raw);
    if (parsed.isEmpty) return 0;
    return await store.importIcsEvents(parsed);
  } catch (e, st) {
    log.error('icsIntent.import', e, st);
    return 0;
  }
}

/// Importe un fichier .ics partagé (chemin local). Renvoie le nombre ajoutés.
Future<int> importIcsFile(String path) async {
  try {
    if (!path.toLowerCase().endsWith('.ics')) return 0;
    return await importIcsText(await File(path).readAsString());
  } catch (e, st) {
    log.error('icsIntent.file', e, st);
    return 0;
  }
}

/// Branche l'écoute des partages entrants (Android uniquement).
/// Appelé une fois au démarrage de l'app, dans Safe.runAsync.
Future<void> initIcsSharing() async {
  if (kIsWeb || !Platform.isAndroid) return;
  final intent = ReceiveSharingIntent.instance;

  // --- contenu reçu à l'ouverture de l'app (cold start) ---
  final initialFiles = await intent.getInitialMedia();
  for (final f in initialFiles) {
    if (f.type == SharedMediaType.file) {
      final n = await importIcsFile(f.path);
      if (n > 0) log.info('icsIntent: $n${T(' événement(s) importé(s) depuis ')}${f.path}');
    }
  }
  // --- partages reçus app déjà ouverte (warm start) ---
  // (receive_sharing_intent 1.9 : uniquement des fichiers ; un .ics partagé
  // depuis Gmail/Outlook arrive en SharedMediaFile avec un chemin local)
  intent.getMediaStream().listen((files) async {
    for (final f in files) {
      if (f.type == SharedMediaType.file) {
        // importIcsFile attrape tout en interne et renvoie un int (jamais d'exception)
        final n = await importIcsFile(f.path);
        if (n > 0) log.info('icsIntent: $n${T(' événement(s) importé(s) (partage)')}');
      }
    }
  }, onError: (e) => log.warn('icsIntent.stream', e));

  await intent.reset(); // consomme l'intent initial pour ne pas le relire
}
