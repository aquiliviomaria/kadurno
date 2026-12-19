# Estado de implementação — Kadurno — 2026-12-10

## Redesign implementado

### Fase 1 — Entrada e navegação
- Login com senha opcional, animação breve, mensagens e indicador de carregamento.
- Início com Loja, Frangos, Dívidas Gerais e Precificar; menu secundário comum,
  voltar visível e acesso ao início. Navegar não bloqueia a sessão.
- Rotas preservadas ao voltar; carrinhos separados por pessoa/loja durante a sessão
  da aplicação. A inactividade continua a bloquear o acesso.
- Tema claro com verde #183B35, bege #F4EDE4, castanho #C58C68, cinza #25272B;
  vermelho para dívidas/prejuízos e verde para pagamentos/resultados positivos.

### Fase 2 — Loja
- Painel com períodos, vendas, recebimentos, custo vendido, despesas, resultado
  estimado, caixa aberto, retiradas pessoais e avisos de quantidade/validade.
  Separa os movimentos avícolas e distingue dinheiro de lucro.
- Vendas com pesquisa/código/categoria, adição por toque, carrinho, quantidades,
  alteração autorizada de preço, subtotal, total fixo e comprovativo PDF.
- Dinheiro, M-Pesa, e-Mola, transferência, fiado e pagamentos mistos. Troco só
  sobre dinheiro entregue; receitas e custos registados uma vez por venda.
- Compras com fornecedor, quantidade, transporte, desconto e histórico de custo
  por unidade. A aquisição aumenta o stock, sem duplicar despesas operacionais.
- Fotografias com prioridade. Na sua ausência, ícones locais reconhecem nomes
  como peixe, pão, arroz, açúcar, leite, ovos, carne, frutas, bebidas e limpeza.
  A categoria é a alternativa, seguida de um cesto. Funciona sem Internet,
  com acentos, maiúsculas e plurais; inclui pré-visualização durante o cadastro,
  catálogo, compras/quantidades, pesquisa de vendas e carrinho.

### Fase 3 — Frangos
- Painel próprio, lotes activos, aves, mortalidade, custos, vendas, resultado e
  tarefas; acesso a alimentação, medicamentos, equipamentos e histórico filtrado
  por acontecimento, lote e datas.
- Lotes com fotografia, fornecedor, data, raça, aquisição e observações. Entradas
  e saídas justificadas, mortes, contagem, vendas, custos, consumo e peso médio.
- Fotografias reutilizáveis entre produtos, recursos e lotes; selecção opcional.
- Rações/medicamentos com marca, fabricante, apresentação, quantidade, preço,
  fornecedor, fotografia e notas. Tratamentos guardam data, quantidade, custo
  e responsável. Não se sugerem doses ou calendários veterinários.

### Fase 4 — Dívidas Gerais
- Lista de todas as lojas, origem Loja/Frangos/outra, pesquisa, saldos, telefone,
  filtros pendentes/parciais/pagas/vencidas e histórico de prestações.
- Registo de dívida anterior sem recriar receitas; empréstimo cria saída de
  dinheiro separada da despesa. Contacto e data prevista opcionais.
- Pagamentos guardam data, meio e pessoa; movimentos pertencem à loja da dívida,
  mesmo quando outra loja está seleccionada. Dívidas pagas permanecem no histórico.

### Fase 5 — Precificar e unidades
- Calculadora independente do catálogo, com custos adicionais editáveis,
  transporte, embalagem, margem ou acréscimo, preço mínimo/recomendado, lucro
  bruto e preço final manual; arredondamento racional sem dupla aproximação.
- Unidades predefinidas e personalizadas com símbolo, base, factor e fracções.
  Conversões compatíveis entre massa, volume ou unidades explicitamente ligadas.
  Uma embalagem sem peso definido nunca é convertida automaticamente para kg.
- Unidade efectiva persistida nos metadados, preservando a restrição da tabela
  original e os movimentos antigos. Cópias validam as novas referências.
- Precisão de quantidade: três casas decimais na unidade de registo. Conversões
  que excedam esta precisão são recusadas, em vez de arredondar silenciosamente.

## Funcionalidades anteriores preservadas

