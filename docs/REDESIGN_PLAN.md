# Redesign Kadurno — 10 de Dezembro de 2026

## Auditoria
Flutter 3.47 / Dart 3.13, Riverpod, GoRouter, SQLite/Drift v3. O esquema inclui
produtos tipados e documentos JSON transaccionais com auditoria. Valores monetários
em centavos e quantidades em milésimos. Cópias completas e transferência local
existem; não há sincronização incremental. Não serão acrescentadas dependências.

A entrada e os formulários já são responsivos. A navegação actual usa rotas que
substituem páginas, perdendo carrinhos; o evento hidden bloqueia imediatamente a
sessão. O POS usa um formulário por produto; não há pagamentos mistos na interface.
Relatórios existentes agregam loja e frangos. Dívidas são filtradas pela loja
seleccionada. Fotografias de lotes existem no modelo mas não no formulário.
Unidades são uma lista fixa. A calculadora já distingue margem/acréscimo e usa
BigInt, mas não agrega custos nem converte unidades.

## Plano e ficheiros
1. Entrada/navegação: app.dart, navigation.dart, theme.dart, login_screen.dart,
   workspace_screen.dart e features/modules. Quatro módulos, menu persistente,
   voltar, sessão e manutenção das páginas na pilha.
2. Loja: operations_service.dart, sales_screen.dart, catalog_screen.dart e painel
   comercial. Dados reais, pagamentos mistos, carrinho e compras/histórico.
3. Frangos: painel próprio, operations_screen.dart, media_tools.dart e operações
   de lotes. Fotografias reutilizáveis, entradas justificadas e recursos.
4. Dívidas: operações globais, origem e histórico, pagamento na loja da dívida.
5. Preços/unidades: cálculo independente, custos, conversões racionais e unidades
   persistidas como documentos. Sem reconstruir tabelas nem apagar dados.
6. Testes por fase: operações/finanças, permissões, cópia/reposição, navegação,
   ecrãs pequenos e compilação Linux offline. Actualizar estado após cada fase.

## Persistência
As extensões usam campos opcionais e novos tipos de business_records existentes.
Os documentos antigos continuam válidos; cópias novas validam os novos tipos.
Não se altera o esquema SQLite nem se executa limpeza dos dados.


### Compatibilidade das unidades
A coluna SQL `products.unit` tem uma restrição às unidades originais. As unidades
novas ficam em documentos `unit` e a unidade efectiva em `product_meta.unit`;
a coluna original conserva um valor compatível. Catálogo, stock, venda e recibo
usam a unidade efectiva. Não se reconstrói a tabela. Produtos com movimentos não
podem mudar de unidade de registo; a venda pode converter uma quantidade numa
unidade compatível. Uma embalagem independente nunca implica um peso automático.

### Navegação e rascunhos
As rotas são empilhadas para permitir voltar sem recriar o formulário. Carrinhos
em memória são separados por negócio, pessoa e loja; a venda valida novamente a
loja e o stock ao guardar. Rascunhos não são vendas e não alteram o SQLite. Fechar
o processo não conserva o carrinho. A inactividade continua a bloquear a sessão;
mudar de módulo ou ocultar brevemente a janela não termina a sessão.

### Ícones sem fotografia
Regras locais associam nomes de mercearia a ícones incluídos no Flutter. A primeira
palavra reconhecida do nome tem prioridade; depois tenta-se a categoria e por fim
um cesto. Acentos e maiúsculas não afectam a escolha. A fotografia tem prioridade,
e uma imagem inválida usa a mesma alternativa. Não altera a categoria nem usa rede.

## Revisão de 12 de Dezembro — separação efectiva

A auditoria encontrou consumo avícola em `stock_balances` e relatórios globais na
Loja. As novas entradas e consumos de ração/medicamento usam documentos
`resource_stock` por recurso/estabelecimento e `resource_purchase` imutável. A
movimentação e o custo do lote são gravados na mesma transacção. O vínculo antigo
`resource.product` serve apenas para ler a unidade de registo dos dados legados;
nunca dá autorização para retirar stock comercial. Não houve transferência ou
reclassificação automática de saldos históricos.

`report(module: 'shop' | 'poultry')` separa valores, meses, responsáveis e dívidas.
As sessões de caixa da Loja excluem movimentos avícolas novos. A exportação exige
escolher um módulo. As dívidas consultam o documento original, e a consulta de um
lote de outra loja usa um âmbito explícito de leitura sem alterar a loja activa.

