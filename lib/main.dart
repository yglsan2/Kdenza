import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';


import 'i18n.dart';
import 'models.dart';
import 'palette.dart';
import 'store.dart';
import 'views/week_view.dart';
import 'views/day_view.dart';
import 'views/month_view.dart';
import 'views/notes_view.dart';
import 'views/search_view.dart';
import 'views/year_view.dart';
import 'views/settings_view.dart';
import 'views/event_editor.dart';
import 'views/lock_view.dart';
import 'views/panels.dart';
import 'views/week_view.dart' show weekBoundaryKey;
import 'export.dart';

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
        final page = Color(Palette.pageColorFor(s.pageColor, s.darkMode));
        return MaterialApp(
          title: 'Agenda Libre',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            brightness: s.darkMode ? Brightness.dark : Brightness.light,
            scaffoldBackgroundColor: page,
            colorScheme: ColorScheme.fromSeed(
              seedColor: Color(s.accentColor),
              brightness: s.darkMode ? Brightness.dark : Brightness.light,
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
              color: s.darkMode ? const Color(0xFF22242B) : Colors.white.withValues(alpha: 0.75),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            checkboxTheme: CheckboxThemeData(
              fillColor: WidgetStateProperty.all(Color(s.accentColor)),
            ),
            appBarTheme: AppBarTheme(
              backgroundColor: page,
              foregroundColor: s.darkMode ? Colors.white : const Color(0xFF2B2B2B),
              elevation: 0,
            ),
            // mode sombre « néon » : icônes et contours violets sur fond noir
            iconTheme: IconThemeData(color: s.darkMode ? Color(s.accentColor) : null),
            outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                foregroundColor: Color(s.accentColor),
                side: BorderSide(color: Color(s.accentColor).withValues(alpha: s.darkMode ? 0.9 : 0.6)),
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
      const NotesView(),
      const SearchView(),
      YearView(onOpenDay: _goToDay),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(t('appTitle', store.settings.locale)),
        // contour violet « néon » sous la barre en mode sombre
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: store.settings.darkMode ? Color(store.settings.accentColor).withValues(alpha: 0.4) : Colors.transparent),
        ),
        actions: [
          // drapeau de langue (français pour l’instant ; ajout facile dans lib/i18n.dart)
          IconButton(
            tooltip: 'Langue',
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('soundLangNote', store.settings.locale)))),
            icon: Text(supportedLocales[store.settings.locale] ?? '🇫🇷', style: const TextStyle(fontSize: 20)),
          ),
          // cloche = rappels
          IconButton(
            tooltip: t('remindersTitle', store.settings.locale),
            icon: const Icon(Icons.notifications_active_outlined),
            onPressed: () => showRemindersSheet(context),
          ),
          // horloge = focus semaine / mois
          PopupMenuButton<String>(
            tooltip: 'Focus',
            icon: const Icon(Icons.schedule),
            onSelected: (v) {
              if (v == 'week') showFocusSheet(context, month: false);
              if (v == 'month') showFocusSheet(context, month: true);
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'week', child: Text(t('menuFocusWeek', store.settings.locale))),
              PopupMenuItem(value: 'month', child: Text(t('menuFocusMonth', store.settings.locale))),
            ],
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (v) async {
              final now = DateTime.now();
              try {
                switch (v) {
                  case 'png':
                    final f = await exportWeekPng(weekBoundaryKey, now);
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Image : ${f.path}')));
                    break;
                  case 'pdf':
                    final f = await exportWeekPdf(now);
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF : ${f.path}')));
                    break;
                  case 'search': setState(() => _index = 4); break;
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
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e')));
              }
            },
            itemBuilder: (_) {
              final loc = store.settings.locale;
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
        ],
      ),
      body: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          // raccourcis clavier (desktop / tablette clavier)
          LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyN): () =>
              showEventEditor(context, store, initialDay: _focusedDay, onOpenDay: _goToDay),
          LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyF): () => setState(() => _index = 4),
          LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.comma): () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SettingsView()),
              ),
          LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit1): () => setState(() => _index = 0),
          LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit2): () => setState(() => _index = 1),
          LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit3): () => setState(() => _index = 2),
          LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit4): () => setState(() => _index = 3),
          LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit5): () => setState(() => _index = 4),
          LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit6): () => setState(() => _index = 5),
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.view_week_outlined), selectedIcon: const Icon(Icons.view_week), label: t('tabWeek', store.settings.locale)),
          NavigationDestination(icon: const Icon(Icons.today_outlined), selectedIcon: const Icon(Icons.today), label: t('tabDay', store.settings.locale)),
          NavigationDestination(icon: const Icon(Icons.calendar_month_outlined), selectedIcon: const Icon(Icons.calendar_month), label: t('tabMonth', store.settings.locale)),
          NavigationDestination(icon: const Icon(Icons.sticky_note_2_outlined), selectedIcon: const Icon(Icons.sticky_note_2), label: t('tabNotes', store.settings.locale)),
          NavigationDestination(icon: const Icon(Icons.search_outlined), selectedIcon: const Icon(Icons.search), label: t('tabSearch', store.settings.locale)),
          NavigationDestination(icon: const Icon(Icons.grid_view_outlined), selectedIcon: const Icon(Icons.grid_view), label: t('tabYear', store.settings.locale)),
        ],
      ),
    );
  }
}
