import 'package:crypto_indicator_lab/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows the four M0 tabs and switches sections', (tester) async {
    await tester.pumpWidget(const CryptoIndicatorLabApp());

    expect(find.text('Crypto Indicator Lab'), findsOneWidget);
    expect(find.text('Início'), findsNWidgets(2));
    expect(find.text('Mercado'), findsNWidgets(1));
    expect(find.text('Indicadores'), findsOneWidget);
    expect(find.text('Dados'), findsOneWidget);

    await tester.tap(find.text('Indicadores'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Estrutura inicial do aplicativo. Esta seção será '
        'implementada em uma etapa futura do roadmap.',
      ),
      findsOneWidget,
    );
  });
}