Precificar tem páginas próprias para serviços e receitas. Valores monetários são
inteiros, quantidades usam milésimos, e cálculos intermédios usam BigInt. Taxas e
margem partilham o denominador `1 - taxas - margem`, validado antes do cálculo.
`pricing_calculation` conserva os inputs e ingredientes; a gravação recalcula e
valida os custos. A calculadora simples anterior continua acessível.

Skeletons finitos não representam dados reais e não bloqueiam a interface. Os
testes aguardam a conclusão da leitura, em vez de depender de um spinner infinito.
Menus têm scroll próprio; voltar mantém a pilha e os carrinhos por pessoa/loja.

## Actualização de interfaces — 15 de Dezembro de 2026

O pedido desta intervenção abrange as dez interfaces da referência. O texto
anexado foi usado como contexto funcional; os fluxos existentes foram mantidos.
O repositório já continha alterações não submetidas antes desta intervenção.
Não foram substituídos dados reais por exemplos nem recriadas tabelas.

### Fase 1 — Identidade, entrada e navegação

- Paleta verde `#183B35`, bege `#F4EDE4`, castanho `#C58C68`, texto `#25272B`
  e branco; destaques secundários em tons verdes e terra.
- Cartões com contornos e sombras suaves, formulários e botões consistentes.
- Ilustração vectorial original da loja, desenhada localmente sem rede.
- Entrada e criação inicial de negócio com identidade comum. A criação de
  utilizadores de um negócio existente continua reservada ao administrador.
- Quatro cartões principais e menu verde com o utilizador e o negócio reais.
- Ficheiros: `lib/app/{theme,components,illustrations,navigation}.dart`,
  `lib/features/foundation/{login_screen,setup_screen}.dart`,
  `lib/features/modules/module_home.dart`.

### Fase 2 — Loja, produto e stock

- Dashboard com vendas reais em destaque, valores recebidos, resultado estimado,
  stock baixo, esgotados e acções rápidas.
- Produto com fotografia junto ao nome, quantidade/unidade separadas e preços
  agrupados quando a largura permite. Mantidos custos por unidade e conversões.
- Compras e entradas em massa continuam a usar os fluxos transaccionais existentes.
- Ficheiros: `lib/features/modules/module_dashboard.dart`,
  `lib/features/products/catalog_screen.dart`, `lib/app/components.dart`.

### Fase 3 — Venda

- Scanner dentro do POS, na parte superior; pesquisa disponível e produtos
  seleccionados abaixo. Total e recebimento fixos no rodapé.
- Câmara activada explicitamente, lanterna, mudança de câmara, código manual e
  leitor USB. Pausa em segundo plano, mudança de página, menu e finalização.
- Reutilizada a protecção contra leituras repetidas do mesmo código. Para outro
  exemplar do mesmo produto, o operador rearma a leitura; a linha é consolidada.
- Código desconhecido oferece pesquisa/registo com a permissão existente.
- Mantidas vendas normais, crédito, pagamentos e retiradas sem receita fictícia.
- Ficheiros: `lib/features/products/inline_scanner.dart`,
  `lib/features/operations/sales_screen.dart`.
- Limite de validação: testes de widget não substituem teste da câmara física.

### Fase 4 — Contactos e dívidas

- Ecrã de contactos com pesquisa, filtros, detalhes, edição e histórico de compras
  da loja, respeitando permissões.
- Telefone normalizado, alternativa, localização, observações e tipo Outro.
  Campos adicionais usam documentos JSON existentes; sem migração destrutiva.
- Chamadas abrem o marcador; SMS/WhatsApp têm mensagem editável antes de abrir a
  aplicação. Android usa intents; Linux usa o programa registado para o URI.
- Dívidas mostram saldos reais e acções de contacto com lembrete preenchido.
- Confirmação de venda pode preparar mensagem com o valor efectivo.
- Ficheiros: `lib/features/contacts/`, `lib/features/operations/{operations_service,
  operation_form,debts_screen,sales_screen}.dart`, `lib/app/app.dart`,
  `lib/features/foundation/foundation_service.dart`,
  `android/app/src/main/kotlin/dev/kadurno/kadurno/MainActivity.kt`.
- Verificação em dispositivo com aplicações de chamadas/SMS/WhatsApp continua
  necessária; estas aplicações não são simuladas pelos testes de widget.

