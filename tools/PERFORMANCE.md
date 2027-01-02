# Medições e decisões de desempenho

O ensaio `flutter test tools/performance_benchmark_test.dart` usa 10.000 candles sintéticos, SQLite em memória e execução no computador. São medições pontuais, sujeitas a carga, aquecimento e concorrência; não representam o Android nem comprovam ganhos percentuais.

Em uma execução antes das mudanças, carregar e calcular a análise completa levou 73 ms, preparar a prévia de um candle repetido levou 13 ms e consultar os resumos levou 1 ms. Em uma execução posterior, esses tempos foram 102 ms, 1 ms e 1 ms, respectivamente; a análise de tendência para Mercado levou 32 ms e reteve 33 candles, e interpretar 10.000 linhas CSV levou 56 ms. As medições não foram controladas, e não demonstram melhora no tempo da análise completa.

As listas de Mercado calculam apenas EMA20 e SMA50 e conservam a janela de exibição e de variação de 24h depois de processar o histórico completo, preservando as sementes. A análise detalhada continua carregando todos os indicadores. Até oito resultados são mantidos em memória por repositório, com versão por série e descarte quando muda o período de corte; importação, demonstração e exclusão invalidam os resultados afetados.

As comparações na importação consultam apenas o intervalo de timestamps do lote e repetem a verificação na transação. O modo ao vivo salva diretamente nessa transação e solicita os últimos 1.440 candles por SQL. Resultados e conflitos continuam registrados. No gráfico, a busca de grupos visíveis é binária; linhas densas preservam primeiro, último, mínimo e máximo por pixel, mantendo quebras de continuidade, e o histograma conserva extremos positivos e negativos. O grupo provisório pode ser refeito sem reagrupar toda a série fechada.

O cálculo ao vivo reutiliza segmentos anteriores apenas quando a série anterior é um prefixo idêntico e há uma lacuna que permite recalcular o último segmento isoladamente. Em séries contínuas ou com janela deslizante, usa o cálculo integral para manter as sementes exatas; não existe atualização incremental completa para esses casos. A leitura do histórico para calcular tendência ainda é integral: cortá-la sem estado anterior alteraria as médias exponenciais.

Arquivos CSV de pelo menos 64 KiB e ZIPs mensais ou de pelo menos 64 KiB são interpretados em isolate; arquivos menores permanecem no fluxo direto. A lista de Mercado constrói as linhas sob demanda. A consulta de resumo geral não foi substituída nem ganhou dados persistidos: a medição pontual de 1 ms não demonstrou necessidade para esta amostra.

Faltam medições comparáveis no Android para memória, quadros lentos, arraste, navegação, importações extensas, rede e bateria. Medir em aparelho físico ou emulador funcional com dados sintéticos antes de tirar conclusões sobre o impacto percebido.
