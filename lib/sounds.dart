import 'package:audioplayers/audioplayers.dart';

import 'store.dart';

/// Service de sons de l'app : petits WAV synthétisés localement
/// (assets/sounds/*.wav), aucun son externe, désactivable dans les réglages.
/// Liste : marimba, goutte, souffle, cloche, carillon, piano, harpe,
/// clarinette, vibraphone, flute, flute_pan.
const availableSounds = <String, String>{
  'marimba': 'Marimba',
  'goutte': 'Goutte d’eau',
  'souffle': 'Souffle',
  'cloche': 'Cloche (douce)',
  'carillon': 'Carillon',
  'piano': 'Piano (doux)',
  'harpe': 'Harpe',
  'clarinette': 'Clarinette',
  'vibraphone': 'Vibraphone',
  'flute': 'Flûte',
  'flute_pan': 'Flûte de pan',
};

class SoundService {
  SoundService._();
  static final SoundService instance = SoundService._();
  AudioPlayer? _player; // créé paresseusement : aucun crash si le son est indisponible (tests, web…)

  /// Joue le son choisi dans les réglages (si les sons sont activés).
  Future<void> play([String? name]) async {
    try {
      final s = store.settings;
      if (!s.soundEnabled) return;
      final n = name ?? s.soundName;
      if (!availableSounds.containsKey(n)) return;
      _player ??= AudioPlayer();
      await _player!.stop();
      await _player!.play(AssetSource('sounds/$n.wav'), volume: 0.6);
    } catch (_) {
      // pas de son disponible (ex. web, tests) : on ne plante jamais pour un son
    }
  }
}