- Uma aplicação Kadurno, ícone de caderno, sem aplicação de licenciamento.
- SQLite/Drift v3, migrações aditivas, permissões, auditoria e movimentos imutáveis.
- Lotes de mercadorias/validade, saída FEFO, custo médio, perdas, contagem,
  consumo familiar, devoluções, caixa físico e meios electrónicos separados.
- Despesas fixas/variáveis, recorrências, retiradas, xitiques e relatórios.
- CSV/XLSX com associação de colunas; catálogo/movimentos em CSV e relatórios/PDF.
- Cópias completas cifradas e transferência por rede local com QR e confirmação,
  exclusiva do administrador. Restauração validada e transaccional.

## Validação da revisão anterior

- Análise estática sem problemas e 64 testes aprovados, incluindo navegação,
  ícones, vendas, dívidas, unidades, cópias e transferência local.
- Compilação Linux concluída sem acesso à Internet. Aplicação iniciada com
  `./scripts/kadurno mobile`, em janela de 390 × 780.
- Registos locais: `build/verification/redesign-tests.log` e
  `build/verification/redesign-run.log`. Pré-visualização das vendas:
  `build/previews/sales-phone.png`.
- O ambiente GTK emitiu avisos de acessibilidade/tema ao iniciar; não impediram
  a inicialização do motor Flutter.
Os testes usam bases em memória ou temporárias. Nenhuma conta, base de dados ou
cache do utilizador foi apagada nesta revisão.

## Limitações conhecidas

- Linux e interfaces de telefone/tablet são verificados localmente. Android real,
  câmara/scanner, dois aparelhos e compilação/assinatura de APK ainda precisam de
  validação no dispositivo. A janela Linux móvel não é um emulador Android.
- O carrinho em curso fica em memória; fechar o processo exige iniciar nova venda.
  Os dados registados persistem, mas a aplicação pede entrada ao ser reaberta.
- QR transfere uma cópia completa; não há sincronização incremental nem resolução
  de conflitos. Alertas aparecem no app; não são notificações com o app fechado.
- Importação tabular foca o catálogo; PDF é saída de consulta. SQLite local não
  é cifrado. A cópia exportada é cifrada; não há recuperação de senha esquecida
  sem outro administrador ou cópia acessível.
- Balança/impressora, rotinas avícolas relativas à idade, relatórios avançados e
  publicação nas lojas continuam fora desta revisão. Marca/domínio por verificar.

Comandos e roteiro: `RUNNING.md`. Arquitectura: `docs/REDESIGN_PLAN.md`.


## Revisão de 12 de Dezembro de 2026 — concluída e validada em Linux

### Fase 1 — Auditoria concluída
- Flutter/Riverpod/GoRouter e SQLite/Drift; preservar alterações existentes.
- Confirmado: atalhos avícolas no dashboard comercial e menu global misturado.
- Confirmado: alimentação/medicação retiravam produtos do stock comercial;
  relatórios gerais somavam ambos os módulos. Criado stock avícola próprio.
- POS adicionava 1 unidade por toque e não tinha filtro de categoria explícito.
- Entrada de stock exigia embalagens inteiras, custo e pagamento manual, sem
  selector de unidade; erros de formato eram apresentados como erro genérico.
- Cálculo existente não tinha modos de serviço/ficha técnica nem taxas variáveis.
- Sessão e carrinhos já preservados durante navegação; manter bloqueio por
  inactividade e permissões. Não apagar ou mover dados históricos implicitamente.
- Auditoria orientou componentes/skeleton, separação, POS/stock, dívidas e
  precificação; regressão com SQLite temporário, incluindo reabertura.

### Fases 2 a 6 — implementação concluída
- Skeleton reutilizável aplicado ao arranque e às páginas com leitura assíncrona;
  animação breve, sem dependências, respeitando redução de movimento.
- Menus/barras contextuais; Loja com quatro indicadores e acções rápidas;
  Mais reservado a gestão do sistema e dados.
- Quantidade/unidade antes de adicionar à venda, filtros de categoria, ícone com
  badge, painel de itens e total fixo; bloqueio de submissões repetidas.
- Stock com conversão, preenchimento automático de custo/pagamento, histórico e
  quantidade inicial atómica com o cadastro. Categorias, comparação com dados do
  catálogo e fornecedor/observações no formulário simplificado.
