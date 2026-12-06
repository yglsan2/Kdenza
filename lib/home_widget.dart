import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';

import 'engine.dart';
import 'store.dart';

/// Nom du récepteur Android déclaré dans AndroidManifest.xml.
const String kAndroidWidgetName = 'AgendaWidgetProvider';

/// Met à jour le widget d'écran d'accueil avec les événements du jour.
/// 100 % local : aucune donnée ne sort du téléphone.
/// Ne fait rien sur PC / web (le widget n'existe que sur Android).
Future<void> updateHomeWidget() async {
  if (kIsWeb || !(Platform.isAndroid)) return;
  try {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final evs = store.eventsOn(today);
    final title = 'Agenda Libre — ${DateFormat('EEEE d MMM', 'fr').format(today)}';
    final buf = StringBuffer();
    // ligne « Maintenant » façon Ezenda : prochain créneau + temps libre
    final next = nextTimedEventAfter(now, store.visibleEvents);
    if (next != null) {
      final start = next.startMinutes!;
      final inMin = DateTime(next.date.year, next.date.month, next.date.day)
          .add(Duration(minutes: start))
          .difference(now)
          .inMinutes;
      buf.writeln('⏭ ${next.title} à ${(start ~/ 60).toString().padLeft(2, '0')}:${(start % 60).toString().padLeft(2, '0')} (dans ${inMin ~/ 60} h ${inMin % 60} min)');
    } else {
      final free = freeMinutesUntilNext(now, evs);
      buf.writeln('⏳ Temps libre restant : ${free ~/ 60} h ${free % 60} min');
    }
    if (evs.isEmpty) {
      buf.writeln('Rien de prévu aujourd’hui ✨');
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
    debugPrint('home_widget: mise à jour ignorée ($e)');
  }
}
