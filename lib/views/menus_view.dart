import '../palette.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import '../i18n.dart';

/// Vue « Menus de la semaine » (façon planner visuel thème néon sombre) :
/// les 7 jours en mini-carrés colorés empilés, avec Matin / Midi / Soir.
/// Case vide = « RAS » (bulle « Rien à Signaler » au survol) ;
/// appui long sur une case = crayon en haut à droite + saisie du menu
/// en 3 parties (Entrée · Plat · Dessert, à la française).
class MenusView extends StatefulWidget {
  const MenusView({super.key, this.onClose, this.onShowYear});

  final VoidCallback? onClose; // bouton retour
  final VoidCallback? onShowYear; // voir le panorama annuel

  @override
  State<MenusView> createState() => _MenusViewState();
}

class _MenusViewState extends State<MenusView> {
  late DateTime _weekStart;
  int _weekOffset = 0; // 0 = cette semaine, 1 = semaine dernière, etc.

  @override
  void initState() {
    super.initState();
    _weekStart = startOfWeekFor(appNow(), store.settings.startOfWeek);
  }

  DateTime get _shownWeek => addDays(_weekStart, -7 * _weekOffset);

  void _shift(int weeks) => setState(() => _weekOffset = (_weekOffset + weeks).clamp(0, 12));

