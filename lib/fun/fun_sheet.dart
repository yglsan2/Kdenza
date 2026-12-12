import 'package:flutter/material.dart';

import '../i18n.dart';
import '../log.dart';
import '../models.dart';
import '../safe.dart';
import '../store.dart';
import 'fun_en.dart';
import 'fortune_cookie_service.dart';
import 'horoscope_service.dart';

/// ============================================================================
/// Feuille « ✨ Mode fun » : horoscope du jour (signe, décan, thème astral,
/// phases de lune) + gâteau de chance 🥠.
/// 100 % local (services copiés depuis MoodCast, aucun appel réseau).
/// ============================================================================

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

class _FunSheetBody extends StatefulWidget {
  @override
  State<_FunSheetBody> createState() => _FunSheetBodyState();
}

class _FunSheetBodyState extends State<_FunSheetBody> {
  String? _fortune;

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final now = appNow();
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
                  label: Text(_fortune == null ? T('Ouvrir un gâteau de chance 🥠') : T('Encore un ! 🥠')),
                  onPressed: () => setState(() => _fortune = FortuneCookieService.drawFortune()),
                ),
              ),
            ]),
          ],
        ],
      ),
    );
  }

  /// Bloc horoscope du jour : signe (d'après la date de naissance de « Moi »),
  /// décan, signe chinois, phase de lune + texte du jour. Pattern 4 blocs + logs.
  Widget _horoscopeBlock(BuildContext context, DateTime now) {
    try {
      final birth = DateTime.tryParse(store.settings.moiBirthdate ?? '');
      if (birth == null) {
        return Text(T('Date de naissance de « Moi » non renseignée — réglez-la dans le profil pour connaître votre signe ✨'),
            style: const TextStyle(color: Colors.grey, fontStyle: FontStyle.italic));
      }
      final sign = HoroscopeService.getSignForDate(birth);
      final decan = HoroscopeService.getDecanForDate(birth);
      final chinese = HoroscopeService.getChineseZodiacForDate(birth);
      final text = HoroscopeService.dailyHoroscope(sign, now, decan: decan);
      final phaseName = HoroscopeService.moonPhaseName(HoroscopeService.moonPhase(now));
      final themeLabels = <String, String>{
        'amour': T('Amour'), 'travail': T('Travail'), 'sante': T('Santé'), 'chance': T('Chance'),
      };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('🔮 ${T('Horoscope du jour')} — ${sign.symbol} ${locFun(sign.name)} (${locFun(sign.element)})',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 4),
          Text('${T('Décan')} ${decan.decanNumber}ᵉ : ${locFun(decan.ruler)} — ${locFun(decan.trait)}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          Text('🐉 ${T('Signe chinois')} : ${locFun(chinese.animal)} ${locFun(chinese.element)}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          Text('🌙 ${T('Lune')} : $phaseName', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 8),
          Text(text, style: const TextStyle(fontSize: 13.5)),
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
