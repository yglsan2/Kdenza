import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import '../log.dart';
import '../store.dart';
import '../i18n.dart';

/// Canal natif (Android) pour poser FLAG_SECURE quand l'app est verrouillée :
/// l'agenda n'apparaît alors ni dans les captures d'écran, ni dans les
/// vignettes du sélecteur d'applications récentes.
const MethodChannel _secureChannel = MethodChannel('kdenza/secure');

/// Active/désactive FLAG_SECURE. Ne fait jamais échouer l'app (ex. sur
/// Windows, où le canal n'existe pas : on logue et on ignore).
void _setSecureFlag(bool secure) {
  try {
    _secureChannel.invokeMethod('setSecure', {'secure': secure}).catchError((e) {
      log.warn(T('FLAG_SECURE indisponible (hors Android ?)'), e);
      return null;
    });
  } catch (e, st) {
    log.error('FLAG_SECURE', e, st);
  }
}

/// Verrouillage de l'app (gratuit, façon fonction Pro de les apps propriétaires) :
/// PIN 4 chiffres + biométrie (empreinte / Windows Hello) si activée.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});

  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> {
  bool _unlocked = false;
  String _pin = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    // si pas de PIN réglé, aucun verrou
    if (store.settings.appLockPin == null) {
      _unlocked = true;
      _setSecureFlag(false);
    } else {
      _setSecureFlag(true); // verrouillé au démarrage
      _tryBiometric();
    }
  }

  /// Applique FLAG_SECURE dès que l'état de verrouillage change (sans
  /// bloquer le build : exécution post-frame).
  void _syncSecure() {
    final wantSecure = store.settings.appLockPin != null && !_unlocked;
    SchedulerBinding.instance.addPostFrameCallback((_) => _setSecureFlag(wantSecure));
  }

  Future<void> _tryBiometric() async {
    if (!store.settings.useBiometric) return;
    try {
      final localAuth = LocalAuthentication();
      final ok = await localAuth.authenticate(
        localizedReason: T('Déverrouiller Kdenza'),
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
      );
      if (ok && mounted) {
        setState(() {
          _unlocked = true;
          _syncSecure();
        });
      }
    } catch (_) {
      // biométrie indisponible : le PIN suffit
    }
  }

  void _onDigit(String d) {
    if (_pin.length >= 4) return;
    setState(() {
      _pin += d;
      _error = null;
    });
    if (_pin.length == 4) {
      if (_pin == store.settings.appLockPin) {
        store.clearLockRequest();
        setState(() {
          _unlocked = true;
          _syncSecure();
        });
      } else {
        setState(() {
          _pin = '';
          _error = T('PIN incorrect');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // reverrouillage demandé depuis le menu « Verrouiller maintenant »
    if (_unlocked && !store.lockRequested) return widget.child;
    if (store.lockRequested) {
      _unlocked = false;
      _syncSecure(); // on re-pose FLAG_SECURE
    }
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // logo Kdenza (tuile) au-dessus du cadenas
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.asset('assets/branding/kdanz_icon.png', width: 72, height: 72, fit: BoxFit.cover),
            ),
            const SizedBox(height: 10),
            const Icon(Icons.lock_outline, size: 40),
            const SizedBox(height: 12),
             Text(T('Kdenza est verrouillé'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 16),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(4, (i) => Container(
                width: 14,
                height: 14,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(),
                  color: i < _pin.length ? Theme.of(context).colorScheme.primary : Colors.transparent,
                ),
              )),
            ),
            const SizedBox(height: 20),
            for (final row in [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
              ['', '0', '<'],
            ])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final d in row)
                    SizedBox(
                      width: 64,
                      height: 52,
                      child: TextButton(
                        onPressed: d.isEmpty
                            ? null
                            : d == '<'
                                ? () => setState(() => _pin = _pin.isEmpty ? _pin : _pin.substring(0, _pin.length - 1))
                                : () => _onDigit(d),
                        child: Text(d, style: const TextStyle(fontSize: 20)),
                      ),
                    ),
                ],
              ),
            if (store.settings.useBiometric) ...[
              const SizedBox(height: 10),
              TextButton.icon(
                icon: const Icon(Icons.fingerprint),
                label:  Text(T('Empreinte / Windows Hello')),
                onPressed: _tryBiometric,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Définit ou retire le PIN de verrouillage (4 chiffres).
Future<void> configureLockPin(BuildContext context) async {
  String pin = '';
  String confirm = '';
  bool confirming = false;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title:  Text(T('Verrouillage de l’appli')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(confirming ? T('Confirmez le PIN') : T('Choisissez un PIN à 4 chiffres')),
            const SizedBox(height: 12),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(4, (i) => Container(
                width: 16,
                height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(),
                  color: i < (confirming ? confirm : pin).length ? Colors.black : Colors.transparent,
                ),
              )),
            ),
            const SizedBox(height: 12),
            for (final row in [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
              ['', '0', '<'],
            ])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final d in row)
                    SizedBox(
                      width: 52,
                      height: 44,
                      child: TextButton(
                        onPressed: d.isEmpty
                            ? null
                            : d == '<'
                                ? () => setState(() {
                                      final cur = confirming ? confirm : pin;
                                      if (confirming) {
                                        confirm = cur.isEmpty ? cur : cur.substring(0, cur.length - 1);
                                      } else {
                                        pin = cur.isEmpty ? cur : cur.substring(0, cur.length - 1);
                                      }
                                    })
                                : () => setState(() {
                                      if (confirming) {
                                        if (confirm.length < 4) confirm += d;
                                      } else if (pin.length < 4) {
                                        pin += d;
                                      }
                                      if (!confirming && pin.length == 4) confirming = true;
                                      if (confirming && confirm.length == 4) {
                                        if (confirm == pin) {
                                          store.updateSettings(store.settings.copyWith(appLockPin: pin));
                                          Navigator.of(ctx).pop();
                                        } else {
                                          pin = '';
                                          confirm = '';
                                          confirming = false;
                                          ScaffoldMessenger.of(ctx).showSnackBar( SnackBar(content: Text(T('PIN différent, recommencez'))));
                                        }
                                      }
                                    }),
                        child: Text(d, style: const TextStyle(fontSize: 18)),
                      ),
                    ),
                ],
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (store.settings.appLockPin != null) {
                store.updateSettings(store.settings.copyWith(appLockPin: null, useBiometric: false));
              }
              Navigator.of(ctx).pop();
            },
            child:  Text(T('Désactiver')),
          ),
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child:  Text(T('Annuler'))),
        ],
      ),
    ),
  );
}
