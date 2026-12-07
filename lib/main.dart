import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';


import 'home_widget.dart';
import 'i18n.dart';
import 'models.dart';
import 'palette.dart';
import 'store.dart';
import 'views/day_view.dart';
import 'views/month_view.dart';
import 'views/notes_view.dart';
import 'views/search_view.dart';
import 'views/year_view.dart';
import 'views/settings_view.dart';
import 'views/event_editor.dart';
import 'views/lock_view.dart';
import 'views/panels.dart';
import 'views/inbox_panel.dart';
import 'views/menus_view.dart';
import 'views/week_view.dart';
import 'export.dart';
import 'log.dart';

final _notifications = FlutterLocalNotificationsPlugin();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Indispensable : les noms de jours/mois en français (DateFormat 'fr').
  try {
    await initializeDateFormatting('fr', null);
    Intl.defaultLocale = 'fr';
  } catch (_) {
    Intl.defaultLocale = 'en';
  }
  store = PlannerStore(notifications: _notifications);
  await store.initNotifications();
  // Widget d'écran d'accueil Android : rafraîchi à chaque changement du store
  // (activable/désactivable dans les réglages).
  store.addListener(() {
    try {
      if (store.settings.widgetEnabled) updateHomeWidget();
    } catch (_) {
      // le widget ne doit jamais faire planter l'app
    }
  });
  runApp(const AgendaLibreApp());
}

