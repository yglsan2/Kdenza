import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../safe.dart';
import '../sounds.dart';
import '../palette.dart';
import '../emojis.dart';
import '../integrations/links.dart';
import '../dev_jargon.dart';
import '../taskauto.dart';
import '../geo/travel.dart';
import '../meeting_note.dart';
import 'color_picker.dart';
import '../store.dart';
import '../engine.dart';
import 'widgets.dart';
import 'inbox_panel.dart' show showEditShopDialog;
import '../i18n.dart';

/// Bottom sheet d'édition d'un événement/tâche : titre, jour, horaires,
/// catégorie (code couleur), récurrence, rappel, note. Tout est gratuit.
Future<void> showEventEditor(
  BuildContext context,
  PlannerStore store, {
  PlannerEvent? event,
  DateTime? initialDay,
  int? initialStartMinutes,
  String? initialCategoryId,
  String? sharedOwnerId, // édition collaborative : pousse au proprio du planning partagé
  required void Function(DateTime) onOpenDay,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).cardColor,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => _EventEditor(
      store: store,
      event: event,
      initialDay: initialDay,
      initialStartMinutes: initialStartMinutes,
      initialCategoryId: initialCategoryId,
      sharedOwnerId: sharedOwnerId,
      onOpenDay: onOpenDay,
    ),
  );
}

class _EventEditor extends StatefulWidget {
  const _EventEditor({required this.store, this.event, this.initialDay, this.initialStartMinutes, this.initialCategoryId, this.sharedOwnerId, required this.onOpenDay});

  final PlannerStore store;
  final PlannerEvent? event;
  final DateTime? initialDay;
  final int? initialStartMinutes;
  final String? initialCategoryId;
  final String? sharedOwnerId;
  final void Function(DateTime) onOpenDay;

