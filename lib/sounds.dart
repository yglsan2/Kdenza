import 'package:audioplayers/audioplayers.dart';

import 'log.dart';
import 'safe.dart';
import 'store.dart';
import 'i18n.dart';

/// Service de sons de l'app : petits WAV synthétisés localement
/// (assets/sounds/*.wav), aucun son externe, désactivable dans les réglages.
/// Liste : marimba, goutte, souffle, cloche, carillon, piano, harpe,
/// clarinette, vibraphone, flute, flute_pan.
final availableSounds = <String, String>{
  'marimba': 'Marimba',
  'goutte': T('Goutte d’eau'),
  'souffle': 'Souffle',
  'cloche': T('Cloche (douce)'),
  'carillon': 'Carillon',
  'piano': T('Piano (doux)'),
  'harpe': 'Harpe',
  'clarinette': 'Clarinette',
  'vibraphone': 'Vibraphone',
  'flute': T('Flûte'),
  'flute_pan': T('Flûte de pan'),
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
final uiSounds = <String, String>{
  'click': T('Clic (touche)'),
  'toggle': 'Interrupteur',
  'swipe': T('Glissé (whoosh)'),
  'drag': T('Déplacement (whoosh métal)'),
  'drop': T('Dépose (pose douce)'),
  'pickup': T('Prise en main'),
  'confirm': T('Confirmation (impact doux)'),
  'tick': T('Tic-tac (minuteur)'),
  'error': T('Refus (cliquetis)'),
};

/// Thèmes sonores d'interface : chaque thème = un dossier `assets/sfx/<clé>/`
/// contenant les 9 sons ci-dessus. « classique » = les MP3 à la racine de
/// `assets/sfx/` (thème par défaut, sources Sonniss GDC 2026 partie 1).
final uiSoundThemes = <String, String>{
  'classique': T('Classique (Sonniss)'),
  'neon': T('Néon / Sci-Fi'),
  'meca': T('Mécanique'),
  'papier': T('Papier / cartonné'),
  'nature': T('Nature / organique'),
  'gadget': T('Gadget / électrique'),
  'glitch': T('Glitch / industriel'),
  'boite': T('Boîte à musique / vintage'),
  'doux': T('Doux (synthétique classique)'),
  'retro': T('Rétro 8-bit (synthétique)'),
  // Thèmes « instrument » : chaque GESTE = une courte note de l'instrument
  // (standard UI sound design : one-shot percussif par interaction, jamais
  // de mélodie) — clic = note aiguë, swipe = gliss, coche = mini-accord.
  'marimba': T('Marimba — touches en bois'),
  'vibra': T('Vibraphone — touches métal doux'),
  'carillon': T('Carillon — touches de cloche'),
  'piano': T('Piano — touches douces'),
  'harpe': T('Harpe — touches pincées'),
  'flute': T('Flûte — touches soufflées'),
  // Thèmes issus des packs gratuits téléchargés (Kenney = CC0, JDSherbert = gratuit) :
  // sons réels de bibliothèque UI, mappés geste par geste (voir assets/sfx/NOTICE.txt).
  'kenney': T('Classique Kenney (UI pro, CC0)'),
  'digital': T('Digital / électronique (Kenney, CC0)'),
  'pixel': T('Pixel 8-bit (JDSherbert)'),
  'scifi': T('Sci-Fi (JDSherbert)'),
  'bois': T('Bois / organique (JDSherbert)'),
  'silence': T('🔇 Silence (aucun son)'),
};

class SoundService {
  SoundService._();
  static final SoundService instance = SoundService._();
  AudioPlayer? _player; // créé paresseusement : aucun crash si le son est indisponible (tests, web…)
  AudioPlayer? _uiPlayer; // lecteur dédié aux sons d'UI (indépendant des rappels)

  /// Callback appelé quand un son est joué avec succès.
  /// Enveloppé dans Safe.run : un callback qui plante ne fait jamais planter l'app.
  void Function(String name)? onPlayed;

  /// Callback appelé quand un son échoue (asset absent, codec indisponible…).
  /// L'app peut s'en servir pour logger, afficher un retour discret, basculer
  /// de thème… sans jamais bloquer l'interface. Voir aussi le repli automatique
  /// de [playUi] sur le thème « classique ».
  void Function(String name, Object error)? onError;

  /// Tente de jouer [path] ; retourne true si OK, false sinon.
  /// Pattern 4 blocs : try / catch typé+catch-all / finally, plus les callbacks.
  Future<bool> _tryPlay(AudioPlayer player, String path, String name, double volume) async {
    try {
      await player.stop();
      await player.play(AssetSource(path), volume: volume);
      Safe.run('sound.onPlayed', () => onPlayed?.call(name), quiet: true);
      return true;
    } catch (e) {
      // toute erreur de lecture (asset absent, codec indisponible, plateforme
      // sans audio…) est absorbée ici et remontée via le callback onError.
      log.warn('son "$path" indisponible', e);
      Safe.run('sound.onError', () => onError?.call(name, e), quiet: true);
      return false;
    } finally {
      // point de nettoyage : rien à libérer tant que le player est réutilisé,
      // mais le bloc garantit la symétrie du pattern 4 blocs.
    }
  }

  /// Joue le son choisi dans les réglages (si les sons sont activés).
  /// En cas d'échec, repli sur le son « marimba » ; jamais d'exception qui fuit.
  Future<void> play([String? name]) async {
    final String n;
    try {
      final s = store.settings; // peut échouer si le store n'est pas encore init (tests)
      if (!s.soundEnabled) return;
      n = name ?? s.soundName;
    } catch (e) {
      log.warn('play: réglages illisibles, son ignoré', e);
      Safe.run('sound.onError', () => onError?.call(name ?? 'settings', e), quiet: true);
      return;
    }
    if (!availableSounds.containsKey(n)) return;
    _player ??= AudioPlayer();
    final ok = await _tryPlay(_player!, 'sounds/$n.wav', n, 0.6);
    if (!ok && n != 'marimba') {
      _player ??= AudioPlayer();
      await _tryPlay(_player!, 'sounds/marimba.wav', 'marimba', 0.6); // repli sûr
    }
  }

  String? _lastUiName; // anti-double : même son dans les 90 ms = un seul joue
  DateTime? _lastUiAt;

  /// Hook de test : si true, aucun [AudioPlayer] n'est créé — la lecture audio
  /// est simulée comme en échec (onError appelé, aucun crash, déterministe).
  /// Permet de tester les sons sans plateforme audio et sans fuite d'erreurs
  /// asynchrones entre tests.
  bool debugSkipAudio = false;

  /// Joue un son d'interface (clic, swipe, drop…).
  ///
  /// Court et discret (volume 0.35) ; respecte le réglage
  /// « Sons de l’app » + le réglage dédié « Sons d’interface » + le thème
  /// « Silence » (aucun son). Ne plante jamais : si le son du thème choisi
  /// échoue, on repli automatiquement sur le thème « classique ».
  Future<void> playUi(String name) async {
    final String theme;
    final double vol;
    try {
      final s = store.settings; // peut échouer si le store n'est pas encore init (tests)
      if (!s.soundEnabled || !s.uiSoundsEnabled) return;
      if (!uiSounds.containsKey(name)) return;
      // thème choisi : dossier sfx/<theme>/ ; « classique » = racine de sfx/
      theme = uiSoundThemes.containsKey(s.uiSoundTheme) ? s.uiSoundTheme : 'classique';
      if (theme == 'silence') return; // thème « aucun son » demandé explicitement
      vol = s.uiSoundVolume.clamp(0.0, 1.0); // volume réglable (slider dans les réglages)
    } catch (e) {
      log.warn('playUi: réglages illisibles, son ignoré', e);
      Safe.run('sound.onError', () => onError?.call(name, e), quiet: true);
      return;
    }
    // anti-double : un appui déclenche parfois deux appels (listener global + widget)
    final now = appNow();
    if (_lastUiName == name && _lastUiAt != null && now.difference(_lastUiAt!).inMilliseconds < 90) return;
    _lastUiName = name;
    _lastUiAt = now;
    if (debugSkipAudio) {
      // environnement de test : on simule un échec de lecture (pas de plateforme)
      Safe.run('sound.onError', () => onError?.call(name, StateError(T('audio ignoré (test)'))), quiet: true);
      return;
    }
    // extension : .mp3 d'abord, .ogg ensuite (thèmes Kenney en ogg — Android
    // lit l'Ogg Vorbis nativement ; si la plateforme refuse, repli classique)
    final base = theme == 'classique' ? 'sfx/$name' : 'sfx/$theme/$name';
    await Safe.runAsync('playUi($name)', () async {
      _uiPlayer ??= AudioPlayer();
      var ok = await _tryPlay(_uiPlayer!, '$base.mp3', name, vol);
      if (!ok) ok = await _tryPlay(_uiPlayer!, '$base.ogg', name, vol);
      if (!ok && theme != 'classique') {
        log.info('${T('repli du thème "')}$theme" vers "classique" pour "$name"');
        _uiPlayer ??= AudioPlayer();
        await _tryPlay(_uiPlayer!, 'sfx/$name.mp3', name, vol); // repli sur le thème par défaut
      }
    }, quiet: true);
  }
}
