# Referência histórica de desenvolvimento

Este documento preserva o conteúdo do README anterior à reorganização de 02/01/2027. Registra decisões, medições, configuração local e validações da época; algumas descrições podem estar desatualizadas. Para a apresentação atual do projeto, consulte o [README](README.md).

# Crypto Indicator Lab

**Estado:** M6 implementado. O APK de debug foi gerado e validado no emulador Android em modo avião. A validação em um celular físico segue pendente.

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

1. Abra PowerShell na raiz do checkout, atualmente `C:\Dev\quant_studies`.
2. Instale Android Studio e os componentes Android SDK pelo SDK Manager. Este checkout usa Flutter stable; Git e a extensão Flutter do VS Code são opcionais.
3. Confira o ambiente:

```powershell
cd C:\Dev\quant_studies
git --version
flutter --version
flutter doctor -v
flutter devices
```

Se o SDK estiver em uma localização personalizada, configure `flutter config --android-sdk <caminho-do-sdk>`. Depois execute `flutter doctor --android-licenses`, revise e aceite as licenças e rode `flutter doctor -v` e `flutter devices` novamente. Conecte um celular Android com depuração USB ou inicie um emulador para validar no dispositivo.

O projeto usa Gradle 9.5.0 e requer Java de 17 a 25. O Android Studio desta máquina já inclui Java 25 no diretório `C:\Program Files\Android\Android Studio\jbr`. Para usá-lo nesta sessão do PowerShell, defina `$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'` e confira `flutter doctor -v`.

O identificador Android atual é provisório: `com.cryptoindicatorlab.crypto_indicator_lab`. Confirmar o identificador definitivo antes de qualquer release.

Referências: https://docs.flutter.dev/install/with-vs-code ; https://docs.flutter.dev/platform-integration/android/setup ; https://docs.flutter.dev/deployment/android .

## Abrir no Codex

No aplicativo desktop ChatGPT, selecione Codex e abra a pasta `C:\Dev\quant_studies`. Se preferir o Codex CLI já instalado, execute:

```powershell
cd C:\Dev\quant_studies
codex
```

Alternativamente: abra a pasta no VS Code com `code .` e use a extensão Codex, se instalada. O histórico do chat anterior não é necessário para começar: este pacote centraliza o contexto.

**Primeiro prompt para o Codex:**

> Leia AGENTS.md, README.md, SPECIFICATION.md, ARCHITECTURE.md, INDICATORS.md, ROADMAP.md e os mockups em design/. Confira o ambiente local com flutter doctor -v. Apresente as decisões em aberto e o plano do M0; implemente somente M0, se o ambiente permitir. Não expanda o MVP nem implemente módulos futuros. Execute as verificações previstas e informe os resultados reais.

Após configurar o Android SDK, o APK de teste pode ser gerado por `flutter build apk --debug`, no caminho `build/app/outputs/flutter-apk/app-debug.apk`. A distribuição estável a amigos deve usar uma chave de assinatura própria, guardada fora do repositório.

## Dados e licença

O botão **Dados → Baixar histórico** obtém arquivos Spot diretamente de
Binance Vision para pares Spot ativos, nos intervalos 15m, 1h, 4h e
1D. O usuário escolhe 30, 90 ou 365 dias completos UTC, com 90 como padrão.
Para cada mês UTC, 16 dias ou mais usam o arquivo mensal; até 15 usam
arquivos diários, com até quatro downloads simultâneos. Se o mensal retornar
404, o aplicativo tenta os dias selecionados individualmente. A Binance pode
não ter publicado arquivos recentes ou não oferecer alguns dias; esses dias são
informados como indisponíveis. Candles fora do período escolhido são descartados.
Os arquivos são processados em memória e os candles válidos são gravados no
SQLite em uma transação. A origem é identificada como Binance Vision Spot.
Dias indisponíveis, duplicatas e conflitos são informados ao final. O download
usa a biblioteca `archive` 4.8.3 (MIT).

Em 31/12/2026, uma medição pontual no emulador Android API 37, com APK de
debug, BTCUSDT em 1h e 90 dias, levou aproximadamente 10,4 segundos até o
resultado aparecer (incluindo gravação e a latência da consulta da tela).
Foram inseridos 1.440 candles e 720 já existiam; nenhum dia foi informado
como indisponível. O tempo depende da rede, dos arquivos disponíveis e do
dispositivo e não representa uma comparação controlada com a versão anterior.

