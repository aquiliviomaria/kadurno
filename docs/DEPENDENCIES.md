# Dependências seleccionadas

Resolução inicial com Flutter 3.47.7 / Dart 3.13.5. Versões exactas, incluindo
transitivas, em `pubspec.lock`. A versão 0.2 acrescenta selecção de ficheiros/fotos, scanner, PDF, QR e leitura XLSX.

| Pacote | Versão resolvida | Utilização | Licença da versão |
| --- | --- | --- | --- |
| drift | 2.35.4 | SQLite, esquema, consultas e transacções | MIT |
| flutter_riverpod | 3.5.0 | Injecção dos serviços | MIT |
| go_router | 18.1.5 | Navegação protegida por sessão | BSD-3-Clause |
| cryptography | 2.9.0 | PBKDF2-HMAC-SHA256 | Apache-2.0 |
| flutter_secure_storage | 11.2.0 | Identidade local no armazenamento seguro | BSD-3-Clause |
| path_provider | 2.1.6 | Directório privado da aplicação | BSD-3-Clause |
| path | 1.9.1 | Construção de caminhos | BSD-3-Clause |
| uuid | 4.6.0 | Identificadores de entidades | MIT |

As licenças acima foram consultadas nos ficheiros LICENSE das versões instaladas.
Os avisos de terceiros deverão acompanhar a distribuição. Os pacotes de geração
e teste não são funcionalidades em execução no produto.

Referências consultadas: [Drift](https://drift.simonbinder.eu/setup/),
[Riverpod](https://pub.dev/packages/flutter_riverpod),
[GoRouter](https://pub.dev/packages/go_router),
[Cryptography](https://pub.dev/packages/cryptography),
[Secure Storage](https://pub.dev/packages/flutter_secure_storage).

Scanner: Android/iOS/macOS/web segundo o plugin; este projecto tem alvos
Android e Linux, com entrada USB/manual no Linux. Não foram adicionadas
dependências de notificações ou WebRTC.

## Acrescentadas na versão 0.2

| Pacote | Versão resolvida | Uso | Licença consultada no pacote |
| --- | --- | --- | --- |
| image_picker | 1.2.4 | Fotografias/câmara | BSD-3-Clause |
| mobile_scanner | 7.5.0 | Códigos de barras e QR | BSD-3-Clause |
| file_selector | 1.1.0 | Abrir/guardar ficheiros no desktop; abrir no Android | BSD-3-Clause |
| pdf | 3.13.1 | Resultados e comprovativos PDF | Apache-2.0 |
| qr_flutter | 4.1.0 | Código de transferência | BSD-3-Clause |
| archive | 4.7.1 | Contentor XLSX/ZIP | MIT |
| xml | 7.0.1 | Valores guardados nas folhas XLSX | MIT |

No Android a gravação usa `ACTION_CREATE_DOCUMENT` através de um canal nativo,
sem pedir acesso geral ao armazenamento. O utilizador escolhe o destino.

## SQLite incluído para compilação offline

`third_party/sqlite/sqlite3.c` e `sqlite3.h` contêm SQLite 3.53.4 em domínio público,
a mesma versão do binário usado anteriormente. O hook do pacote sqlite3 compila
essas fontes locais. A origem e o SHA-256 do arquivo estão no README dessa pasta.
Não há download de binários SQLite durante `run`, `build-linux` ou `test`.
