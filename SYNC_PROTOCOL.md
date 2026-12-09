# Transferência P2P e plano de sincronização

## Implementado: cópia integral v1

O administrador gera uma cópia AES-GCM. O QR contém endereço privado IPv4,
porta temporária, token HTTP, chave independente e validade de cinco minutos.
O remetente aprova o pedido; o receptor verifica a cifra e confirma a reposição.
Uma transacção substitui o estado completo, com cópia preventiva do destino
quando já existe negócio. A origem é mantida. Não é preciso Internet; ambos
os dispositivos precisam de alcançar a mesma rede/hotspot local.

Não há mistura de estados, fila incremental ou indicação de sincronização
contínua. As alterações posteriores ficam em cada aparelho até nova cópia.

## Planeado: sincronização incremental

O UUID local e as referências de auditoria são a preparação inicial. Antes de
transportar dados, implementar identidade criptográfica e autorização por dispositivo.

Envelope previsto: event_id, business_id, device_id, user_id, entity_type,
entity_id, operation, payload, created_at, schema_version, assinatura, sequência
causal e estado local. Credenciais e segredos exigem um protocolo próprio; não
copiar hashes ou toda a base indiscriminadamente para vendedores.

Aplicar recepção idempotente na mesma transacção que os movimentos de negócio;
validar assinatura, permissões, versão e referências. Não resolver conflitos
financeiros apenas com o relógio. Duas vendas offline do último item preservam
ambas as vendas e abrem um conflito visível de stock.

QRs devem usar sessão temporária, expiração, confirmação administrativa e uso
único. WebRTC pode necessitar sinalização e TURN. Não prometer ligação directa
universal. Transferência integral e backup são fluxos diferentes de sincronização.
