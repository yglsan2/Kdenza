import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';

import 'engine.dart';
import 'store.dart';
import 'i18n.dart';

/// Nom du récepteur Android déclaré dans AndroidManifest.xml.
const String kAndroidWidgetName = 'AgendaWidgetProvider';

/// Met à jour le widget d'écran d'accueil avec les événements du jour.
/// 100 % local : aucune donnée ne sort du téléphone.
/// Ne fait rien sur PC / web (le widget n'existe que sur Android).
Future<void> updateHomeWidget() async {
  if (kIsWeb || !(Platform.isAndroid)) return;
  try {
    final now = appNow();
    final today = DateTime(now.year, now.month, now.day);
    final evs = store.eventsOn(today);
    // le wordmark « Kdenza » est affiché par le layout (ImageView centré) : le titre ne garde que la date
    final title = DateFormat('EEEE d MMM', gLocale).format(today);
    final buf = StringBuffer();
    // « 3 prochains blocs » : les 3 prochains créneaux horaires à venir
    final upcoming = nextTimedEventsAfter(now, store.visibleEvents, 3);
    if (upcoming.isNotEmpty) {
      buf.writeln(T('⏭ Prochains blocs :'));
      for (final e in upcoming) {
        final start = e.startMinutes!;
        final end = e.endMinutes;
        final hm = (int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
        final when = DateFormat('EEE d MMM', gLocale).format(e.date);
        buf.writeln('${e.emoji != null && e.emoji!.isNotEmpty ? '${e.emoji} ' : ''}$when · ${hm(start)}${end != null ? '–${hm(end)}' : ''}  ${e.title}');
      }
    } else {
      final free = freeMinutesUntilNext(now, evs);
      buf.writeln('${T('⏳ Rien de prévu bientôt — temps libre restant : ')}${free ~/ 60} h ${free % 60} min');
    }
    if (evs.isEmpty) {
      buf.writeln(T('Rien de prévu aujourd’hui ✨'));
    } else {
      for (final e in evs) {
        final time = e.startMinutes != null
            ? '${(e.startMinutes! ~/ 60).toString().padLeft(2, '0')}:${(e.startMinutes! % 60).toString().padLeft(2, '0')}'
            : '•';
        final star = e.priority >= 2 ? '★ ' : (e.priority == 1 ? '☆ ' : '');
        final check = e.isTask ? (e.done ? '☑ ' : '☐ ') : '';
        buf.writeln('$time  $check$star${e.title}');
      }
    }
    await HomeWidget.saveWidgetData<String>('widget_title', title);
    await HomeWidget.saveWidgetData<String>('widget_body', buf.toString());
    await HomeWidget.updateWidget(androidName: kAndroidWidgetName);
  } catch (e) {
    // le widget ne doit jamais faire planter l'app
    debugPrint('${T('home_widget: mise à jour ignorée (')}$e)');
  }
}