Os dados e derivados estão sujeitos aos termos da Binance Vision, versão 1.1
de 21/12/2026, incluindo CC BY-NC-SA 4.0 e as restrições e permissões adicionais
dos termos. O download destina-se ao uso autorizado pelo usuário. Antes de
distribuição ou exploração comercial, revisar os termos com a Binance.

Uma medição exploratória no computador, com 35.040 candles sintéticos e Python
local, produziu SQLite de 1.708.032 bytes e Parquet/Zstandard de 630.419 bytes.
A mediana para ler os últimos 500 candles foi 0,42 ms no SQLite e 1,79 ms no
Parquet. A leitura integral convertida em linhas levou 31,27 ms e 15,80 ms,
respectivamente. Acrescentar 96 candles levou 2,30 ms no SQLite e 20,70 ms
para regravar o Parquet. São medições pontuais em cache quente. O ensaio não
mede consumo de memória nem desempenho Android. O SQLite permanece como
armazenamento do aplicativo.

Usar a Binance Vision apenas dentro dos usos autorizados. O APK compartilhado não deve trazer bases reais, dados derivados específicos ou sinais pré-calculados da Binance; os amigos importam fontes para as quais têm autorização. Não pressupor que gratuidade permite redistribuição. Ver termos: https://github.com/binance/binance-public-data/blob/master/TERMS_AND_CONDITIONS.md e https://data.binance.vision/faq.pdf (consultados na definição do projeto, versão datada de 21/12/2026). Confirmar novamente antes de distribuição comercial ou inclusão de dados de terceiros.

Na abertura, o app carrega as opções rápidas salvas e, após sete dias desde a última atualização bem-sucedida, consulta em segundo plano os até dez pares USDT Spot ativos de maior volume em USDT nas 24 horas anteriores. Sem lista salva, oferece BTCUSDT, ETHUSDT e SOLUSDT. Sem rede, mantém a lista anterior e tenta novamente na próxima abertura. O campo aceita um ativo ou par completo; antes do download e do modo ao vivo, a API pública valida se o par existe, está ativo e aceita Spot. A validação exige conexão; séries já armazenadas continuam disponíveis offline. O ranking é uma sugestão da Binance Spot, não uma classificação geral de liquidez. A migração SQLite para a versão 3 preserva as séries e preferências existentes; não há dependências novas.

## Decisões

As fórmulas e os comportamentos técnicos propostos nos documentos devem ser usados para obter resultados reproduzíveis; parâmetros, biblioteca de gráfico e arquitetura de estado podem ser refinados com aprovação quando necessário. Consultar ROADMAP.md e evitar implementar tudo de uma vez.

Dependências do projeto: `material_ui` (resolvido para 1.14.0), API Material 3, BSD-3-Clause dos Flutter Authors; `sqflite` 2.4.8 e `sqflite_common_ffi` 2.4.8 (testes desktop), BSD 2-Clause; `file_picker` 13.6.3, MIT. `flutter_lints` 6.0.0 é dependência de desenvolvimento BSD-3-Clause. `cupertino_icons` 1.0.9, herdada do scaffold, é MIT e não é usada na UI. Não há dependências de serviço de dados ou gráficos.

Defaults do M1: demonstração com 500 candles em cada combinação dos 3 símbolos e 4 timeframes iniciais, gerados localmente e sem dados de terceiros. O CSV sempre pede símbolo e timeframe; a identidade da fonte usa o nome de arquivo normalizado em minúsculas. Timestamps aceitos são ISO 8601 com timezone explícito, Unix em milissegundos (13 dígitos) ou microssegundos (16 dígitos). Candles ainda abertos são rejeitados; conflitos na mesma chave permanecem intactos.

## Validar a análise no celular

Com o ambiente Android configurado, rode `flutter run`. Abra **Dados**, carregue a demonstração sintética e selecione **Mercado → BTCUSDT**. Troque de intervalo, experimente uma sobreposição e um painel, aproxime com dois dedos, arraste para consultar um período anterior e toque em um candle para inspecionar OHLCV e os indicadores.

