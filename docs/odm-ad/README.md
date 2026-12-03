# Guia ODM Active Directory: visão geral

**Objetivo:** documentar a migração de estações de trabalho com o Quest On Demand Migration for Active Directory: tirar a estação do domínio antigo, colocar no novo e refazer as permissões locais (ReACL), sem o usuário perder o perfil.

**Status no lab:** ⬜ Planejado. Este guia vai sendo preenchido conforme a fase avança.

---

## O que é

O ODM Active Directory migra objetos do AD e, principalmente, **dispositivos**. Um agente instalado em cada estação recebe as tarefas do portal: refazer as permissões de arquivos, perfis e serviços para as contas novas (ReACL) e trocar o domínio da máquina na hora do corte.

Ele entra por último num projeto: a estação só muda de domínio quando o usuário já tem conta, senha e dados no destino. A ordem completa está no [guia geral](../00-guia-geral-migracao-t2t.md#2-os-produtos-do-quest-on-demand-e-a-ordem-entre-eles).

## O que está planejado

| # | Etapa | Status |
|---|---|---|
| 1 | Criar uma VM Windows 10 ou 11 com um usuário que tenha perfil e arquivos locais. Decisão pendente: o domínio de partida. Seguindo a direção do SID History do lab (`acme.lab` → `nexus.lab`), a estação começa na Acme | ⬜ |
| 2 | Instalar o agente de dispositivo e ver a estação aparecer no portal | ⬜ |
| 3 | ReACL: refazer as permissões do perfil e dos arquivos para a conta da `nexus.lab` | ⬜ |
| 4 | Corte: trocar a estação de domínio e testar o login com a conta nova | ⬜ |
| 5 | Pós-corte: perfil preservado, acesso às pastas e o que precisou ser refeito à mão | ⬜ |

Ver também: [Directory Sync](../directory-sync/) (as contas com SID History que esta fase usa) · [Documentação do lab](../README.md)