- Stock avícola próprio (`resource_stock`, `resource_purchase`), consumo atómico,
  fotografias de evolução (`flock_photo`) e relatórios/exportação por módulo.
  Ligações históricas a produtos preservadas, mas não usadas para novos consumos.
- Dívidas com consulta do documento original e estabelecimento de origem sem
  trocar o contexto seleccionado; filtro de empréstimos e pagamentos preservados.
- Precificação em MT: serviços e receitas em páginas próprias, passos curtos,
  ingredientes reutilizáveis, rendimento, taxas opcionais a zero, margem, markup,
  preço manual, distribuição por 100 MT e cálculos guardados. Calculadora simples
  anterior preservada como ferramenta adicional.
- Alertas do dashboard avícola também filtrados por contexto, sem avisos de
  produtos comerciais. Leituras assíncronas interrompem a sequência ao sair do ecrã.

### Fase 7 — validação concluída
- Testes novos da interface aprovados: entrada de 1,5 kg com custo automático,
  navegação por módulos, serviço com margem e taxas, receita com rendimento,
  preço manual e gravação/restauração de ingredientes.
- Pré-visualizações de telefone verificadas: quatro módulos, Loja, POS e modos
  de precificação.
- Suite completa: **72 testes aprovados**, incluindo SQLite real temporário,
  reabertura, rollback, isolamento Loja/Frangos, pagamentos, unidades, sessão,
  permissões, cópias cifradas e transferência local.
- Análise estática de `lib` e `test`: **sem problemas**.
- Compilação Linux debug concluída com sucesso; executável e recursos Flutter
  disponíveis em `build/linux/x64/debug/bundle/`.
- Registos: `build/verification/correction-tests.log`,
  `build/verification/correction-analysis.log` e
  `build/verification/correction-build.log`.

### Compatibilidade e limites desta revisão
- Sem migração destrutiva nem transferência automática de saldos antigos da Loja
  para Frangos. Recursos avícolas antigos conservam a unidade do vínculo original,
  mas novas compras/consumos usam o stock avícola independente.
- A sessão e os formulários em memória mantêm-se durante a navegação. O bloqueio
  por inactividade e a autenticação após reiniciar o processo foram preservados.
- Câmara/scanner em Android e validação física em dois aparelhos continuam
  dependentes de dispositivos; as verificações aqui usam Linux e testes Flutter.

## Scanner e registo em massa — implementação em validação

- Auditoria: existia leitura individual na venda e no formulário, mas faltavam
  leitura contínua, pesquisa por scanner no catálogo e compra com várias linhas.
- Novo acesso: Loja → Adicionar stock → Registo em massa (também em Compras).
- Câmara automática com moldura, lanterna, troca de câmara e tratamento de
  permissão/erro. Leitura contínua offline com o catálogo local, sem digitação de códigos.
- A câmara não consegue distinguir dois exemplares físicos com o mesmo código:
  uma nova leitura do mesmo código exige «Ler próximo exemplar». Códigos diferentes
  continuam na mesma sessão.
- Produtos conhecidos agrupados; novos produtos preenchidos na própria entrada;
  códigos desconhecidos podem ser associados a fichas existentes ou novas da lista.
- Revisão com fotografias, quantidades/unidades, custos, subtotais, edição e remoção.
  Conversão de compra/venda, custos adicionais, margem e preço manual por linha.
- Confirmação transaccional de todos os produtos/compras/movimentos; identificador
  de entrada evita duplicação por confirmação repetida. Falhas revertem a entrada.
- Códigos alternativos únicos por negócio, com validação em cadastro e restauração.
  Nenhuma API externa nem dependência nova; SQLite/Drift v3 preservado.
- Rascunho em memória por utilizador/estabelecimento; voltar conserva a lista.
  Encerrar o processo descarta o rascunho. Entradas confirmadas persistem.
- Testes em curso: 120 chips em cinco produtos, rollback, idempotência, permissões,
  conversões, cópias/reabertura, preços e navegação com leituras simuladas nos testes.
- Câmara/scanner físicos em Android/iOS continuam por validar em dispositivo.


## Interfaces actualizadas em 15/12/2026

Identidade verde/bege/terra aplicada à entrada, início, menu, loja, venda,
produto, frangos, dívidas, preços e contactos. O POS tem scanner embutido e
rodapé fixo; o módulo de contactos usa os registos existentes e abre chamadas
ou mensagens editáveis. Precificação aceita lucro em MT além de margem.

