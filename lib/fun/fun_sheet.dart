import 'dart:math' show Random;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/material.dart';

import '../i18n.dart';
import '../log.dart';
import '../models.dart';
import '../store.dart';
import '../views/week_view.dart' show showProfilesSheet;
import 'fun_en.dart';
import 'fortune_cookie_service.dart';
import 'horoscope_service.dart';

/// ============================================================================
/// Feuille « ✨ Mode fun » : horoscope du jour (signe, décan, thème astral,
/// phases de lune) + gâteau de chance 🥠 (quota : 2 gâteaux max par jour).
/// 100 % local (services repris de MoodCast, aucun appel réseau).
/// ============================================================================

/// Nombre de clics de refus humoristiques avant le « dernier gâteau ».
const int kFortuneRefusals = 10;

/// Refus anti-abus : pile de 10 phrases brassée chaque jour (aucune répétition
/// tant que l'utilisateur n'a pas cliqué 10 fois). Déterministe par jour.
@visibleForTesting
String refusalFor(String todayKey, int used) => _refusalFor(todayKey, used);

String _refusalFor(String todayKey, int used) {
  final idx = List<int>.generate(kFortuneRefusals, (i) => i);
  idx.shuffle(Random(todayKey.hashCode));
  return locFun(const [
    'Non mais sérieux, un gâteau à la fois 🥠😅',
    'Le four est en surchauffe là… 🥠🔥',
    'Tu veux vraiment tous les gâteaux ? Ils sont pour tout le monde 🥠',
    'Même le serveur de gâteaux fait grève 🥠🪧',
    'Patience, jeune padawan du biscuit 🥠🧘',
    'Les gâteaux ne sont pas un abonnement illimité 🥠',
    'Sérieusement ? Encore un clic ? 🥠👀',
    'Le quota de gâteaux n’est pas négociable 🥠🚔',
    'Tu testes la patience de l’app là, avoue 🥠😏',
    'Presque… mais non 🥠🙃',
  ][idx[(used - 1) % kFortuneRefusals]]);
}

/// Ouvre la feuille mode fun (horoscope du jour + gâteaux de chance).
Future<void> showFunSheet(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: _FunSheetBody(),
      ),
    ),
  );
}

/// Clé jour « aaaa-mm-jj » pour le quota de gâteaux de chance.
String _todayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class _FunSheetBody extends StatefulWidget {
  @override
  State<_FunSheetBody> createState() => _FunSheetBodyState();
}

class _FunSheetBodyState extends State<_FunSheetBody> {
  String? _fortune;
  String _profile = 'moi'; // horoscope affiché : fiche « Moi » ou « Invité »

  /// Nombre de clics sur le gâteau aujourd’hui (repart à zéro chaque jour).
  int _clicksToday(PlannerSettings s, DateTime now) =>
      s.funFortuneDay == _todayKey(now) ? s.funFortuneCount : 0;

  /// Gâteaux réellement ouverts aujourd’hui (1er clic + « dernière fois »).
  int _fortunesDrawn(int clicks) => (clicks >= 1 ? 1 : 0) + (clicks > kFortuneRefusals ? 1 : 0);