### Fase 5 — Precificar

- Serviços começam por materiais, transporte e outros gastos. Cobrança pelo tempo
  é opcional; cálculos antigos continuam a poder ser abertos.
- Lucro em MT ou margem percentual, com taxas deduzidas. Lucro em MT não é reduzido
  pelo arredondamento comercial do preço recomendado.
- Resultado em destaque e lucro da produção inteira nos alimentos.
- Ficheiros: `lib/core/money/pricing.dart`,
  `lib/features/products/{pricing_screen,pricing_operations}.dart`.

### Fase 6 — Validação

Registo final dos comandos e resultados abaixo, após conclusão dos testes.

Validação executada nesta intervenção:

- Suite completa inicial: 79 casos, 77 aprovados; dois percursos de interface
  exigiram actualização para a nova posição dos botões e para o scanner embutido.
- Passagem dirigida de contactos, preços, módulos, scanner/vendas e stock:
  12 casos, 11 aprovados. O teste restante revelou que `PopScope` ainda estava
  bloqueado quando o registo em massa tentava regressar depois de guardar.
- Corrigida a transição: libertar a protecção, reconstruir a página e só então
  regressar. Não altera nem repete a transacção de stock.
- Passagem final de stock e prévias: 3 casos aprovados, incluindo entrada em
  massa, consolidação de códigos, venda com duas leituras do mesmo produto e
  produto desconhecido sem alteração de stock.
- Verificados contactos normalizados, edição sem perda de campos, cópia e
  reposição, lucro fixo com taxas/arredondamentos, pagamentos, sessão e módulos.
- Previews reais de widgets em 320×640, 390×844 e 800×1100, e POS com texto a
  180%. Ficheiros em `build/previews/modern-*.png`. Os registos usados nas
  prévias são fixtures de testes em bases em memória; não são dados inseridos
  no negócio do utilizador.
- `git diff --check`: sem erros de espaços.

Os testes novos estão em `test/features/contacts_test.dart` e
`test/widget/modern_interfaces_test.dart`. Foram ampliados os testes de preços,
vendas e entrada de stock, e ajustado o percurso de navegação dos módulos.
A única correcção funcional extra no fluxo de compras está em
`lib/features/operations/stock_intake_screen.dart`.

Pendente de verificação em equipamento: leitura física EAN/UPC/Code 128,
permissões/alternância/lanterna da câmara e abertura de chamadas, SMS e WhatsApp.
O ambiente de testes desta intervenção é Linux; não se declara validação física
Android com base apenas em screenshots ou mocks.

- Análise estática final (`dart analyze lib test`): **No issues found**.

- Compilação Android tentada com `KADURNO_OFFLINE=1 flutter build apk --debug
  --no-pub --no-android-gradle-daemon`. A preparação Gradle/Flutter tornou o
  ambiente muito lento e chegou a impedir a resposta das ferramentas. A
  tentativa foi interrompida; **não foi gerado nem validado um novo APK nesta
  intervenção**. Não usar um APK antigo da pasta build como prova destas
  alterações. A ponte Kotlin e a integração com aplicações externas ainda
  precisam da compilação Android e da verificação em dispositivo.

## Revisão visual viva — referência ilustrada

A pedido explícito do utilizador, esta revisão substitui a restrição anterior de
cores discretas por verde vivo, laranja, roxo e verde profundo, mantendo fundos
claros e quentes. A imagem fornecida orienta a composição das interfaces.

- Início: quatro cartões com gradientes, ilustrações tridimensionais, títulos
  centrados e faixa pêssego; removidos o cumprimento e o desenho plano anterior.
- Acesso/criação: ilustração de mercearia gerada e marca vertical no acesso.
- Menu: verde profundo, ícones claros, avatar verde e selecção arredondada.
- Loja: resumo verde com barras decorativas, quatro indicadores compactos e
  quatro acções em quadrados pastel. As barras não representam uma série de
  vendas; os valores numéricos continuam a vir da base de dados.
- Frangos: banner ilustrado, quatro indicadores e caixa de tarefas pendentes.
- Venda: scanner integrado, miniaturas coloridas, quantidades, faixa de total e
  botão inferior “Finalizar venda”; mantém o fluxo de pagamento e persistência.
- Produto: campos aos pares em telemóvel e miniaturas de categoria ilustradas;
  fotografias reais guardadas pelo utilizador têm prioridade sobre os ícones.
