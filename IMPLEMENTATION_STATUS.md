# Estado de implementação — Kadurno 0.2.0 — 2026-12-08

## Implementado nesta revisão

- Navegação inferior com Início, Vender, Produtos e Mais; início com atalhos
  coloridos e linguagem simples em português. Cadastro inicial com apenas o nome
  da pessoa e o nome da loja; senha e criação de frangos opcionais.
- Produtos com campos principais primeiro e fotografia/detalhes recolhidos.
  Formulários em ecrã inteiro no telefone, teclado numérico e calendário para datas.
- Dívidas pendentes a vermelho e pagas a verde, acompanhadas de estados escritos
  e filtros; entradas e saídas de dinheiro também distinguem as cores.
- Pré-visualização Linux de 390 × 780 com `mobile`/`open-mobile`; recomendações,
  configurações de execução e tarefas offline para VS Code em `.vscode`.

- Nome Kadurno, ícone de caderno, tema claro, uma aplicação sem licenciamento.
  A senha é opcional e a gestão da equipa é exclusiva do administrador.
- Base local SQLite/Drift v3, migração aditiva desde v1/v2, auditoria e movimentos
  financeiros/de stock imutáveis. Dinheiro em centavos e quantidades em milésimos.
- Catálogo com fotos, códigos, categorias, preço manual ou margem configurável,
  mínimo de stock, unidades inteiras/fraccionadas e histórico de alterações.
  Câmara/scanner em Android; no Linux, ficheiro de imagem e leitor USB/manual.
- Compras com conversão de embalagens para unidade de venda, lotes e validade,
  saída FEFO, custo médio, contagem, perdas e consumo familiar. Impede venda
  de quantidades inexistentes e de lotes expirados.
- Carrinho, desconto, troco, pagamentos em dinheiro/M-Pesa/e-Mola/transferência,
  venda parcial/a crédito, identificação do vendedor e devoluções parciais.
- Contactos reutilizáveis, dívidas de clientes/fornecedores/empréstimos,
  pagamentos parciais, telefone/data opcionais, despesas por categoria,
  despesas recorrentes, entradas/retiradas do proprietário e xitiques.
- Abertura/fecho do caixa físico, diferença justificada e separação dos meios
  electrónicos. Pagar dívida não duplica receita; compra não duplica despesa.
- Lotes de frangos, custos, consumo de ração/medicamentos do stock, mortes,
  pesagens, contagem obrigatória antes de venda, vendas a crédito, saídas,
  fecho e histórico. Recursos, equipamentos e rotinas reutilizáveis.
- Resultados por período/estabelecimento/consolidado, meses, produtos e pessoas.
  Exportação do catálogo/movimentos em CSV e resultados e comprovativos de venda em PDF.
- Importação CSV e XLSX de produtos com associação de colunas, pré-visualização e
  actualização por código/barras, numa transacção completa.
- Cópia completa cifrada com AES-GCM e PBKDF2; reposição transaccional,
  validação de referências e cópia preventiva antes de substituir negócio.
- Transferência de cópia pela rede local: QR temporário, chave fora do pedido
  HTTP, aprovação do remetente, confirmação do receptor, apenas administrador.

## Reinicialização pedida

A conta e o SQLite anteriores deste app em Linux foram removidos a pedido do
utilizador; `flutter clean` removeu a cache de compilação. A aplicação abre no
assistente de criação, sem conta de demonstração. Os testes usam bases isoladas.
Não foram removidas contas ou caches de outras aplicações.

## Validação desta revisão

A análise estática passou sem problemas e os **53 testes** passaram numa execução
completa de `./scripts/kadurno test --concurrency=2 --timeout 2m`.
Abrangem vendas, stock, caixa, frangos, permissões, migrações atómicas, importação,
cópias cifradas, transferência local e interfaces de telefone/tablet.
Foi corrigido também o acesso ao provider depois de sair do ecrã de vendas.

`./scripts/kadurno run -d linux` compilou e abriu o Kadurno nesta máquina.
Compilação e testes foram executados com apenas loopback disponível, sem rota
para a Internet. O SDK e os pacotes estavam preparados localmente; o SQLite
3.53.4 é compilado a partir das fontes incluídas em `third_party/sqlite`.
`./scripts/kadurno open` abre a última compilação sem chamar Flutter.

Logs anteriores: `build/verification/offline-tests.log` e `offline-run.log`.
Validação da interface móvel: `build/verification/mobile-tests.log` e `mobile-run.log`.
`./scripts/kadurno mobile` compilou offline e arrancou a aplicação Linux com
`KADURNO_MOBILE=1`, sem alterar os dados existentes.
Os testes incluem pagamento com mudança de cor/filtros e calendário com gravação
no formato existente. Imagens de telefone/tablet em `build/previews`.
O nome visível é **Kadurno**, tanto na configuração Linux como Android.
Android real e compilação Android offline continuam pendentes.

## Limitações e trabalho ainda pendente

- A transferência QR é uma cópia completa, não sincronização incremental nem
  resolução de conflitos entre aparelhos que trabalham simultaneamente.
- Alertas de stock/validade e rotinas aparecem nos ecrãs; não há notificações
  agendadas do sistema quando a aplicação está fechada.
- Importação tabular está focada no catálogo. PDF é saída de consulta e não
  fonte universal de importação. Cópias Kadurno transportam o histórico completo.
- SQLite local não é cifrado; a cópia exportada é cifrada. Não existe recuperação
  de senha administrativa esquecida sem outro administrador/cópia acessível.
- Integração com balança/impressora, partilha incremental, rotinas avícolas
  relativas à idade do lote e relatórios avançados continuam por implementar.
- Câmara, scanner, permissões Android e partilha entre dois aparelhos reais
  exigem validação no dispositivo. Linux não tem scanner de câmara neste plugin.
- APK, assinatura de produção e publicação ainda não validados nesta revisão.
- Disponibilidade da marca, domínio e identificadores continua pendente.

Comandos e roteiro de teste em `RUNNING.md`.
