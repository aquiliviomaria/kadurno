# Modelo local — versão 2

Estado implementado: nove tabelas Drift/SQLite. Os nomes do domínio abaixo
correspondem às tabelas em snake_case. A aplicação aloja um negócio por instalação.

| Tabela | Campos principais e restrições |
| --- | --- |
| businesses | UUID PK; singleton UNIQUE CHECK = 1; nome; moeda; arredondamento; módulos; tempo de bloqueio; criação |
| establishments | UUID PK; business_id FK; nome; localização; activo; criação |
| accounts | UUID PK; business_id FK; username UNIQUE normalizado; nome; perfil CHECK ADMIN/MANAGER/SELLER; hash versionado; activo; falhas; bloqueio; criação |
| account_permissions | PK composta account_id + permission; FK para accounts |
| devices | UUID PK; business_id FK; criação |
| product_categories | UUID PK; business_id FK; nome e chave normalizada; UNIQUE por negócio/chave |
| products | UUID PK; business_id/category_id FK; nome; código/barcode únicos por negócio; unidade; custo/preço em centésimos CHECK; estado; revisão; criação/actualização |
| product_price_changes | UUID PK; product_id/user_id FK; revisão única por produto; custo/preço anterior e novo; motivo; data; imutável |
| audit_logs | UUID PK; business_id/user_id/device_id FKs; acção; entidade; detalhes JSON; criação |

```mermaid
erDiagram
  businesses ||--o{ establishments : possui
  businesses ||--o{ accounts : possui
  accounts ||--o{ account_permissions : recebe
  businesses ||--o{ devices : identifica
  businesses ||--o{ audit_logs : regista
  accounts o|--o{ audit_logs : executa
  devices ||--o{ audit_logs : origina
  businesses ||--o{ products : possui
  product_categories o|--o{ products : classifica
  products ||--o{ product_price_changes : regista
  accounts ||--o{ product_price_changes : altera
```

Os perfis são um conjunto fechado validado na base; permissões adicionais são
linhas explícitas. Não existe ainda tabela de acesso por estabelecimento. Os
utilizadores autenticados vêem os estabelecimentos activos do negócio; a atribuição
de estabelecimentos e permissões de vendas será acrescentada antes do POS.

`PRAGMA foreign_keys=ON` em todas as aberturas. Índices adicionais por negócio/data
na auditoria e por negócio nos estabelecimentos. Auditoria protegida por triggers
que rejeitam UPDATE e DELETE; a aplicação nunca oferece essas operações.

## Migrações

`schemaVersion=2`: `onCreate` cria as nove tabelas, índices e triggers.
`onUpgrade` de v1 para v2 acrescenta categorias, produtos e histórico de preços,
sem recriar as tabelas anteriores. O teste utiliza o esquema v1 exportado da
implementação anterior e registos de negócio, administrador, loja e auditoria.
Verifica a autenticação após migração, o catálogo e as chaves estrangeiras.

Guardar o esquema antes de cada alteração. `dart run tool/export_schema.dart`
exporta o esquema actual para uma fixture versionada; não substitui migrações.

## Modelo lógico de expansão (concretização v3 abaixo)

ProductUnits, UnitConversions, Suppliers, Purchases, StockMovements,
Sales, SaleItems, Payments, Returns, CashSessions, Expenses, Receivables, Payables,
Flocks, FeedConsumption, Treatments, SyncEvents, SyncConflicts e Backups.
Manter UUIDs, transacções e referências por negócio/estabelecimento ao expandir.

A opção de acesso sem senha usa `accounts.password_hash` vazio. A opção foi introduzida sem alteração do esquema v2; na migração v3, nenhum hash existente é apagado nem se alteram as tabelas para activar esta opção.

## Esquema implementado v3

Migração aditiva: `lib/core/database/operations_schema.dart`. As tabelas anteriores
continuam geradas por Drift. As novas tabelas usam SQL parametrizado e transacções
na mesma ligação; não exigem regenerar `database.g.dart`.

