import 'package:material_ui/material_ui.dart';

import 'indicator_catalog.dart';
import 'indicator_example.dart';

Future<void> openIndicatorGuide(BuildContext context, IndicatorId id) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (context) => IndicatorGuideScreen(id: id)),
    );

class IndicatorGuideScreen extends StatelessWidget {
  const IndicatorGuideScreen({required this.id, super.key});

  final IndicatorId id;

  @override
  Widget build(BuildContext context) {
    final guide = indicatorCatalog[id]!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(guide.name)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text(
              guide.category.label,
              style: TextStyle(color: theme.colorScheme.primary),
            ),
            const SizedBox(height: 6),
            Text(guide.purpose, style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            IndicatorExample(id: id),
            const SizedBox(height: 18),
            _GuideSection(title: 'Fórmula resumida', body: guide.formula),
            _GuideSection(title: 'Parâmetros do MVP', body: guide.parameters),
            _GuideSection(title: 'Como interpretar', body: guide.reading),
            _GuideSection(title: 'Limitações', body: guide.limitations),
          ],
        ),
      ),
    );
  }
}

class _GuideSection extends StatelessWidget {
  const _GuideSection({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        const SizedBox(height: 4),
        Text(body),
      ],
    ),
  );
}
