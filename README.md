# Crypto Lab

O Crypto Lab é um aplicativo Android de análise técnica de criptoativos. Ele transforma históricos de candles em gráficos, indicadores e diagnósticos explicáveis, com processamento e armazenamento no próprio dispositivo.

Foi criado para uso pessoal e testes privados. A análise é descritiva: o aplicativo não executa ordens nem recomenda investimentos. A interface é em português e não exige conta, backend ou credenciais de exchange.

## O que você pode fazer

- **Analisar gráficos:** consultar candles e volume, aproximar, navegar ou visualizar todo o histórico, inspecionar valores e alternar intervalos e indicadores. Ao reduzir o zoom, o gráfico agrupa candles e identifica o intervalo exibido; os indicadores continuam calculados no intervalo original. Grupos incompletos são indicados como indisponíveis. Os históricos usam intervalos de 15 minutos, 1 hora, 4 horas e 1 dia, conforme os dados disponíveis.
- **Consultar indicadores:** usar médias móveis SMA e EMA, RSI, MACD, Bandas de Bollinger, ATR, ADX, VWAP e Canais de Keltner. Um guia no aplicativo explica a finalidade e as limitações de cada família.
- **Entender o contexto:** consultar diagnósticos de tendência, momentum, volatilidade e referência de preço, junto dos valores que os fundamentam. Dados insuficientes são indicados como indisponíveis.
- **Organizar ativos:** pesquisar séries locais, marcar favoritos e acompanhar um panorama do ativo selecionado.
- **Gerenciar históricos:** importar arquivos CSV autorizados com prévia e validação, baixar dados Spot da Binance Vision ou carregar uma demonstração sintética identificada. As séries ficam separadas por origem no SQLite do dispositivo.
- **Acompanhar ao vivo:** abrir uma série local e iniciar manualmente o acompanhamento Spot de 1 minuto pela API pública da Binance. O candle em formação é provisório; indicadores e diagnósticos usam candles fechados. A conexão é encerrada ao sair da análise ou colocar o app em segundo plano.

## Começar a usar

1. Abra o aplicativo e selecione **Dados → Carregar demonstração sintética** para experimentar sem internet.
2. Em **Mercado**, abra um ativo para explorar o gráfico, trocar o intervalo e consultar os indicadores e o diagnóstico.
3. Para usar outros históricos, escolha **Dados → Importar arquivo CSV** ou **Baixar histórico**. No download, selecione uma opção rápida ou informe um ativo ou par Spot, escolha o intervalo e o período.
4. Na análise de um par Spot válido, toque em **Ao vivo · 1m** para iniciar o acompanhamento conectado.

## Dados e conexão

Os dados já armazenados, a demonstração e o guia de indicadores podem ser consultados offline. O download, a validação de pares e o modo ao vivo exigem internet. O app não inclui históricos reais da Binance; use apenas dados cuja utilização seja autorizada.

As opções rápidas sugerem até dez pares Spot com cotação em USDT, ordenados pelo volume negociado em USDT nas últimas 24 horas. A lista salva é carregada na abertura e atualizada em segundo plano após sete dias desde a última atualização bem-sucedida. Sem lista salva, são oferecidos BTCUSDT, ETHUSDT e SOLUSDT; sem conexão, a lista anterior é mantida e a atualização é tentada na próxima abertura.

Os dados da Binance estão sujeitos aos termos do provedor. Consulte os [termos da Binance Vision](https://github.com/binance/binance-public-data/blob/master/TERMS_AND_CONDITIONS.md) e as [perguntas frequentes](https://data.binance.vision/faq.pdf), especialmente antes de redistribuir dados ou utilizá-los comercialmente. O acesso à API pública também está sujeito aos termos aplicáveis da Binance.

## Executar e desenvolver

O projeto usa Flutter e Dart, Android SDK e SQLite. Instale o [Flutter](https://docs.flutter.dev/get-started/install) e configure o [ambiente Android](https://docs.flutter.dev/platform-integration/android/setup). Na raiz do projeto, confira o ambiente e inicie o aplicativo em um emulador ou celular conectado:

```sh
flutter doctor -v
flutter devices
flutter pub get
flutter run
```

Para verificar o projeto e gerar um APK de debug:

```sh
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
```

O APK gerado fica em `build/app/outputs/flutter-apk/app-debug.apk`. Uma distribuição estável exige configuração de assinatura de release.

## Documentação

- [Especificação](SPECIFICATION.md) — objetivos e critérios funcionais originais do MVP.
- [Arquitetura](ARCHITECTURE.md) — camadas, armazenamento e formato de importação.
- [Indicadores](INDICATORS.md) — fórmulas, convenções e diagnóstico.
- [Roadmap](ROADMAP.md) — etapas e histórico de entregas.
- [Desempenho](tools/PERFORMANCE.md) — medições sintéticas e decisões de otimização.
- [Referência histórica](REFERENCIA_HISTORICA.md) — decisões, medições, configuração local e validações anteriormente registradas no README.
- [Referências visuais](design/README.md) e [guias de indicadores](reference/) — materiais de apoio ao projeto.
- [Instruções de desenvolvimento](AGENTS.md) — orientações para agentes que trabalham no repositório.
