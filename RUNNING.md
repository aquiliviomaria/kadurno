# Executar e testar o Kadurno

Abra um terminal no projecto:

```sh
cd /run/media/aquilivio/aquilivio/Lab/kadurno
```

O script encontra automaticamente o Flutter em `~/flutter` ou no PATH. Se estiver
noutro local, configure `export FLUTTER_SDK=/caminho/para/flutter`.

## Testes automatizados

```sh
./scripts/kadurno test
```

Não precisam de Android, emulador nem GTK. Usam bases de dados isoladas em memória
ou temporárias; não alteram os dados da aplicação instalada. O comando usa
`pub get --offline --enforce-lockfile`, análise e testes com `--no-pub`. As ferramentas
correm num ambiente com apenas a interface de rede local (loopback), sem acesso à
Internet. Os testes de transferência local continuam a funcionar.

O SDK Flutter e os pacotes necessários já estão preparados nesta máquina. Noutro
computador, é necessário preparar ou copiar o SDK e a cache de pacotes antes de
trabalhar offline. Se faltar um pacote, o comando informa o erro, sem o descarregar.

Para executar apenas um grupo:

```sh
./scripts/kadurno test test/features/products_test.dart
```

## Abrir com tamanho de telemóvel

```sh
./scripts/kadurno mobile
```

Compila offline e abre uma janela de 390 × 780. Para abrir a última versão já
compilada: `./scripts/kadurno open-mobile`. É uma pré-visualização do tamanho do
ecrã no Linux, não um emulador Android. Os dados guardados são os mesmos.

## Usar no VS Code

Instale a extensão **Flutter**, publicada por **Dart Code**; a extensão Dart é
instalada juntamente. O projecto inclui estas recomendações em `.vscode`.

Para o fluxo offline, abra **Terminal → Executar tarefa** e escolha
**Kadurno: telemóvel (offline)**. Existe também uma tarefa para executar os testes.

Para depurar com F5, abra **Executar e Depurar** e escolha
**Kadurno — telemóvel no Linux**. Este modo usa o Flutter directamente, com os
pacotes já preparados (`--no-pub`); as tarefas anteriores isolam a compilação da
Internet.

Para um Android real ou emulado, escolha o dispositivo na barra inferior e use
**Kadurno — Android seleccionado**. A extensão não inclui um emulador: é preciso
preparar o SDK e um dispositivo virtual no Android Studio, ou ligar um telemóvel
por USB. Com um emulador já configurado, o comando **Flutter: Launch Emulator**
na paleta do VS Code permite iniciá-lo. A preparação inicial pode exigir Internet.

