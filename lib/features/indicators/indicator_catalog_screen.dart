import 'package:material_ui/material_ui.dart';

import 'indicator_catalog.dart';
import 'indicator_guide_screen.dart';

class IndicatorCatalogScreen extends StatefulWidget {
  const IndicatorCatalogScreen({super.key});

  @override
  State<IndicatorCatalogScreen> createState() => _IndicatorCatalogScreenState();
}

class _IndicatorCatalogScreenState extends State<IndicatorCatalogScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final matches = indicatorCatalog.entries.where(
      (item) => item.value.matches(_query),
    );
    return SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Semantics(
            header: true,
            child: Text('Indicadores', style: theme.textTheme.headlineMedium),
          ),
          const SizedBox(height: 4),
          const Text('Entenda o que cada indicador mede'),
          const SizedBox(height: 16),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Buscar indicador',
              prefixIcon: Icon(Icons.search),
            ),
            textInputAction: TextInputAction.search,
            onChanged: (query) => setState(() => _query = query),
          ),
          const SizedBox(height: 12),
          if (matches.isEmpty)
            const Text(
              'Nenhum indicador encontrado. Busque pelo nome ou pela sigla.',
            ),
          for (final category in IndicatorCategory.values)
            if (matches.any((item) => item.value.category == category))
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
                      child: Semantics(
                        header: true,
                        child: Text(
                          category.label,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ),
                    for (final item in matches.where(
                      (item) => item.value.category == category,
                    ))
                      ListTile(
                        leading: Icon(
                          _icon(item.key),
                          color: theme.colorScheme.primary,
                        ),
                        title: Text(item.value.name),
                        subtitle: Text(item.value.purpose),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => openIndicatorGuide(context, item.key),
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  IconData _icon(IndicatorId id) => switch (id) {
    IndicatorId.averages => Icons.show_chart,
    IndicatorId.adx || IndicatorId.macd => Icons.bar_chart,
    IndicatorId.rsi || IndicatorId.atr => Icons.timeline,
    IndicatorId.bollinger || IndicatorId.keltner => Icons.multiline_chart,
    IndicatorId.vwap => Icons.horizontal_rule,
  };
}
