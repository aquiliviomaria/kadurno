# Segurança — estado desta entrega

- PBKDF2-HMAC-SHA256, 600 000 iterações, salt aleatório individual de 128 bits,
  saída de 256 bits, formato versionado. Derivação em isolate; comparação de bytes
  sem retorno antecipado. Senhas opcionais; quando definidas, de 8 a 128 caracteres, nunca texto simples.
- Hashes na base local; UUID do dispositivo em Flutter Secure Storage. Falha ao
  abrir o armazenamento seguro impede arranque, sem fallback para texto simples.
- Sessão apenas em memória. Seleccionar perfil após arranque; exigir senha apenas quando definida; voltar à selecção em segundo plano
  e após 1/5/10/15 minutos de inactividade. Cronómetro monotónico para inactividade.
- Cinco falhas de senha bloqueiam a conta durante um minuto. Contadores e prazo
  persistem na base. Operações de autenticação serializadas para impedir corridas.
- Bloqueio durante verificação de senha cancela a abertura da sessão.
- Rotas protegidas e permissões verificadas novamente no serviço antes de escrever.
- Auditoria append-only por triggers. Valores anteriores/novos nas alterações;
  credenciais nunca são registadas. Apenas utilizadores autorizados consultam.
- Backup automático Android desactivado para evitar restaurar identidade segura
  e base de forma incoerente. Cópia explícita cifrada implementada na versão 0.2, descrita abaixo.

## Limites conhecidos

SQLite não é cifrado; triggers não protegem contra quem altera directamente o
ficheiro com acesso ao sistema. Não há resistência garantida contra dispositivo
rooted, relógio manipulado ou reinstalação. O bloqueio de tentativas usa hora UTC
local; não há fonte de tempo de confiança offline. UUID não é identidade
criptográfica P2P. Não existe recuperação de senha do único administrador.
Desinstalar pode apagar os dados locais: exportação/recuperação deve ser entregue
antes de uso real. Não há backup seguro, revogação remota, auditoria assinada nem
verificação de integridade entre dispositivos nesta etapa.

Rever estes limites e validar em hardware Android antes da publicação. Não
apresentar esta versão como certificada, inviolável ou pronta para produção.

## Perfis sem senha

Um `password_hash` vazio representa explicitamente um perfil sem senha; não é um hash de uma senha vazia. Hashes existentes são preservados. Só o ADMIN pode alterar esta opção. O login continua a verificar o estado activo e a registar o utilizador e o método de entrada.
Sem senha, qualquer pessoa com acesso ao dispositivo pode escolher esse perfil, incluindo um perfil ADMIN sem senha. Os registos identificam o perfil escolhido, mas não comprovam quem o utilizou.

## Cópias e transferência implementadas na versão 0.2

Cópia portátil: AES-256-GCM, salt aleatório de 16 bytes, nonce aleatório de 12 bytes,
PBKDF2-HMAC-SHA256 com 600.000 iterações; trabalho criptográfico num isolate.
A autenticação GCM rejeita senha errada ou ficheiro alterado. Limite de envelope
64 MiB. O ficheiro contém hashes de acesso e fotografias, sempre dentro da cifra.

Apenas ADMIN exporta ou substitui um negócio existente. Aparelhos sem negócio
podem restaurar uma cópia cuja senha conheçam. Para substituir, a interface exige
confirmação escrita e gravação de cópia cifrada preventiva. A senha da cópia não
é a senha obrigatória de acesso: o perfil pode continuar sem senha.

P2P v1: HTTP na rede privada transporta somente o envelope cifrado. O QR contém
endereço privado, porta, token de autorização e segredo de cifragem independentes.
O segredo de cifragem não vai no pedido HTTP. Não divulgar o QR: quem o tiver
poderá pedir a cópia durante cinco minutos, sujeito à aprovação na origem.
O remetente aprova o endereço solicitante; o receptor confirma a reposição.
Sem redirects, limite de tamanho/tempo, envio único, encerramento ao bloquear
ou sair do ecrã. Metadados de tráfego/endereço não são ocultados por TLS.

O app Android permite HTTP para esta ligação local cifrada na camada de aplicação;
o receptor rejeita domínios/endereço público e não segue redireccionamentos.
A abertura explícita do selector de ficheiros/câmara suspende temporariamente o
bloqueio por background para que a operação iniciada possa regressar ao formulário.
