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

# 1) BUG emoji picker : _cat doit rester la clé BRUTE (sentinelle), traduction à l'affichage
patch('lib/views/widgets.dart', [
    ("  String _cat = T('Récents');", "  String _cat = 'Récents'; // sentinelle BRUTE (clé), traduite seulement à l'affichage"),
    ("        : _cat == T('Récents')", "        : _cat == 'Récents'"),
    ("            ? (recents.isNotEmpty ? recents : emojiCategories[T('Travail & études')]!)",
     "            ? (recents.isNotEmpty ? recents : emojiCategories['Travail & études']!)"),
    ("    final cats = [T('Récents'), ...emojiCategories.keys];", "    final cats = ['Récents', ...emojiCategories.keys];"),
    ("shown.isEmpty ? 'Aucun emoji pour « $query »' :", "shown.isEmpty ? '${T('Aucun emoji pour « ')}$query »' :"),
])

# 2) Vue colonnes
patch('lib/views/week_view.dart', [
    ("Text(s.weekBlockMode ? 'Vue colonnes' : T('Vue time-blocking (blocs)'))",
     "Text(s.weekBlockMode ? T('Vue colonnes') : T('Vue time-blocking (blocs)'))"),
])

# 3) 'Semaine n°' resté en FR (fragment sans accent non pris par phase3)
patch('lib/views/agenda_view.dart', [
    ("'Semaine ${DateFormat('w', gLocale).format(_weekStart(_page))} · '",
     "'${T('Semaine ')}${DateFormat('w', gLocale).format(_weekStart(_page))} · '"),
    ("? 'Semaine ${DateFormat('w', gLocale).format(weekStart)} · ${DateFormat('d MMM', gLocale).format(weekStart)}'",
     "? '${T('Semaine ')}${DateFormat('w', gLocale).format(weekStart)} · ${DateFormat('d MMM', gLocale).format(weekStart)}'"),
])
patch('lib/views/day_view.dart', [
    ("Text('Semaine ${isoWeekNumber(day)}',", "Text('${T('Semaine ')}${isoWeekNumber(day)}',"),
])

# 4) onglets FACTURES / ANNIVERSAIRES (caps ascii -> pas pris par le filtre FR)
patch('lib/views/tasks_sheet.dart', [
    ("Tab(text: 'FACTURES'),", "Tab(text: T('FACTURES')),"),
    ("Tab(text: 'ANNIVERSAIRES'),", "Tab(text: T('ANNIVERSAIRES')),"),
])