  @override
  Widget build(BuildContext context) {
    final shown = _shownWeek;
    final days = List.generate(7, (i) => addDays(shown, i));
    final isCurrentWeek = _weekOffset == 0;
    final noMenus = store.weekHasNoMenus(shown);
    final accent = currentAccent();

    return Scaffold(
      appBar: AppBar(
        // bouton retour
        leading: IconButton(icon: const Icon(Icons.arrow_back), tooltip: T('Retour'), onPressed: widget.onClose),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
             Text(T('Menus de la semaine'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            Text(
              isCurrentWeek
                  ? T('cette semaine')
                  : _weekOffset == 1
                      ? T('semaine dernière')
                      : 'il y a $_weekOffset semaines',
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.normal),
            ),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.chevron_left), tooltip: T('Semaine précédente'), onPressed: () => _shift(1)),
          IconButton(icon: const Icon(Icons.chevron_right), tooltip: T('Semaine suivante'), onPressed: () => _shift(-1)),
          IconButton(icon: const Icon(Icons.calendar_month), tooltip: T('Voir l’année (panorama)'), onPressed: widget.onShowYear),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(10),
        children: [
          // RAS global si la semaine est vide
          if (noMenus)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(T('RAS — rien à signaler pour cette semaine 🍽️'),
                style: TextStyle(color: Colors.grey.shade600, fontStyle: FontStyle.italic),
              ),
            ),
          for (final day in days) _dayRow(context, day, accent),
          const Divider(height: 24),
          _favoritesSection(context, accent),
        ],
      ),
    );
  }

  /// Une ligne = mini-carré du jour (couleur du jour) + 3 cases Matin/Midi/Soir.
  Widget _dayRow(BuildContext context, DateTime day, Color accent) {
    final s = store.settings;
    final dayColor = Color(s.weekdayColor(day.weekday));
    // slots = CLÉS DE STOCKAGE : jamais de T() ici (en EN la clé deviendrait 'morning' et
    // casserait la persistance des menus). slotLabels = libellés FR canoniques, traduits
    // à l'affichage via T(label) dans _mealCell.
    const slots = ['matin', 'midi', 'soir'];
    const slotLabels = ['Matin', 'Midi', 'Soir'];
    final today = appNow();
    final isToday = day.year == today.year && day.month == today.month && day.day == today.day;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // mini-carré du jour, couleur personnalisable, coins arrondis
          Container(
            width: 52,
            height: 96,
            decoration: BoxDecoration(
              color: dayColor.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(12),
              border: isToday ? Border.all(color: Colors.black87, width: 2) : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(DateFormat('EEE', gLocale).format(day).toUpperCase().substring(0, 3),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
                // en EN, le numéro du jour prend l'ordinal anglais (« 8th »)
                Text(gLocale == 'en' ? '${day.day}${ordinalSuffixEn(day.day)}' : '${day.day}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // les 3 repas
          Expanded(
            child: Column(
              children: [
                for (var i = 0; i < 3; i++)
                  _mealCell(context, day, slots[i], slotLabels[i], accent, dayColor),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Case d'un repas : « RAS » + bulle d'aide si vide ; appui long = crayon + édition.
  Widget _mealCell(BuildContext context, DateTime day, String slot, String label, Color accent, Color dayColor) {
    final text = store.menuOf(day, slot);
    final isEmpty = text.isEmpty;
    return Tooltip(
      message: isEmpty ? T('Rien à Signaler — appui long pour écrire le menu') : menuTextLoc(text),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: () {
          Feedback.forLongPress(context); // retour haptique sur l'appui long
          _editMeal(context, day, slot, text);
        },
        child: Container(
          height: 30,
          margin: const EdgeInsets.only(bottom: 3),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: isEmpty ? Colors.transparent : dayColor.withValues(alpha: 0.18),
            border: Border.all(color: dayColor.withValues(alpha: isEmpty ? 0.35 : 0.8), width: isEmpty ? 0.8 : 1.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Stack(
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 38,
                    child: Text(T(label), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: dayColor)),
                  ),
                  Expanded(
                    child: Text(
                      isEmpty ? T('RAS') : menuTextLoc(text), // « NTR » en EN (Nothing To Report)
                      style: TextStyle(
                        fontSize: 11.5,
                        fontStyle: isEmpty ? FontStyle.italic : FontStyle.normal,
                        color: isEmpty ? Colors.grey : null,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              // crayon en haut à droite quand un menu est écrit
              if (!isEmpty)
                const Positioned(
                  top: 1,
                  right: 2,
                  child: Icon(Icons.edit, size: 10, color: Colors.grey),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Édition d'un repas en 3 parties (Entrée · Plat · Dessert) + favoris par course.
  Future<void> _editMeal(BuildContext context, DateTime day, String slot, String current) async {
    final parts = store.splitMenuCourses(current);
    final ctrls = [TextEditingController(text: parts[0]), TextEditingController(text: parts[1]), TextEditingController(text: parts[2])];
    final labels = [T('Entrée'), T('Plat'), T('Dessert')];
    final icons = [Icons.restaurant_menu, Icons.dinner_dining, Icons.cake];
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Menu — ${dayLabel(day, 'EEE d MMM')} (${T(slot)})'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++) ...[
                  Row(children: [
                    Icon(icons[i], size: 16),
                    const SizedBox(width: 6),
                    Text(labels[i], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ]),
                  TextField(controller: ctrls[i], decoration: InputDecoration(hintText: labels[i], isDense: true)),
                  // favoris de ce course, auto-classés
                  Wrap(
                    spacing: 4,
                    children: [
                      for (final f in store.favFoods.where((f) => f.split('|')[2] == ['entree', 'plat', 'dessert'][i]))
                        ActionChip(
                          label: Text('${f.split('|')[0]} ${T(f.split('|')[1])}', style: const TextStyle(fontSize: 10)),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => ctrls[i].text = f.split('|')[1],
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                store.setMenu(day, slot, ''); // efface = RAS
                Navigator.pop(ctx);
              },
              child:  Text(T('Effacer (RAS)'), style: TextStyle(color: Colors.redAccent)),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child:  Text(T('Annuler'))),
            FilledButton(
              onPressed: () {
                final joined = ctrls.map((c) => c.text.trim()).where((t) => t.isNotEmpty).join(' · ');
                store.setMenu(day, slot, joined);
                Navigator.pop(ctx);
              },
              child:  Text(T('Enregistrer')),
            ),
          ],
        ),
      ),
    );
  }

  /// Rubrique « Mes recettes favorites » : prédéfinies + personnalisées via « + ».
  Widget _favoritesSection(BuildContext context, Color accent) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.favorite, size: 18),
            const SizedBox(width: 6),
             Text(T('Mes recettes favorites'), style: TextStyle(fontWeight: FontWeight.bold)),
            const Spacer(),
            IconButton(
              icon: const Icon(Icons.add_circle_outline),
              tooltip: T('Ajouter un aliment personnalisé'),
              onPressed: () => _addFavFood(context),
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final f in store.favFoods)
              Dismissible(
                key: ValueKey(f),
                direction: DismissDirection.endToStart,
                background: Container(color: Colors.redAccent, alignment: Alignment.centerRight, child: const Icon(Icons.delete, color: Colors.white, size: 16)),
                onDismissed: (_) => store.removeFavFood(f),
                child: Chip(
                  label: Text(f.split('|').take(2).join(' '), style: const TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                  side: BorderSide(color: accent.withValues(alpha: 0.5)),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _addFavFood(BuildContext context) async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title:  Text(T('Nouvel aliment favori')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration:  InputDecoration(labelText: T('Nom (ex. salade de riz, gâteau au chocolat…)')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child:  Text(T('Annuler'))),
          FilledButton(
            onPressed: () async {
              final ok = await store.addFavFood(ctrl.text); // course deviné automatiquement
              if (ok && context.mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('« ${ctrl.text.trim()}${T(' » ajouté (course : ')}${store.guessCourse(ctrl.text) == 'entree' ? T('Entrée') : store.guessCourse(ctrl.text) == 'dessert' ? T('Dessert') : T('Plat')})'), duration: const Duration(seconds: 2)),
                );
              }
            },
            child:  Text(T('Ajouter')),
          ),
        ],
      ),
    );
  }
}

/// Traduit un menu stocké (« Salade · Pâtes ») partie par partie : T() retombe
/// sur le texte original si aucune clé (saisie libre de l'utilisateur).
String menuTextLoc(String text) {
  if (gLocale == 'fr' || text.isEmpty) return text;
  return store.splitMenuCourses(text).where((p) => p.isNotEmpty).map((p) => T(p)).join(' · ');
}
