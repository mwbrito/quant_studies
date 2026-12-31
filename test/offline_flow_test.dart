import 'dart:io';

import 'package:crypto_indicator_lab/data/db/local_database.dart';
import 'package:crypto_indicator_lab/data/repositories/market_data_repository.dart';
import 'package:crypto_indicator_lab/domain/models/market_data.dart';
import 'package:crypto_indicator_lab/features/local_data/data_screen.dart';
import 'package:crypto_indicator_lab/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as sqlite;

void main() {
  setUpAll(sqlite.sqfliteFfiInit);

  testWidgets(
    'local CSV preview, commit, favorite, restart and confirmed deletion',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync('cil-m6-');
      final path = '${directory.path}${Platform.pathSeparator}integration.db';
      final first = LocalDatabase(
        factory: sqlite.databaseFactoryFfiNoIsolate,
        path: path,
      );
      final reopened = LocalDatabase(
        factory: sqlite.databaseFactoryFfiNoIsolate,
        path: path,
      );
      addTearDown(() async {
        await first.close();
        await reopened.close();
        await sqlite.databaseFactoryFfiNoIsolate.deleteDatabase(path);
        directory.deleteSync();
      });
      final repository = MarketDataRepository(first);
      await tester.runAsync(() => first.database);
      final bytes = File('test/fixtures/m6_sintetico.csv').readAsBytesSync();
      var pickerFails = true;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: DataScreen(
            repository: repository,
            pickCsv: () async {
              if (pickerFails) {
                throw StateError('seletor de teste indisponível');
              }
              return (name: 'm6_sintetico.csv', readBytes: () async => bytes);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final importButton = find.text('Importar arquivo CSV');
      await tester.tap(importButton);
      await tester.pumpAndSettle();
      expect(find.textContaining('Falha ao preparar a prévia'), findsOneWidget);
      pickerFails = false;

      Future<void> preview() async {
        await tester.tap(importButton);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).first, 'M6TESTE');
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();
        expect(find.text('Prévia da importação'), findsOneWidget);
      }

      await preview();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect((await repository.getStorageSummary()).candleCount, 0);
      await preview();
      await tester.tap(find.text('Importar 3'));
      await tester.pumpAndSettle();
      expect((await repository.getStorageSummary()).candleCount, 3);
      await preview();
      final repeat = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Importar 0'),
      );
      expect(repeat.onPressed, isNull);
      expect(find.text('Duplicadas: 3'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(CryptoIndicatorLabApp(repository: repository));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mercado'));
      await tester.pumpAndSettle();
      expect(find.textContaining('24h +18,18%'), findsOneWidget);
      await tester.tap(find.byTooltip('Adicionar aos favoritos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('M6TESTE'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Remover dos favoritos'), findsOneWidget);
      expect(find.byTooltip('Voltar'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(first.close);

      final persisted = MarketDataRepository(reopened);
      const asset = (symbol: 'M6TESTE', origin: DataOrigin.csv);
      expect(
        (await tester.runAsync(persisted.getMarketPreferences))!.favorites,
        contains(asset),
      );
      await tester.pumpWidget(CryptoIndicatorLabApp(repository: persisted));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dados'));
      await tester.pumpAndSettle();
      final remove = find.byTooltip('Excluir série M6TESTE 1h');
      await tester.scrollUntilVisible(
        remove,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect((await persisted.getStorageSummary()).candleCount, 3);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      expect((await persisted.getStorageSummary()).candleCount, 0);
    },
  );
}
