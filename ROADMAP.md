# Roadmap com entregas incrementais

Não executar todos os módulos em uma única sessão. Cada etapa deve funcionar e ser verificada antes de avançar. O proprietário aprova mudança de escopo.

**Status em 31/12/2026:** M0 e M1 implementados. M1 inclui SQLite versionado, modelos, demo determinística, importação CSV com prévia e confirmação, e tela Dados. `dart format` concluído, `flutter analyze` sem problemas e 12 testes aprovados. Build APK e smoke test Android pendentes: `flutter doctor -v` não localizou o Android SDK, `flutter devices` listou somente Windows, Chrome e Edge, e o Java detectado (11.0.24) é incompatível com o Gradle 9.5.0 do scaffold, que exige Java 17 ou posterior abaixo de 26.

| Módulo | Entrega concreta | Critério de saída |
|---|---|---|
| M0 — Ambiente e skeleton | Projeto Android Flutter, tema e navegação base de 4 abas | doctor verificado, app abre no celular/emulador disponível, build debug ou bloqueio documentado, análise e testes básicos |
| M1 — Data | SQLite, modelos, demo determinística, importação CSV e tela Dados | importar, reiniciar, repetir import e testar erros; demo funciona offline |
| M2 — Indicator Engine | SMA/EMA, RSI, MACD, Bollinger, ATR, ADX, VWAP e Keltner | testes independentes, alinhamento, warm-up, sem lookahead e exceções cobertas |
| M3 — Asset Analysis | gráfico candles/volume, timeframes, overlays, painel indicador | gráfico usa dados do repo, zoom/pan, tooltip, troca de intervalo e indicadores válidos |
| M4 — Market Analytics | diagnóstico em quatro eixos, Início, Mercado e favoritos | outputs explicáveis e coerentes, IDs/filtros persistentes, variação de 24h correta |
| M5 — Indicator Guide | catálogo e template de detalhe didático | 8 famílias com fórmula, interpretação e avisos consistentes |
| M6 — Integração e APK | revisão das 5 telas, acessibilidade, teste offline real, build | APK instalado/validado pelo usuário ou limitação explícita, sem dados reais embutidos |

**M2 implementado.** O motor Dart cobre as oito famílias e entrega resultados alinhados à série com reinício após lacunas. A referência independente em `tools/indicator_reference.py` gera os valores comparados com tolerância absoluta de `1e-8`.

**M3 implementado.** A análise mostra candles e volume de uma série local, com troca de intervalo, sobreposições e painéis de indicadores. O gráfico mantém as lacunas na escala UTC e permite navegar, aproximar e inspecionar candles. A validação em dispositivo Android está pendente por falta do SDK.

**M4 implementado.** Início mostra o panorama técnico e os favoritos. Mercado oferece busca, filtros, variação de 24h e contagens de tendência da lista filtrada. A análise mostra o diagnóstico em quatro eixos. Favoritos e preferências ficam no SQLite. A validação em Android continua pendente.

**M5 implementado.** O catálogo offline agrupa as oito famílias por finalidade e aceita busca por nome ou sigla. Os detalhes incluem fórmula, parâmetros, leitura, limitações e exemplos sintéticos calculados pelo motor do app. O guia também abre a partir da Análise.

**M6 implementado e validado no emulador.** A revisão inclui localização PT-BR, navegação do gráfico por botões e teste das cinco telas com texto a 200%. A análise passou e os 31 testes foram aprovados. O build gerou `build/app/outputs/flutter-apk/app-debug.apk` após o reparo da API 36 do SDK. O APK foi instalado no emulador, que confirmou a importação nativa, a consulta e a persistência após reinício em modo avião. A inspeção do pacote não encontrou CSVs, bancos locais nem arquivos de chave. Ficam pendentes a validação em celular físico e a assinatura de release.