Para acompanhar um par Spot válido em 1 minuto, abra a análise e
toque em **Ao vivo · 1m**. O aplicativo busca até 24 horas de candles fechados
pela API pública da Binance Spot e acompanha o candle em formação enquanto a
tela está aberta. O candle aberto é provisório; indicadores e diagnóstico usam
somente candles fechados. Os candles fechados ficam em uma série SQLite própria
da API, separada da demonstração e dos arquivos Vision. Ao sair da tela ou
colocar o app em segundo plano, a conexão é encerrada. Se houver desconexão,
o último valor permanece identificado como possivelmente desatualizado; use
**Ativar ao vivo** para buscar novamente o histórico e reconectar. Depois de
retornar à lista e reabrir a análise, o intervalo **1m** armazenado também
pode ser consultado offline na fonte Binance Spot · API.

O recurso usa dados de rede e não coleta em segundo plano. Ainda não há
medição de consumo de dados ou bateria em celular físico, nem opção de limitar
o uso a Wi-Fi. A API pública não exige credenciais para esse fluxo; o acesso e
os dados estão sujeitos aos termos aplicáveis da Binance para dados de API.

O M3 usa `CustomPainter` do Flutter para traçar candles, volume e indicadores em uma escala compartilhada de tempo UTC. O gráfico abre com até 48 intervalos visíveis, com EMA 20, SMA 50 e painel RSI. A análise mantém a última série escolhida por ativo e origem enquanto o app estiver aberto.

Para validar o M4, procure `btcusdt` em **Mercado**, marque a estrela, filtre por **Favoritos** e mude o intervalo. Reinicie em modo avião e confira a estrela, o filtro e o intervalo. Em **Início**, toque em um favorito para atualizar o panorama e abra-o para conferir os indicadores que justificam cada classificação.

A migração do SQLite para a versão 2 preserva o histórico e adiciona favoritos por símbolo e origem, os filtros de Mercado e o ativo selecionado para o panorama. Mercado usa 1h como intervalo inicial. A variação de 24h exige o candle no horário exato no mesmo histórico. O diagnóstico usa uma tolerância relativa de `1e-8` ao comparar o fechamento com o VWAP.

Para validar o M5, abra **Indicadores** em modo avião, busque `SMA` ou `medias moveis` e abra o detalhe. Confira o exemplo sintético, os parâmetros e as limitações. Na análise de um ativo, use **Como ler os indicadores** para abrir o mesmo guia para a sobreposição ou o painel ativos.

Os exemplos do guia usam candles sintéticos de 1h e o mesmo motor da análise. Eles exibem até 48 candles, com uma sessão UTC de 24 candles para o VWAP. Essa consulta não grava a demonstração no SQLite.

## Gerar e validar o APK do M6

O APK local de debug fica em `build/app/outputs/flutter-apk/app-debug.apk`. O pacote foi inspecionado e não contém CSVs, bancos locais nem arquivos de chave. Para distribuir uma versão estável, ainda é preciso configurar a assinatura de release.

No SDK Manager do Android Studio, selecione a plataforma Android API 36, Android SDK Build-Tools, Platform-Tools, Command-line Tools e o NDK lado a lado na versão `28.2.13676358`, usada pelo Flutter desta máquina. Revise e aceite as licenças solicitadas. Se usar um diretório de SDK personalizado, defina `ANDROID_HOME` na sessão do PowerShell com esse caminho. [Configuração oficial do Flutter para Android](https://docs.flutter.dev/platform-integration/android/setup)

```powershell
flutter doctor -v
flutter devices
flutter build apk --debug
flutter install --debug -d <id-do-dispositivo>
```

Com o APK instalado, copie [m6_sintetico.csv](test/fixtures/m6_sintetico.csv) para o celular e ative o modo avião. Em **Dados**, use o símbolo `M6TESTE` e o intervalo **1h**. A prévia deve mostrar três candles aceitos. Confirme e repita a seleção para verificar que os três aparecem como duplicados. Em **Mercado**, abra o ativo, confira a variação de **+18,18%** em 24h e marque a estrela. Inspecione um candle com os botões anterior e seguinte, abra o guia e reinicie o app para verificar a persistência. Por fim, em **Dados**, cancele uma exclusão e depois confirme. A série deve sumir somente após a confirmação.

O teste de integração no Windows cobre prévia, confirmação, repetição do CSV, favoritos, reabertura do SQLite e exclusão. O teste de interface percorre as cinco telas com texto a 200%. No emulador, o APK foi instalado e testado com modo avião ligado e Wi-Fi desligado. Foram confirmados a seleção nativa de CSV, a consulta em Mercado e Análise, a persistência do favorito após reiniciar, a exclusão da série importada e o carregamento da demonstração e do guia. A validação no celular físico e com TalkBack fica pendente.
