# Kadurno

**Gestão simples. Negócios organizados.**

Aplicação Flutter offline-first para gestão comercial, finanças e avicultura.
A versão 0.2 acrescenta stock, vendas, dívidas, caixa, finanças, lotes de frangos,
importação/exportação e cópias cifradas com transferência local por QR. Continua
em desenvolvimento; os limites e a validação estão em IMPLEMENTATION_STATUS.md.

Guia com comandos prontos: [RUNNING.md](RUNNING.md).

## Executar

Requer Flutter >= 3.47 e Dart >= 3.13. Para Android, requer também o Android SDK;
para Linux, as dependências indicadas em RUNNING.md. Ambiente de desenvolvimento
identificado: Flutter 3.47.7 / Dart 3.13.5. O SDK actual define Android mínimo 24.

```sh
./scripts/kadurno test
./scripts/kadurno run -d linux  # compilar offline e abrir
./scripts/kadurno open          # abrir a última compilação sem recompilar
# Ou, com um dispositivo Android ligado:
./scripts/kadurno devices
./scripts/kadurno run -d ID_DO_DISPOSITIVO
./scripts/kadurno apk
```

O código gerado de Drift é incluído; regenere-o depois de alterar as tabelas.
Não execute a compilação/testes enquanto `build_runner` ainda estiver a escrever
os ficheiros gerados. `pubspec.lock` fixa as versões resolvidas.

O APK de desenvolvimento, quando compilado, fica em
`build/app/outputs/flutter-apk/app-debug.apk`. Não existe ainda configuração de
assinatura de produção. O identificador `dev.kadurno.kadurno` é provisório.

## O que pode experimentar

1. Criar negócio, primeiro estabelecimento e administrador sem Internet.
2. Seleccionar moeda, arredondamento e módulos pretendidos.
3. Escolher o utilizador e entrar. A senha é opcional; quando definida, tem pelo menos 8 caracteres.
4. Criar/editar/desactivar estabelecimentos e utilizadores, redefinir senhas e
   atribuir permissões adicionais. Apenas administradores gerem utilizadores.
5. Alternar o estabelecimento activo, consultar auditoria e ajustar definições.
6. Criar, pesquisar e editar produtos, categorias e preços com histórico.
7. Calcular preços por margem, acréscimo ou valor manual, com arredondamento exacto.
8. Registar compras, quantidades, validades, vendas, fiado e devoluções.
9. Controlar caixa, despesas, empréstimos, xitiques e pagamentos de dívidas.
10. Acompanhar lotes de frangos, recursos, mortalidade, vendas e rotinas.
11. Importar catálogo, exportar resultados e guardar/restaurar cópias cifradas.
12. Transferir uma cópia completa para outro dispositivo na rede local por QR.
13. Bloquear/terminar sessão e reabrir a aplicação: os dados persistem, a sessão não.

Não existem contas nem dados de demonstração pré-carregados. Os módulos
seleccionados no assistente definem a configuração; não implicam que todas as
funcionalidades comerciais/avícolas/financeiras já estejam implementadas.

## Estrutura

- `lib/app`: composição, rotas, tema e componentes comuns.
- `lib/core/database`: esquema, migração inicial e ligação nativa em isolate.
- `lib/core/security`: credenciais e identidade local no armazenamento seguro.
- `lib/core/money`: cálculos monetários sem ponto flutuante.
- `lib/features/foundation`: serviços e ecrãs de configuração/administração.
- `lib/features/products`: catálogo, histórico de preços e calculadora.
- `lib/features/operations`: inventário, vendas, finanças, avicultura e resultados.
- `lib/features/data`: importação, exportação, cópia cifrada e transferência local.
- `test`: segurança, persistência, permissões, dinheiro e interface responsiva.

Consulte [estado de implementação](IMPLEMENTATION_STATUS.md),
[arquitectura](ARCHITECTURE.md), [modelo de dados](DATABASE_SCHEMA.md),
[segurança](SECURITY.md), [regras](BUSINESS_RULES.md) e
[plano de sincronização](SYNC_PROTOCOL.md).

## Identidade

Kadurno · Kadurno Business · Kadurno Poultry · Kadurno Finance.
Antes da publicação, verificar nome/marca, domínio e identificadores nas lojas.
A disponibilidade ainda não foi confirmada.

O tema claro é o padrão, com um caderno como ícone. Há uma única aplicação, sem gerador de licenças ou código de activação. O administrador pode definir ou remover senhas em Equipa.