**Aprimoramento após M6.** Nome Android alterado para Crypto Lab, ícone baseado na imagem fornecida e download sob demanda de arquivos diários Spot da Binance Vision. Os candles são gravados no SQLite. A avaliação sintética de SQLite e Parquet está descrita na [referência histórica](REFERENCIA_HISTORICA.md) e pode ser repetida com `tools/storage_benchmark.py`.

**Otimização do download.** Meses com pelo menos 16 dias selecionados usam arquivo mensal; os demais e o fallback de mensal ausente usam até quatro downloads diários simultâneos. A disponibilidade depende da publicação pela Binance Vision.

**Análise intraday ao vivo.** A análise permite iniciar manualmente candles Spot de 1 minuto, com histórico recente da API e atualizações enquanto a tela está ativa. O candle em formação não entra nos indicadores. No emulador Android, foram observados a conexão, o candle em formação e o estado desconectado após desligar. A validação no celular físico, a medição de bateria e dados e a opção de rede não tarifada ficam pendentes.

**Opções rápidas Spot.** Catálogo de até dez pares USDT ativos ordenados pelo volume negociado nas últimas 24 horas, atualizado em segundo plano a cada sete dias após sucesso e persistido no SQLite versão 3. Na ausência de conexão, preserva a lista e tenta na próxima abertura. Download e modo ao vivo validam o par na API pública; dados locais permanecem acessíveis offline.

**Zoom adaptativo.** O gráfico permite mostrar todo o histórico e agrupa candles em 1h, 4h, dia, semana UTC iniciada na segunda-feira ou mês de calendário conforme o espaço disponível. O agrupamento é visual, sem persistência; períodos incompletos ficam indisponíveis, e grupos com candle em formação são provisórios. Os indicadores permanecem na série original. Não foram acrescentadas dependências.

**Desempenho.** Consultas e gravação ao vivo limitam as leituras necessárias, Mercado usa cálculos de tendência e cache, linhas são construídas sob demanda e o gráfico reduz o desenho em telas densas. Arquivos maiores são processados em isolate. O reaproveitamento incremental de indicadores é limitado a segmentos separados por lacuna; a consulta geral de resumos permaneceu inalterada após medição pontual. Critérios e resultados estão em [tools/PERFORMANCE.md](tools/PERFORMANCE.md); medições Android permanecem pendentes.

## M0 detalhado

1. Ler documentação e confirmar `git --version`, `flutter --version`, `flutter doctor -v`, `flutter devices` (se disponíveis). Se ferramenta faltar, registrar e orientar, não instalar às escondidas.
2. Criar skeleton na raiz sem sobrescrever documentos. Inicializar git se necessário. Comando proposto: `flutter create --platforms=android --project-name crypto_indicator_lab .` (conferir suporte e colisões antes de executar). Definir identificador do app provisório e documentar; confirmar definitivo antes de release.
3. Aplicar tema escuro Material 3 e bottom navigation com placeholders claros. Referências apenas de design.
4. Validar formatação, análise, testes básicos e build de debug, se toolchain pronta. Se aparelho fisicamente conectado, testar com autorização. Não afirmar teste não executado.
5. Atualizar README com comandos reais e ROADMAP com status. Parar após M0.

## Pós-MVP — não implementar agora

- V2: replay candle a candle, backtesting com regras configuradas, custos/slippage e avaliação out-of-sample.
- V3: scanner avançado sobre dados autorizados, construtor de estratégias, possível fonte de dados conectada se licenciada.
- Eventual distribuição Play Store ou modelo comercial só após avaliação de dados, assinatura, privacidade e requisitos atuais.

## Checklist de release privado

- Build, testes e integridade de dados; demo explícita; import local.
- APK não contém arquivo Binance, nem dados de terceiro, nem indicadores pré-calculados sobre eles.
- Teste em modo avião: importar, consultar, favoritar, reiniciar, apagar série.
- Sem transação financeira, login ou trackers.
- Assinatura release própria e chave privada guardada fora do repositório antes de instalar atualizações distribuídas a amigos.
