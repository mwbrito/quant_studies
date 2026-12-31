# Crypto Indicator Lab

**Estado:** especificação inicial para implementação; ainda não contém um app executável.

Aplicativo Android de análise técnica de criptoativos, para uso pessoal e testes privados com amigos. O objetivo é transformar histórico de candles em gráficos e diagnósticos explicáveis, com processamento local. Não é uma corretora, robô de execução ou sistema de recomendação de investimento.

## Produto

- Android, Flutter e Dart; dados locais em SQLite.
- Mercado Spot; universo inicial BTCUSDT, ETHUSDT, SOLUSDT.
- Timeframes 15m, 1h, 4h e 1D.
- Oito famílias de indicadores: SMA/EMA, RSI, MACD, Bollinger Bands, ATR, ADX, VWAP e Keltner Channels.
- Quatro abas: Início, Mercado, Indicadores, Dados. Análise do ativo é uma rota de detalhe.
- Interface em português, tema escuro, sem conta, backend, anúncios ou monetização.
- Histórico importado pelo usuário; demonstração com dados sintéticos identificados.
- MVP entregue como APK local, sem Play Store.

## Documentação

| Arquivo | Conteúdo |
|---|---|
| SPECIFICATION.md | Escopo, telas, fluxos e critérios de aceitação |
| ARCHITECTURE.md | Camadas, armazenamento, importação e dependências |
| INDICATORS.md | Fórmulas, convenções, interpretação e testes |
| ROADMAP.md | Etapas e entregáveis verificáveis |
| AGENTS.md | Instruções para agentes de programação |
| design/ | Cinco mockups, referências visuais |
| reference/ | Guias HTML em português e inglês (gráficos ilustrativos, não motor matemático) |

## Começar no Windows

1. Extraia este ZIP em `C:\Dev` de modo que a raiz fique em `C:\Dev\crypto_indicator_lab`, com AGENTS.md e os demais arquivos diretamente nela.
2. Instale Flutter SDK (stable), Android Studio e Android SDK, Git e a extensão Flutter de VS Code.
3. Abra PowerShell, no diretório do projeto, e confira:

```powershell
cd C:\Dev\crypto_indicator_lab
git --version
flutter --version
flutter doctor -v
flutter devices
```

Se solicitado, execute `flutter doctor --android-licenses`, revise e aceite as licenças. Não é necessário corrigir alertas para plataformas que não serão usadas. Preferir celular físico com depuração USB, especialmente em máquina com 16 GB RAM.

Referências: https://docs.flutter.dev/install/with-vs-code ; https://docs.flutter.dev/platform-integration/android/setup ; https://docs.flutter.dev/deployment/android .

## Abrir no Codex

No aplicativo desktop ChatGPT, selecione Codex, adicione/abra um projeto local e selecione a pasta `C:\Dev\crypto_indicator_lab`. Inicie uma tarefa nesse projeto, não em um repositório remoto. Se preferir o Codex CLI já instalado, execute:

```powershell
cd C:\Dev\crypto_indicator_lab
codex
```

Alternativamente: abra a pasta no VS Code com `code .` e use a extensão Codex, se instalada. O histórico do chat anterior não é necessário para começar: este pacote centraliza o contexto.

**Primeiro prompt para o Codex:**

> Leia AGENTS.md, README.md, SPECIFICATION.md, ARCHITECTURE.md, INDICATORS.md, ROADMAP.md e os mockups em design/. Confira o ambiente local com flutter doctor -v. Apresente as decisões em aberto e o plano do M0; implemente somente M0, se o ambiente permitir. Não expanda o MVP nem implemente módulos futuros. Execute as verificações previstas e informe os resultados reais.

O primeiro APK de teste será gerado após a inicialização do projeto, por `flutter build apk --debug`, no caminho `build/app/outputs/flutter-apk/app-debug.apk`. A distribuição estável a amigos deve usar uma chave de assinatura própria, guardada fora do repositório.

## Dados e licença

Usar a Binance Vision apenas dentro dos usos autorizados. O APK compartilhado não deve trazer bases reais, dados derivados específicos ou sinais pré-calculados da Binance; os amigos importam fontes para as quais têm autorização. Não pressupor que gratuidade permite redistribuição. A versão inicial não consulta APIs da Binance nem contém dados reais. Ver termos: https://github.com/binance/binance-public-data/blob/master/TERMS_AND_CONDITIONS.md e https://data.binance.vision/faq.pdf (consultados na definição do projeto, versão datada de 21/12/2026). Confirmar novamente antes de distribuição comercial ou inclusão de dados de terceiros.

## Decisões

As fórmulas e os comportamentos técnicos propostos nos documentos devem ser usados para obter resultados reproduzíveis; parâmetros, biblioteca de gráfico e arquitetura de estado podem ser refinados com aprovação quando necessário. Consultar ROADMAP.md e evitar implementar tudo de uma vez.