- Dívidas: linhas compactas com origem, data, valor e estado; expansão para
  pagamentos, histórico e contactos; pesquisa/filtros no topo e criação em baixo.
- Contactos: avatares, nome/telefone e chamada/WhatsApp na mesma linha; SMS e
  restantes dados continuam acessíveis no detalhe.
- Precificação: separadores de serviços/alimentos, custos expansíveis, margem
  numérica e slider, preço em painel verde, custo/lucro e sugestão em pêssego.
  Lucro em MT, taxas, arredondamento, preço manual e cálculos guardados continuam
  disponíveis. Mantida a fórmula real de margem: custo de 500 MT com margem de
  30%, sem taxas, resulta em 714,29 MT; os números inconsistentes da imagem não
  foram usados como fórmula.

Nove imagens foram criadas com a ferramenta integrada `image_gen` (sem CLI/API):
`shop-hero`, `poultry-hero`, `shop-icon`, `chicken-icon`, `debt-icon`,
`calculator-icon`, `rice-icon`, `oil-icon` e `basket-mark`, todas em `assets/illustrations/`.
Os prompts completos estão em `assets/illustrations/prompts.json`.
As ilustrações são recursos de interface, não fotografias do negócio nem dados
de demonstração introduzidos na aplicação.

As capturas de revisão são produzidas por widgets reais com registos de teste,
em memória, através de `test/widget/modern_interfaces_test.dart`.

### Ícones adicionais de produtos

A pedido do utilizador, acrescentados peixe, açúcar, farinha, pão e manteiga.
Óleo e arroz já integram a mesma família visual. `productIllustration` reconhece
nomes com acentos e plurais, dá prioridade ao nome sobre a categoria e preserva
fotografias reais. Os cinco prompts adicionais estão em
`assets/illustrations/product-prompts.json`. Total: 14 recursos PNG incorporados.

### Verificação da revisão visual

- `dart analyze lib test`: sem problemas.
- Pré-visualizações em `build/previews/modern-*.png`: 320 × 640, 390 × 844 e
  800 × 1100; carrinho preenchido também verificado com texto a 180%.
- Testes de widgets cobrem acesso/criação, navegação, operações de venda e
  dívida, entrada de stock, cálculos de serviços/alimentos, persistência e
  prioridade das fotografias sobre os sete ícones de mercearia.
- Revisão visual das capturas de início, acesso, loja, frangos, venda preenchida,
  contactos, dívidas e resultado de precificação.
- Esta revisão não produziu um APK nem validou câmara/chamadas num dispositivo
  Android físico.

### Câmara, lotes e formulários interactivos

- O scanner integrado inicia a câmara automaticamente nas plataformas móveis
  suportadas. Pausa durante operações, navegação e segundo plano; retoma quando
  volta a estar activo. A introdução manual é apenas uma alternativa secundária.
  Os testes de câmara usam a interface simulada do plugin, não hardware físico.
- O cartão “Lotes activos” abre a lista. Tocar num lote abre a sua ficha com
  aves vivas, mortes, vendidas e acções directas: registar mortes, vender,
  alimentar e medicar/vacinar. A venda conduz primeiro à contagem física quando
  necessária. Stock, valores e histórico continuam nas operações transaccionais
  existentes. Inclui filtros de histórico, fotografias e estado de lote fechado.
- `EditorFrame` aplica cabeçalhos com gradiente e ícones, campos agrupados,
  avisos destacados e botão fixo de guardar aos formulários partilhados.
  Em telemóvel ocupa o ecrã para permitir trabalhar com o teclado; em tablet
  surge numa janela arredondada. Modais de confirmação/histórico, calendários,
  menus popup e painéis inferiores seguem o mesmo tema.
- O menu inferior tem fundo elevado arredondado, ícones coloridos e destaque
  próprio da opção activa, conservando a navegação de cada módulo.

Validação final: 24 testes de widgets aprovados (23 na execução da pasta
`test/widget`, mais a repetição aprovada do teste do lote após ajustar a espera
pela abertura do formulário). `dart analyze lib test` sem problemas e
`git diff --check` sem erros. As prévias incluem
`modern-product-editor-390.png`, `modern-product-editor-800.png`,
`modern-poultry-390.png` e `flock-detail-390.png` em `build/previews/`.


## Ajustes de navegação, lotes e precificação — 16/12/2026

