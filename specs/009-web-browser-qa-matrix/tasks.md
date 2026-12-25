# SPEC-009 — Roadmap verificável

- [x] **Q900** Registrar intenção aprovada do usuário e bootstrap do Spec Kit para matriz web 2 × 2, sob claim exclusivo de governança.
- [x] **Q901** Atualizar a constituição: 4 células obrigatórias (desktop Chrome/Firefox + Android Chrome/Firefox), evidência exata, versionamento e amendment log.
- [x] **Q902** Verificar diff/ausência de overlap com QA-002/hosting/arte, criar PR documental e checar CI exact-head quando disponível; handoff sem merge.
- [x] **Q903** Incorporar a matriz nos documentos vivos de SPEC-008/QA sob claim próprio, **somente após** integração/autorização; nenhuma escrita na branch fechada PR #139.
- [ ] **Q904** Registrar 4 resultados manuais reais contra build web verificável (WD-CH, WD-FF, WA-CH, WA-FF); `4/4 PASS` é obrigatório para homologação web.

**Observação preservada (2026-10-18):** Windows desktop browser — zoom in/out, clique no personagem e na fazenda OK; navegador **não informado**. Nenhuma célula nomeada recebe PASS por inferência.

**Q902 technical evidence (PR #141):** exact-head `4c52f5ac8ccc073c27849ee4995cc14f4dbe2491`: 16 GitHub Actions, **15 SUCCESS + 1 optional SKIPPED**, zero failures; file diff compared to `master` includes only constitution, SPEC-009 triptych and `.siga` claim. Final closeout commit must rerun exact-head checks. No merge.

Integração Q903 no ramo SIGA candidato: adendos em docs/qa/QA-001-WEB-PREVIEW.md e QA-002-TOUCH-TEST.md; PR #139 preservado. Q904 ainda NOT_RUN.
