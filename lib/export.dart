import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'models.dart';
import 'store.dart';
import 'i18n.dart';

/// Export de la semaine en **PDF imprimable** (A4 paysage, couleurs des
/// jours, cases à cocher) — la fonction "Pro" de Wickely, ici gratuite.
Future<File> exportWeekPdf(DateTime weekStart) async {
  final s = store.settings;
  final monday = startOfWeekFor(weekStart, s.startOfWeek);
  final weekNum = isoWeekNumber(addDays(monday, 3));
  final days = List.generate(7, (i) => addDays(monday, i));

  final doc = pw.Document();
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(24),
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            '${T('Semaine ')}$weekNum — ${DateFormat('d MMMM yyyy', gLocale).format(days.first)} au ${DateFormat('d MMMM yyyy', gLocale).format(days.last)}',
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 10),
          pw.Expanded(
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                for (final d in days)
                  pw.Expanded(
                    child: pw.Container(
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.grey400),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                        children: [
                          // en-tête coloré avec la couleur du jour
                          pw.Container(
                            color: PdfColor.fromInt(s.weekdayColor(d.weekday)),
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Column(
                              children: [
                                pw.Text(
                                  DateFormat('EEEE', gLocale).format(d),
                                  style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                                ),
                                pw.Text(
                                  '${d.day}',
                                  style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                                ),
                              ],
                            ),
                          ),
                          pw.Expanded(
                            child: pw.Padding(
                              padding: const pw.EdgeInsets.all(6),
                              child: pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.start,
                                children: [
                                  for (final e in store.eventsOn(d))
                                    pw.Padding(
                                      padding: const pw.EdgeInsets.only(bottom: 4),
                                      child: pw.Row(
                                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                                        children: [
                                          if (e.isTask)
                                            pw.Container(
                                              width: 9,
                                              height: 9,
                                              margin: const pw.EdgeInsets.only(right: 4, top: 2),
                                              decoration: pw.BoxDecoration(border: pw.Border.all()),
                                            ),
                                          pw.Expanded(
                                            child: pw.Text(
                                              '${e.emoji != null ? '${e.emoji} ' : ''}${e.isTask ? '' : '${_hm(e.startMinutes!)} '}${e.title}',
                                              style: pw.TextStyle(
                                                fontSize: 9,
                                                decoration: e.done ? pw.TextDecoration.lineThrough : null,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Text('${T('Kdenza — visual time planner libre, généré le ')}${DateFormat('d/MM/yyyy HH:mm', gLocale).format(appNow())}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey)),
        ],
      ),
    ),
  );

  final bytes = await doc.save();
  final dir = await getApplicationDocumentsDirectory();
  final file = File('${dir.path}/semaine_${monday.year}-W$weekNum.pdf');
  await file.writeAsBytes(bytes);
  return file;
}

/// Export de la vue semaine en **image PNG** (pour partager, imprimer…).
Future<File> exportWeekPng(GlobalKey boundaryKey, DateTime weekStart) async {
  final ctx = boundaryKey.currentContext;
  if (ctx == null) throw StateError(T('vue semaine non montée'));
  final boundary = ctx.findRenderObject() as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 2.0);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  if (byteData == null) throw StateError('capture impossible');
  final dir = await getApplicationDocumentsDirectory();
  final monday = startOfWeekFor(weekStart, store.settings.startOfWeek);
  final file = File('${dir.path}/semaine_${monday.year}-${monday.month.toString().padLeft(2, '0')}-${monday.day.toString().padLeft(2, '0')}.png');
  await file.writeAsBytes(byteData.buffer.asUint8List());
  return file;
}

String _hm(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}
