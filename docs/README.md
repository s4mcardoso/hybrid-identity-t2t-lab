# Documentação do laboratório

Guias de consulta do laboratório de migração tenant-to-tenant. Cada guia explica as opções de cada tela, o que foi escolhido no lab e por quê. O passo a passo da montagem (as duas florestas, os dois Entra Connect e o `immutableId` igual nos dois tenants), com os problemas resolvidos, está no [README principal](../README.md).

## Comece por aqui

[**Guia geral: como funciona uma migração tenant-to-tenant**](00-guia-geral-migracao-t2t.md): o que muda de lugar, a ordem dos produtos da Quest, as fases do projeto (pré-carga, deltas, corte, hypercare), big bang x ondas e um glossário.

## Estudo

[**Anotações de estudo**](estudo/): o lab explicado parte por parte, com analogias, erros de cliente real e perguntas para revisar.

## Guias por produto

Na ordem em que entram no projeto:

| # | Produto | Para que serve | Status no lab | Guias |
|---|---|---|---|---|
| 1 | [**Entra Connect**](entra-connect/regras-e-x500.md) | Leva as contas do AD local para cada tenant e mantém o `immutableId` igual nos dois | ✅ Concluído | [Regras de sincronização e X500](entra-connect/regras-e-x500.md) |
| 2 | [**Directory Sync**](directory-sync/) | Sincroniza objetos entre os ambientes, com SID History e sincronização de senha | ✅ Concluído (senha com Modern; PPS testado e removido) | [Agente](directory-sync/agente.md) · [Ambientes](directory-sync/ambientes.md) · [Template](directory-sync/template.md) · [Workflow](directory-sync/workflow.md) · [Senha (PPS)](directory-sync/senha-pps.md) · [Senha (Modern)](directory-sync/senha-modern.md) |
| 3 | [**ODM M365**](odm-m365/) | Casa as contas e migra o conteúdo: e-mail, OneDrive, Teams, SharePoint e Power Platform | 🟧 Em andamento | [Contas](odm-m365/contas.md) · [Rótulos](odm-m365/rotulos.md) · [E-mail](odm-m365/email.md) · [Grupos e objetos](odm-m365/grupos-e-objetos.md) · [Teams e grupos](odm-m365/teams-grupos.md) · [Power Platform](odm-m365/power-platform.md) |
| 4 | [**ODM Active Directory**](odm-ad/) | Muda as estações de domínio e refaz as permissões (ReACL) | ⬜ Planejado | Em breve |

```
docs/
├── 00-guia-geral-migracao-t2t.md   conceitos, fases e glossário
├── entra-connect/                  regras de sincronização e X500
├── directory-sync/                 agente, ambientes, template, workflow (SID History) e senha (PPS e Modern)
├── odm-m365/                       um guia por módulo, com visão geral no README
├── odm-ad/                         estações e ReACL (planejado)
├── purview/                        conceitos do Purview e impacto na migração
├── estudo/                         anotações de revisão, uma parte por vez
└── img/                            prints de todos os guias
```

## Guias de apoio

[**Microsoft Purview para quem migra**](purview/): o que é o Purview, por que ele existe mesmo com as permissões do SharePoint, rótulo x política de publicação, um exemplo de empresa e o impacto na migração.

## Cenários

Os guias são por produto porque as telas são as mesmas em qualquer projeto; o que muda entre os cenários são as escolhas. Cada guia registra as escolhas do cenário 1 e, quando o cenário 2 for montado, ganha as diferenças.

| Cenário | O que simula | Status |
|---|---|---|
| 1. Carve-out (Acme → Nexus) | A Nexus sai do grupo e ganha um tenant próprio | 🟧 Em andamento |
| 2. Fusão (Nexus → Acme) | As duas empresas passam a usar um tenant só | ⬜ Planejado |

Os prints ficam em [`img/`](img/). Domínios de tenant, e-mails e IDs foram borrados; os nomes de empresas e pessoas são fictícios.
