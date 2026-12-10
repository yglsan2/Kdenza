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

# noms de catégories / puces de tâches : traduction à l'affichage
patch('lib/views/event_editor.dart', [
    ("                      child: Text(\n                        c.name,",
     "                      child: Text(\n                        T(c.name),"),
])
patch('lib/views/tasks_sheet.dart', [
    ("label: Text('${t.emoji} ${t.name}', style: const TextStyle(fontSize: 11)),",
     "label: Text('${t.emoji} ${T(t.name)}', style: const TextStyle(fontSize: 11)),"),
    ("Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),",
     "Text(T(c.name), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),"),
])
patch('lib/views/widgets.dart', [
    ("_infoChip(context, Icons.label_outline, cat.name, color: Color(cat.color)),",
     "_infoChip(context, Icons.label_outline, T(cat.name), color: Color(cat.color)),"),
])
# défauts de catégories et puces : T() sur tous les noms (les ids restent inchangés)
patch('lib/store.dart', [
    ("Category(id: 'pro', name: 'Pro', color: 0xFFEA580C),", "Category(id: 'pro', name: T('Pro'), color: 0xFFEA580C),"),
    ("Category(id: 'famille', name: 'Famille', color: 0xFF16A34A),", "Category(id: 'famille', name: T('Famille'), color: 0xFF16A34A),"),
    ("Category(id: 'loisirs', name: 'Loisirs', color: 0xFF7C3AED),", "Category(id: 'loisirs', name: T('Loisirs'), color: 0xFF7C3AED),"),
    ("Category(id: 'divers', name: 'Divers', color: 0xFF90A4AE),", "Category(id: 'divers', name: T('Divers'), color: 0xFF90A4AE),"),
    ("TaskChip('Travail', '💼', 0xFFEA580C),", "TaskChip(T('Travail'), '💼', 0xFFEA580C),"),
    ("TaskChip('Lectures', '📚', 0xFF7C3AED),", "TaskChip(T('Lectures'), '📚', 0xFF7C3AED),"),
    ("TaskChip('Piscine', '🏊', 0xFF0EA5E9),", "TaskChip(T('Piscine'), '🏊', 0xFF0EA5E9),"),
    ("TaskChip('RDV', '📅', 0xFF9F1239),", "TaskChip(T('RDV'), '📅', 0xFF9F1239),"),
    ("TaskChip('Shopping', '🛍️', 0xFFEA580C),", "TaskChip(T('Shopping'), '🛍️', 0xFFEA580C),"),
    ("TaskChip('Coiffeur', '💇', 0xFF7C3AED),", "TaskChip(T('Coiffeur'), '💇', 0xFF7C3AED),"),
    ("TaskChip('Courses', '🛒', 0xFF2563EB),", "TaskChip(T('Courses'), '🛒', 0xFF2563EB),"),
])
