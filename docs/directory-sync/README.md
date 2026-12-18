# Guia Directory Sync: visão geral

**Directory Sync:** **Visão geral** · [Agente](agente.md) · [Ambientes](ambientes.md) · [Template](template.md) · [Workflow](workflow.md) · [Senha (PPS)](senha-pps.md) · [Senha (Modern)](senha-modern.md)

**Objetivo:** reunir os guias do Quest On Demand Migration Directory Sync usados no laboratório e mostrar a ordem em que cada parte entra.

**Pré-requisitos:** um agente do Directory Sync em cada floresta, conectado ao Quest On Demand (instalação no guia do [Agente](agente.md)), e os pré-requisitos de SID History quando ele for usado ([Fase 9](../../README.md#fase-9-pré-requisitos-do-sid-history)).

---

## O que é

O Directory Sync sincroniza objetos (usuários, grupos e contatos) entre ambientes: AD local para AD local, AD local para nuvem ou nuvem para nuvem. Também grava SID History e sincroniza senhas. Quando um dos lados é AD local, ele precisa de um agente instalado num servidor membro daquele domínio.

No lab, quem cria as contas da Nexus no Tenant B é o Entra Connect. O Directory Sync entra para o que o Entra Connect não faz: levar um usuário da floresta `acme.lab` para a `nexus.lab` com o SID antigo e, depois, sincronizar senhas.

## A ordem de montagem

```mermaid
flowchart LR
    Z["Agente<br/>um por floresta,<br/>registrado no portal"] --> A["Ambientes<br/>um por floresta,<br/>com escopo e filtros"] --> B["Template<br/>o que sincronizar<br/>e como casar"] --> C["Workflow<br/>etapas, Test Mode<br/>e execução"] --> D["Senha (PPS)<br/>filtro, serviço<br/>e LDAPS"] --> E["Senha (Modern)<br/>filtro nos dois DCs<br/>e agentes"]
    classDef ok fill:#EAF3DE,stroke:#3B6D11,color:#27500A
    class Z,A,B,C,D,E ok
```

| # | Guia | O que cobre | Status no lab |
|---|---|---|---|
| 0 | [Agente](agente.md) | Requisitos, conta de serviço, telas do instalador, conferência, boas práticas e problemas comuns | ✅ |
| 1 | [Ambientes](ambientes.md) | As abas de configuração de cada ambiente: escopo de OUs, filtros, senhas e descoberta | ✅ |
| 2 | [Template](template.md) | As opções do template `Local to Local SID History Sync` | ✅ |
| 3 | [Workflow](workflow.md) | As etapas do workflow, as execuções em Test Mode e a migração com SID History | ✅ |
| 4 | [Senha (PPS)](senha-pps.md) | Arquitetura do Password Propagation Service, montagem e a investigação da senha que não chegava | ✅ |
| 5 | [Senha (Modern)](senha-modern.md) | Conceitos (PPS x Modern, caixa Allow, filtro LDAP, eventos 1502/1503, RC4, DLL e API), remoção do PPS, filtro no DC01 e no DC02, ordem do portal e teste | ✅ |

O resultado da migração com SID History (o usuário da Nexus abrindo a pasta da Acme sem nenhuma mudança de permissão) está na [Fase 10 do README](../../README.md#fase-10-migração-do-testeacme1-com-sid-history).

---

**Directory Sync:** **Visão geral** · [Agente](agente.md) · [Ambientes](ambientes.md) · [Template](template.md) · [Workflow](workflow.md) · [Senha (PPS)](senha-pps.md) · [Senha (Modern)](senha-modern.md)
