import 'package:material_ui/material_ui.dart';

import 'data/db/local_database.dart';
import 'data/repositories/market_data_repository.dart';
import 'domain/models/market_preferences.dart';
import 'features/analysis/local_asset_list.dart';
import 'features/local_data/data_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = MarketDataRepository(await LocalDatabase.openMobile());
  runApp(CryptoIndicatorLabApp(repository: repository));
}

class CryptoIndicatorLabApp extends StatelessWidget {
  const CryptoIndicatorLabApp({required this.repository, super.key});

  final MarketDataStore repository;

  @override
  Widget build(BuildContext context) {
    const background = Color(0xFF0D1724);
    const surface = Color(0xFF152333);
    const accent = Color(0xFF36D8B6);

    return MaterialApp(
      title: 'Crypto Indicator Lab',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: const ColorScheme.dark(
          primary: accent,
          onPrimary: background,
          secondary: accent,
          surface: surface,
          onSurface: Color(0xFFF2F5F8),
        ),
        scaffoldBackgroundColor: background,
        useMaterial3: true,
      ),
      home: MainNavigation(repository: repository),
    );
  }
}

class MainNavigation extends StatefulWidget {
  const MainNavigation({required this.repository, super.key});

  final MarketDataStore repository;

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _selectedIndex = 0;
  final _analysisPreferences = <AssetGroup, int>{};

  static const _sections = <_AppSection>[
    _AppSection('Início', Icons.home_outlined, Icons.home),
    _AppSection('Mercado', Icons.bar_chart_outlined, Icons.bar_chart),
    _AppSection('Indicadores', Icons.show_chart_outlined, Icons.show_chart),
    _AppSection('Dados', Icons.storage_outlined, Icons.storage),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Crypto Indicator Lab')),
      body: switch (_selectedIndex) {
        0 || 1 => LocalAssetList(
          key: ValueKey(_selectedIndex),
          title: _sections[_selectedIndex].label,
          store: widget.repository,
          isMarket: _selectedIndex == 1,
          preferences: _analysisPreferences,
          openData: () => setState(() => _selectedIndex = 3),
        ),
        3 => DataScreen(repository: widget.repository),
        _ => _PlaceholderPage(section: _sections[_selectedIndex]),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: [
          for (final item in _sections)
            NavigationDestination(
              icon: Icon(item.icon),
              selectedIcon: Icon(item.selectedIcon),
              label: item.label,
            ),
        ],
      ),
      restorationId: 'main-navigation',
    );
  }
}

class _PlaceholderPage extends StatelessWidget {
  const _PlaceholderPage({required this.section});

  final _AppSection section;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              section.selectedIcon,
              size: 48,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              section.label,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Estrutura inicial do aplicativo. Esta seção será implementada '
              'em uma etapa futura do roadmap.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _AppSection {
  const _AppSection(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