- A ilustração de acesso passou para baixo do formulário; removido o texto
  “Acesso local”. A lista de utilizadores só se abre ao tocar no campo da conta.
- O cabeçalho usa um único controlo: menu nas entradas de módulo ou voltar
  nos detalhes. Existem dois menus de operações, Loja e Frangos, com acesso
  pelo menu inferior e troca de módulo através do Início. Cada um inclui as suas dívidas, filtradas
  por origem e estabelecimento; Dívidas Gerais continua a agregar as origens.
- A leitura de barras e QR foi unificada no componente de câmara. O registo
  de produtos permite ler o código principal e códigos adicionais pela câmara;
  não apresenta campos de digitação. Dispositivos sem suporte de câmara
  informam a indisponibilidade; produtos sem código continuam a poder ser criados.
- A entrada em Frangos mostra lotes activos e abre directamente as operações
  do lote. Estatísticas e tendências apresentam dados reais: vendas da Loja,
  vendas de frangos e mortalidade, com sete dias e comparação com os anteriores.
- Precificar apresenta Novo e Histórico em Serviços e Alimentos e bebidas.
  Os rascunhos ficam separados por tipo; ingredientes independentes da Loja
  são guardados no cálculo. Impostos e comissões são opcionais em Mais opções.
- Validação desta revisão: **25 testes de widget aprovados** nas passagens
  completa e dirigidas (19 na primeira, os 5 corrigidos depois e 1 teste novo
  de tendências). Incluem os fluxos de câmara simulada, lotes, saldos por módulo,
  ingredientes independentes, históricos separados, acesso e navegação.
- Capturas verificadas em 320, 390 e 800 px; POS também com texto ampliado.
  Pré-visualizações em `build/previews/modern-*.png`.
- `git diff --check`: sem problemas. A análise estática final foi interrompida
  devido à sobrecarga de I/O do ambiente. A nova tentativa também não concluiu;
  sem resultado final, não é declarada
  como aprovada nesta revisão. A câmara física continua a requerer validação em Android.

## Revisão pedida em 18/12/2026

- Entrada sem a ilustração da loja; lema abaixo do botão Entrar. A escolha de
  utilizador só aparece depois do primeiro toque em Entrar. Sem deslocação em
  ecrãs comuns; teclado e texto acessível podem activar a deslocação necessária.
- Movimento finito nos ícones ilustrados, cesto, cartões e transições; feedback
  contextual em vendas, compras e registos avícolas. A preferência do sistema
  por movimento reduzido é respeitada; mortalidade usa feedback discreto.
- Carrinho em popup, modo de itens compactos e checkout explícito: pagar agora,
  pagar uma parte ou ficar em dívida. O checkout também serve vendas de frangos,
  com cliente existente ou novo nome e telefone opcional.
- Contactos com compras, dívidas e pagamentos; sem dívida a verde, dívida até 30
  dias a amarelo e dívida com mais de 30 dias a vermelho. Valores e estado seguem
  os registos do estabelecimento seleccionado.
- Estatísticas em cada lote, tendências próprias, visão geral e indicação de
  lucro/prejuízo estimado. Aves em criação continuam valorizadas como stock.
- Operações de consulta, actualização e anulação com permissões no serviço,
  auditoria e compensações; activação de módulos/lojas e apagar são do admin.
- Sincronização local bidireccional por QR/Wi-Fi/hotspot. Sem servidor pago.
  Primeiro emparelhamento importa para instalação sem negócio; depois compara
  ambos os lados, combina alterações compatíveis e preserva conflitos. Sessões
  limitadas e conteúdo cifrado com chave aleatória por QR. Repetições são
  idempotentes e o perfil do colaborador mantém as permissões do administrador.
- Validação: 7 testes dirigidos aprovados para permissões, reversões,
  sincronização bidireccional, reposição de backup, entrada compacta, carrinho e
  pagamento parcial. O teste de navegação detectou uma espera insuficiente pelo
  fecho do formulário; foi ajustado para aguardar a gravação e usar o menu inferior.
- A repetição completa terminou com sinal 15 antes de executar os testes. A
  tentativa dirigida ao novo Precificar e menus não passou do carregamento em
  cinco minutos e foi interrompida; a análise estática final também não concluiu,
  após cerca de 39 minutos (incluindo pausa durante os testes). O ambiente
  apresentava saturação de I/O. Não se declara aprovação destas últimas verificações.