Validação: análise estática sem avisos; testes de lógica/persistência e widgets,
incluindo 320, 390 e 800 píxeis e texto ampliado. Corrigido o regresso da entrada
em massa depois de confirmar stock. Detalhes, ficheiros, comandos, resultados e
limitações por fase em `docs/REDESIGN_PLAN.md` (secção de 15/12/2026). Câmara real
e aplicações externas ainda precisam de verificação num Android físico.

## Fluxos actualizados em 16/12/2026

Entrada com ilustração abaixo do formulário e utilizadores visíveis apenas ao
abrir o selector. Cabeçalhos usam menu ou voltar; Loja e Frangos têm menus e
dívidas próprios. Códigos de barras são lidos pela câmara, incluindo o cadastro
de produtos. Frangos abre na escolha dos lotes activos e respectivas operações;
ambos os módulos apresentam estatísticas e tendências dos registos reais.

Precificação tem Novo e Histórico separados para serviços e alimentos/bebidas,
ingredientes independentes do catálogo e impostos opcionais em Mais opções.
Nesta revisão, 25 testes de widget passaram nas execuções completa e dirigidas.
O estado da análise estática e a validação visual estão documentados na secção
de 16/12/2026 de `docs/REDESIGN_PLAN.md`. Câmara física ainda por validar.


## Revisão de 18/12/2026

Entrada sem a imagem da loja, com lema abaixo de Entrar e lista de utilizadores
apenas após abrir o selector. Movimento nas ilustrações, transições e confirmações,
com respeito por movimento reduzido. Carrinho em popup e itens compactos.

Loja e Frangos partilham as opções pagar agora, pagar uma parte ou ficar em dívida;
cliente existente ou novo, telefone opcional. Contactos apresentam histórico e cor
conforme a antiguidade da dívida. Cada lote tem estatísticas, tendência e indicação
de resultado estimado; a Loja também apresenta indicação de lucro/prejuízo.

Consulta, edição de descrições/observações e anulação administrativa conservam a
auditoria e compensam stock/valores. Exclusão, activação de módulos/lojas e fecho de
lotes exigem administrador no serviço, além das restrições da interface.

Sincronização local bidireccional por QR na mesma rede Wi-Fi/hotspot, sem nuvem.
Compara o histórico comum guardado pelo administrador, reúne alterações compatíveis
e conserva conflitos. Pedidos repetidos não duplicam operações; dados cifrados
com AES-GCM e perfil do colaborador associado ao dispositivo. Primeiro
emparelhamento numa instalação sem negócio. Sessões de cinco minutos, com troca
a cada vinte segundos enquanto ambas as telas permanecem abertas.

Validação final desta revisão: ver `docs/REDESIGN_PLAN.md`. Câmara e ligação entre
dois dispositivos físicos ainda precisam de validação em Android.

Precificar simplificado: formulário único em cada tipo, ingredientes em popup e
um botão Calcular. Menus de Loja e Frangos agrupam só os próprios assuntos;
funções gerais ficam no Início e em Mais.

Verificação desta simplificação: formatação e diff sem erros; testes de UI e
análise estática finais pendentes devido à saturação de I/O do ambiente. Os sete
testes dirigidos anteriores de operações, sincronização e checkout passaram.

## Revisão de 19/12/2026

Formulários com mais espaço e ícones animados; Precificar permite consultar,
editar e apagar cálculos no histórico. Custos, resultados, Dinheiro e Relatórios
usam gráficos interactivos, mesmo sem movimentos. Cada lote mostra quantidades,
lucro/prejuízo e custos de forma gráfica.

O lote fecha automaticamente quando todas as aves foram vendidas, morreram ou
saíram. Registos antigos e quantidades superiores às disponíveis são recusados.
O administrador pode anular o último evento, com reposição das aves e valores,
reabertura quando aplicável e auditoria, para registar a correcção.

Validação desta revisão: 25 testes dirigidos aprovados, incluindo lotes,
correcções financeiras, sincronização, histórico de preços e UI em 320/390 px.
Pré-visualizações e cobertura descritas em `docs/REDESIGN_PLAN.md`.
Análise estática final sem problemas; formatação e `git diff --check` aprovados.
