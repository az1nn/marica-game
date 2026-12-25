# V1 — integração funcional candidata (2026-12-25)

Base reconciliada: master 42a9e26df571b0d6dc19d3ad36110709955167e4.
Branch exclusiva `siga/v1-integrated-implementation-20261225`. As 13 PRs de origem
permanecem intactas; seus 8 tips superiores foram integrados sem sobrescrever claims.
Todos os resultados devem ser reexecutados no SHA do PR; este documento não
declara check remoto, homologação física, aceite artístico ou merge.

| Spec | Entrega candidata / lacuna |
| --- | --- |
| 001 | Pet composto original, reprodução simples F/M, ancestralidade de 2 gerações, sucessão de dois descendentes, cuidado e relógio; saturação genética #86 continua decisão de design. |
| 003 | Regressão Godot integral, mutação de harvest, browser input/reload, matriz de estados, mapa de ownership e proveniência. Jest e automação Roblox são referência de port futuro; Graphify ainda não avaliado. |
| 004 | Jogo jogável: fundador, três espécies, plantio/colheita/alimento, expansão, berçário/reserva, moedas/reputação, mercado/vet, save V2. Ranking offline; provider e serviço online abertos. |
| 005 | Protótipos V2 herdados, cena adaptativa e estágios de plantas; placeholders de desenho para espécies/estrutura/cultivo, não aprovação artística. |
| 006/007 | Skills e routing preservados, validação repetida. |
| 008 | Diagnósticos QA preservados; touch/mouse legado e teste jogável complementar. Hosting autenticado + teste humano permanecem separados. |
| 009 | Matriz incorporada ao QA; WD-CH/WD-FF/WA-CH/WA-FF ainda NOT_RUN para homologação manual. |
| 010 | Cadeia consolidada em candidata, claims preservados. Certificação/merge dependem de gates independentes. |

## Limites explícitos / decisões provisórias

- Godot 4.7.2-stable (checksum registrado), WebGL 2, export Web sem threads.
- Vida padrão 21 dias, faixa de metadados 14–28; somente ativos envelhecem;
  nursery/reserve pausam o relógio biológico, evitando cascata offline infinita.
  Balanceamento de preços, crescimento e cuidado são candidatos; validar DESIGN.
- V1 save migra para arquivo V2 separado sem sobrescrever histórico. Migração
  V1 não inventa reprodução de dois pais que não possua metadados suficientes:
  fail closed. Clock local não é autoridade de segurança online.
- Founder soulbound não pode ser movido para reserva. Não existe marketplace
  V1. Pesca adiada (G485) para não bloquear o core.
- V2 modelo reserva pedigree e parentalidade cruzada na linhagem materna.
  Saturação genética mantém teto de 1 conforme G430: #86 não está resolvida.
- Backend público não provisionado; SPEC-011 proposta, sem autorização implícita
  de serviços pagos/identidade pública.
- Sem aprovação de fonte/redistribuição, o PNG V4 já existente na cadeia é usado
  apenas na candidata protegida. Não adicionamos cópias de arte aprovada de fora
  do repositório nem divulgamos artefato publicamente.
- A validação técnica não substitui a matriz manual 4/4 nem profiling físico,
  aprovação ARTIST/CENA/LENTE, homologação de direitos ou ratificação de release.

## Ownership / surface

| Owner | Componentes | Teste |
| --- | --- | --- |
| GODOT / ARCH | domain/farm_catalog, farm_state, breeding; application/farm_game | v1_farm_e2e_runner |
| ARCH | adapters/local/farm_save_v2, save_store | V1 fixture, V2 restart, falha after_temp, regressões G440–447 |
| CENA / GODOT | scenes/v1_farm, presentation/v1_farm, v1_farm_canvas | v1_web_smoke |
| QA | tools/qa/run_v1_regressions, v1_web_smoke, v1-integrated.yml | CI exact head, mutation |
| ARTIST / LENTE | V4 original + placeholders procedurais | captura e revisão, NÃO gate de aprovação |
| DESIGN | preços, tempo, slots, herança, ranking | decisão de balanceamento e issue #86 |

## Proveniência

V4 original: `game/assets/arch_probes/S01_A01_v4_original.png`; blob Git
da7806ebfcb051c8fd32ccdbad4760b7136f97dd; SHA256
b8089122d323de7dc7c235604f752ce2643990a867aceaead60409d700e2aa7e.
Herdado de #77; aceitação de conceito não significa licença final/export público.
Terreno, estruturas, cultivos e demais espécies renderizam geometria de código
original desta candidata, sem alegação de equivalência a conceitos aprovados.
Sem novas mídias externas. CI integrado publica apenas evidência textual, não
novas screenshots/exports de arte.

## Matriz LENTE (evidência técnica, não homologação)

| Estado | Setup/observação | Evidência automatizada |
| --- | --- | --- |
| Começo | founder + 80 Coins / fazenda vazia | web snapshot start |
| Cultivo | interação real tab Cultivos + Plantar | web snapshot planted |
| Retorno | galinha adotada + save persistido | web snapshot reloaded |
| Doença/terminal | relógio injetado, cuidado/saúde | runner deterministic |
| Geração 2 | sucessão e replay após reload | runner deterministic |
| Reprodução | parentesco, cooldown, dois pais congelados | runner deterministic |
| Fazenda densa/perfil físico | max 10 ativos; Android físico | NOT_RUN |

Captura web automatizada são dois perfis em Chromium com emulação de toque;
não conta como uma das quatro células manuais. Capturas dos estados terminal
e G2 ainda faltam para LENTE. O layout atual é funcional, não pipeline final
de pixel art; proporções, animações e leitura visual requerem revisão.

## Runbook

```bash
godot --headless --editor --path game --import --quit
GODOT=godot tools/qa/run_v1_regressions.sh
mkdir -p build/v1
godot --headless --path game --export-release Web "$(pwd)/build/v1/index.html"
python tools/qa/v1_web_smoke.py --web-dir build/v1 --output /tmp/v1-proof --head-sha "$(git rev-parse HEAD)"
```

Para verificação CI: workflow Marica V1 integrated candidate roda no head
exato e produz manifesto com hashes, logs de regressão e mutação. Não usar
manifestações emulados como aprovação humana. Vercel --playable apenas na
branch candidata com proteção existente; produção master não foi alterada.

## First published evidence and correction

PR #144 at `ebb5c32525a3d4593ddb8dc0a9cda56ef27ed7f9`: exact checkout
local full regressions PASS and Web smoke PASS (2 real engine browser profiles
with plant/adopt/reload, touch emulated in portrait). Vercel READY and export
marker at that exact SHA; protected endpoint not independently boot-tested.
Godot CI first run 51854791493 failed G415 because three new files used tabs
instead of game/.gdformatrc's 4 spaces. Corrected by formatting from game;
all 73 scripts pass formatter/lint locally; no gate relaxed and no runtime
semantic change. The corrected candidate requires its own exact-head CI.