- Formatação Dart e `git diff --check` concluídos. Os testes novos incluem popup
  de ingredientes em 320 px com teclado, cálculo, histórico e isolamento de menus,
  mas a sua execução final continua pendente. Câmara e dois dispositivos físicos
  ainda não foram exercitados nesta revisão.

### Simplificação do Precificar e dos menus

- Serviços e Alimentos e bebidas usam um formulário único por tipo, com um
  botão Calcular. Ingredientes abrem num popup; impostos continuam opcionais.
- Retirados os passos Anterior/Continuar e o atalho Cálculo simples de produtos.
  Novo, Histórico e ingredientes independentes da Loja continuam disponíveis.
- Menus curtos e próprios de Loja ou Frangos; opções secundárias agrupadas em
  Stock, Contactos, Dinheiro, Cuidados e Histórico. Categorias em Produtos.
  Precificar e Dívidas Gerais no Início; conta, sincronização e registos em Mais,
  acessível pelo botão de menu do Início.

## Formulários, gráficos e integridade dos lotes — 19/12/2026

- Popup de ingredientes com campos mais espaçados, rótulos sempre visíveis e
  grupos «O que vai usar» / «O que comprou». Cabeçalhos e ícones animados.
- Histórico de Precificar com detalhes, edição do mesmo registo (sem duplicação)
  e eliminação administrativa com motivo e auditoria. Edições antigas são
  recusadas quando o cálculo já mudou ou foi apagado.
- Gráficos animados de custos, taxas e lucro no Precificar, incluindo valores
  zero. Dinheiro mostra entradas, saídas, saldo e evolução; registos completos
  ficam num painel expansível. Relatórios apresentam resultados, património,
  evolução mensal e rankings, com valores negativos representados abaixo/à
  esquerda de zero e selecção de pontos. Preferência de movimento reduzido respeitada.
- Cada lote apresenta gráfico de aves vivas, vendidas, mortas e outras saídas,
  resultado e indicação «Está a lucrar», «Está em prejuízo» ou resultado neutro.
  A estimativa em criação conserva o valor das aves ainda em stock; o resultado
  final resulta das receitas menos os custos quando todas as aves saíram.
- O serviço verifica entradas = vivas + vendidas + mortes + outras saídas.
  O evento que esgota as aves fecha automaticamente o lote; não é possível
  vender ou registar mortes além das aves disponíveis. Formulários antigos
  detectam alterações ao lote antes de guardar.
- «Corrigir registo», no histórico do lote, permite ao administrador anular do
  mais recente para o mais antigo, repondo quantidades e valores. Anular o evento
  final reabre o lote; receitas/dívidas de vendas anuladas também são revertidas.
  O registo original e o motivo ficam na auditoria.

### Validação de 19/12/2026

- **25 testes dirigidos aprovados**, nas passagens inicial, alargada e repetição
  visual. A repetição confirmou a correcção de um transbordo no centro do gráfico
  de lotes com texto ampliado; não se declara uma execução completa da suíte.
- Cobertura: conservação de aves, fecho automático, formulários desactualizados,
  eventos concorrentes, anulação de venda/mortalidade com reversão financeira,
  cópia de lotes apagados, sincronização do fecho feito pelo colaborador, isolamento
  dos módulos, stock, relatórios, cálculo/histórico de preços e interfaces.
- Ficheiros exercitados: `revision19_test.dart`, `revision19_ui_test.dart`,
  `pricing_food_test.dart`, `flock_detail_test.dart`, `business_trend_test.dart`,
  `features/operations_test.dart`, `module_isolation_test.dart`,
  `revision18_test.dart` e `module_experience_test.dart`.
- Pré-visualizações revistas: `pricing-ingredient-popup-320.png`,
  `pricing-history-details-390.png`, `flock-detail-320.png`,
  `flock-loss-320.png`, `finance-loss-320.png` e `report-zero-320.png`, em
  `build/previews/`. O popup também foi testado com teclado; gráficos com
  valores zero/negativos e texto a 160%, respeitando movimento reduzido.
- A câmara e a sincronização entre dois aparelhos físicos continuam a exigir
  validação nesses aparelhos. Nesta revisão, a troca bidireccional foi testada
  com duas bases de dados em memória.
- Análise estática final (`dart analyze lib test`): **No issues found!**.
  Formatação Dart e `git diff --check` concluídos sem problemas.
