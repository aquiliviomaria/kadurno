# Regras de negócio

## Implementadas nesta entrega

- Primeiro utilizador é ADMIN; username normalizado e único; senha opcional.
- Configuração inicial cria negócio, local, dispositivo, administrador e auditoria
  atomicamente. Uma falha de auditoria reverte as outras escritas.
- Gestão de utilizadores exclusiva do ADMIN. O administrador não pode desactivar
  nem retirar o seu próprio perfil. O ADMIN pode definir ou remover senhas. Credenciais nunca entram na auditoria; alterações do modo de acesso são registadas.
- Perfis MANAGER/SELLER não recebem poderes administrativos implícitos.
  Permissões adicionais incluem locais, produtos, stock, finanças, avicultura, relatórios, auditoria e definições. Vendedores podem registar vendas. Gestão de utilizadores
  não é delegável. Permissões são verificadas no serviço em cada alteração.
- Deve permanecer pelo menos um estabelecimento activo. Desactivar preserva dados.
- Pelo menos um módulo seleccionado. Moedas iniciais: MZN, USD, ZAR e EUR.
- Valores monetários em centésimos inteiros; intermediários BigInt; limite explícito
  de 9 000 000 000 000 centésimos para evitar overflow silencioso.
- Margem sobre venda: custo / (1 − margem), com margem abaixo de 100%.
- Acréscimo: custo × (1 + acréscimo).
- Arredondamento aplicado uma única vez ao valor racional exacto: centésimo,
  inteiro próximo/acima/abaixo, múltiplo de 5 ou 10. Empates arredondam para cima.
- Preço manual mantém o valor introduzido. A calculadora não grava produtos.
- Resultado bruto unitário não é lucro líquido.
- Cadastro de produtos é partilhado pelo negócio. Consulta disponível a utilizadores
  autenticados com módulo comercial ou avícola activo; alterações e histórico de custos/preços
  exigem a permissão de gerir produtos.
- Códigos internos normalizados para maiúsculas e códigos de barras são únicos
  por negócio, inclusive para produtos inactivos. Categorias reutilizadas sem
  distinguir maiúsculas/minúsculas. Campos vazios não criam identificadores.
- Alterar custo ou preço exige motivo. Alteração, histórico e auditoria são
  transaccionais. A revisão impede sobrescrever silenciosamente uma edição anterior.
- Desactivar não apaga o produto. A moeda fica bloqueada após criar produtos para
  não reinterpretar valores financeiros existentes.
- Stock separado por estabelecimento, em milésimos da unidade do produto.
  Compras convertem embalagens em unidades de venda; saídas consomem lotes FEFO.
  Lotes expirados não podem ser vendidos; perdas e contagens podem retirá-los.

## Regras de operações implementadas

Vendas a crédito criam contas a receber; pagamentos não duplicam vendas; compra
não é integralmente custo de vendas; CMV acompanha a venda; troco não é receita;
levantamentos pessoais não são despesas; devoluções mantêm a venda original;
stock depende de movimentos transaccionais, separados por estabelecimento;
as operações são auditadas e a reposição é integral, sem combinação de conflitos.

A calculadora aceita até duas casas decimais e não aceita separadores de milhares.
Quantidades aceitam até três casas decimais; produtos discretos vendem-se por unidades inteiras.

Os custos de pintos, ração e medicamentos permanecem no valor das aves existentes.
A venda reconhece o custo proporcional; mortes repartem o custo pelas aves
restantes e reconhecem perda quando não sobra nenhuma. A contagem física deve
coincidir com entradas menos mortes/saídas antes de vender. Fechar um lote exige
saldo de zero aves. Não são fornecidas doses veterinárias automáticas.

Xitiques e entradas/retiradas do proprietário alteram caixa sem criar receita
ou despesa operacional. O caixa físico exclui M-Pesa/e-Mola/transferência.
As dívidas têm pessoa obrigatória, contacto e data opcionais.