  /// Tirage d’un gâteau de chance avec anti-abus humoristique : 1er clic = gâteau,
  /// clics 2 à 10 = refus aléatoires (jamais les mêmes le même jour), 11e clic =
  /// « c’est la dernière fois » + un dernier gâteau, puis bouton désactivé jusqu’à demain.
  /// Pattern 4 blocs + logs.
  Future<void> _drawFortune() async {
    try {
      final now = appNow();
      final today = _todayKey(now);
      final s = store.settings;
      final used = _clicksToday(s, now);
      if (used > kFortuneRefusals) {
        // séquence terminée pour aujourd’hui
        log.info('fun_sheet: séquence gâteaux terminée pour $today ($used clics)');
        return;
      }
      if (used >= 1 && used <= kFortuneRefusals) {
        // refus humoristique, aucun tirage
        final msg = _refusalFor(today, used);
        log.info('fun_sheet: refus n°$used pour $today : $msg');
        await store.updateSettings(s.copyWith(funFortuneDay: today, funFortuneCount: used + 1));
        if (mounted) {
          setState(() {}); // rafraîchit le libellé du bouton (Encore un ! -> Dernière fois !)
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 3)));
        }
        return;
      }
      final f = FortuneCookieService.drawFortune();
      final last = used == kFortuneRefusals;
      await store.updateSettings(s.copyWith(funFortuneDay: today, funFortuneCount: used + 1));
      log.info('fun_sheet: gâteau ouvert (clic ${used + 1}${last ? ', dernière fois' : ''}) pour $today');
      if (mounted) {
        setState(() => _fortune = f);
        if (last) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(locFun('Bon d’accord, c’est bien parce que tu insistes… c’est la dernière fois ! 🥠😄')),
            duration: const Duration(seconds: 4),
          ));
        }
      }
    } on Exception catch (e) {
      log.warn('fun_sheet tirage gâteau: ignoré', e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Le gâteau reste coincé dans le four… réessayez 🥠🙂'))));
      }
    } catch (e, st) {
      log.error('fun_sheet tirage gâteau', e, st);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Le gâteau reste coincé dans le four… réessayez 🥠🙂'))));
      }
    } finally {
      // rien à nettoyer : le quota est persisté dans les settings
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final now = appNow();
    final clicks = _clicksToday(s, now);
    final drawn = _fortunesDrawn(clicks);
    final done = clicks > kFortuneRefusals;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            const Text('✨', style: TextStyle(fontSize: 20)),
            const SizedBox(width: 8),
            Expanded(child: Text(T('✨ Mode fun'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
            IconButton(tooltip: T('Fermer'), icon: const Icon(Icons.close), onPressed: () => Navigator.of(context).pop()),
          ]),
          const SizedBox(height: 6),
          if (!s.funHoroscope && !s.funFortuneCookie)
            Text(T('Activez le mode fun dans les réglages (roue crantée) pour débloquer les surprises ✨'),
                style: const TextStyle(color: Colors.grey, fontStyle: FontStyle.italic)),
          if (s.funHoroscope) ...[
            const SizedBox(height: 8),
            _horoscopeBlock(context, now),
          ],
          if (s.funFortuneCookie) ...[
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 10),
            Text('🥠 ${T('Gâteau de chance')}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            Text(T('Gâteaux ouverts aujourd’hui : ') + '$drawn/2',
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
            const SizedBox(height: 8),
            if (_fortune != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4)),
                ),
                child: Text('« $_fortune »', style: const TextStyle(fontSize: 14, fontStyle: FontStyle.italic)),
              ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.cookie_outlined),
                  label: Text(_fortune == null
                      ? T('Ouvrir un gâteau de chance 🥠')
                      : (done
                          ? T('Demain, un nouveau gâteau 🥠')
                          : (clicks == kFortuneRefusals ? T('Dernière fois ! 🥠') : T('Encore un ! 🥠')))),
                  onPressed: done ? null : _drawFortune,
                ),
              ),
            ]),
          ],
        ],
      ),
    );
  }

  /// Bloc horoscope : signe (d'après la date de naissance de la fiche choisie),
  /// décan, signe chinois, phase de lune + horoscopes jour / semaine / mois / année /
  /// chinois. Pattern 4 blocs + logs.
  Widget _horoscopeBlock(BuildContext context, DateTime now) {
    try {
      final s = store.settings;
      final moiBirth = DateTime.tryParse(s.moiBirthdate ?? '');
      final invBirth = DateTime.tryParse(s.inviteBirthdate ?? '');
      // aucune date de naissance renseignée -> guidage vers le panneau « Moi »
      if (moiBirth == null && invBirth == null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(T('🔮 Votre horoscope a besoin de votre date de naissance pour révéler votre signe ✨'),
                style: const TextStyle(color: Colors.grey, fontStyle: FontStyle.italic)),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.cake_outlined),
              label: Text(T('✨ Renseigner ma date de naissance dans « Moi »')),
              onPressed: () async {
                try {
                  Navigator.of(context).pop(); // ferme la feuille fun
                  await showProfilesSheet(context); // panneau « Moi » & « Invité »
                } on Exception catch (e) {
                  log.warn('fun_sheet: ouverture panneau Moi: ignoré', e);
                } catch (e, st) {
                  log.error('fun_sheet: ouverture panneau Moi', e, st);
                }
              },
            ),
          ],
        );
      }
      // si les deux fiches ont une date, l'utilisateur choisit laquelle lire
      if (moiBirth == null) {
        _profile = 'invite';
      } else if (invBirth == null) {
        _profile = 'moi';
      }
      final birth = _profile == 'moi' ? moiBirth! : invBirth!;
      final profileName = _profile == 'moi'
          ? (s.profileNameMoi.isEmpty ? T('Moi') : T(s.profileNameMoi))
          : (s.profileNameInvite.isEmpty ? T('Invité') : T(s.profileNameInvite));
      final sign = HoroscopeService.getSignForDate(birth);
      final decan = HoroscopeService.getDecanForDate(birth);
      final chinese = HoroscopeService.getChineseZodiacForDate(birth);
      final daily = HoroscopeService.dailyHoroscope(sign, now, decan: decan);
      final phaseName = HoroscopeService.moonPhaseName(HoroscopeService.moonPhase(now));
      final themeLabels = <String, String>{
        'amour': T('Amour'), 'travail': T('Travail'), 'sante': T('Santé'), 'chance': T('Chance'),
      };
      final weekStart = now.subtract(Duration(days: now.weekday - 1));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text('🔮 ${T('Horoscope du jour')} — ${sign.symbol} ${locFun(sign.name)} (${locFun(sign.element)})',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ),
            if (moiBirth != null && invBirth != null)
              ToggleButtons(
                isSelected: [_profile == 'moi', _profile == 'invite'],
                onPressed: (i) => setState(() => _profile = i == 0 ? 'moi' : 'invite'),
                borderRadius: BorderRadius.circular(8),
                constraints: const BoxConstraints(minHeight: 32, minWidth: 64),
                children: [Text(T('Moi')), Text(T('Invité'))],
              ),
          ]),
          if (moiBirth != null && invBirth != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(profileName, style: const TextStyle(fontSize: 11, color: Colors.grey)),
            ),
          const SizedBox(height: 4),
          Text('${T('Décan')} ${decan.decanNumber}ᵉ : ${locFun(decan.ruler)} — ${locFun(decan.trait)}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          Text('🐉 ${T('Signe chinois')} : ${locFun(chinese.animal)} ${locFun(chinese.element)}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          Text('🌙 ${T('Lune')} : $phaseName', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 8),
          Text(daily, style: const TextStyle(fontSize: 13.5)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in HoroscopeService.dailyThemes)
              Chip(
                label: Text('${t == 'amour' ? '❤️' : t == 'travail' ? '💼' : t == 'sante' ? '🌿' : '🍀'} ${themeLabels[t]}'),
                visualDensity: VisualDensity.compact,
              ),
          ]),
          const SizedBox(height: 4),
          for (final t in HoroscopeService.dailyThemes)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text('• ${themeLabels[t]} : ${HoroscopeService.dailyHoroscopeByTheme(sign, now, t, decan: decan)}',
                  style: const TextStyle(fontSize: 12)),
            ),
          const SizedBox(height: 6),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(left: 8),
            title: Text('🗓 ${T('Semaine')}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            children: [Text(HoroscopeService.weeklyHoroscope(sign, weekStart, decan: decan), style: const TextStyle(fontSize: 12.5))],
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(left: 8),
            title: Text('📅 ${T('Mois')}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            children: [Text(HoroscopeService.monthlyHoroscope(sign, now, decan: decan), style: const TextStyle(fontSize: 12.5))],
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(left: 8),
            title: Text('🎆 ${T('Année')} ${now.year}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            children: [Text(HoroscopeService.yearlyHoroscope(sign, now.year, decan: decan), style: const TextStyle(fontSize: 12.5))],
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(left: 8),
            title: Text('🐉 ${T('Horoscope chinois')}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            children: [
              Text('• ${T('Aujourd’hui')} : ${HoroscopeService.dailyHoroscopeChinese(chinese, now)}', style: const TextStyle(fontSize: 12.5)),
              Text('• ${T('Semaine')} : ${HoroscopeService.weeklyHoroscopeChinese(chinese, weekStart)}', style: const TextStyle(fontSize: 12.5)),
              Text('• ${T('Année')} ${HoroscopeService.getChineseZodiacForDate(now).chineseYear} : ${HoroscopeService.yearlyHoroscopeChinese(chinese, now.year)}', style: const TextStyle(fontSize: 12.5)),
            ],
          ),
        ],
      );
    } on Exception catch (e) {
      log.warn('fun_sheet horoscope: ignoré', e);
      return Text(T('Les astres sont cachés aujourd’hui… réessayez plus tard 🌫️'), style: const TextStyle(color: Colors.grey));
    } catch (e, st) {
      log.error('fun_sheet horoscope', e, st);
      return Text(T('Les astres sont cachés aujourd’hui… réessayez plus tard 🌫️'), style: const TextStyle(color: Colors.grey));
    } finally {
      // rien à nettoyer : tout est local et sans état persistant
    }
  }

}
