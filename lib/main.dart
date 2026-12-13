import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_state.dart';
import 'screens/busy_screen.dart';
import 'screens/find_screen.dart';
import 'screens/report_screen.dart';
import 'screens/saved_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    // Player-added courts, check-ins and reports. The app still finds
    // courts from OpenStreetMap if this is unavailable.
    await Supabase.initialize(
      url: 'https://bqpsowmknofckevcrnaq.supabase.co',
      anonKey:
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImJxcHNvd21rbm9mY2tldmNybmFxIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDkzOTIzMjcsImV4cCI6MjA2NDk2ODMyN30.25RXvW4u2wwoYmiI7xDG82NacOfDufC0In9APDUTbag',
    );
  } catch (_) {}
  runApp(const HoopFinderApp());
}

class HoopFinderApp extends StatefulWidget {
  const HoopFinderApp({super.key});

  @override
  State<HoopFinderApp> createState() => _HoopFinderAppState();
}

class _HoopFinderAppState extends State<HoopFinderApp> {
  final _state = AppState();

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: _state,
      child: MaterialApp(
        title: 'Hoop Finder',
        debugShowCheckedModeBanner: false,
        theme: HF.theme(),
        home: const HomeShell(),
      ),
    );
  }
}

/// Bottom tabs from the concept art: Find, Saved, Busy times, Report.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      body: IndexedStack(
        index: state.tab,
        children: const [
          FindScreen(),
          SavedScreen(),
          BusyScreen(),
          ReportScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: state.tab,
        onDestinationSelected: state.setTab,
        height: 64,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.map_outlined), label: 'Find'),
          NavigationDestination(
              icon: Icon(Icons.bookmark_border), label: 'Saved'),
          NavigationDestination(
              icon: Icon(Icons.bar_chart), label: 'Busy times'),
          NavigationDestination(
              icon: Icon(Icons.flag_outlined), label: 'Report'),
        ],
      ),
    );
  }
}
