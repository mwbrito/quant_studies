import 'package:material_ui/material_ui.dart';

import 'data/db/local_database.dart';
import 'data/download/quick_options.dart';
import 'data/repositories/market_data_repository.dart';
import 'domain/models/market_preferences.dart';
import 'features/analysis/local_asset_list.dart';
import 'features/indicators/indicator_catalog_screen.dart';
import 'features/local_data/data_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final database = await LocalDatabase.openMobile();
  final repository = MarketDataRepository(database);
  final quickOptions = QuickOptions(database);
  quickOptions.initialize();
  runApp(
    CryptoIndicatorLabApp(repository: repository, quickOptions: quickOptions),
  );
}

class CryptoIndicatorLabApp extends StatelessWidget {
  const CryptoIndicatorLabApp({
    required this.repository,
    this.quickOptions,
    super.key,
  });

  final MarketDataStore repository;
  final QuickOptions? quickOptions;

  @override
  Widget build(BuildContext context) {
    const background = Color(0xFF0D1724);
    const surface = Color(0xFF152333);
    const accent = Color(0xFF36D8B6);

    return MaterialApp(
      title: 'Crypto Lab',
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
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
      home: MainNavigation(repository: repository, quickOptions: quickOptions),
    );
  }
}

class MainNavigation extends StatefulWidget {
  const MainNavigation({
    required this.repository,
    this.quickOptions,
    super.key,
  });

  final MarketDataStore repository;
  final QuickOptions? quickOptions;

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
      appBar: AppBar(title: const Text('Crypto Lab')),
      body: switch (_selectedIndex) {
        0 || 1 => LocalAssetList(
          key: ValueKey(_selectedIndex),
          title: _sections[_selectedIndex].label,
          store: widget.repository,
          isMarket: _selectedIndex == 1,
          preferences: _analysisPreferences,
          openData: () => setState(() => _selectedIndex = 3),
        ),
        3 => DataScreen(
          repository: widget.repository,
          quickOptions: widget.quickOptions,
        ),
        _ => const IndicatorCatalogScreen(),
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

class _AppSection {
  const _AppSection(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
