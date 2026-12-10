import io

def patch(path, pairs):
    s = io.open(path, encoding='utf-8').read()
    for a, b in pairs:
        if a not in s:
            print('NOT FOUND in', path, ':', a[:70])
            continue
        s = s.replace(a, b)
    io.open(path, 'w', encoding='utf-8').write(s)
    print('patched', path)

patch('lib/views/widgets.dart', [
    ("label: Text(c, style: const TextStyle(fontSize: 12)),",
     "label: Text(T(c), style: const TextStyle(fontSize: 12)),"),
    ("title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),",
     "title: Text(T(c.name), style: const TextStyle(fontWeight: FontWeight.w700)),"),
    ("label: Text('${p.emoji != null ? '${p.emoji} ' : ''}${p.name}', style: const TextStyle(fontSize: 12)),",
     "label: Text('${p.emoji != null ? '${p.emoji} ' : ''}${T(p.name)}', style: const TextStyle(fontSize: 12)),"),
    ("DropdownMenuItem<String>(value: c.name, child: Text('${c.emoji} ${c.name}')),",
     "DropdownMenuItem<String>(value: c.name, child: Text('${c.emoji} ${T(c.name)}')),"),
    ("label: Text(p, style: const TextStyle(fontSize: 12)),",
     "label: Text(T(p), style: const TextStyle(fontSize: 12)),"),
    ("final ownerLabel = e.owner == 'invite' ? '👤 ${s.profileNameInvite}' : '👤 ${profileMoiLabel(s)}';",
     "final ownerLabel = e.owner == 'invite' ? '👤 ${T(s.profileNameInvite)}' : '👤 ${T(profileMoiLabel(s))}';"),
])

patch('lib/views/event_editor.dart', [
    ("label: Text('${j.emoji} ${j.label}', style: const TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis),",
     "label: Text('${j.emoji} ${T(j.label)}', style: const TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis),"),
    ("_emoji == null ? 'Aucun — appuyez pour en choisir un' : 'Choisi : $_emoji (appuyez pour changer ou retirer)',",
     "_emoji == null ? T('Aucun — appuyez pour en choisir un') : T('Choisi : ') + '$_emoji' + T(' (appuyez pour changer ou retirer)'),"),
])

patch('lib/views/settings_view.dart', [
    ("Text(th.name.split(' — ').first, style:",
     "Text(T(th.name.split(' — ').first), style:"),
    ("Text(th.name.contains('—') ? th.name.split(' — ').last : '', style:",
     "Text(th.name.contains('—') ? T(th.name.split(' — ').last) : '', style:"),
    ("trailing: Text(const ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'][s.endOfWeek - 1], style: const TextStyle(fontWeight: FontWeight.bold)),",
     "trailing: Text(T(const ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'][s.endOfWeek - 1]), style: const TextStyle(fontWeight: FontWeight.bold)),"),
])