Referências: [Flutter no VS Code](https://docs.flutter.dev/tools/vs-code) e
[configurações de execução](https://dartcode.org/docs/launch-configuration/).

## Abrir no computador — Fedora

Nesta máquina, execute em duas linhas separadas (o caminho é `/run/media`,
com a letra **m**):

```sh
cd /run/media/aquilivio/aquilivio/Lab/kadurno
./scripts/kadurno run -d linux
```

O comando compila as alterações offline e abre o Kadurno na sessão gráfica normal.
Para abrir a última compilação sem esperar pela compilação:

```sh
./scripts/kadurno open
```

Para apenas compilar: `./scripts/kadurno build-linux`. Este fluxo não oferece
hot reload; depois de editar o código, execute novamente `run -d linux`.
O SQLite 3.53.4 está incluído em `third_party/sqlite` e é compilado localmente,
sem descarregar bibliotecas nativas. Não execute `flutter clean` a cada arranque.

**Preparação de outro computador:** instale as ferramentas de desenvolvimento
uma vez (este passo de instalação requer os pacotes do sistema disponíveis):

```sh
sudo dnf install clang cmake ninja-build pkgconf-pkg-config gtk3-devel libstdc++-devel libsecret-devel util-linux iproute
./scripts/kadurno run -d linux
```

Execute a aplicação na sua sessão gráfica normal, com o porta-chaves do sistema
desbloqueado. O armazenamento seguro depende desse serviço; não há fallback
para guardar segredos em texto simples.

Dependências base: [Flutter para Linux](https://docs.flutter.dev/platform-integration/linux/setup)
e [Flutter Secure Storage](https://pub.dev/packages/flutter_secure_storage).
Os nomes acima correspondem aos pacotes Fedora.

## Abrir no Android

A validação offline desta versão cobre Linux. Android exige que o SDK, NDK e
as dependências Gradle estejam previamente instalados; a preparação Android
ainda não foi validada nesta máquina.

Ligue o telemóvel por USB, active as opções de programador e a depuração USB,
e autorize este computador no telemóvel.

```sh
./scripts/kadurno devices
./scripts/kadurno run -d ID_DO_DISPOSITIVO
```

Substitua `ID_DO_DISPOSITIVO` pelo ID apresentado. Também pode usar um emulador
configurado no Android Studio. Não existia emulador configurado nesta máquina
na última inspecção.

Se `doctor` indicar falta de `cmdline-tools`, abra Android Studio → SDK Manager →
SDK Tools e instale Android SDK Command-line Tools. Depois execute:

```sh
./scripts/kadurno doctor
/home/aquilivio/flutter/bin/flutter --no-version-check doctor --android-licenses
```

## APK de desenvolvimento

```sh
./scripts/kadurno apk
```

Resultado esperado quando a compilação terminar:
`build/app/outputs/flutter-apk/app-debug.apk`.
É um APK debug; não é uma versão assinada para publicação.

## Roteiro manual

1. Preencha o seu nome e o nome da loja ou banca. A senha é opcional; não há senha predefinida.
2. Entre com o administrador e crie um produto com custo e preço.
3. Pesquise por nome, categoria, código interno ou código de barras.
4. Edite o preço e indique o motivo; consulte o histórico no menu do produto.
5. Crie um vendedor, termine sessão e confirme que este consulta o catálogo mas
   não consegue editar produtos sem a permissão correspondente.
6. Feche a aplicação e volte a abrir. Confirme que o negócio/produtos permanecem
   e que volta a escolher o perfil (e introduzir a senha, se definida).
7. Desligue a Internet e repita as operações. A aplicação instalada funciona
   localmente. A compilação e os testes Linux também são executados sem Internet
   no ambiente já preparado.

Não desinstale nem apague os dados para reiniciar testes com informação importante.
Guarde uma cópia cifrada em **Mais → Guardar ou trazer dados** antes de apagar dados.

## Entrar sem senha

Na configuração inicial ou ao criar um utilizador, deixe a senha e a confirmação
vazias. Na entrada, seleccione o nome e toque em **Entrar**.

Para retirar uma senha já existente, entre como administrador, abra **Mais → Quem me ajuda**,
edite o utilizador, active **Permitir entrada sem senha** e guarde. Os dados
permanecem. Deixar apenas o campo «Nova senha» vazio mantém o acesso actual.
Para voltar a proteger o perfil, edite-o e preencha uma nova senha e a confirmação.

O Kadurno não precisa de outra aplicação, licença ou código de activação.

## Depois de alterar as tabelas Drift

```sh
./scripts/kadurno generate
./scripts/kadurno test
```

Aguarde o fim da geração antes de testar. Alterações de esquema exigem migração
incremental e teste de preservação dos dados; não basta regenerar o código.

## Roteiro da versão 0.2

1. Active os módulos comercial, financeiro e avícola no assistente ou nas Definições.
2. No catálogo, crie «Arroz», unidade **Quilograma**, custo 100 e preço 150.
   Adicione uma fotografia e stock mínimo de 2. Nas Definições pode mudar a margem
   sugerida para os novos produtos (inicialmente 5%).
3. Em **Compras**, registe 1 embalagem de 25 kg, custo total 2500 e
   pagamento 2500. Confirme 25 kg disponíveis. A validade é opcional.
4. Crie um cliente em **Clientes e fornecedores**. Telefone é opcional.
5. Abra o **Caixa** com 500. Em **Registar venda**, adicione 0,5 kg de arroz,
   receba 100 em dinheiro e confirme 25 de troco. Experimente também fiado:
   valor recebido 0 e cliente seleccionado.
6. Em **Dívidas**, receba parte do saldo. Em **Resultados**, confirme que esse
   pagamento não cria uma segunda receita. Consulte as vendas por pessoa e mês.
7. Em **Vendas registadas**, devolva parte de uma venda e confira o stock e a
   dívida/reembolso. Na contagem de stock, registe perdas ou consumo familiar.
8. Em **Dinheiro e despesas**, registe transporte/energia, despesas recorrentes,
   retirada pessoal, empréstimo e contribuições/recebimentos de xitique.
9. Crie um produto de ração, compre-o em Compras e associe-o em **Rações e medicamentos**.
   Crie um lote com 20 pintos, registe ração e uma morte. Confirme a contagem
   física de 19 antes da primeira venda. Registe pagamentos ou fiado dos frangos.
10. Em **Rotinas e equipamentos**, registe bebedouros/comedouros e tarefas como
    «verificar água às 07:00». Marcar uma rotina avança a data pela periodicidade.
11. Como administrador, abra **Mais → Guardar ou trazer dados**. Importe CSV ou a primeira folha de um XLSX (valores guardados), exporte CSV/PDF
    e guarde uma cópia cifrada com uma senha que consiga conservar.
12. Para partilhar, abra **Enviar para outro telemóvel** nos dois dispositivos.
    Ligue-os ao mesmo Wi-Fi/hotspot. A origem gera um código e aprova o pedido;
    o destino lê o código e confirma a reposição. No Linux, cole o código completo
    ou use um leitor USB. O QR expira em cinco minutos. O firewall precisa de
    permitir a ligação local à porta temporária mostrada no código.
13. Reinicie a aplicação e confirme a persistência. Repita com a Internet desligada.

Na reposição para um aparelho já configurado, o app exige guardar primeiro uma
cópia preventiva do negócio actual. A transferência não apaga a origem e não
combina alterações posteriores feitas em dois dispositivos.

A limpeza solicitada da conta/cache anterior já foi efectuada nesta máquina.
Não precisa de repetir `flutter clean` para executar a versão actual.
