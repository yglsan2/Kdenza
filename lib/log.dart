import 'package:flutter/foundation.dart';

/// ============================================================================
/// Logger minimal de Kdenza.
///
/// Niveaux : debug / info / warn / error. Tout passe par `debugPrint`
/// (visible dans la console Flutter ; rien n'est envoyé sur le réseau).
/// En release, seuls warn et error sont affichés pour alléger la console.
/// ============================================================================

enum LogLevel { debug, info, warn, error }

class AppLog {
  AppLog._();
  static final AppLog instance = AppLog._();

  /// Active les logs verbeux (debug/info). Off par défaut en release.
  bool verbose = kDebugMode;

  void _emit(LogLevel level, String message, [Object? error, StackTrace? st]) {
    if (!verbose && level.index < LogLevel.warn.index) return;
    final tag = ['DBG', 'INF', 'WRN', 'ERR'][level.index];
    debugPrint('[$tag] $message${error != null ? ' — $error' : ''}');
    if (st != null && level == LogLevel.error) debugPrint(st.toString());
  }

  void debug(String m) => _emit(LogLevel.debug, m);
  void info(String m) => _emit(LogLevel.info, m);
  void warn(String m, [Object? e]) => _emit(LogLevel.warn, m, e);

  /// Erreur : toujours loguée, avec l'exception et la stack trace.
  void error(String m, [Object? e, StackTrace? st]) =>
      _emit(LogLevel.error, m, e, st ?? (e is Error ? e.stackTrace : null));
}

/// Raccourci global : `log.info('...')`.
final log = AppLog.instance;
