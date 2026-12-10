import io

def patch(path, pairs):
    s = io.open(path, encoding='utf-8').read()
    for a, b in pairs:
        if a not in s:
            print('NOT FOUND in', path, ':', a[:80])
            continue
        s = s.replace(a, b)
    io.open(path, 'w', encoding='utf-8').write(s)
    print('patched', path)

patch('lib/store.dart', [
    ("'⏳ $remaining min restantes · '", "'⏳ $remaining ${T('min restantes · ')}'"),
    ("'Prochaine : ${nx.title} à ${_fmtTime(nx.startMinutes!)}'", "'${T('Prochaine : ')}${nx.title}${T(' à ')}${_fmtTime(nx.startMinutes!)}'"),
    ("'Dernière tâche de la journée'", "T('Dernière tâche de la journée')"),
])
patch('lib/views/menus_view.dart', [
    ("? 'Entrée' : store.guessCourse(ctrl.text) == 'dessert' ? 'Dessert' : 'Plat'",
     "? T('Entrée') : store.guessCourse(ctrl.text) == 'dessert' ? T('Dessert') : T('Plat')"),
])
patch('lib/views/month_view.dart', [
    ("${isToday(day) ? ' · aujourd’hui' : ''}", "${isToday(day) ? T(' · aujourd’hui') : ''}"),
])
patch('lib/views/panels.dart', [
    ("' — notifications désactivées'", "T(' — notifications désactivées')"),
    ("' · journée fragmentée'", "T(' · journée fragmentée')"),
])
patch('lib/views/settings_view.dart', [
    ("' + biométrie'", "T(' + biométrie')"),
])
patch('lib/views/shared_event_sheet.dart', [
    (": ' · toute la journée'", ": T(' · toute la journée')"),
])
patch('lib/views/week_view.dart', [
    ("'${cat?.name ?? 'Sans catégorie'} · ${fmtDur(e.value)}", "'${cat != null ? T(cat.name) : T('Sans catégorie')} · ${fmtDur(e.value)}"),
])
