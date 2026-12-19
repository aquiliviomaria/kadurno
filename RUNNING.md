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
    o destino lê o QR com a câmara e confirma a reposição num dispositivo compatível.
    O QR expira em cinco minutos. O firewall precisa de
    permitir a ligação local à porta temporária mostrada no código.
13. Reinicie a aplicação e confirme a persistência. Repita com a Internet desligada.

Na reposição para um aparelho já configurado, o app exige guardar primeiro uma
cópia preventiva do negócio actual. A transferência não apaga a origem e não
combina alterações posteriores feitas em dois dispositivos.

A limpeza solicitada da conta/cache anterior já foi efectuada nesta máquina.
Não precisa de repetir `flutter clean` para executar a versão actual.


## Experimentar o redesign

1. Entre no Kadurno: no início aparecem Loja, Frangos, Dívidas Gerais e Precificar.
2. Abra Loja → Produtos. Escreva “Peixe”, “Pão”, “Arroz” ou “Sabão”, sem fotografia,
   e confirme a miniatura automática. Pode acrescentar uma fotografia depois.
3. Em Compras, registe quantidade, mercadoria, desconto, transporte e pagamento.
   Consulte o fornecedor e o custo por unidade no Histórico de compras.
4. Em Nova venda, toque em vários produtos; use +/−, quantidade ou retirar.
   O total fica visível. Em Receber, experimente dinheiro, pagamento parcial
   com cliente, ou pagamentos mistos. O valor em falta fica nas Dívidas Gerais.
5. Abra o menu durante uma venda, visite Precificar e volte. O carrinho continua.
6. Em Frangos → Lotes, registe foto, aquisição, morte, entrada justificada e
   contagem antes de vender. Fotografia → Reutilizar permite usar uma imagem anterior.
7. Em Dívidas Gerais, registe uma dívida anterior ou empréstimo e um pagamento
   parcial. Histórico mostra a data, meio e pessoa que registou o pagamento.
8. Em Precificar, experimente custo 100 MT e margem 5%: 105,26 MT. Compare com
   acréscimo de 5%: 105,00 MT. Acrescente transporte e embalagem se necessário.
9. Crie “Saco de 25 kg”, base Quilograma, factor 25. Em Produtos e quantidades,
   escolha a unidade de compra e a de venda. No carrinho, toque na quantidade
   para introduzir, por exemplo, 450 gramas. Não misture massa e volume.

Os testes não apagam a sua conta. Para as verificações específicas do redesign:

```sh
./scripts/kadurno test test/features/redesign_test.dart test/widget --concurrency=2
```

## Registar produtos por código de barras

1. Abra Loja → Adicionar stock → Registo em massa → Ler códigos de barras.
2. Leia um código de cada vez. Produtos conhecidos acumulam quantidade na lista.
   Para outro exemplar com o mesmo código, toque em **Ler próximo exemplar**.
   A leitura usa a câmara; não existe campo de introdução manual do código.
3. Para um código desconhecido, escolha **Novo produto** e preencha a ficha uma
   vez, ou associe o código a um produto existente. Leituras seguintes reutilizam
   essa ficha, mesmo antes de confirmar a entrada.
4. Toque em **Rever produtos**, confira quantidades, unidades, custos e pagamento.
   **Confirmar entrada** guarda a compra e actualiza todo o stock em conjunto.
   Voltar conserva a lista durante a sessão; fechar o processo descarta o rascunho.

## Gerar APK Android

Para compilar **offline no Linux**, com os SDKs e dependências já preparados:

```sh
./scripts/kadurno apk-offline
```

O comando resolve os pacotes Dart com `--offline --enforce-lockfile`, activa o
resolvedor offline do Gradle e bloqueia a rede externa de todas as ferramentas
de compilação. Precisa de `unshare` e `ip`, como os restantes comandos offline.
Se faltar uma dependência, termina com erro; não faz downloads automaticamente.
O Flutter actualiza a versão Android a partir de `pubspec.yaml`.

**Preparação inicial com Internet**, uma vez por máquina ou quando as dependências
mudarem: instale os SDKs Android/NDK e aceite as respectivas licenças, depois execute:

```sh
flutter pub get --enforce-lockfile
flutter build apk --release --no-pub
```

Espere que esta primeira compilação termine com sucesso antes de desligar a
Internet. `--no-pub`, sozinho, não torna a compilação Android offline.
Conserve as caches do Flutter, Pub e Gradle e a instalação do Android SDK/NDK.
Pode passar opções adicionais, por exemplo
`./scripts/kadurno apk-offline --split-per-abi` para gerar um APK por arquitectura.

