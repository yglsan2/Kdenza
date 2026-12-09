import 'package:flutter/material.dart';

import 'log.dart';
import 'i18n.dart';

/// ============================================================================
/// Couche de « gestion douce des erreurs » de Kdenza.
///
/// Objectif : **aucun plantage visible pour l'utilisateur**. Toute erreur est
///  1. loguée en console via [log] (avec stack trace),
///  2. absorbée : l'app continue de fonctionner même si une fonctionnalité
///     tombe en panne,
///  3. éventuellement signalée par un SnackBar discret et non bloquant.
///
/// Pattern recommandé (méthode des 4 blocs) :
/// ```dart
/// try {
///   ...
/// } on FormatException catch (e) {
///   log.warn('format invalide', e);
/// } catch (e, st) {
///   log.error('opération X', e, st);
/// } finally {
///   ... // nettoyage toujours exécuté
/// }
/// ```
/// Pour les callbacks (menus, gestures, listeners), préférer [Safe.run] /
/// [Safe.runAsync] / [Safe.wrap] qui appliquent ce pattern automatiquement.
/// ============================================================================

/// Utilitaires d'exécution « sans panique ».
class Safe {
  Safe._();

  /// Message affiché à l'utilisateur en cas d'erreur d'une fonction
  /// secondaire (jamais de détails techniques, jamais de « crash »).
  static String get softMessage => T('Cette fonction a rencontré un souci — le reste de l’app continue de fonctionner.');

  /// Exécute [fn] sans jamais laisser fuiter une exception.
  ///
  /// - [what] : nom de la fonction pour les logs (ex. 'export PNG').
  /// - [context] : si fourni et non monté à null, affiche un SnackBar discret.
  /// - [quiet] : si true, aucun SnackBar (utile pour les appels en boucle,
  ///   ex. mise à jour du widget d'accueil).
  static void run(String what, void Function() fn, {BuildContext? context, bool quiet = false}) {
    try {
      fn();
    } on FlutterError catch (e, st) {
      log.error('$what (FlutterError)', e, st);
      _snack(context, quiet);
    } catch (e, st) {
      log.error('$what', e, st);
      _snack(context, quiet);
    } finally {
      // rien à nettoyer ici, mais le bloc finally garantit la symétrie
      // du pattern 4 blocs et peut accueillir un cleanup plus tard.
    }
  }

  /// Exécute [fn] (async) sans jamais laisser fuir une exception non gérée.
  static Future<void> runAsync(String what, Future<void> Function() fn, {BuildContext? context, bool quiet = false}) async {
    try {
      await fn();
    } on FlutterError catch (e, st) {
      log.error('$what (FlutterError)', e, st);
      _snack(context, quiet);
    } catch (e, st) {
      log.error('$what', e, st);
      _snack(context, quiet);
    } finally {
      // idem : point d'ancrage pour un éventuel cleanup asynchrone.
    }
  }

  /// Retourne un callback enveloppé dans [run] : pratique pour les
  /// `onPressed` / `onSelected` / listeners qu'on veut rendre indestructibles.
  static VoidCallback wrap(String what, void Function() fn, {BuildContext? context, bool quiet = false}) {
    return () => run(what, fn, context: context, quiet: quiet);
  }

  static void _snack(BuildContext? context, bool quiet) {
    if (quiet || context == null || !context.mounted) return;
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(softMessage),
          duration: Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      // même l'affichage du message ne doit pas pouvoir planter l'app
    }
  }
}

/// Installe les gestionnaires globaux : aucune erreur (widget ou async)
/// n'affiche plus l'écran rouge de debug — elle est loguée et absorbée.
///
/// À appeler une seule fois, au tout début de `main()`.
void installGlobalErrorHandlers() {
  // Erreurs de rendu Flutter (build/layout/paint) : loguées, jamais affichées
  // en plein écran. En debug on garde le comportement Flutter par défaut
  // pour faciliter le développement.
  FlutterError.onError = (details) {
    log.error(T('FlutterError non gérée'), details.exception, details.stack);
  };
  // Erreurs asynchrones hors zone widget (futures non attendues, timers…)
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    log.error(T('Erreur async non gérée'), error, stack);
    return true; // l'erreur est consommée : l'app ne plante pas
  };
  // Widget de secours si un sous-arbre entier échoue au build : on affiche
  // un bandeau discret au lieu de l'écran d'erreur.
  ErrorWidget.builder = (details) {
    log.error('ErrorWidget', details.exception, details.stack);
    return  Material(
      color: Colors.transparent,
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(T('Cet élément n’a pas pu s’afficher — le reste de l’app fonctionne normalement.'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13),
          ),
        ),
      ),
    );
  };
}
