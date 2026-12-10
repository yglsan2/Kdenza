import io

def patch(path, pairs):
    s = io.open(path, encoding='utf-8').read()
    for a, b in pairs:
        if a not in s:
            print('NOT FOUND', path, a[:70])
            continue
        s = s.replace(a, b)
    io.open(path, 'w', encoding='utf-8').write(s)
    print('patched', path)

patch('lib/views/event_editor.dart', [
    ("'Début'", "T('Début')"),
    ("'Nouvel élément'", "T('Nouvel élément')"),
])
patch('lib/views/inbox_panel.dart', [
    ("'Récurrent (hebdo) — désactiver'", "T('Récurrent (hebdo) — désactiver')"),
])
patch('lib/views/menus_view.dart', [
    ("'Rien à Signaler — appui long pour écrire le menu'", "T('Rien à Signaler — appui long pour écrire le menu')"),
])
patch('lib/views/panels.dart', [
    ("'aujourd’hui'", "T('aujourd’hui')"),
])
patch('lib/views/quick_add_bar.dart', [
    ("'Entrée non comprise'", "T('Entrée non comprise')"),
])
patch('lib/views/settings_view.dart', [
    ("'7 jours (semaine complète)'", "T('7 jours (semaine complète)')"),
    ("'non renseignée — 100 % local'", "T('non renseignée — 100 % local')"),
    ("'Sauvegarde restaurée'", "T('Sauvegarde restaurée')"),
    ("'Nouvelle catégorie'", "T('Nouvelle catégorie')"),
])
patch('lib/views/week_view.dart', [
    ("? 'l’invité' :", "? T('l’invité') :"),
])
patch('lib/views/widgets.dart', [
    ("'Ajouter un produit personnalisé…'", "T('Ajouter un produit personnalisé…')"),
    ("'Priorité haute'", "T('Priorité haute')"),
])
patch('lib/sync/sync_service.dart', [
    ("'Téléchargé depuis un autre appareil ✓'", "T('Téléchargé depuis un autre appareil ✓')"),
    ("'Envoyé vers les autres appareils ✓'", "T('Envoyé vers les autres appareils ✓')"),
])
patch('lib/views/shared_event_sheet.dart', [
    (": ' · ${hm(e.startMinutes!)}–${e.endMinutes != null ? hm(e.endMinutes!) : ''}'", ": ' · ${hm(e.startMinutes!)}–${e.endMinutes != null ? hm(e.endMinutes!) : ''}'"),
])
