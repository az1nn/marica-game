# SPEC-011 — Ranking opcional (proposta, ainda não ratificada)

G490/G491/G493–G498 de SPEC-004. O jogo deve funcionar integralmente offline.
Ranking é uma extensão posterior, sem exigir conta, rede ou alteração de save V2.

- Score candidato: pontos monotônicos por evento válido de sucessão e progresso
  genético, mais diversidade sustentável; pesos, limites e períodos versionados
  antes de ativação. Não publicar pontuação ou identidade sem consentimento.
- Identidade pública: apelido escolhido e identificador opaco; nunca e-mail, nome
  real, dispositivo, endereço, save completo ou identificadores familiares.
  Opt-in, saída, exclusão e moderação; leaderboard somente leitura ao visitante.
- Evidência: cliente offline não constitui autoridade sobre eventos. Um save local
  adulterado não pode virar score competitivo só por enviar hash ou checksum.
  Cenário verificável requer protocolo server-authoritative/validação de replay,
  identidade autenticada, nonce idempotente, limites por conta e janela de tempo.
- Provider/ADR: decisão ainda aberta; avaliar custo, privacidade, disponibilidade,
  persistência transacional e prevenção de abuso. Nenhuma credencial ou endpoint
  real é configurado nesta candidata.
- Fallback: LeaderboardPort com OfflineNullAdapter; rejeita todo envio, não
  simula ranking ou grava pontuação pública.

## Aceitação antes de ativação

1. Fórmula e versionamento aprovados; score calculado no servidor.
2. Opt-in e minimização verificados; exclusão e moderação comprovadas.
3. Payload, replay, falsificação, limites, concorrência, paginação e isolamento
   exercitados com testes independentes de abuso.
4. Ranking read model acessível, com sem rede/erro/paginação claramente visíveis.
5. O core permanece jogável com rede indisponível. Nenhum preço/score fictício
   apresentado como serviço ativo.

Status: port offline implementado; fórmula final, ADR, serviço e ranking online
não implementados/ativados. Não confundir rejeição local com proteção server-side.
