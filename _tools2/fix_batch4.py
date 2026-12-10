import io

def patch(path, pairs):
    s = io.open(path, encoding='utf-8').read()
    for a, b in pairs:
        if a not in s:
            print('NOT FOUND', path, repr(a[:70]))
            continue
        s = s.replace(a, b)
    io.open(path, 'w', encoding='utf-8').write(s)
    print('patched', path)

# --- gouttière d'heures + _hm : format 12/24h effectif ---
patch('lib/views/block_week_view.dart', [
    ("""                              '${h.toString().padLeft(2, '0')}h',""",
     """                              fmtTime(context, h * 60, store.settings.use24hEffective),"""),
    ("""  static String _hm(int minutes) {
    final h = minutes ~/ 60, m = minutes % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }""",
     """  static String _hm(BuildContext ctx, int minutes) => fmtTime(ctx, minutes, store.settings.use24hEffective);"""),
    ("${_hm(start)}", "${_hm(context, start)}"),
    ("${_hm(m.minutes)}", "${_hm(context, m.minutes)}"),
])

# --- libellés restants ---
patch('lib/export.dart', [
    ("'Semaine $weekNum — ", "'\${T('Semaine ')}$weekNum — "),
])
patch('lib/home_widget.dart', [
    ("'⏭ Prochains blocs :'", "T('⏭ Prochains blocs :')"),
])
patch('lib/main.dart', [
    ("'Agenda'", "T('Agenda')"),
    ("'Calendrier'", "T('Calendrier')"),
])
patch('lib/sounds.dart', [
    ("'🔇 Silence (aucun son)'", "T('🔇 Silence (aucun son)')"),
])
patch('lib/views/week_view.dart', [
    ("? 'Semaine $weekNum · ", "? '\${T('Semaine ')}$weekNum · "),
    ("'👤 MA RUBRIQUE « MOI »'", "T('👤 MA RUBRIQUE « MOI »')"),
])
patch('lib/views/event_editor.dart', [
    ("'Produits habituels de \${widget.store.shopOf(_shopId)?.name ?? 'ce magasin'}…'",
     "'\${T('Produits habituels de ')}\${widget.store.shopOf(_shopId)?.name ?? T('ce magasin')}…'"),
    ("'Choisir une date'", "T('Choisir une date')"),
    ("label: Text(p == null ? 'Aucun' : formatReminder(p)),", "label: Text(p == null ? T('Aucun') : formatReminder(p)),"),
    ("_reminder == null ? 'Aucun' : ", "_reminder == null ? T('Aucun') : "),
    ("'+$d min → fin ", "'+$d\${T(' min → fin ')}"),
])
patch('lib/views/inbox_panel.dart', [
    ("'Courses du ", "'\${T('Courses du ')}"),
    ("\${store.inbox.length} produits)", "\${store.inbox.length}\${T(' produits)')}"),
    ("\${t.items.length} produit(s)", "\${t.items.length}\${T(' produit(s)')}"),
])
patch('lib/views/lock_view.dart', [
    ("'Confirmez le PIN'", "T('Confirmez le PIN')"),
])
patch('lib/views/menus_view.dart', [
    ("? 'cette semaine'", "? T('cette semaine')"),
    ("'matin'", "T('matin')"), ("'midi'", "T('midi')"), ("'soir'", "T('soir')"),
    ("'Matin'", "T('Matin')"), ("'Midi'", "T('Midi')"), ("'Soir'", "T('Soir')"),
])
patch('lib/views/month_view.dart', [
    ("'Vue grille (blocs horaires)'", "T('Vue grille (blocs horaires)')"),
])
patch('lib/views/panels.dart', [
    ("'Aucun fichier choisi'", "T('Aucun fichier choisi')"),
    ("'Focus mois — ", "'\${T('Focus mois — ')}"),
    ("'Focus semaine — ", "'\${T('Focus semaine — ')}"),
    ("'Charge du jour — $bandLabel'", "'\${T('Charge du jour — ')}$bandLabel'"),
    ("\${reminders.length} rappel(s) actif(s)", "\${reminders.length}\${T(' rappel(s) actif(s)')}"),
])
patch('lib/views/settings_view.dart', [
    ("'Couleur du $name'", "'\${T('Couleur du ')}$name'"),
    ("Text(c.name),", "Text(T(c.name)),"),
    ("'Langue'", "T('Langue')"),
    ("'Rappels'", "T('Rappels')"),
    ("'Aucun'", "T('Aucun')"),
    ("\${sh.customProducts.length} produit(s) perso — catalogue & ajouts perso…", "\${sh.customProducts.length}\${T(' produit(s) perso — catalogue & ajouts perso…')}"),
    ("'importer ICS'", "T('importer ICS')"),
    ("'Midi'", "T('Midi')"),
    ("'Importer \${selected.length} ticket(s)'", "'\${T('Importer ')}\${selected.length}\${T(' ticket(s)')}'"),
])
patch('lib/views/tasks_sheet.dart', [
    ("Tab(text: 'RAPPELS'),", "Tab(text: T('RAPPELS')),"),
    ("'Mon objectif de ", "'\${T('Mon objectif de ')}"),
    ("'Semaine du ", "'\${T('Semaine du ')}"),
    (" au ", "${T(' au ')}"),
    ("'sans cible'", "T('sans cible')"),
    ("'Nouvelle facture'", "T('Nouvelle facture')"),
    ("'Nom (ex. Électricité)'", "T('Nom (ex. Électricité)')"),
    ("'Modifier « \${cat.name} »'", "'\${T('Modifier « ')}\${cat.name} »'"),
])
patch('lib/views/widgets.dart', [
    ("'Marquer non fait'", "T('Marquer non fait')"),
    ("'Aucun rappel'", "T('Aucun rappel')"),
    ("'Rappel \${formatReminder(_total)} avant'", "'\${T('Rappel ')}\${formatReminder(_total)}\${T(' avant')}'"),
    ("'Rappel \${formatReminder(event.reminderMinutes)} avant'", "'\${T('Rappel ')}\${formatReminder(event.reminderMinutes)}\${T(' avant')}'"),
    ("'Jours'", "T('Jours')"), ("'Heures'", "T('Heures')"), ("'Minutes'", "T('Minutes')"),
    ("'Produits habituels (sans magasin)'", "T('Produits habituels (sans magasin)')"),
    ("'Ajouter \${_selected.length} produit(s)'", "'\${T('Ajouter ')}\${_selected.length}\${T(' produit(s)')}'"),
    ("'Modifier « \${p.name} »'", "'\${T('Modifier « ')}\${p.name} »'"),
    ("'Nouveau produit perso'", "T('Nouveau produit perso')"),
    ("'Enregistrer'", "T('Enregistrer')"),
    ("'🔁 Tous les jours'", "T('🔁 Tous les jours')"),
    ("'🔁 Chaque semaine'", "T('🔁 Chaque semaine')"),
    ("'🔁 Chaque mois'", "T('🔁 Chaque mois')"),
    ("'Rejoindre la visio (\${info.label})'", "'\${T('Rejoindre la visio (')}\${info.label})'"),
    ("'Ouvrir sur \${link.label}'", "'\${T('Ouvrir sur ')}\${link.label}'"),
    ("'Supprimer « \${e.title} » ?'", "'\${T('Supprimer « ')}\${e.title} » ?'"),
    ("'Style Calendrier'", "T('Style Calendrier')"),
    ("'+1 mois'", "T('+1 mois')"),
    ("'−1 mois'", "T('−1 mois')"),
    ("'Aucun'", "T('Aucun')"),
])
patch('lib/views/tasks_extra_tabs.dart', [
    (" · rappel ", " · \${T('rappel ')}"),
    (" avant'", " \${T('avant')}'"),
])
patch('lib/views/year_view.dart', [
    ("\$blocks bloc(s)", "\$blocks\${T(' bloc(s)')}"),
])
patch('lib/views/month_view.dart', [
    (" bloc(s)'", " \${T('bloc(s)')}'"),
])
patch('lib/views/quick_add_bar.dart', [
    (": 'Ajout rapide : « dentiste jeu 14h »…',", ": T('Ajout rapide : « dentiste jeu 14h »…'),"),
    ("'\${T('Ajouté : ')}\${first.title} — \${first.startMinutes! ~/ 60}h\${(first.startMinutes! % 60).toString().padLeft(2, '0')}'",
     "'\${T('Ajouté : ')}\${first.title} — \${fmtTime(context, first.startMinutes!, store.settings.use24hEffective)}'"),
])