- `business_records`: documentos tipados por `kind`, JSON validado, revisão,
  negócio/local/utilizador e datas. Inclui contactos, compras, vendas, dívidas,
  caixa, despesas, lotes de aves, recursos e rotinas.
- `stock_balances`: quantidade em milésimos e valor em centavos por local/produto.
- `stock_batches`: saldo de cada entrada e validade para saída FEFO.
- `stock_movements`: movimentos imutáveis vinculados ao documento e utilizador.
- `business_ledger`: caixa, receita, custo do vendido e despesa, com método de
  pagamento e sessão de caixa. Actualização/eliminação bloqueadas por triggers.

Operação, stock, dívida, razão financeiro e auditoria são gravados na mesma
transacção. Reposição usa lista fechada de tabelas/colunas, sem executar SQL do
ficheiro, verifica referências e reinstala os triggers locais na mesma transacção.

Criação e migração são transacções únicas, incluindo `PRAGMA user_version`.
Uma falha a meio reverte tabelas, índices e a versão, permitindo repetir a abertura.
Testes em ficheiros reais simulam a interrupção da criação e da migração v2→v3
e verificam que os produtos/contas anteriores são preservados.

## Extensões documentais de 12 de Dezembro de 2026

Sem migração destrutiva ou alteração do schema v3:

- `resource_stock`: recurso, quantidade em milésimos e valor em centavos; chave
  estável por estabelecimento/recurso, revista transaccionalmente.
- `resource_purchase`: origem de cada entrada avícola, unidade, quantidade, custo
  e responsável. Alimentação/tratamentos continuam em `flock_event`.
- `flock_photo`: referência ao lote, fotografia, data, observação e responsável.
- `pricing_calculation`: modo, inputs decimais, ingredientes com custo proporcional,
  unidade de produção e arredondamento. Não cria receita, venda ou movimento de stock.
- `product_meta`: fornecedor e observações opcionais. Cadastro com quantidade
  inicial cria `adjustment` e os movimentos de stock na mesma transacção.

O validador de backups reconhece estes documentos e valida as referências. Os
registos anteriores permanecem legíveis; não se presume um saldo avícola a partir
do stock comercial existente.

### Entradas em massa e códigos alternativos

`product_meta.barcodes` guarda códigos alternativos do mesmo produto, mantendo
`products.barcode` como código principal. A validação transaccional assegura que
um código não pertence a dois produtos do mesmo negócio (incluindo inactivos).

`stock_intake` agrega os identificadores dos documentos `purchase`, total, autor
e impressão SHA-256 dos dados confirmados. A chave `intake:<requestId>` identifica
uma única confirmação. Cada compra conserva os movimentos/ledger habituais e
usa essa chave no campo `batch`. Não há alteração destrutiva de tabelas.


### Campos de contacto e precificação (15/12/2026)

Os documentos `contact` aceitam `alternatePhone` e `address` opcionais. Novas
escritas normalizam `phone`/`alternatePhone` para formato internacional (prefixo
+258 para números locais de nove dígitos). Contactos existentes são lidos sem
migração; uma edição rápida preserva os campos adicionais omitidos. O tipo
`other` é aceite, além de `customer`, `supplier` e `both`.

Os documentos `pricing_calculation` podem incluir `profitMode` (`margin` ou
`amount`) e `fields.profit` (texto monetário). Ausência de `profitMode` mantém o
modo antigo por margem. Não há alteração da versão do esquema SQLite.

### Estado local de sincronização (18/12/2026)

`local_sync_state(key TEXT PRIMARY KEY, data TEXT NOT NULL)` é criada de forma
aditiva na inicialização. Guarda o perfil emparelhado, estado comum por dispositivo,
último pedido/resposta, envio pendente e instante da última troca. Não integra
`backupTables`: é metadado do dispositivo, não uma tabela do negócio. Os negócios
mantêm o formato de cópia schema 3. Operações apagadas usam `deleted`, `deletedAt`
e `deleteReason` nos documentos, auditoria imutável e movimentos compensatórios.
`lastEvent` no documento do lote liga eventos novos aos dados anteriores guardados
na auditoria, permitindo reverter do mais recente para o mais antigo.
