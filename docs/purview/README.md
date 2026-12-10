# Guia Microsoft Purview para quem migra

**Objetivo:** explicar o que é o Microsoft Purview, por que ele existe mesmo com as permissões do SharePoint e do OneDrive, e por que ele pesa numa migração tenant-to-tenant.

> [!NOTE]
> Guia em construção. Esta primeira parte cobre os conceitos. O passo a passo do lab (rótulo com criptografia criado nos dois tenants, Match no ODM e o teste de abrir no destino) entra quando o teste terminar. O fluxo do ODM para rótulos já está em [Rótulos de confidencialidade](../odm-m365/rotulos.md).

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

## 4. Por que o Purview pesa na migração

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

**Próximo:** o passo a passo do lab, com o rótulo "Lab - Criptografado" nos dois tenants, o Match no ODM e o teste de abrir no destino *(em breve)*.
