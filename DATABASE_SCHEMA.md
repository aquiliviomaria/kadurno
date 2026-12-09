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
