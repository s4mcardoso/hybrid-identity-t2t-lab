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
| **Match Selected** | Seleciona os rótulos da origem e o ODM procura no destino um rótulo com o **mesmo caminho** (*Match by path attribute*). Não há tela para escolher o par | Rótulos com o mesmo nome e a mesma hierarquia nos dois lados, testes, lab |
| **Match from File** | Importa um CSV com os pares origem e destino | Quando o time de segurança do cliente define a tabela de equivalência, ou quando são muitos rótulos e sub-rótulos |

**Qual vou usar mais:** em cliente, o **Match from File**. A equivalência entre rótulos é uma decisão de segurança e compliance, não do migrador: o cliente aprova a tabela, ela fica como evidência no projeto, e o mesmo arquivo serve para refazer o Match se algo for desfeito. O **Match Selected** fica para empresas com poucos rótulos e nomes iguais nos dois lados, e para testes.

O botão **Match Selected** só fica ativo com pelo menos um rótulo marcado na lista.

No lab, a primeira descoberta achou 3 rótulos ativos na origem: *Confidential - Finance*, *Highly Confidential* e *Project - Falcon*. A coluna Target Label fica vazia até o Match. O quarto rótulo, o que criptografa, só apareceu depois ([seção 2](#2-no-lab-do-match-à-prova-no-destino)).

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

## 2. No lab: do Match à prova no destino

**Status:** ✅ Concluído em 29/12/2026. Um arquivo e um e-mail com o rótulo *Lab - Criptografado* migraram, abriram no destino e continuaram protegidos.

### Objetivo

Provar, com um rótulo que criptografa de verdade, que o conteúdo migrado abre no destino **e continua protegido**. Só "abrir" não basta: um arquivo que perdeu a proteção no caminho também abre.

### Pré-requisitos

- O rótulo **Lab - Criptografado** criado e publicado nos dois tenants, com *Access control* ligado para toda a organização (configuração no [guia do Purview](../purview/README.md#6-como-o-lab-reproduz-o-exemplo)).
- Consentimentos AIP: **Read** na origem e **Write** no destino.
- Contas `teste.nexus1` e `teste.nexus2` casadas, com caixa e OneDrive nos dois lados.

> [!NOTE]
> Os outros três rótulos do lab (*Confidential - Finance*, *Highly Confidential* e *Project - Falcon*) estão com *Access control: None*. Eles migram, mas **não servem para este teste**, porque sem criptografia o arquivo abre de qualquer jeito.

### Passo a Passo

#### 2.1 Descobrir e casar

1. No projeto, abrir **Sensitivity Labels** e rodar **Discover All**. No lab, o *Lab - Criptografado* não veio na primeira tentativa (ver [Resolução de Problemas](#resolução-de-problemas)). Depois do conserto, a lista passou de 3 para 4 rótulos:

   ![Quatro rótulos, com o Lab - Criptografado como Discovered](../img/89-rotulos-quatro-descobertos.png)

2. Marcar só o *Lab - Criptografado* e clicar em **Match > Match Selected**.
3. Na tela **Matching**, escolher **Match by path attribute**; em **Schedule**, **Run now**; e ir até o **Finish**.
4. Esperar a tarefa terminar em **Tasks** e atualizar a lista. O status passa de *Discovered* para **Matched**, com o *Target Label* preenchido:

   ![Os quatro rótulos como Matched](../img/90-rotulos-matched.png)

> [!IMPORTANT]
> **O Match Selected não pergunta qual é o rótulo do destino.** Ele procura sozinho um rótulo com o **mesmo caminho** (nome e hierarquia), como `\Lab - Criptografado`. Se os nomes forem diferentes nos dois lados, o caminho é o **Match from File**.

#### 2.2 O teste com arquivo

1. **Criar um arquivo novo na origem.** No OneDrive do Teste Nexus 1, um documento do Word chamado `rotulo-teste-2812`, com o rótulo *Lab - Criptografado*. Arquivo novo porque o delta não leva um item que só trocou de rótulo.
2. **Provar que funciona antes de migrar.** Compartilhar com o Teste Nexus 2 da origem e abrir com ele. Se falhar aqui, o problema não é da migração.
3. **Migrar.** Em **OneDrive**, marcar só o Teste Nexus 1 e rodar **Migrate OneDrive** com:

   | Tela | Escolha |
   |---|---|
   | Attribute Options | *Matching target account* e *Update permissions for migrated content* |
   | **Sensitivity Labels** | **Process document sensitivity labels**, com **Match and apply corresponding labels** |

4. **Abrir no destino** com o Teste Nexus 1 e conferir o **escudo** ao lado do nome do arquivo:

   ![Arquivo aberto no destino com o escudo e o rótulo Lab - Criptografado](../img/91-rotulo-arquivo-destino.png)

5. **Abrir com o Teste Nexus 2 do destino.** Isso prova as duas portas juntas: o compartilhamento (Attribute Options) e o rótulo (Sensitivity Labels).

| Conferência | Resultado |
|---|---|
| Tarefa do OneDrive (28/12, 10h29 às 10h31) | 1 arquivo, 2 pastas e 1 permissão |
| Teste Nexus 1 no destino | Abriu, com o escudo vermelho e o cadeado do *Lab - Criptografado* |
| Teste Nexus 2 no destino | Recebeu o compartilhamento, abriu, com o mesmo rótulo |

**O que não serve como prova:**

- **O log do ODM.** Ele conta arquivos e pastas, mas não cita o nome do arquivo nem o rótulo.
- **O cabeçalho e a marca-d'água.** São texto dentro do documento. No lab, a marca `ORIGEM - ACME` continuou no arquivo depois da migração, mesmo com o rótulo do destino aplicado e sem marca-d'água configurada nele.
- **O escudo no primeiro segundo.** Ele apareceu vazio logo que o Word abriu e carregou pouco depois. Esperar antes de concluir, e só abrir o menu, sem clicar em nenhum rótulo: clicar aplicaria o rótulo à mão e estragaria a prova.

#### 2.3 O teste com e-mail

1. **Enviar da origem** um e-mail com o rótulo, do Teste Nexus 1 para o Teste Nexus 2 (*Teste rotulo email 2812*).
2. **Migrar só a caixa do Teste Nexus 1**, com **Process emails and calendar items sensitivity labels** marcado e **Manage Mail Forwarding desmarcado**.
3. **Abrir no destino, na pasta Sent Items** do Teste Nexus 1. O e-mail abriu, com o texto e o rótulo:

   ![E-mail aberto nos Sent Items do destino com o rótulo](../img/92-rotulo-email-destino.png)

**Por que Sent Items, e não Inbox.** As caixas já tinham passado pelo Switch, e a origem encaminha para o destino. Uma mensagem no Inbox do destino poderia ter chegado pelo encaminhamento, sem o ODM ter migrado nada. Nos itens enviados não há essa dúvida.

> [!WARNING]
> No lab, a tarefa deste teste usou o template da pré-carga numa caixa que já tinha passado pelo Switch, e o encaminhamento ficou invertido. O caso está no [guia de e-mail](email.md#72-o-encaminhamento-invertido-depois-do-switch).

#### 2.4 E quem está fora da empresa?

O mesmo rótulo foi testado com um e-mail para uma conta do Gmail:

| O que se viu | Detalhe |
|---|---|
| O e-mail chegou | Com remetente, data e **assunto** visíveis |
| O texto não | No lugar, um aviso de mensagem protegida e o anexo `message_v3.rpmsg` |
| Tentar ler | Não abriu nem com o login do Google nem com o código de uso único. O erro foi genérico (*"Sorry, we can't display your message right now"*) |

O texto não ficou exposto, mas o erro **não fala em permissão**, então não dá para afirmar que foi o rótulo que negou o acesso. Registrado como: não abriu, causa não confirmada.

**O assunto não é criptografado.** Nada sensível deve ir nele, mesmo com rótulo.

### Resolução de Problemas

| Sintoma | O que conferir | O que resolveu ou explicou |
|---|---|---|
| Rótulo publicado não aparece no **Discover All** | Política, sincronização, mais de 24 horas da criação, consentimentos | **Re-Grant** dos consentimentos AIP nos dois tenants e novo Discover All (abaixo) |
| Match rodou, mas o rótulo continua *Discovered* | Em **Tasks**, se a tarefa existe e terminou. Depois, atualizar a página | Se não há tarefa, faltou o **Finish**. Se terminou, o destino pode não ter rótulo com o mesmo caminho |
| Dois rótulos com o mesmo nome no Purview | O ícone de pasta | No lab há dois *Highly Confidential*: um é rótulo, o outro é **grupo**. O grupo só organiza e não tem *Access control* |
| Arquivo abre no destino, mas sem escudo | Esperar carregar e abrir de novo | Se continuar vazio, conferir se a tarefa tinha *Match and apply*. O arquivo pode ter chegado sem proteção |

#### Como cheguei na causa do rótulo que não aparecia

O *Lab - Criptografado* existia nos dois tenants havia mais de duas semanas, mas o Discover All trazia só três rótulos. Uma hipótese por vez, olhando antes de mexer:

| Hipótese | Conferência | Resultado |
|---|---|---|
| A lista estava velha | Discover All rodado no mesmo dia, sem erro | Descartada |
| Rótulo novo demais | A Quest fala em [até 24 horas](https://support.quest.com/kb/4379126); o rótulo tinha mais de 15 dias | Descartada |
| Rótulo fora de política | Política para todas as contas, com o rótulo dentro, *Sync completed* | Descartada |
| Consentimento faltando | Read na origem e Write no destino, os dois *Granted* | Parecia certo |
| O ODM não mostra rótulo que criptografa | Os outros três não criptografam | Descartada depois: ele criptografa e apareceu |

O que resolveu: **Re-Grant Consent** nos dois tenants e um novo **Discover All**. Vieram os quatro.

> [!NOTE]
> **O que não está provado.** Os dois consentimentos foram renovados juntos, então não dá para dizer qual deles resolveu, nem por quê. Num projeto, renove **um por vez**, rodando o Discover All entre eles.

### Lições

1. ***Granted* diz que a permissão foi dada um dia, não que está tudo funcionando.** Se um rótulo publicado não aparece depois de 24 horas, renovar o consentimento é um teste barato.
2. **Abrir não basta: tem que abrir e continuar protegido.** Confira o escudo, não a marca-d'água.
3. ***Matched* liga um rótulo ao outro, mas não confere quem pode abrir.** Se o rótulo da origem libera só um grupo, o do destino precisa apontar para o grupo equivalente, com as pessoas certas dentro.

---

**ODM M365:** [Visão geral](README.md) · [Contas](contas.md) · **Rótulos** · [E-mail](email.md) · [Grupos e objetos](grupos-e-objetos.md) · [Teams e grupos](teams-grupos.md) · [Power Platform](power-platform.md) · [OneDrive](onedrive.md) · SharePoint *(em breve)*
