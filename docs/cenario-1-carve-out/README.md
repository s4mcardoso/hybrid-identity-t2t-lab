# Cenário 1: Carve-out (Acme → Nexus)

A Nexus fazia parte do grupo Acme e usava o tenant do grupo. Neste cenário ela sai e ganha um tenant próprio. O passo a passo da identidade (as duas florestas, os dois Entra Connect e o `immutableId` igual nos dois tenants) está no [README principal](../../README.md). Os conceitos gerais (fases, estratégias e glossário) estão no [guia geral da migração](../00-guia-geral-migracao-t2t.md). Esta pasta reúne os guias de consulta de cada produto, com as opções de tela explicadas, o que foi escolhido no lab e por quê.

| Produto | Guia | O que cobre |
|---|---|---|
| **Entra Connect** | [Regras de sincronização e X500](guia-entra-connect-regras.md) | Como o Entra Connect funciona por dentro, as regras de UPN e e-mail do lab, `NULL` x `AuthoritativeNull` e o X500 das caixas migradas |
| **Directory Sync** | [Ambientes](guia-directory-sync-ambientes.md) | Configurações de cada ambiente: escopo de OUs, filtros, senhas e descoberta |
| | [Template](guia-directory-sync-template.md) | Opções do template `Local to Local SID History Sync` |
| | [Workflow](guia-directory-sync-workflow.md) | Etapas do workflow, Test Mode e a migração com SID History |
| **ODM M365** | [Visão geral](guia-odm-m365.md) | O que vale para todos os módulos: ordem do trabalho, tenants, aba Tasks e validação. Liga os guias abaixo |
| | [Contas](guia-odm-m365-contas.md) | Discovery, Match e Map from File |
| | [Rótulos](guia-odm-m365-rotulos.md) | Rótulos de confidencialidade com criptografia, antes do conteúdo |
| | [E-mail](guia-odm-m365-email.md) | O assistente Migrate Mail tela por tela, pré-carga, deltas e encaminhamento |
| | [Teams e grupos](guia-odm-m365-teams-grupos.md) | Teams, grupos do M365 e de segurança: Provision e Migrate |
| | [Power Platform](guia-odm-m365-power-platform.md) | Do consentimento ao cutover, com a investigação do erro BAP e os alertas de pós-migração |
| | OneDrive e SharePoint | Em breve |

Os prints ficam em [`img/`](img/). Domínios de tenant, e-mails e IDs foram borrados; os nomes de empresas e pessoas são fictícios.