class AgendaLibreApp extends StatelessWidget {
  const AgendaLibreApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store.settings;
        // thème nommé (Aviniti, Jour, Océan…) ou « perso » (couleurs manuelles)
        final th = resolveTheme(s.appTheme, darkMode: s.darkMode, pageColor: s.pageColor, accentColor: s.accentColor);
        final dark = th.dark;
        final page = Color(th.page);
        final accent = Color(th.accent);
        return MaterialApp(
          title: 'Kdanz',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            brightness: dark ? Brightness.dark : Brightness.light,
            scaffoldBackgroundColor: page,
            colorScheme: ColorScheme.fromSeed(
              seedColor: accent,
              brightness: dark ? Brightness.dark : Brightness.light,
              surface: page,
            ),
            fontFamily: s.fontFamily.isEmpty ? null : s.fontFamily,
            textTheme: TextTheme(
              bodyMedium: TextStyle(fontSize: 14 * s.fontScale),
              bodyLarge: TextStyle(fontSize: 16 * s.fontScale),
              titleMedium: TextStyle(fontSize: 15 * s.fontScale, fontWeight: FontWeight.w600),
              titleLarge: TextStyle(fontSize: 20 * s.fontScale, fontWeight: FontWeight.bold),
            ),
            cardTheme: CardThemeData(
              // thème Jour clair : cartes blanches légèrement translucides avec ombre douce
              color: dark ? const Color(0xFF14141A) : Colors.white.withValues(alpha: 0.85),
              elevation: dark ? 0 : 1,
              shadowColor: dark ? null : Colors.black.withValues(alpha: 0.08),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            checkboxTheme: CheckboxThemeData(
              fillColor: WidgetStateProperty.all(accent),
            ),
            appBarTheme: AppBarTheme(
              backgroundColor: page,
              foregroundColor: dark ? Colors.white : const Color(0xFF2B2B2B),
              elevation: 0,
            ),
            // thème sombre « néon » : icônes violettes sur fond noir
            iconTheme: IconThemeData(color: dark ? accent : null),
            outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                foregroundColor: accent,
                side: BorderSide(color: accent.withValues(alpha: dark ? 0.9 : 0.6)),
              ),
            ),
          ),
          // PAS de const ici : le sous-arbre doit se reconstruire quand le store change
          home: LockGate(child: HomeShell()),
        );
      },
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  DateTime _focusedDay = DateTime.now();
  bool _inboxOpen = false; // panneau latéral « boîte de réception »

  /// Bascule la boîte de réception : panneau latéral fixe sur grand écran,
  /// tiroir (endDrawer) sur écran étroit (téléphone).
  void _toggleInbox() {
    final wide = MediaQuery.of(context).size.width >= 860;
    setState(() => _inboxOpen = !_inboxOpen);
    if (!wide && _inboxOpen) Scaffold.of(context).openEndDrawer();
  }

  void _goToDay(DateTime d) {
    setState(() {
      _focusedDay = d;
      _index = 1; // onglet Jour
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      WeekView(onOpenDay: _goToDay),
      DayView(focusedDay: _focusedDay, onDayChanged: (d) => setState(() => _focusedDay = d)),
      MonthView(onOpenDay: _goToDay),
      YearView(onOpenDay: _goToDay), // Année juste après Mois : regroupement logique
      const NotesView(),
      const SearchView(),
    ];
    final s = store.settings;
    final th = resolveTheme(s.appTheme, darkMode: s.darkMode, pageColor: s.pageColor, accentColor: s.accentColor);
    final accent = Color(th.accent);
    // Bouton « néon » : contour violet + fond transparent qui laisse voir le noir (thème Aviniti)
    Widget neon(Widget child) => th.neon
        ? Container(
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accent.withValues(alpha: 0.85), width: 1.2),
              color: accent.withValues(alpha: 0.08), // transparent : le fond noir transparaît
            ),
            child: child,
          )
        : child;
    return Scaffold(
      appBar: AppBar(
        // logo Kdanz (tuile) à gauche, marges équilibrées
        leading: Padding(
          padding: const EdgeInsets.only(left: 14, right: 2),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Image.asset('assets/branding/kdanz_icon.png', width: 34, height: 34, fit: BoxFit.cover),
          ),
        ),
        // nom de l'app à côté du logo + slogan discret en dessous
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(t('appTitle', s.locale), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            const Text('planifier. organiser. maîtriser son temps.', style: TextStyle(fontSize: 9, fontWeight: FontWeight.normal, letterSpacing: 0.4)),
          ],
        ),
        // contour violet « néon » sous la barre en mode sombre
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: th.dark ? accent.withValues(alpha: 0.4) : Colors.transparent),
        ),
        // chaque bouton est enveloppé dans le « néon » violet si le thème l'exige
        actions: [for (final a in <Widget>[
          // bouton de visualisation : change de page (Semaine / Jour / Mois / Notes / Recherche / Année)
          PopupMenuButton<int>(
            tooltip: 'Changer de visualisation',
            icon: const Icon(Icons.view_carousel_outlined),
            onSelected: (i) => setState(() => _index = i),
            itemBuilder: (_) {
              final loc = s.locale;
              final labels = [t('tabWeek', loc), t('tabDay', loc), t('tabMonth', loc), t('tabYear', loc), t('tabNotes', loc), t('tabSearch', loc)];
              final icons = [Icons.view_week, Icons.today, Icons.calendar_month, Icons.grid_view, Icons.sticky_note_2, Icons.search];
              return List.generate(6, (i) => PopupMenuItem<int>(
                    value: i,
                    child: Row(children: [
                      Icon(icons[i], size: 20, color: _index == i ? accent : null),
                      const SizedBox(width: 10),
                      Text(labels[i], style: TextStyle(fontWeight: _index == i ? FontWeight.bold : FontWeight.normal, color: _index == i ? accent : null)),
                      if (_index == i) ...[const Spacer(), Icon(Icons.check, size: 18, color: accent)],
                    ]),
                  ));
            },
          ),
          // bouton du nombre de jours affichés en vue semaine : 7 j / 5 j / VSD / WE / 1 j
          PopupMenuButton<int>(
            tooltip: 'Jours affichés en vue semaine',
            icon: const Icon(Icons.calendar_view_week),
            onSelected: (v) => store.updateSettings(store.settings.copyWith(daySpan: v)),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 7, child: Text('7 j — semaine complète')),
              PopupMenuItem(value: 5, child: Text('5 j — lun–ven')),
              PopupMenuItem(value: 3, child: Text('VSD — ven, sam, dim')),
              PopupMenuItem(value: 2, child: Text('WE — week-end (sam, dim)')),
              PopupMenuItem(value: 1, child: Text('1 j — un seul jour')),
            ],
          ),
          // drapeau de langue (français pour l’instant ; ajout facile dans lib/i18n.dart)
          IconButton(
            tooltip: 'Langue',
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('soundLangNote', s.locale)))),
            icon: Text(supportedLocales[s.locale] ?? '🇫🇷', style: const TextStyle(fontSize: 20)),
          ),
          // cloche = rappels
          IconButton(
            tooltip: t('remindersTitle', s.locale),
            icon: const Icon(Icons.notifications_active_outlined),
            onPressed: () => showRemindersSheet(context),
          ),
          // 🍽️ menus de la semaine (Matin / Midi / Soir, façon Weekly Planner Aviniti)
          IconButton(
            tooltip: 'Menus de la semaine (Matin · Midi · Soir)',
            icon: const Icon(Icons.restaurant_menu),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MenusView(
                  onClose: () => Navigator.of(context).pop(),
                  onShowYear: () {
                    Navigator.of(context).pop();
                    setState(() => _index = 3); // vue Année
                  },
                ))),
          ),
          // horloge = focus semaine / mois
          PopupMenuButton<String>(
            tooltip: 'Focus',
            icon: const Icon(Icons.schedule),
            onSelected: (v) {
              if (v == 'now') showNowSheet(context);
              if (v == 'week') showFocusSheet(context, month: false);
              if (v == 'month') showFocusSheet(context, month: true);
              if (v == 'timer') showFocusTimerSheet(context);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'now', child: Text('☀️ Maintenant (prochain créneau, charge du jour)')),
              PopupMenuItem(value: 'week', child: Text(t('menuFocusWeek', s.locale))),
              PopupMenuItem(value: 'month', child: Text(t('menuFocusMonth', s.locale))),
              const PopupMenuItem(value: 'timer', child: Text('⏱ Minuteur focus (tâches du jour)')),
            ],
          ),
          // boîte de réception (inbox façon Sunsama / Akiflow)
          IconButton(
            tooltip: 'Boîte de réception : ajoutez ici, glissez sur l’agenda ensuite',
            icon: Badge(
              isLabelVisible: store.inbox.isNotEmpty,
              label: Text('${store.inbox.length}', style: const TextStyle(fontSize: 9)),
              child: const Icon(Icons.inbox_outlined),
            ),
            onPressed: _toggleInbox,
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (v) async {
              final now = DateTime.now();
              try {
                switch (v) {
                  case 'png':
                    final f = await exportWeekPng(weekBoundaryKey, now);
                    log.info('export PNG: ${f.path}');
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Image exportée ✓')));
                    break;
                  case 'pdf':
                    final f = await exportWeekPdf(now);
                    log.info('export PDF: ${f.path}');
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF exporté ✓')));
                    break;
                  case 'search': setState(() => _index = 5); break;
                  case 'month': setState(() => _index = 2); break;
                  case 'stats': showStatsSheet(context); break;
                  case 'lock':
                    if (store.settings.appLockPin != null) {
                      store.requestLock();
                    } else if (context.mounted) {
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsView()));
                    }
                    break;
                  case 'resetWeek': await confirmResetWeek(context, startOfWeekFor(now, store.settings.startOfWeek)); break;
                  case 'resetAll': await confirmResetAll(context); break;
                  case 'settings':
                    if (context.mounted) Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsView()));
                    break;
                }
              } catch (e) {
                debugPrint('menu ⋮ : $e'); // détail en console, message générique pour l'utilisateur
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Une erreur est survenue')));
              }
            },
            itemBuilder: (_) {
              final loc = s.locale;
              return [
                PopupMenuItem(value: 'search', child: Text('🔍 ${t('menuSearch', loc)}')),
                PopupMenuItem(value: 'month', child: Text('📅 ${t('menuMonthView', loc)}')),
                const PopupMenuDivider(),
                PopupMenuItem(value: 'png', child: Text('🖼 ${t('menuExportPng', loc)}')),
                PopupMenuItem(value: 'pdf', child: Text('📄 ${t('menuExportPdf', loc)}')),
                const PopupMenuDivider(),
                PopupMenuItem(value: 'stats', child: Text('📊 ${t('menuStats', loc)}')),
                PopupMenuItem(value: 'lock', child: Text('🔒 ${t('menuLock', loc)}')),
                const PopupMenuDivider(),
                PopupMenuItem(value: 'resetWeek', child: Text('♻️ ${t('menuResetWeek', loc)}')),
                PopupMenuItem(value: 'resetAll', child: Text('⚠️ ${t('menuResetAll', loc)}')),
                const PopupMenuDivider(),
                PopupMenuItem(value: 'settings', child: Text('⚙️ ${t('menuSettings', loc)}')),
              ];
            },
          ),
        ]) neon(a)],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 860;
          return Row(
            children: [
              Expanded(
                child: CallbackShortcuts(
                  bindings: <ShortcutActivator, VoidCallback>{
                    // raccourcis clavier (desktop / tablette clavier)
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyN): () =>
                        showEventEditor(context, store, initialDay: _focusedDay, onOpenDay: _goToDay),
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyF): () => setState(() => _index = 5),
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.comma): () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const SettingsView()),
                        ),
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit1): () => setState(() => _index = 0),
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit2): () => setState(() => _index = 1),
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit3): () => setState(() => _index = 2),
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit4): () => setState(() => _index = 3), // Année
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit5): () => setState(() => _index = 4), // Notes
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit6): () => setState(() => _index = 5), // Recherche
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyI): () => _toggleInbox(), // Ctrl+I = inbox
                    LogicalKeySet(LogicalKeyboardKey.arrowLeft): () => setState(() {
                          _focusedDay = _focusedDay.subtract(const Duration(days: 1));
                          if (_index == 0) _index = 1;
                        }),
                    LogicalKeySet(LogicalKeyboardKey.arrowRight): () => setState(() {
                          _focusedDay = _focusedDay.add(const Duration(days: 1));
                          if (_index == 0) _index = 1;
                        }),
                  },
                  child: IndexedStack(index: _index, children: pages),
                ),
              ),
              // grand écran : panneau latéral rétractable fixe à droite
              if (wide && _inboxOpen)
                InboxPanel(onClose: () => setState(() => _inboxOpen = false)),
            ],
          );
        },
      ),
      // écran étroit (téléphone) : la même boîte de réception s'ouvre en tiroir
      endDrawer: InboxPanel(onClose: () {
        setState(() => _inboxOpen = false);
        Navigator.of(context).pop();
      }),
      // plus de barre de navigation en bas : tout passe par le bouton de
      // visualisation en haut, pour laisser toute la hauteur à la grille
    );
  }
}
