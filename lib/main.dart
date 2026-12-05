import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';


import 'store.dart';
import 'views/week_view.dart';
import 'views/day_view.dart';
import 'views/month_view.dart';
import 'views/notes_view.dart';
import 'views/search_view.dart';
import 'views/settings_view.dart';

final _notifications = FlutterLocalNotificationsPlugin();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
        final page = Color(s.pageColor);
        return MaterialApp(
          title: 'Agenda Libre',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            brightness: s.darkMode ? Brightness.dark : Brightness.light,
            scaffoldBackgroundColor: s.darkMode ? const Color(0xFF17181C) : page,
            colorScheme: ColorScheme.fromSeed(
              seedColor: Color(s.accentColor),
              brightness: s.darkMode ? Brightness.dark : Brightness.light,
              surface: s.darkMode ? const Color(0xFF17181C) : page,
            ),
            textTheme: TextTheme(
              bodyMedium: TextStyle(fontSize: 14 * s.fontScale),
              bodyLarge: TextStyle(fontSize: 16 * s.fontScale),
              titleMedium: TextStyle(fontSize: 15 * s.fontScale, fontWeight: FontWeight.w600),
              titleLarge: TextStyle(fontSize: 20 * s.fontScale, fontWeight: FontWeight.bold),
            ),
            cardTheme: CardThemeData(
              color: s.darkMode ? const Color(0xFF22242B) : Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            checkboxTheme: CheckboxThemeData(
              fillColor: WidgetStateProperty.all(Color(s.accentColor)),
            ),
            appBarTheme: AppBarTheme(
              backgroundColor: s.darkMode ? const Color(0xFF17181C) : page,
              foregroundColor: s.darkMode ? Colors.white : const Color(0xFF2B2B2B),
              elevation: 0,
            ),
          ),
          home: const HomeShell(),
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
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Agenda Libre'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Réglages',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsView()),
            ),
          ),
        ],
      ),
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.view_week_outlined), selectedIcon: Icon(Icons.view_week), label: 'Semaine'),
          NavigationDestination(icon: Icon(Icons.today_outlined), selectedIcon: Icon(Icons.today), label: 'Jour'),
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Mois'),
          NavigationDestination(icon: Icon(Icons.sticky_note_2_outlined), selectedIcon: Icon(Icons.sticky_note_2), label: 'Notes'),
          NavigationDestination(icon: Icon(Icons.search_outlined), selectedIcon: Icon(Icons.search), label: 'Recherche'),
        ],
      ),
    );
  }
}
