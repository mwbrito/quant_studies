# Instruções de desenvolvimento — Crypto Indicator Lab

Leia README.md, SPECIFICATION.md, ARCHITECTURE.md, INDICATORS.md, ROADMAP.md e as referências em design/ antes de modificar código. Os documentos descrevem a intenção do proprietário; dúvidas relevantes devem ser esclarecidas.

## Colaboração e escopo

- Trabalhar em português nas interações; nomes de código em inglês, UI PT-BR.
- Executar somente o módulo solicitado, com entregas pequenas verificáveis. Não implementar roadmap futuro, adicionar telas ou trocar stack por conta própria.
- Se o ambiente não estiver pronto, relatar o erro exato, o comando utilizado e a solução específica. Não fingir que testou ou compilou.
- Antes de editar, verificar estado do repositório e arquivos reais. Não pressupor estruturas inexistentes, nem apagar/refatorar módulos sem necessidade.
- Preservar alterações do usuário. Não sobrescrever documentos de contexto, não reverter alterações alheias, não executar comandos destrutivos. Não instalar ferramentas globais, alterar PATH ou publicar externamente sem autorização.
- Manter arquivos pequenos, funções claras, dependências mínimas. Preferir lógica em Dart puro e testes independentes. Nenhum backend, conta, IA, API de exchange ou dados pessoais no MVP.
- Manter motor financeiro separado de UI e SQLite; não usar números de mockups e HTML como resultados.
- Indicadores nunca usam futuro, nunca substituem null por zero, mostram warm-up e indisponibilidade. Diagnóstico não recomenda ordens.
- Não incluir dados reais da Binance, tokens, credenciais, keystores ou bases locais no repositório ou APK; usar fixtures sintéticas e importação autorizada. Respeitar licenças das bibliotecas. Não redistribuir arquivos reais.
- Modelos visuais são referências: manter paleta e navegação, corrigir dados simulados inconsistentes, seguir critérios funcionais.
- Documentar decisões novas (incluindo dependência escolhida, defaults e licença); pedir validação se alterar escopo, dados, custo, assinatura ou arquitetura central.

## Definition of done

Para cada módulo:
1. Implementar somente o escopo combinado e atualizar status relevante.
2. Executar `dart format`, `flutter analyze`, `flutter test` (quando ambiente permitir); executar testes de integração/build pertinentes.
3. Informar arquivos alterados, comandos de verificação, resultados e limitações reais. Não esconder pendências.
4. Dar instrução simples para o proprietário validar no celular.
5. Encerrar com a próxima etapa proposta, sem iniciá-la automaticamente.

No primeiro contato, seguir ROADMAP M0. Não gerar todos os módulos de uma vez.
