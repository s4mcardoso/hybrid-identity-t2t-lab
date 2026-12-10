# Guia ODM M365: Rótulos de confidencialidade

**ODM M365:** [Visão geral](README.md) · [Contas](contas.md) · **Rótulos** · [E-mail](email.md) · [Grupos e objetos](grupos-e-objetos.md) · [Teams e grupos](teams-grupos.md) · [Power Platform](power-platform.md) · [OneDrive](onedrive.md) · SharePoint *(em breve)*

**Objetivo:** garantir que o conteúdo protegido por rótulos com criptografia continue abrindo no destino depois que a origem for desligada.

**Pré-requisitos:** contas casadas ([Contas](contas.md)), acesso ao Microsoft Purview nos dois tenants e os consentimentos de rótulos (Read e Write) dados no Quest On Demand.

---

## 1. Rótulos de confidencialidade: antes de migrar conteúdo

> [!IMPORTANT]
> **Resolva os rótulos antes da pré-carga.** Um e-mail ou arquivo protegido por rótulo com criptografia fica amarrado ao tenant de origem. Ele migra, mas deixa de abrir quando a origem é desligada. Depois que o conteúdo já migrou sem o tratamento de rótulos, corrigir dá muito mais trabalho.

### Por que vem primeiro

O rótulo (sensitivity label) é uma etiqueta do Microsoft Purview, como "Confidencial". Alguns só marcam o conteúdo; outros também **criptografam**, e a criptografia usa as chaves do tenant de origem. O ODM consegue tirar a proteção na leitura e aplicar de novo no destino com o rótulo equivalente, mas só se os rótulos estiverem descobertos e casados **antes** de a migração copiar o conteúdo.

> [!TIP]
> Se a dúvida é por que usar rótulo se o SharePoint já tem permissões, ou o que cada opção de permissão do rótulo significa, veja o [guia do Purview](../purview/README.md).

### A pergunta do levantamento

Antes de qualquer migração de conteúdo:

| Pergunta | Onde conferir |
|---|---|
| A origem tem rótulos publicados? | Purview da origem: **Information Protection > Sensitivity labels** |
| Algum rótulo criptografa? | No rótulo, a parte de **encryption / access control** |
| Existe conteúdo com esses rótulos? | Purview: **Data explorer** ou **Content explorer** |
| O destino já tem rótulos? Com quais nomes? | Purview do destino |

Se a origem não usa rótulos com criptografia, registre que verificou e siga sem o fluxo. Se usa, o fluxo entra no plano.

### O fluxo, na ordem

1. **Consentimentos no Quest On Demand:**

   | Consentimento | Tenant |
   |---|---|
   | AIP protected content migration - **Read** | **Origem** (só pode ser usado nela) |
   | AIP protected content migration - **Write** | **Destino** (só pode ser usado nele) |

2. **Criar os rótulos no destino e publicar.** A definição do rótulo não migra, só o conteúdo rotulado. O cliente decide se o destino terá os mesmos rótulos ou uma estrutura nova. Publicar numa política é obrigatório para o rótulo valer.
3. **Descobrir** (Discover All) na área **Sensitivity Labels** do projeto. O ODM lista os rótulos com o caminho completo; a barra `\` mostra a hierarquia de rótulo e sub-rótulo.
4. **Casar** (Match) cada rótulo da origem com o do destino, por seleção ou por arquivo.
5. Só então migrar o conteúdo com a opção de rótulos marcada: **Process emails and calendar items sensitivity labels** no e-mail, e a opção equivalente no OneDrive, no SharePoint e no Teams.

![Rótulos descobertos na origem](../img/68-labels-descobertos.png)

### Match Selected ou Match from File (rótulos)

| Opção | Como funciona | Quando usar |
|---|---|---|
| **Match Selected** | Seleciona os rótulos da origem e escolhe o par no destino na tela | Poucos rótulos com equivalência óbvia, testes, lab |
| **Match from File** | Importa um CSV com os pares origem e destino | Quando o time de segurança do cliente define a tabela de equivalência, ou quando são muitos rótulos e sub-rótulos |

**Qual vou usar mais:** em cliente, o **Match from File**. A equivalência entre rótulos é uma decisão de segurança e compliance, não do migrador: o cliente aprova a tabela, ela fica como evidência no projeto, e o mesmo arquivo serve para refazer o Match se algo for desfeito. O **Match Selected** fica para empresas com poucos rótulos e nomes iguais nos dois lados, e para testes.

O botão **Match Selected** só fica ativo com pelo menos um rótulo marcado na lista.

No lab, a descoberta achou 3 rótulos ativos na origem: *Confidential - Finance*, *Highly Confidential* e *Project - Falcon*. A coluna Target Label fica vazia até o Match.

### Dicas e cuidados

- **Publicação demora.** Rótulo novo leva de minutos a horas para aparecer no Outlook e no OneDrive dos usuários. Crie e publique no destino logo no começo do projeto.
- **Casar pelo sentido, não só pelo nome.** "Confidencial" na origem pode corresponder a "Restrito" no destino. Quem define o par é o time de segurança do cliente, e a decisão fica registrada.
- **Rótulo sem par no destino** precisa de decisão: criar um equivalente ou aceitar migrar sem rótulo, com o cliente de acordo.
- **Arquivo protegido por senha** não passa pelo tratamento de rótulos e migra como está, com o rótulo da origem.
- **Delta não pega mudança só de rótulo.** Se alguém só troca o rótulo de um item na origem, o incremental não leva esse item de novo.
- **Origem só lê, destino escreve.** Por isso Read na origem e Write no destino. É o mesmo padrão dos outros consentimentos (Minimal na origem, Full no destino).
- **Teste com conteúdo de verdade.** Crie na origem um e-mail e um arquivo com um rótulo que criptografa, migre e abra no destino com o usuário migrado. Só a abertura no destino prova que o fluxo funcionou.

### Padrão que uso

1. No levantamento, a pergunta "vocês usam rótulos do Purview com criptografia?" entra no checklist.
2. Se sim: consentimentos Read e Write, rótulos criados e publicados no destino, descoberta e Match, tudo **antes da pré-carga**.
3. Teste com um e-mail e um arquivo protegidos antes da primeira onda.
4. Em todas as tarefas de conteúdo, a opção de rótulos marcada.

---

**ODM M365:** [Visão geral](README.md) · [Contas](contas.md) · **Rótulos** · [E-mail](email.md) · [Grupos e objetos](grupos-e-objetos.md) · [Teams e grupos](teams-grupos.md) · [Power Platform](power-platform.md) · [OneDrive](onedrive.md) · SharePoint *(em breve)*
