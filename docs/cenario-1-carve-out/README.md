# Cenário 1: Carve-out (Acme → Nexus)

A Nexus fazia parte do grupo Acme e usava o tenant do grupo. Neste cenário ela sai e ganha um tenant próprio. O passo a passo da identidade (as duas florestas, os dois Entra Connect e o `immutableId` igual nos dois tenants) está no [README principal](../../README.md). Esta pasta reúne os guias de consulta de cada produto, com as opções de tela explicadas, o que foi escolhido no lab e por quê.

| Guia | O que cobre |
|---|---|
| [Ambientes do Directory Sync](guia-ambientes-directory-sync.md) | Configurações de cada ambiente: escopo de OUs, filtros, senhas e descoberta |
| [Template do Directory Sync](guia-template-directory-sync.md) | Opções do template `Local to Local SID History Sync` |
| [Workflow do Directory Sync](guia-workflow-directory-sync.md) | Etapas do workflow, Test Mode e a migração com SID History |
| [ODM M365: contas e conteúdo](guia-odm-m365.md) | Discovery, Match, rótulos, e-mail, OneDrive e Teams |
| [ODM M365: Power Platform](guia-odm-power-platform.md) | Do consentimento ao cutover, com a investigação do erro BAP e os alertas de pós-migração |

Os prints ficam em [`img/`](img/). Domínios de tenant, e-mails e IDs foram borrados; os nomes de empresas e pessoas são fictícios.