  @override
  State<_EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<_EventEditor> {
  late TextEditingController _title;
  late TextEditingController _note;
  late TextEditingController _place;
  String? _travelMode;
  double? _placeKm;
  late DateTime _day;
  bool _timed = false;
  int _start = 9 * 60;
  int _end = 10 * 60;
  String? _categoryId;
  int? _customColor;
  String? _emoji;
  // navigation hiérarchique du pack info : rubrique puis sous-catégorie choisies
  String? _jCat;
  String? _jGroup;
  // l'emoji se choisit via le sélecteur dédié (showEmojiPicker, bottom sheet)
  Recurrence _rec = const Recurrence();
  int? _reminder;
  bool _done = false;
  String _owner = 'moi';
  int _priority = 0;
  String? _shopId;
  List<SubTask> _subtasks = []; // checklist du bloc (checklist de sous-tâches)
  final _subtaskCtrl = TextEditingController();
  List<String> _attachments = []; // pièces jointes (📷 photo, 🖼️ image galerie, 📄 fichier)
  String? _videoLink; // lien visio (Meet/Zoom/Teams) — bouton « Rejoindre » sur le bloc
  bool _bufferAfter = false; // tampon de 10 min après l'appel visio

  @override
  void initState() {
    super.initState();
    final e = widget.event;
    _title = TextEditingController(text: e?.title ?? '');
    _note = TextEditingController(text: e?.note ?? '');
    _place = TextEditingController(text: e?.place ?? '');
    _travelMode = e?.travelMode;
    _placeKm = e?.placeKm;
    _day = DateTime(
      (e?.date ?? widget.initialDay ?? appNow()).year,
      (e?.date ?? widget.initialDay ?? appNow()).month,
      (e?.date ?? widget.initialDay ?? appNow()).day,
    );
    // un créneau tapé sur la grille ouvre directement en mode « Horaire »
    _timed = e?.startMinutes != null || widget.initialStartMinutes != null;
    _start = e?.startMinutes ?? widget.initialStartMinutes ?? 9 * 60;
    _end = e?.endMinutes ?? (_start + 60);
    _categoryId = e?.categoryId ?? widget.initialCategoryId;
    _customColor = e?.customColor;
    _emoji = e?.emoji;
    // l'emoji existant est remis en tête du titre (il sera ré-extrait à l'enregistrement)
    if (_emoji != null && !_title.text.startsWith(_emoji!)) {
      _title.text = '$_emoji ${_title.text}';
    }
    _rec = e?.recurrence ?? const Recurrence();
    _reminder = e?.reminderMinutes ?? store.settings.defaultReminderMinutes;
    _done = e?.done ?? false;
    _owner = e?.owner ?? widget.store.settings.profile;
    _priority = e?.priority ?? 0;
    _shopId = e?.shopId;
    _subtasks = List<SubTask>.from(e?.subtasks ?? const []);
    _attachments = List<String>.from(e?.attachments ?? const []);
    _videoLink = e?.videoLink ?? videoLinkIn('${e?.title ?? ''} ${e?.note ?? ''}');
    _bufferAfter = e?.bufferAfter ?? false;
    // Zéro friction : si le presse-papiers contient un lien visio (copié depuis
    // Meet/Zoom/Teams/Outlook), on propose de l'ajouter en un tap. La lecture
    // du presse-papiers n'est possible que dans un geste utilisateur : ici on
    // est dans le tap qui ouvre l'éditeur, donc autorisé.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _videoLink != null) return;
      try {
        final data = await Clipboard.getData(Clipboard.kTextPlain);
        final clip = data?.text ?? '';
        final v = videoLinkIn(clip);
        if (v != null && mounted) setState(() => _clipVisio = v);
      } catch (_) {
        // presse-papiers illisible (pas de geste) → on ignore silencieusement
      }
    });
  }

  String? _clipVisio; // lien visio détecté dans le presse-papiers à l'ouverture

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    _subtaskCtrl.dispose();
    super.dispose();
    // _emojiSearch supprimé : la recherche vit dans le sélecteur d'emoji
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      locale: const Locale('fr'),
    );
    if (picked != null) setState(() => _day = picked);
  }

  /// Encart déroulant d'horaire (tranches de 30 min) : fiable sur mobile comme
  /// sur PC, et l'heure de fin est bien prise en compte à l'enregistrement.
  Widget _timeDropdown(bool isStart, PlannerSettings s) {
    final cur = isStart ? _start : _end;
    // NB : le libellé « Début »/« Fin » est un Text AU-DESSUS du champ, pas un labelText
    // flottant : avec un labelText, un changement programmatique de `value` (puces +15 min…)
    // laissait le libellé en place, chevauchant l'horaire affiché.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 2),
          child: Text(isStart ? T('Début') : T('Fin'), style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontWeight: FontWeight.w600)),
        ),
        DropdownButtonFormField<int>(
      value: cur, // value (pas initialValue) : le menu suit toujours l'état courant (_start/_end)
      isExpanded: true,
      decoration: InputDecoration(
        border: const OutlineInputBorder(),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        prefixIcon: Icon(isStart ? Icons.access_time : Icons.access_time_filled, size: 18),
      ),
      // pas de 15 min de 0 h à 24 h (0..1440) : toute valeur snappée (15/30/60) est dedans
      items: List.generate(97, (i) => i * 15)
          .map((m) => DropdownMenuItem<int>(value: m, child: Text(fmtTime(context, m, s.use24hEffective))))
          .toList(),
      onChanged: (v) {
        if (v == null) return;
        setState(() {
          if (isStart) {
            _start = v;
            if (_end <= _start) _end = (_start + 60).clamp(0, 1440);
          } else {
            _end = v > _start ? v : _start + 60;
          }
        });
      },
    ),
      ],
    );
  }

  /// Ajoute la sous-tâche saisie (checklist du bloc). Champ vide + clic sur « + » :
  /// on ajoute une sous-tâche par défaut (le bouton ne fait jamais « rien »).
  void _addSubtask() {
    var t = _subtaskCtrl.text.trim();
    if (t.isEmpty) t = T('Nouvelle sous-tâche');
    setState(() {
      _subtasks = [..._subtasks, SubTask(id: '${appNow().millisecondsSinceEpoch}-$t', text: t)];
      _subtaskCtrl.clear();
    });
  }

  /// Nom affichable d'une pièce jointe (dernier segment du chemin).
  static String _attachmentName(String path) {
    final p = path.replaceAll('\\', '/');
    return p.split('/').last;
  }

  /// Émoji selon le type de fichier (image → 🖼️, sinon 📄).
  static String _attachmentEmoji(String path) {
    final n = _attachmentName(path).toLowerCase();
    if (n.endsWith('.jpg') || n.endsWith('.jpeg') || n.endsWith('.png') || n.endsWith('.gif') || n.endsWith('.webp') || n.endsWith('.heic')) return '🖼️';
    return '📄';
  }

  /// Fenêtre contextuelle « Joindre photo ou fichier » : 3 options avec émojis.
  /// Toute erreur (permission refusée, plugin indisponible…) est absorbée : l'app continue.
  Future<void> _pickAttachment() async {
    SoundService.instance.playUi('click');
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
             Padding(
              padding: EdgeInsets.all(12),
              child: Text(T('📎 Joindre photo ou fichier'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ),
            ListTile(
              leading: const Text('📷', style: TextStyle(fontSize: 24)),
              title:  Text(T('Prendre une photo'), style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle:  Text(T('appareil photo')),
              onTap: () async {
                Navigator.pop(ctx);
                await Safe.runAsync('pickImage.camera', () async {
                  final x = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 85);
                  if (x != null && mounted) setState(() => _attachments.add(x.path));
                }, quiet: true);
                if (mounted) setState(() {});
              },
            ),
            ListTile(
              leading:  Text(T('🖼️'), style: TextStyle(fontSize: 24)),
              title:  Text(T('Image de la galerie'), style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle:  Text(T('une ou plusieurs images existantes')),
              onTap: () async {
                Navigator.pop(ctx);
                await Safe.runAsync('pickImage.gallery', () async {
                  final xs = await ImagePicker().pickMultiImage(imageQuality: 85);
                  if (xs.isNotEmpty && mounted) setState(() => _attachments.addAll(xs.map((x) => x.path)));
                }, quiet: true);
                if (mounted) setState(() {});
              },
            ),
            ListTile(
              leading: const Text('📄', style: TextStyle(fontSize: 24)),
              title:  Text(T('Fichier local'), style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle:  Text(T('PDF, doc, vidéo, audio…')),
              onTap: () async {
                Navigator.pop(ctx);
                await Safe.runAsync('pickFile', () async {
                  final r = await FilePicker.platform.pickFiles(allowMultiple: true);
                  if (r != null && r.files.isNotEmpty && mounted) {
                    setState(() => _attachments.addAll(r.files.map((f) => f.path ?? f.name)));
                  }
                }, quiet: true);
                if (mounted) setState(() {});
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar( SnackBar(content: Text(T('Indiquez un titre'))));
      return;
    }
    // un emoji en tête du titre est extrait dans le champ dédié (affiché une seule fois)
    // canonicalFr : une saisie faite en EN (« Meeting ») est re-stockée en FR (« Réunion »)
    var title = canonicalFr(_title.text.trim());
    String? emoji = _emoji;
    final (em, rest) = splitLeadingEmoji(title);
    if (em != null) {
      emoji = em;
      title = rest;
    }
    final e = PlannerEvent(
      id: widget.event?.id ?? appNow().millisecondsSinceEpoch.toString(),
      title: title,
      date: _day,
      startMinutes: _timed ? _start : null,
      endMinutes: _timed ? _end : null,
      categoryId: _categoryId,
      recurrence: _rec,
      reminderMinutes: _timed ? _reminder : null,
      done: _done,
      note: _note.text.trim(),
      customColor: _customColor,
      emoji: emoji,
      carried: widget.event?.carried ?? false,
      owner: _owner,
      priority: _priority,
      shopId: _shopId,
      subtasks: [for (final st in _subtasks) st.copyWith(text: canonicalFr(st.text))], // stockage FR canonique
      attachments: _attachments,
      videoLink: _videoLink ?? videoLinkIn('$title ${_note.text}'),
      bufferAfter: _bufferAfter,
      place: _place.text.trim().isEmpty ? null : _place.text.trim(),
      placeKm: _placeKm,
      travelMode: _travelMode,
    );
    var ev = e;
    // TÂCHES AUTO : à la création, si l'utilisateur a laissé vide, on suggère
    // catégorie / priorité / emoji d'après le texte saisi ; et les lignes « ☐ … »
    // de la note deviennent des sous-tâches (dédoublonnées).
    if (widget.event == null) {
      final txt = '${ev.title} ${ev.note}';
      final sugCat = ev.categoryId == null ? suggestCategory(txt, widget.store.categories) : null;
      final sugPrio = ev.priority == 0 ? suggestPriority(txt) : 0;
      final sugEmoji = ev.emoji == null ? suggestEmoji(txt) : null;
      if (sugCat != null || sugPrio > 0 || sugEmoji != null) {
        ev = ev.copyWith(
          categoryId: sugCat?.id ?? ev.categoryId,
          priority: sugPrio > 0 ? sugPrio : ev.priority,
          emoji: sugEmoji ?? ev.emoji,
        );
      }
      final actions = extractActionItems(ev.note);
      if (actions.isNotEmpty) {
        final subs = [...ev.subtasks];
        for (final a in actions) {
          if (!subs.any((s) => s.text == a)) subs.add(SubTask(id: '${ev.id}-act-${subs.length}', text: a));
        }
        ev = ev.copyWith(subtasks: subs);
      }
    }
    // alerte de conflit (non bloquante) : un bloc existe déjà sur ce créneau // peut être déplacé vers un créneau libre (choix « move » ci-dessous)
    final conflicts = widget.store.conflictsFor(e);
    if (conflicts.isNotEmpty && context.mounted) {
      final c = conflicts.first;
      final cStart = c.startMinutes ?? 0;
      final cEnd = c.endMinutes ?? cStart + 30;
      String hm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}h${(m % 60).toString().padLeft(2, '0')}';
      // créneaux libres suivants (pour proposer un déplacement, façon « trouver un horaire »)
      final dur = ((e.endMinutes ?? 0) - (e.startMinutes ?? 0));
      final slots = findFreeSlots(
        events: widget.store.visibleEvents,
        from: appNow(),
        durationMinutes: dur <= 0 ? 30 : dur,
        daysAhead: 7,
        maxResults: 3,
        snapMinutes: widget.store.settings.snapMinutes,
        bufferAfter: widget.store.bufferAfterFor,
        bufferBefore: widget.store.bufferBeforeFor,
      ).where((s) => !(s.day == e.date && s.startMinutes == e.startMinutes)).toList();
      final choice = await showDialog<String>(
        context: context,
        builder: (dctx) => AlertDialog(
          title: Text(T('⚠️ Chevauchement détecté')),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${T('Ce bloc chevauche « ')}${T(c.title)}${T(' » (')}$hm(cStart)–$hm(cEnd)${T(') le ')}${DateFormat('EEE d MMM', gLocale).format(c.date)}.'),
            if (slots.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(T('Prochains créneaux libres :'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              for (final s in slots)
                Text('• ${DateFormat('EEE d MMM', gLocale).format(s.day)} · ${hm(s.startMinutes)}–${hm(s.endMinutes)}', style: const TextStyle(fontSize: 12)),
            ],
          ]),
          actions: [
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                Tooltip(message: T('Ne rien faire'), child: TextButton(onPressed: () => Navigator.pop(dctx, 'cancel'), child: Text(T('Annuler'), maxLines: 1, softWrap: false))),
                if (slots.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Tooltip(message: T('Déplacer cette activité vers un autre jour'), child: TextButton(onPressed: () => Navigator.pop(dctx, 'move'), child: Text(T('Déplacer au prochain créneau libre'), maxLines: 1, softWrap: false))),
                ],
                const SizedBox(width: 8),
                Tooltip(message: T('Conserver malgré le chevauchement'), child: FilledButton(onPressed: () => Navigator.pop(dctx, 'keep'), child: Text(T('Garder quand même'), maxLines: 1, softWrap: false))),
              ],
            ),
          ],
        ),
      );
      if (choice == null || choice == 'cancel') return;
      if (choice == 'move' && slots.isNotEmpty) {
        final s = slots.first;
        ev = ev.copyWith(date: s.day, startMinutes: s.startMinutes, endMinutes: s.endMinutes);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('${T('Bloc déplacé au ')}${DateFormat('EEE d MMM', gLocale).format(s.day)} · ${hm(s.startMinutes)}')));
        }
      }
    }
    if (widget.sharedOwnerId != null) {
      // édition collaborative : mise à jour locale + push au proprio (visible en live)
      final ok = await widget.store.updateSharedEvent(ev);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(ok ? T('Bloc partagé mis à jour ✓ (visible en live par tous)') : T('Mise à jour locale seule (hors ligne)'))));
      }
    } else if (widget.event == null) {
      await widget.store.addEvent(ev);
    } else {
      await widget.store.updateEvent(ev);
    }
    // tampon de 10 min après un appel visio (option cochée) : bloc « 📝 Tampon »
    // si le créneau juste après la fin est libre.
    if (_bufferAfter && _timed && ev.videoLink != null) {
      final bufStart = _end;
      final bufEnd = (_end + 10).clamp(0, 1439);
      final clash = !widget.store.slotFree(_day, bufStart, bufEnd);
      if (!clash) {
        await widget.store.addEvent(PlannerEvent(
          id: '${ev.id}-tampon',
          title: T('Tampon visio (notes)'),
          date: _day,
          startMinutes: bufStart,
          endMinutes: bufEnd,
          emoji: '📝',
          categoryId: ev.categoryId,
          owner: ev.owner,
        ));
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store.settings;
    // mode d'affichage de la fenêtre d'édition (réglage « Fenêtre d'édition ») :
    // 0 = minimal, 1 = standard (défaut), 2 = complet (avec magasin/courses)
    final em = s.editorMode;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(widget.event == null ? T('Nouvel élément') : T('Modifier'), style: Theme.of(context).textTheme.titleLarge)),
                IconButton(icon: const Icon(Icons.close), tooltip: T('Fermer sans enregistrer'), onPressed: () => Navigator.of(context).pop()),
              ],
            ),
            // Emoji de l'élément : aperçu + bouton évident ouvrant le grand sélecteur
            Row(children: [
              Pressable(
                radius: 12,
                glowColor: currentAccent(),
                onTap: () async {
                  final em = await showEmojiPicker(context, initial: _emoji);
                  if (em == null || !mounted) return;
                  setState(() {
                    _emoji = _emoji == em ? null : em;
                    // l'emoji choisi remplace proprement l'ancien emoji en tête du titre
                    if (_emoji != null) {
                      _title.text = '$em ${stripLeadingEmoji(_title.text)}';
                      _title.selection = TextSelection.collapsed(offset: _title.text.length);
                    } else {
                      _title.text = stripLeadingEmoji(_title.text);
                    }
                  });
                },
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: currentAccent().withValues(alpha: 0.8), width: 1.4),
                    color: currentAccent().withValues(alpha: 0.10),
                  ),
                  child: Center(child: Text(_emoji ?? '😀', style: const TextStyle(fontSize: 28))),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                     Text(T('Emoji'), style: TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      _emoji == null ? T('Aucun — appuyez pour en choisir un') : T('Choisi : ') + '$_emoji' + T(' (appuyez pour changer ou retirer)'),
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    // le bouton vit DANS la colonne flexible : la ligne ne déborde jamais,
                    // même sur un écran de 320 px
                    TextButton.icon(
                      icon: const Icon(Icons.emoji_emotions_outlined),
                      label:  Text(T('Choisir un emoji')),
                      onPressed: () async {
                        final em = await showEmojiPicker(context, initial: _emoji);
                        if (em == null || !mounted) return;
                        setState(() {
                          _emoji = _emoji == em ? null : em;
                          if (_emoji != null) {
                            _title.text = '$em ${stripLeadingEmoji(_title.text)}';
                            _title.selection = TextSelection.collapsed(offset: _title.text.length);
                          } else {
                            _title.text = stripLeadingEmoji(_title.text);
                          }
                        });
                      },
                    ),
                  ],
                ),
              ),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: _title,
              autofocus: true,
              decoration:  InputDecoration(labelText: T('Titre'), border: OutlineInputBorder()),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
            ),
            // modèles rapides + titres récents (façon maison) : chips sous le titre,
            // chacune avec son émoji (👥 réunion, 🎯 focus, 📞 appel, 🔒 perso privé)
            if (widget.event == null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  // tuples (emoji, libellé FR canonique, durée) : on STOCKE le libellé FR
                  // (neutre de langue) et on ne traduit qu'à l'AFFICHAGE via T(tpl.$2),
                  // sinon le titre enregistré dépendrait de la langue active au moment du tap.
                  for (final tpl in [
                    ('👥', 'Réunion', 30), ('🎯', 'Focus', 120), ('📞', 'Appel', 15), ('🔒', 'Perso', 60),
                  ])
                    ActionChip(
                      label: Text('${tpl.$1} ${T(tpl.$2)} · ${tpl.$3} min'),
                      tooltip: '${T('Remplit le titre « ')}${T(tpl.$2)} » ${tpl.$1}${T(' et règle la durée à ')}${tpl.$3}${T(' min (fin ')}${fmtTime(context, (_start + tpl.$3).clamp(0, 1440), s.use24hEffective)})',
                      avatar: const Icon(Icons.bolt, size: 14),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() {
                        // l'emoji en tête du titre sera extrait dans le champ emoji à l'enregistrement
                        // on met le libellé TRADUIT dans le champ (sinon « Réunion » s'affiche en EN) ;
                        // à l'enregistrement, canonicalFr() re-stocke la clé FR.
                        _title.text = '${tpl.$1} ${T(tpl.$2)}';
                        _title.selection = TextSelection.collapsed(offset: _title.text.length);
                        _timed = true;
                        _end = (_start + tpl.$3).clamp(0, 1440);
                      }),
                    ),
                  for (final rt in widget.store.recentTitles.take(8))
                    ActionChip(
                      label: Text(T(rt), overflow: TextOverflow.ellipsis), // titres stockés : traduits à l'affichage
                      avatar: const Icon(Icons.history, size: 14),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _title.text = T(rt)), // récent affiché traduit, re-canonicalisé au save
                    ),
                  // pack info hiérarchique : rubrique -> sous-catégorie -> puces (2 niveaux, inline)
                  if (s.infoPack != 0) ...[
                    if (_jCat == null)
                      for (final c in categoriesForPack(s.infoPack))
                        ActionChip(
                          key: ValueKey('jcat_${c.label}'),
                          label: Text('${c.emoji} ${T(c.label)}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() { _jCat = c.label; _jGroup = null; }),
                        ),
                    if (_jCat != null) ...[
                      ActionChip(
                        key: const ValueKey('jargon_back_cat'),
                        label: Text('‹ ${T('Retour')}', style: const TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _jCat = null),
                      ),
                      if (_jGroup == null)
                        for (final c in categoriesForPack(s.infoPack))
                          if (c.label == _jCat)
                            for (final g in c.groups)
                              ActionChip(
                                key: ValueKey('jgroup_${g.label}'),
                                label: Text(T(g.label), style: const TextStyle(fontSize: 11)),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => setState(() => _jGroup = g.label),
                              ),
                      if (_jGroup != null) ...[
                        ActionChip(
                          key: const ValueKey('jargon_back_group'),
                          label: Text('‹ ${T('Retour')}', style: const TextStyle(fontSize: 11)),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() => _jGroup = null),
                        ),
                        for (final c in categoriesForPack(s.infoPack))
                          if (c.label == _jCat)
                            for (final g in c.groups)
                              if (g.label == _jGroup)
                                for (final j in g.jargons)
                                  ActionChip(
                                    key: ValueKey('jargon_${j.label}'),
                                    label: Text('${j.emoji} ${T(j.label)}', style: const TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis),
                                    visualDensity: VisualDensity.compact,
                                    tooltip: '${T('Remplit le titre « ')}${j.label} » ${j.emoji}',
                                    onPressed: () => setState(() {
                                      // libellé traduit dans le champ ; canonicalFr() au save
                                      _title.text = '${j.emoji} ${T(j.label)}';
                                      _title.selection = TextSelection.collapsed(offset: _title.text.length);
                                      if (_emoji == null) _emoji = j.emoji;
                                    }),
                                  ),
                      ],
                    ],
                  ],
                ],
              ),
            ],
            const SizedBox(height: 10),
            // tâche ou horaire
            SegmentedButton<bool>(
              segments:  [
                ButtonSegment(value: false, label: Text(T('Tâche')), icon: Icon(Icons.check_box_outlined, size: 18)),
                ButtonSegment(value: true, label: Text(T('Horaire')), icon: Icon(Icons.schedule_outlined, size: 18)),
              ],
              selected: {_timed},
              onSelectionChanged: (set) => setState(() => _timed = set.first),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today, size: 18),
                    label: Text(dayLabel(_day, 'EEE d MMM yyyy')),
                    onPressed: _pickDay,
                  ),
                ),
                if (_timed) ...[
                  const SizedBox(width: 8),
                  // encarts déroulants Début / Fin (fiables partout, testables)
                  Expanded(child: _timeDropdown(true, s)),
                  const SizedBox(width: 8),
                  Expanded(child: _timeDropdown(false, s)),
                ],
              ],
            ),
            // durées rapides depuis l'heure de début (15 / 30 / 60 / 120 min, façon maison)
            if (_timed) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  for (final d in const [15, 30, 60, 120])
                    ChoiceChip(
                      // libellé explicite : la puce règle la DURÉE, donc l'heure de FIN résultante
                      label: Text('+$d${T(' min → fin ')}${fmtTime(context, (_start + d).clamp(0, 1440), s.use24hEffective)}'),
                      selected: (_end - _start) == d,
                      // cible tactile 48 px (recommandation Android) : moins de friction sur téléphone
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      // re-taper sur la puce sélectionnée = désélection (retour au défaut 1 h)
                      onSelected: (_) => setState(() => _end = ((_end - _start) == d ? _start + 60 : _start + d).clamp(0, 1440)),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            // --- à partir d'ici, sections selon le mode d'édition (em) ---
            if (em >= 1) ...[
              // planning propriétaire : les deux noms sont personnalisables dans la vue Semaine
              DropdownButtonFormField<String>(
                initialValue: _owner,
                decoration:  InputDecoration(labelText: T('Planning'), border: OutlineInputBorder(), prefixIcon: Icon(Icons.person_outline, size: 18)),
                items: [
                  DropdownMenuItem(value: 'moi', child: Text(T(profileMoiLabel(s)))), // jamais « Toi »
                  DropdownMenuItem(value: 'invite', child: Text(T(s.profileNameInvite))),
                ],
                onChanged: (v) => setState(() => _owner = v ?? 'moi'),
              ),
              const SizedBox(height: 12),
            ],
            if (em >= 2) ...[
              // magasin (listes de courses) — directement dans la fenêtre contextuelle (mode « complet » uniquement)
              DropdownButtonFormField<String?>(
                initialValue: _shopId,
                isExpanded: true,
                decoration:  InputDecoration(
                  labelText: T('Magasin (courses)'),
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.storefront_outlined, size: 18),
                ),
                items: [
                   DropdownMenuItem<String?>(value: null, child: Text(T('Aucun magasin'))),
                  for (final sh in widget.store.shops)
                    DropdownMenuItem<String?>(
                      value: sh.id,
                      child: Row(children: [
                        Container(width: 12, height: 12, margin: const EdgeInsets.only(right: 8), decoration: BoxDecoration(color: Color(sh.color), shape: BoxShape.circle)),
                        Text(T(sh.name)),
                      ]),
                    ),
                   DropdownMenuItem<String?>(value: '__new__', child: Text(T('＋ Nouveau magasin…'))),
                ],
                onChanged: (v) async {
                  if (v == '__new__') {
                    await showEditShopDialog(context);
                    if (mounted) setState(() {}); // rafraîchit la liste des magasins
                    return;
                  }
                  setState(() => _shopId = v);
                },
              ),
              // catalogue de produits habituels : accessible même sans magasin choisi
              // (sans magasin → les produits partent dans l’inbox sans shopId, zéro friction)
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: ActionChip(
                  avatar: const Icon(Icons.shopping_basket_outlined, size: 16),
                  label: Text(_shopId != null
                      ? '${T('Produits habituels de ')}${widget.store.shopOf(_shopId)?.name ?? T('ce magasin')}…'
                      : T('Produits habituels (sans magasin)…')),
                  onPressed: () => showProductCatalogDialog(context, widget.store, _shopId),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (em >= 1) ...[
              // code couleur : catégories
              Text(T('Couleur'), style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in widget.store.categories)
                  GestureDetector(
                    onTap: () => setState(() => _categoryId = _categoryId == c.id ? null : c.id),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Color(c.color).withValues(alpha: _categoryId == c.id ? 0.9 : 0.18),
                        border: Border.all(color: Color(c.color), width: _categoryId == c.id ? 2 : 1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        T(c.name),
                        style: TextStyle(
                          fontSize: 12 * s.fontScale,
                          color: _categoryId == c.id ? Colors.white : null,
                          fontWeight: _categoryId == c.id ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            // couleur personnalisée de l'événement (outrepasse la catégorie)
            // Wrap : sur petit écran le chip passe à la ligne au lieu de déborder
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(T('Couleur perso'), style: Theme.of(context).textTheme.labelLarge),
                GestureDetector(
                  onTap: () => setState(() => _customColor = null),
                  child: Chip(
                    label:  Text(T('Celle de la catégorie')),
                    backgroundColor: _customColor == null ? currentAccent().withValues(alpha: 0.25) : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final c in Palette.categoryColors)
                  GestureDetector(
                    onTap: () => setState(() => _customColor = _customColor == c ? null : c),
                    child: CircleAvatar(
                      radius: 13,
                      backgroundColor: Color(c),
                      child: _customColor == c ? const Icon(Icons.check, size: 15, color: Colors.white) : null,
                    ),
                  ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.colorize, size: 16),
                  label:  Text(T('Pipette / hex…')),
                  onPressed: () async {
                    final picked = await showColorPickerDialog(
                      context,
                      initial: _customColor ?? 0xFF5B8DEF,
                      title: T('Couleur de l’événement'),
                    );
                    if (picked != null) setState(() => _customColor = picked);
                  },
                ),
              ],
            ),
              const SizedBox(height: 12),
            ], // fin de la section Couleur (em >= 1)
            if (em >= 1) ...[
              // récurrence
              _RecurrencePicker(
                value: _rec,
                onChanged: (r) => setState(() => _rec = r),
                use24h: s.use24hEffective,
              ),
              const SizedBox(height: 12),
              // priorité (étoile)
              DropdownButtonFormField<int>(
                initialValue: _priority,
                decoration:  InputDecoration(labelText: T('Priorité'), border: OutlineInputBorder()),
                items:  [
                  DropdownMenuItem(value: 0, child: Text(T('Aucune'))),
                  DropdownMenuItem(value: 1, child: Text(T('☆ Basse'))),
                  DropdownMenuItem(value: 2, child: Text(T('★ Haute'))),
                ],
                onChanged: (v) => setState(() => _priority = v ?? 0),
              ),
              const SizedBox(height: 12),
            ],
            // rappel : préréglages rapides + délai précis J/H/Min personnalisable
            if (_timed)
              Builder(builder: (context) {
                const presets = <int?>[null, 5, 15, 30, 60, 1440];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Icon(Icons.notifications_active_outlined, size: 16),
                      const SizedBox(width: 6),
                       Text(T('Rappel'), style: TextStyle(fontWeight: FontWeight.w700)),
                      const Spacer(),
                      Text(
                        _reminder == null ? T('Aucun') : '${formatReminder(_reminder)}${T(' avant')}',
                        style: TextStyle(fontSize: 12, color: currentAccent(), fontWeight: FontWeight.w700),
                      ),
                    ]),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final p in presets)
                          ChoiceChip(
                            label: Text(p == null ? T('Aucun') : formatReminder(p)),
                            selected: _reminder == p,
                            // cible tactile 48 px (recommandation Android)
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            onSelected: (_) => setState(() => _reminder = p),
                          ),
                        ActionChip(
                          avatar: const Icon(Icons.tune, size: 16),
                          label:  Text(T('Personnalisé…')),
                          onPressed: () async {
                            final v = await showReminderPicker(context, initial: _reminder);
                            if (v == null || !mounted) return; // annulé
                            setState(() => _reminder = v == 0 ? null : v);
                          },
                        ),
                      ],
                    ),
                  ],
                );
              }),
            const SizedBox(height: 10),
            TextField(
              controller: _note,
              maxLines: 2,
              decoration:  InputDecoration(labelText: T('Note (facultatif)'), border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            // Lieu & trajet : calcule l'heure de départ selon le mode de locomotion
            TextField(
              key: const ValueKey('place_field'),
              controller: _place,
              decoration: InputDecoration(
                labelText: T('Lieu (📍) — ex. 12 rue de la Paix, Paris'),
                border: const OutlineInputBorder(),
                suffixIcon: _placeKm != null ? const Icon(Icons.check_circle, color: Colors.green, size: 18) : null,
              ),
              onChanged: (_) => setState(() => _placeKm = null),
            ),
            const SizedBox(height: 6),
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DropdownButtonFormField<String>(
                key: const ValueKey('travel_mode'),
                isExpanded: true, // jamais de débordement avec un libellé long
                initialValue: _travelMode ?? store.settings.defaultTravelMode,
                decoration: InputDecoration(labelText: T('Mode de locomotion'), isDense: true),
                items: [for (final en in travelModeLabels.entries) DropdownMenuItem(value: en.key, child: Text(T(en.value), style: const TextStyle(fontSize: 12)))],
                onChanged: (v) => setState(() => _travelMode = v),
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                key: const ValueKey('travel_calc'),
                icon: const Icon(Icons.route, size: 16),
                label: Text(T('Distance depuis chez moi')),
                onPressed: () => Safe.runAsync('travel.calc', () async {
                  final place = _place.text.trim();
                  final home = store.settings.homeAddress.trim();
                  if (place.isEmpty || home.isEmpty) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Renseignez le lieu ici et votre adresse dans les réglages'))));
                    return;
                  }
                  final a = await geocode(home);
                  final b = await geocode(place);
                  if (a != null && b != null) setState(() => _placeKm = haversineKm(a.lat, a.lng, b.lat, b.lng));
                }, context: context),
              ),
            ]),
            if (_placeKm != null && _timed)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Builder(builder: (ctx) {
                  final mode = _travelMode ?? store.settings.defaultTravelMode;
                  final km = _placeKm!;
                  return Text(
                    '📏 ${km.toStringAsFixed(1)} km · ${T(travelModeLabels[mode]!)} · ~${travelMinutes(km, mode)} min · ${T('départ à ')}${fmtTime(ctx, departureMinutes(_start, km, mode), store.settings.use24hEffective)}',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  );
                }),
              ),
            const SizedBox(height: 10),
            // visio en un clic (Meet / Zoom / Teams) + collage de lien d'outil
            // (GitHub, GitLab, Linear, Jira, Slack, Notion) détecté automatiquement
            Builder(builder: (context) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Wrap (pas Row) : sur écran étroit, les puces passent à la ligne
                  // sans jamais déborder (RenderFlex overflow)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Icon(Icons.videocam_outlined, size: 16),
                       Text(T('Visio'), style: TextStyle(fontWeight: FontWeight.w700)),
                      for (final v in const ['meet', 'zoom', 'teams'])
                        ActionChip(
                          avatar: const Icon(Icons.add_link, size: 14),
                          label: Text(v == 'meet' ? 'Meet' : (v == 'zoom' ? 'Zoom' : 'Teams'), style: const TextStyle(fontSize: 11)),
                          backgroundColor: _videoLink != null && classifyUrl(_videoLink!).service == v
                              ? Theme.of(context).colorScheme.primaryContainer
                              : null,
                          onPressed: () => setState(() => _videoLink = newMeetingLink(v)),
                        ),
                      OutlinedButton.icon(
                        key: const ValueKey('link_paste'),
                        icon: const Icon(Icons.content_paste, size: 14),
                        label:  Text(T('Coller un lien…'), style: TextStyle(fontSize: 11)),
                        onPressed: () async {
                          final data = await Clipboard.getData(Clipboard.kTextPlain);
                          final clip = data?.text?.trim() ?? '';
                          final link = clip.isNotEmpty ? detectLink(clip) : null;
                          if (link == null) {
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar( SnackBar(content: Text(T('Aucun lien dans le presse-papiers'))));
                            return;
                          }
                          setState(() {
                            if (link.isVideo) {
                              _videoLink = link.url;
                            } else {
                              // lien d'outil (GitHub/Linear/Jira/…) : titre + emoji auto
                              final t = titleFromUrl(link.url);
                              if (_title.text.trim().isEmpty && t != null) _title.text = t;
                              if (_emoji == null) _emoji = link.emoji;
                              final note = _note.text.trim();
                              _note.text = note.isEmpty ? link.url : '$note\n${link.url}';
                            }
                          });
                        },
                      ),
                    ],
                  ),
                  if (_clipVisio != null && _videoLink == null) ...[
                    // proposition 1 tap : « lien visio détecté dans le presse-papiers »
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: ActionChip(
                        key: const ValueKey('clip_visio'),
                        avatar: const Icon(Icons.videocam, size: 14),
                        label: Text('${T('Lien visio détecté — l’ajouter ? (')}${classifyUrl(_clipVisio!).label})', style: const TextStyle(fontSize: 11)),
                        onPressed: () => setState(() {
                          _videoLink = _clipVisio;
                          _clipVisio = null;
                        }),
                      ),
                    ),
                  ],
                  if (_videoLink != null) ...[
                    const SizedBox(height: 4),
                    Row(children: [
                      Expanded(
                        child: Text('Lien : $_videoLink', style: const TextStyle(fontSize: 11, color: Colors.blue), overflow: TextOverflow.ellipsis),
                      ),
                      IconButton(
                        key: const ValueKey('copy_visio_link'),
                        tooltip: T('Copier le lien'),
                        icon: const Icon(Icons.content_copy, size: 16),
                        onPressed: () => Safe.runAsync('visio.copy', () async {
                          await Clipboard.setData(ClipboardData(text: _videoLink!));
                          if (mounted) {
                            SoundService.instance.playUi('confirm');
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(T('Lien copié dans le presse-papiers ✓')),
                              duration: const Duration(seconds: 2),
                            ));
                          }
                        }),
                      ),
                      IconButton(
                        tooltip: T('Ouvrir le lien maintenant'),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        onPressed: () => Safe.runAsync('link.open', () async {
                          await launchUrl(Uri.parse(_videoLink!), mode: LaunchMode.externalApplication);
                        }),
                      ),
                      IconButton(
                        tooltip: T('Retirer le lien visio'),
                        icon: const Icon(Icons.close, size: 16),
                        onPressed: () => setState(() => _videoLink = null),
                      ),
                    ]),
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: _bufferAfter,
                      onChanged: (v) => setState(() => _bufferAfter = v ?? false),
                      title: Text(T('Bloquer 10 min de tampon après l’appel (anti-fatigue Zoom, notes)'), style: const TextStyle(fontSize: 12)),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  ],
                ],
              );
            }),
            const SizedBox(height: 10),
            // checklist du bloc : sous-tâches cochables (façon TickTick / Todoist)
            Builder(builder: (context) {
              final total = _subtasks.length;
              final done = _subtasks.where((s) => s.done).length;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(Icons.checklist, size: 16),
                    const SizedBox(width: 6),
                     Text(T('Sous-tâches'), style: TextStyle(fontWeight: FontWeight.w700)),
                    if (total > 0) ...[
                      const SizedBox(width: 8),
                      Text('☑ $done/$total', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    ],
                  ]),
                  const SizedBox(height: 4),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _subtaskCtrl,
                        decoration:  InputDecoration(
                          hintText: T('Ajouter une sous-tâche…'),
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                        ),
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _addSubtask(),
                      ),
                    ),
                    IconButton(
                      tooltip: T('Ajouter la sous-tâche'),
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: _addSubtask,
                    ),
                  ]),
                  for (var i = 0; i < _subtasks.length; i++)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _subtasks[i].done,
                      title: Text(
                        T(_subtasks[i].text),
                        style: TextStyle(
                          fontSize: 13,
                          decoration: _subtasks[i].done ? TextDecoration.lineThrough : null,
                          color: _subtasks[i].done ? Colors.grey : null,
                        ),
                      ),
                      onChanged: (v) => setState(() => _subtasks[i] = _subtasks[i].copyWith(done: v ?? false)),
                      secondary: IconButton(
                        tooltip: T('Supprimer cette sous-tâche'),
                        icon: const Icon(Icons.close, size: 16, color: Colors.grey),
                        onPressed: () => setState(() => _subtasks.removeAt(i)),
                      ),
                    ),
                ],
              );
            }),
            const SizedBox(height: 10),
            // ---- pièces jointes : photo (caméra), image (galerie), fichier local ----
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                const Icon(Icons.attach_file, size: 16),
                const SizedBox(width: 6),
                 Text(T('Pièces jointes'), style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(width: 8),
                TextButton.icon(
                  icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                  label:  Text(T('Joindre photo ou fichier…')),
                  onPressed: _pickAttachment,
                ),
              ]),
            ),
            if (_attachments.isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final a in _attachments)
                    Chip(
                      avatar: Text(_attachmentEmoji(a), style: const TextStyle(fontSize: 14)),
                      label: Text(_attachmentName(a), style: const TextStyle(fontSize: 11)),
                      deleteIcon: const Icon(Icons.close, size: 14),
                      onDeleted: () => setState(() => _attachments.remove(a)),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            // barre de boutons en Wrap : plus d'étirement en hauteur, les libellés
            // restent sur UNE ligne (fix du « Enregistre / r » coupé), chaque bouton
            // a sa bulle d'aide (Tooltip) et reste visible sans scroll.
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (widget.event != null) ...[
                  Tooltip(
                    message: T('Supprimer cette activité (avec confirmation)'),
                    child: SizedBox(
                      height: 44,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                        label: Text(T('Supprimer'), maxLines: 1, softWrap: false, style: const TextStyle(color: Colors.redAccent)),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (c2) => AlertDialog(
                              title: Text(T('🗑️ Supprimer cette activité ?')),
                              content: Text('${T('Voulez-vous vraiment supprimer cette tâche ?')} « ${T(widget.event!.title)} »'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(c2, false), child: Text(T('Annuler'))),
                                FilledButton(onPressed: () => Navigator.pop(c2, true), child: Text(T('Supprimer'))),
                              ],
                            ),
                          );
                          if (ok != true) return;
                          final removed = widget.event!;
                          await widget.store.removeEvent(removed.id);
                          if (context.mounted) {
                            Navigator.of(context).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('« ${T(removed.title)}${T(' » supprimé')}'),
                                action: SnackBarAction(
                                  label: T('Annuler'),
                                  onPressed: () => widget.store.undoRemove(),
                                ),
                                duration: const Duration(seconds: 5),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: T('Déplacer cette activité vers un autre jour'),
                    child: SizedBox(
                      height: 44,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.move_to_inbox_outlined),
                        label: Text(T('Déplacer…'), maxLines: 1, softWrap: false),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _day,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                            locale: const Locale('fr'),
                          );
                          if (picked != null) {
                            await widget.store.moveEventTo(widget.event!.id, picked);
                            if (context.mounted) Navigator.of(context).pop();
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Tooltip(
                  message: T('Annuler sans enregistrer'),
                  child: SizedBox(
                    height: 44,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.close),
                      label: Text(T('Annuler'), maxLines: 1, softWrap: false),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: T('Enregistrer les modifications'),
                  child: SizedBox(
                    height: 44,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.check),
                      label: Text(T('Enregistrer'), maxLines: 1, softWrap: false),
                      onPressed: _save,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RecurrencePicker extends StatefulWidget {
  const _RecurrencePicker({required this.value, required this.onChanged, required this.use24h});

  final Recurrence value;
  final ValueChanged<Recurrence> onChanged;
  final bool use24h;

  @override
  State<_RecurrencePicker> createState() => _RecurrencePickerState();
}

class _RecurrencePickerState extends State<_RecurrencePicker> {
  String get _endMode => widget.value.endDate != null ? 'date' : (widget.value.count != null ? 'count' : 'jamais');

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final onChanged = widget.onChanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<RecurrenceFreq>(
          initialValue: value.freq,
          isExpanded: true, // le libellé long (« Toutes les semaines ») tient même à 320 px
          decoration:  InputDecoration(labelText: T('Répétition'), border: OutlineInputBorder()),
          items:  [
            DropdownMenuItem(value: RecurrenceFreq.none, child: Text(T('Jamais'))),
            DropdownMenuItem(value: RecurrenceFreq.daily, child: Text(T('Tous les jours'))),
            DropdownMenuItem(value: RecurrenceFreq.weekly, child: Text(T('Toutes les semaines'))),
            DropdownMenuItem(value: RecurrenceFreq.monthly, child: Text(T('Tous les mois'))),
            DropdownMenuItem(value: RecurrenceFreq.yearly, child: Text(T('Tous les ans'))),
          ],
          onChanged: (f) => onChanged(value.copyWith(freq: f ?? RecurrenceFreq.none)),
        ),
        if (value.freq != RecurrenceFreq.none) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _endMode,
                  decoration:  InputDecoration(labelText: T('Fin'), border: OutlineInputBorder()),
                  items:  [
                    DropdownMenuItem(value: 'jamais', child: Text(T('Jamais'))),
                    DropdownMenuItem(value: 'count', child: Text(T('Après N fois'))),
                    DropdownMenuItem(value: 'date', child: Text(T('Le…'))),
                  ],
                  onChanged: (m) {
                    if (m == 'jamais') {
                      onChanged(value.copyWith(endDate: null, count: null));
                    } else if (m == 'count') {
                      onChanged(value.copyWith(endDate: null, count: value.count ?? 10));
                    } else {
                      onChanged(value.copyWith(count: null, endDate: value.endDate ?? appNow().add(const Duration(days: 365))));
                    }
                  },
                ),
              ),
              if (_endMode == 'count') ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 90,
                  child: TextFormField(
                    initialValue: '${value.count ?? 10}',
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'N', border: OutlineInputBorder()),
                    onChanged: (v) {
                      final n = int.tryParse(v);
                      if (n != null && n > 0) onChanged(value.copyWith(count: n));
                    },
                  ),
                ),
              ],
              if (_endMode == 'date') ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.event, size: 18),
                    label: Text(value.endDate == null ? T('Choisir une date') : DateFormat('d MMM yyyy', gLocale).format(value.endDate!)),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: value.endDate ?? appNow(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                        locale: const Locale('fr'),
                      );
                      if (picked != null) onChanged(value.copyWith(endDate: picked, count: null));
                    },
                  ),
                ),
              ],
            ],
          ),
        ],
        if (value.freq == RecurrenceFreq.weekly) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              // preset « Jours ouvrés (lun–ven) » par défaut, gratuit
              FilterChip(
                label:  Text(T('Jours ouvrés (lun–ven)')),
                selected: value.weekdays.length == 5 && value.weekdays.every((w) => w <= 5),
                onSelected: (_) => onChanged(value.copyWith(weekdays: [1, 2, 3, 4, 5])),
              ),
              ...List.generate(7, (i) {
              final wd = i + 1;
              final sel = value.weekdays.contains(wd);
              return FilterChip(
                label: Text(DateFormat('E', gLocale).format(DateTime(2024, 1, wd)).substring(0, 1).toUpperCase()),
                selected: sel,
                onSelected: (_) {
                  final list = List<int>.from(value.weekdays);
                  if (sel) {
                    list.remove(wd);
                  } else {
                    list.add(wd);
                  }
                  onChanged(value.copyWith(weekdays: list));
                },
              );
            }),
            ],
          ),
        ],
        if (value.freq == RecurrenceFreq.monthly) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<MonthlyMode>(
            initialValue: value.monthlyMode,
            decoration:  InputDecoration(labelText: T('Chaque mois le…'), border: OutlineInputBorder()),
            items:  [
              DropdownMenuItem(value: MonthlyMode.dayOfMonth, child: Text(T('Même jour du mois'))),
              DropdownMenuItem(value: MonthlyMode.nthWeekday, child: Text(T('N-ième jour de semaine (ex. 2e mardi)'))),
            ],
            onChanged: (m) => onChanged(value.copyWith(monthlyMode: m ?? MonthlyMode.dayOfMonth)),
          ),
        ],
      ],
    );
  }
}