O APK universal fica em `build/app/outputs/flutter-apk/app-release.apk`.
A configuração actual assina a versão release com a chave de desenvolvimento.
A câmara precisa de permissão num dispositivo compatível (Android, iOS ou macOS).
O registo de produtos permite ler o código principal e códigos adicionais com a
câmara. Produtos sem código podem ser registados preenchendo os seus dados.


## Navegação e precificação

- Loja e Frangos têm menus próprios e dívidas filtradas pelo módulo e estabelecimento.
- Em Frangos, toque no lote activo para registar mortes, vendas, alimentação ou
  medicação. Novo lote abre directamente o formulário de criação.
- As duas áreas apresentam Estatísticas e tendências com dados dos registos.
- Em Precificar, escolha Serviços ou Alimentos e bebidas e depois Novo ou Histórico.
  Pode criar ingredientes sem produtos registados na Loja. Impostos e comissões
  são opcionais em Mais opções; o cálculo guarda os ingredientes e os custos.

## Sincronizar dois dispositivos próximos (18/12/2026)

Não exige servidor nem internet. É necessário que ambos estejam na mesma rede
Wi-Fi ou hotspot e consigam comunicar entre si (redes com isolamento de clientes
podem impedir a ligação).

1. No dispositivo do administrador, crie o perfil do colaborador em **Quem me
   ajuda**, atribua as permissões e abra **Definições → Sincronizar dispositivos**.
2. Escolha o utilizador do outro dispositivo e gere o QR. No primeiro
   emparelhamento, o segundo Kadurno deve estar sem negócio configurado: use
   **Entrar por QR do administrador** na configuração inicial.
3. Leia o QR com a câmara e confirme o dispositivo no administrador. A cópia
   inicial leva as lojas, produtos, lotes, contactos e históricos. O dispositivo
   do colaborador fica associado ao perfil escolhido.
4. Cada pessoa pode trabalhar offline. Quando se encontrarem novamente, abram
   **Sincronizar dispositivos**, gerem/leiam um novo QR e troquem as alterações.
   O administrador recebe as alterações do colaborador e este recebe as do
   administrador. A sessão também verifica actualizações a cada 20 segundos
   enquanto ambas as telas continuam abertas, durante a validade de 5 minutos.

A comparação usa o último estado comum guardado no dispositivo do administrador.
Tentativas repetidas não duplicam vendas. Movimentos de stock compatíveis são
combinados; alterações incompatíveis ao mesmo registo ou stock insuficiente
bloqueiam a aplicação da troca e conservam os dados dos dois lados. Corrija o
registo indicado e volte a sincronizar. Um dispositivo já preenchido, sem um
primeiro emparelhamento, não é substituído nem unido automaticamente.

O QR contém uma chave aleatória temporária; o conteúdo viaja autenticado e
cifrado. Os pontos de comparação são locais ao dispositivo, fora da cópia de
segurança financeira: após uma reposição independente pode ser necessário um
novo emparelhamento inicial. Não existe sincronização à distância, em segundo
plano com a aplicação fechada, nem publicação num serviço de nuvem.

## Edição e anulação de registos

**Registos e histórico**, nos menus de Loja, Frangos e Mais, permite consultar,
actualizar descrições/observações e consultar os apagados. Só o administrador
pode apagar/anular. As vendas, compras e movimentos suportados recebem entradas
compensatórias de stock e valores, mantendo a auditoria. Movimentos dependentes
precisam de ser anulados primeiro. Caixas, entradas agrupadas e devoluções são
corrigidas pelos respectivos movimentos de origem. Eventos antigos de frangos
sem dados de reversão precisam de um registo de correcção.

Produtos, categorias, utilizadores e lojas têm opções próprias de apagar ou
apagar/desactivar, conservando referências e histórico. Só o administrador pode
activar/desactivar lojas e módulos ou fechar lotes manualmente. Quando um registo
esgota as aves disponíveis, o lote fecha automaticamente.

A reposição administrativa de uma cópia de segurança limpa as associações de
sincronização desse dispositivo, evitando reutilizar comparações de outro estado
do negócio. A troca normal por QR conserva essas associações.


## Lotes e cálculos (19/12/2026)

Nos lotes, toque no gráfico para consultar vivas, vendidas, mortes e outras
saídas. Ao chegar a zero aves vivas, o lote fecha automaticamente. Para corrigir
uma venda ou mortalidade errada, o administrador abre o histórico do lote e usa
**Corrigir registo**, começando pelo evento mais recente. A anulação repõe aves
e valores e permite lançar o acontecimento correcto; o histórico é conservado.
Se existirem pagamentos posteriores de uma dívida, anule-os primeiro.

Em **Precificar → Histórico**, toque no cálculo para ver os detalhes. O menu
permite **Editar** e, para administrador, **Apagar**. Guardar alterações mantém
um único cálculo e regista a revisão. Os gráficos apresentam zeros quando ainda
não há cálculo ou movimentos, sem criar dados de exemplo.
