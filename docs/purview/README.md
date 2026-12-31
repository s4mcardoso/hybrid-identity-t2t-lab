# Guia Microsoft Purview para quem migra

**Objetivo:** explicar o que é o Microsoft Purview, por que ele existe mesmo com as permissões do SharePoint e do OneDrive, e por que ele pesa numa migração tenant-to-tenant.

> [!NOTE]
> Guia em construção. Esta parte cobre os conceitos, com um exemplo de empresa. O passo a passo do lab (rótulo com criptografia criado nos dois tenants, Match no ODM e o teste de abrir no destino) entra quando o teste terminar. O fluxo do ODM para rótulos já está em [Rótulos de confidencialidade](../odm-m365/rotulos.md).

---

## 1. O que é o Purview

O Microsoft Purview é o conjunto de ferramentas do Microsoft 365 para **proteger e governar a informação**: saber onde está o dado sensível, controlar o que acontece com ele e guardar o que a lei ou o jurídico exigem. Fica em [purview.microsoft.com](https://purview.microsoft.com).

As peças que mais aparecem em empresa:

| Peça | O que faz | Exemplo |
|---|---|---|
| **Rótulos de confidencialidade** (sensitivity labels) | Classificam o conteúdo e, se configurados, criptografam e marcam | "Confidencial - Financeiro" com cabeçalho e criptografia |
| **DLP** (Data Loss Prevention) | Detecta dado sensível e bloqueia ou avisa quando ele sai | Bloquear um e-mail com CPF ou cartão indo para fora (LGPD) |
| **Retenção** | Guarda ou apaga conteúdo por um prazo, mesmo que o usuário apague | Guardar e-mails por 5 anos por exigência fiscal |
| **Audit** | Registra quem abriu, baixou, compartilhou ou apagou | Investigar um vazamento |
| **eDiscovery** | Busca e preserva conteúdo para processos | Separar os e-mails de um funcionário num processo trabalhista |

## 2. Se já existem permissões, por que o Purview?

É a primeira dúvida de quase todo cliente. A resposta está em **onde a proteção fica**.

As permissões do SharePoint, do OneDrive e das pastas protegem o **lugar**. O rótulo com criptografia protege o **arquivo**.

Pense na permissão do SharePoint como a fechadura de uma sala. Quem não tem a chave não entra. Mas quem tem acesso pode baixar a planilha, mandar para o Gmail, copiar num pendrive ou subir num site de compartilhamento. Fora da sala, a fechadura não serve mais, e qualquer pessoa que receber o arquivo consegue abrir.

O rótulo com criptografia funciona como um cofre que o documento leva junto. Se a planilha vazar, quem abrir vê uma tela pedindo login, e se a conta não tiver permissão no rótulo, o arquivo não abre. O rótulo também pode bloquear impressão, cópia e encaminhamento, o que a permissão de pasta não faz.

| | Permissão do SharePoint ou OneDrive | Rótulo com criptografia |
|---|---|---|
| Protege | O site, a biblioteca, a pasta | O arquivo e o e-mail |
| Arquivo baixado ou encaminhado | Perde a proteção | Continua protegido |
| Controla imprimir, copiar, encaminhar | Não | Sim |
| Mostra ao usuário que é sigiloso | Não | Sim (cabeçalho, rodapé, marca d'água) |
| Vale fora do Microsoft 365 | Não | Sim, o arquivo leva a proteção |

As duas coisas se complementam. A permissão decide **quem entra**. O Purview decide **o que acontece com a informação** depois que ela sai do lugar.

## 3. Quem pode abrir: as opções de permissão do rótulo

Ao configurar a criptografia do rótulo (**Access control > Assign permissions now > Assign permissions**), o Purview oferece quatro formas de dizer quem abre:

![Painel Assign permissions do rótulo](../img/pv-01-assign-permissions.png)

| Opção | Quem abre | Quando as empresas usam |
|---|---|---|
| **Add all users and groups in your organization** | Só contas do tenant atual | O padrão para rótulos internos, como "Confidencial - Interno" |
| **Add any authenticated users** | Qualquer pessoa com conta Microsoft, de qualquer empresa | Quando querem impedir cópia e impressão sem limitar quem lê |
| **Add users or groups** | Usuários ou grupos escolhidos | Rótulos de departamento ou de projeto, como "Financeiro" |
| **Add specific email addresses or domains** | Pessoas ou domínios de fora | Projetos com parceiros ou fornecedores |

Depois vem o nível de permissão (**Choose permissions**). A Microsoft renomeou os níveis; artigos antigos e muitos clientes ainda usam os nomes antigos:

| Nível (nome atual) | Nome antigo | O que permite | Uso comum |
|---|---|---|---|
| **Owner** | Co-Owner | Tudo, inclusive exportar e mudar a proteção (Full control) | Donos do conteúdo, administradores |
| **Editor** | Co-Author | Ver, editar, salvar, imprimir, copiar, responder, encaminhar, macros | O mais comum em rótulos internos |
| **Restricted Editor** | Reviewer | Ver e editar, sem imprimir nem copiar | Revisão de documento |
| **Viewer** | Viewer | Só ver | Documento final para leitura |
| **Custom** | Custom | Os direitos marcados um a um | Casos específicos |

No lab, o rótulo de teste usa **all users and groups in your organization** com **Editor**, porque é o caso mais comum em empresa e o que mais dá problema na migração. Repare que a "organização" aparece na tela como o domínio `onmicrosoft.com` do tenant: a própria tela mostra que a permissão fica amarrada a ele.

> [!NOTE]
> A própria tela mistura os nomes: no painel **Choose permissions** o nível aparece como **Editor**, mas na tabela da tela de Access control aparece como **Co-Author**. É o mesmo nível.

### As duas caixas no fim da tela

| Caixa | O que faz | Quando as empresas usam |
|---|---|---|
| **Use dynamic watermarking** | Mostra por cima do documento o e-mail de quem está vendo. Se alguém tirar print ou fotografar a tela, a imagem identifica quem vazou | Documentos de diretoria, fusões e aquisições, resultados antes da divulgação. Exige versões recentes do Office |
| **Use Double Key Encryption** | Usa duas chaves: uma na Microsoft e outra num servidor do próprio cliente. Sem a chave do cliente, nem a Microsoft consegue abrir | Bancos, governo e setores regulados, para uma fatia pequena de dados muito sensíveis. Exige um serviço de chave hospedado pelo cliente |

As duas ficam **desmarcadas** no padrão de empresa e no lab. O Double Key também desliga recursos que dependem de ler o conteúdo (busca, eDiscovery, Copilot, Office na web) e, numa migração, é um caso à parte: o conteúdo depende da chave guardada pelo cliente, então precisa ser planejado com o cliente e com a Quest antes de qualquer cópia.

## 4. Rótulo e política de publicação: duas peças diferentes

O Purview separa **o que o rótulo faz** de **quem vê o rótulo**.

- **Rótulo** (*Sensitivity labels*): define o que acontece com o conteúdo quando ele é aplicado. Nome, escopo (arquivos, e-mails, reuniões, containers), criptografia e marcação.
- **Política de publicação** (*Label publishing policies*): define **quais rótulos** aparecem, **para quem** e com **quais regras de uso** (rótulo padrão, rotulagem obrigatória, justificativa para baixar a classificação, herança do anexo).

Um rótulo recém-criado é invisível: existe no tenant, mas não aparece no botão **Sensitivity** do Office até entrar numa política. Uma comparação: o rótulo é um produto que a fábrica criou; a política decide em quais lojas ele vai para a prateleira e com quais regras de venda.

| | Rótulo | Política de publicação |
|---|---|---|
| Define | O que acontece com o conteúdo | Quem vê o rótulo e as regras de uso |
| Exemplo | "Confidencial" criptografa e põe cabeçalho | "Todos veem Público, Interno e Confidencial; o padrão é Interno" |
| Quantos | Um por classificação | Normalmente uma principal, mais algumas para grupos especiais |
| Sem o outro | Existe, mas ninguém vê | Não tem o que publicar |

> [!NOTE]
> O Purview tem várias coisas chamadas de política. A **label publishing policy** deixa o usuário aplicar o rótulo; a **auto-labeling policy** faz o serviço aplicar sozinho no conteúdo guardado; a **DLP policy** bloqueia ou avisa quando dado sensível sai; a **retention policy** guarda ou apaga por um prazo.

### As regras da política e o padrão de empresa

| Configuração | O que faz | Padrão comum |
|---|---|---|
| Justificativa para remover ou baixar o rótulo | O usuário escreve o motivo; fica no Activity explorer | Ligada |
| Rotulagem obrigatória | O Office não salva o documento nem envia o e-mail sem rótulo | Ligada em empresa madura, sempre com rótulo padrão |
| Rótulo padrão (documentos, e-mails, reuniões, Power BI) | O conteúdo novo já nasce rotulado | "Interno", que só marca. Nunca um rótulo com criptografia |
| Herdar rótulo do anexo | O e-mail assume o rótulo do anexo mais sensível | Ligada, começando por recomendação |
| Link de ajuda | Leva o usuário à política interna | Aponta para a intranet |

**Por que a obrigatoriedade sem rótulo padrão é um problema:** quem cria 20 documentos e manda 80 e-mails por dia recebe a janela "escolha um rótulo" cerca de 100 vezes. Em poucos dias vêm as reclamações e, pior, o usuário começa a escolher qualquer rótulo para a janela sumir, e a classificação fica errada. Com o padrão "Interno", a regra já está cumprida e a janela não aparece; o usuário só mexe quando o conteúdo é mais sensível.

Mais alguns detalhes:

- A política só vale para **apps do Office e e-mails**. PDF salvo pelo navegador, .txt e fotos não pedem rótulo, e arquivos antigos só são cobrados quando alguém abre e salva.
- A localização aparece como **Exchange email**, mas isso não limita o rótulo ao e-mail: o Purview usa o Exchange como lista de pessoas (usuários com caixa e grupos com e-mail). Conta **sem caixa** não recebe a política.
- Se um usuário está em **várias políticas**, as regras não se somam: vale a da política de maior prioridade. Veja [A prioridade das políticas](#a-prioridade-das-políticas).
- A publicação leva **até 24 horas** para chegar aos apps.

### A prioridade dos rótulos

A coluna **Priority** em **Sensitivity labels** é a ordem de sensibilidade: **quanto maior o número, mais sensível o Purview considera o rótulo**. Rótulos dentro de um grupo vêm logo depois da pasta do grupo.

| Situação | Como a prioridade decide |
|---|---|
| Justificativa para baixar | Trocar por um rótulo de número **menor** conta como baixar a classificação |
| Herança do anexo | O e-mail recebe o rótulo do anexo com o número **maior** |
| Auto-labeling | Se duas regras querem rótulos diferentes, ganha o de número **maior** |
| Menu do Office | Os rótulos aparecem nessa ordem |

Exemplo: trocar um documento de **Confidential > All Employees** (10) para **General > Anyone** (6) é baixar a proteção, e com a justificativa ligada o Office pede o motivo.

> [!WARNING]
> Rótulo novo entra **no fim da lista**, com o número mais alto. No lab, o **Lab - Criptografado** ficou com 15, acima do Highly Confidential. Num cliente, arraste o rótulo novo para a posição certa; senão a herança e a justificativa passam a funcionar errado.

### A prioridade das políticas

As **políticas** de publicação também têm uma coluna **Priority**, e a regra é parecida: **quanto maior o número, mais forte a política**. São ordens diferentes: a dos rótulos diz qual rótulo é mais sensível; a das políticas diz qual política manda.

**O que soma e o que não soma.** Quando uma pessoa está em várias políticas:

| | Como funciona | Exemplo |
|---|---|---|
| **Rótulos** | **Somam.** A pessoa vê os rótulos de todas as políticas | Quem está nas três políticas da Nexus vê os quatro rótulos no Word |
| **Regras de uso** (justificativa, obrigatoriedade, rótulo padrão, herança, link de ajuda) | **Não somam.** Vale só a da política de número maior | Se a política mais forte não pede justificativa, ninguém precisa justificar |

Uma comparação: as políticas são avisos num mural. Todo mundo pode usar as etiquetas de todos os avisos, mas, quando os avisos têm regras diferentes, vale o que está pendurado mais em cima.

**Quando a prioridade faz diferença:** só quando a pessoa está em mais de uma política **e** essas políticas têm regras diferentes. Se todas têm as mesmas regras, a ordem não muda nada.

**O que muda a ordem:**
- **Criar uma política nova:** ela entra no fim da lista, com o número mais alto, automaticamente.
- **Mudar na mão:** nos três pontinhos da política há opções para subir ou descer na lista. Apagar uma política também faz as outras mudarem de número.

**A regra prática em empresa:** a política da **empresa toda** fica embaixo (número menor) e as de **grupos especiais** ficam em cima (número maior). Exemplo: os diretores estão na "Política Geral" (padrão "Interno") e na "Política Diretoria" (padrão "Diretoria"). Com a Diretoria acima, o diretor recebe o padrão "Diretoria" e os demais continuam com "Interno".

> [!WARNING]
> **Política nova pode afrouxar regras sem ninguém perceber.** No lab, a **Lab - Criptografado Policy** do destino foi criada com todas as regras desligadas, mas as políticas antigas pediam justificativa. Como a nova entrou com a prioridade mais alta, ela passou a valer para todos, e a justificativa deixou de ser pedida. A correção foi ligar a justificativa também na nova (na origem, a política já foi criada assim).
>
> Antes de criar uma política, abra as que já existem, anote as regras de cada uma em **Policy settings** e repita as mesmas na nova. Política de teste não deve mudar o comportamento da empresa.


### A taxonomia padrão da Microsoft

Os tenants costumam vir com um conjunto de rótulos padrão, e muitas empresas adotam algo bem parecido. No modelo atual (*modern label scheme*), as pastas são **grupos de rótulos**, não rótulos:

| Grupo | Rótulo | O que costuma fazer |
|---|---|---|
| (solto) | Personal | Conteúdo pessoal. Sem proteção |
| (solto) | Public | Pode sair para qualquer um. Sem proteção |
| General | Anyone (unrestricted) | Uso geral. Sem criptografia |
| General | All Employees (unrestricted) | Uso interno, sem criptografia |
| Confidential | Anyone (unrestricted) | Confidencial, sem criptografia, para enviar a parceiros |
| Confidential | All Employees | Criptografia para a organização |
| Confidential | Trusted People | Criptografia com permissões escolhidas pelo usuário |
| Highly Confidential | All Employees | Criptografia para a organização |
| Highly Confidential | Specified People | Criptografia só para pessoas específicas |

A palavra **"unrestricted"** no nome indica que o rótulo não criptografa. Mas o nome e a lista **não provam nada**: qualquer admin pode ter editado o rótulo. Para confirmar, abra o rótulo e veja a parte de **Access control**, ou rode:

```powershell
Connect-IPPSSession -UserPrincipalName <admin do tenant>
Get-Label | Select-Object DisplayName, EncryptionEnabled
```

Depois, confira em **Label publishing policies** se os rótulos que criptografam estão publicados. Rótulo que criptografa e está publicado pode ter conteúdo protegido, e esse conteúdo entra no fluxo de rótulos da migração.

## 5. Um exemplo real: a Construtora Horizonte

Uma empresa fictícia com 2.000 funcionários, para ver as peças funcionando juntas.

**Os rótulos (o "o quê"):**

| Rótulo | O que faz quando é aplicado |
|---|---|
| **Público** | Só marca como público |
| **Interno** | Rodapé "Uso interno - Construtora Horizonte". Sem criptografia |
| **Confidencial** | Cabeçalho vermelho e criptografia: só funcionários abrem |
| **Diretoria** | Criptografia: só o grupo "Diretoria" abre, com marca d'água dinâmica |

**As políticas (o "quem" e o "como"):**

| Política | Rótulos | Para quem | Regras |
|---|---|---|---|
| **Política Geral** | Público, Interno, Confidencial | Todos os funcionários | Padrão "Interno", rotulagem obrigatória, justificativa para baixar |
| **Política Diretoria** | Os quatro | Grupo "Diretoria" (12 pessoas) | As mesmas |

O rótulo **Diretoria** existe para a empresa toda, mas só aparece no Office de 12 pessoas.

**Um dia na empresa:**

- **Ana, do RH**, cria o comunicado da festa de fim de ano. O documento nasce como **Interno**. Ela troca para **Público**, porque vai para o site, e o Office pede o motivo da troca. Fica registrado.
- **Carlos, do Financeiro**, marca a planilha de salários como **Confidencial**. Ela ganha o cabeçalho e fica criptografada. Ele manda por engano para o Gmail pessoal, e lá a planilha não abre.
- **Carlos procura o rótulo Diretoria** e não acha: ele não está na Política Diretoria.
- **A diretora financeira** marca a apresentação de uma fusão como **Diretoria**. Só os 12 diretores abrem, e uma foto da tela mostra o e-mail dela por cima do slide.

**A migração:** a Construtora Horizonte é comprada pelo Grupo Nexus. Se o conteúdo for só copiado:

- a planilha **Confidencial** chega ao OneDrive novo, mas está criptografada para "funcionários da Construtora Horizonte". Quando o tenant antigo for desligado, ninguém abre;
- a apresentação **Diretoria** está amarrada ao grupo do tenant antigo, com o mesmo problema;
- no primeiro dia no tenant novo, a Ana não vê os rótulos que conhecia, porque as **políticas** não existem lá.

Por isso, antes de copiar o conteúdo: criar os rótulos equivalentes no destino, publicar as políticas equivalentes (inclusive a da diretoria só para os diretores) e casar os rótulos no ODM, para ele trocar a criptografia na migração.

## 6. Como o lab reproduz o exemplo

| No exemplo | No lab |
|---|---|
| Rótulo "Confidencial" com criptografia para a organização | **Lab - Criptografado** (organização, nível Editor, cabeçalho e rodapé) |
| "Política Geral" | **Lab - Criptografado Policy**, para todos, sem padrão e sem obrigatoriedade (para não interferir no resto do lab) |
| A planilha do Carlos migrada para o Grupo Nexus | Um arquivo e um e-mail criptografados na Acme, migrados pelo ODM e abertos na Nexus com o teste.nexus1 |

## 7. Por que o Purview pesa na migração

A mesma característica que torna o rótulo útil (a proteção vai junto com o arquivo) é o que complica a migração.

"All users and groups in your organization" quer dizer **a organização de origem**. A criptografia usa as chaves do tenant da Acme. Um documento copiado para a Nexus chega inteiro, mas **ninguém da Nexus consegue abrir**, nem o administrador. Enquanto a origem existe, o usuário ainda abre com a conta antiga. Quando a origem é desligada no fim do carve-out, o conteúdo fica inacessível.

Por isso o ODM tem um fluxo próprio para rótulos: ele lê o conteúdo na origem com o consentimento **Read**, tira a proteção, e grava de novo no destino com o rótulo equivalente usando o consentimento **Write**. Para isso funcionar:

- o destino precisa ter rótulos equivalentes **criados e publicados** antes da migração de conteúdo;
- os rótulos precisam estar **casados** (Match) no ODM;
- a opção de processar rótulos precisa estar marcada nas tarefas de migração.

O detalhe do fluxo está em [Rótulos de confidencialidade](../odm-m365/rotulos.md).

### Checklist do levantamento

| Pergunta | Por que importa |
|---|---|
| A origem tem rótulos com criptografia? | Se não tem, o fluxo de rótulos pode ser dispensado (registre que verificou) |
| Quais permissões cada rótulo dá? | "Organização" e grupos internos quebram no destino; "authenticated users" costuma continuar abrindo, porque aceita conta de qualquer tenant |
| O destino já tem rótulos? Com que nomes? | Define o Match: rótulo novo ou rótulo existente do destino |
| Existe DLP, retenção ou hold na origem? | Retenção e hold não migram sozinhos; o jurídico precisa decidir o que recriar no destino |
| Quem é o dono do Purview no cliente? | Normalmente segurança ou compliance, não o time de migração |

---

**Próximo:** o [passo a passo do lab](../odm-m365/rotulos.md#2-no-lab-do-match-à-prova-no-destino), com o Match do "Lab - Criptografado" no ODM e a prova de que o arquivo e o e-mail abrem no destino.
