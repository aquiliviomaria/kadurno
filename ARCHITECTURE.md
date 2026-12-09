# Arquitectura Kadurno

## Decisão inicial — 2026-12-06

Android é a plataforma prioritária. Flutter/Dart, Riverpod para injecção e estado,
GoRouter para rotas protegidas e Drift/SQLite como fonte operacional local.

Camadas: `app` (composição, router, tema), `core` (base de dados, segurança,
erros, dinheiro), `features` (serviços e apresentação por capacidade).
Widgets validam a entrada para feedback; serviços repetem a validação e verificam
permissões na fronteira de escrita. Operações relacionadas usam transacções.

```mermaid
flowchart TD
  UI[Interface Flutter] --> State[Estado Riverpod e sessão]
  State --> Services[Serviços de aplicação]
  Services --> DB[Drift / SQLite local]
  Services --> Security[Hash de senha / armazenamento seguro]
  Services --> Audit[Auditoria na mesma transacção]
  Sync[Sincronização futura] -. eventos validados .-> Services
```

## Modelo inicial

Um dispositivo aloja um negócio nesta primeira versão. Business possui vários
Establishments e Users; User possui permissões explícitas. As definições iniciais ficam na tabela Business. AuditLog identifica utilizador, dispositivo, entidade e
operação. UUIDs nas entidades, datas UTC e apresentação em hora local.

## Ordem de execução

1. Fundação: persistência, migração inicial, configuração, autenticação,
   estabelecimentos, utilizadores, permissões e auditoria.
2. Catálogo e inventário com cálculos monetários inteiros.
3. POS, pagamentos, devoluções e caixa transaccionais.
4. Finanças, avicultura, relatórios e backups.
5. Sincronização P2P autorizada pelo administrador.

## Riscos e limites

- Não há transporte P2P nesta fundação. Não apresentar dados como sincronizados.
- A consistência de stock offline exige preservar operações concorrentes.
- A base SQLite não é cifrada nesta etapa; proteger o dispositivo e não considerar
  a versão pronta para dados de produção antes da revisão de segurança e backup.
- Recuperação de senha/dados será implementada antes do lançamento. A aplicação não exige licença de activação.
- O identificador Android de desenvolvimento é provisório, não uma marca registada.
- Não haverá números de vendas ou lucro simulados na interface.

## Incremento do catálogo — 2026-12-07

`features/products/product_operations.dart` reúne os casos de uso de catálogo
como extensão da biblioteca do serviço de aplicação. Reutiliza a transacção,
a sessão, as permissões e o registo de auditoria da fundação. A interface não
acede directamente à base de dados. Categorias, produtos e alterações de preço
entram na versão 2 do esquema. A pesquisa inicial filtra o catálogo em memória,
adequada ao início do projecto; paginação/índices de pesquisa serão necessários
para catálogos maiores. Não confundir custo de referência do produto com CMV;
o custo médio de inventário depende dos movimentos da próxima etapa.
