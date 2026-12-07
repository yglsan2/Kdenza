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

/// Sons d'interface tactiles (assets/sfx/*.mp3) issus du bundle gratuit
/// Sonniss #GameAudioGDC (voir assets/sfx/NOTICE.txt pour la licence).
///
/// - click   : tap / sélection
/// - toggle  : interrupteur on/off
/// - swipe   : glissé horizontal (changement de semaine/jour)
/// - drag    : déplacement d'un élément (whoosh métal)
/// - drop    : dépose d'un bloc sur la grille
/// - pickup  : prise d'un élément
/// - confirm : validation / coche
/// - tick    : minuteur (tic-tac)
/// - error   : action refusée
const uiSounds = <String, String>{
  'click': 'Clic (touche)',
  'toggle': 'Interrupteur',
  'swipe': 'Glissé (whoosh)',
  'drag': 'Déplacement (whoosh métal)',
  'drop': 'Dépose (pose douce)',
  'pickup': 'Prise en main',
  'confirm': 'Confirmation (impact doux)',
  'tick': 'Tic-tac (minuteur)',
  'error': 'Refus (cliquetis)',
};

/// Thèmes sonores d'interface : chaque thème = un dossier `assets/sfx/<clé>/`
/// contenant les 9 sons ci-dessus. « classique » = les MP3 à la racine de
/// `assets/sfx/` (thème par défaut, sources Sonniss GDC 2026 partie 1).
const uiSoundThemes = <String, String>{
  'classique': 'Classique (Sonniss)',
  'neon': 'Néon / Sci-Fi',
  'meca': 'Mécanique',
  'papier': 'Papier / cartonné',
  'nature': 'Nature / organique',
};

class SoundService {
  SoundService._();
  static final SoundService instance = SoundService._();
  AudioPlayer? _player; // créé paresseusement : aucun crash si le son est indisponible (tests, web…)
  AudioPlayer? _uiPlayer; // lecteur dédié aux sons d'UI (indépendant des rappels)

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

  /// Joue un son d'interface (clic, swipe, drop…).
  ///
  /// Court et discret (volume 0.35) ; respecte le réglage
  /// « Sons de l’app » + le réglage dédié « Sons d’interface ».
  /// Ne plante jamais : un son indisponible est simplement ignoré.
  Future<void> playUi(String name) async {
    try {
      final s = store.settings;
      if (!s.soundEnabled || !s.uiSoundsEnabled) return;
      if (!uiSounds.containsKey(name)) return;
      // thème choisi : dossier sfx/<theme>/ ; « classique » = racine de sfx/
      final theme = uiSoundThemes.containsKey(s.uiSoundTheme) ? s.uiSoundTheme : 'classique';
      final path = theme == 'classique' ? 'sfx/$name.mp3' : 'sfx/$theme/$name.mp3';
      _uiPlayer ??= AudioPlayer();
      await _uiPlayer!.stop();
      await _uiPlayer!.play(AssetSource(path), volume: 0.35);
    } catch (_) {
      // un son d'UI ne doit jamais interrompre l'interaction
    }
  }
}
