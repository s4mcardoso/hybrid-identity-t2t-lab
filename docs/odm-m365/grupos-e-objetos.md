# Guia ODM M365: grupos, listas e caixas de recurso

**ODM M365:** [Visão geral](README.md) · [Contas](contas.md) · [Rótulos](rotulos.md) · [E-mail](email.md) · **Grupos e objetos** · [Teams e grupos](teams-grupos.md) · [Power Platform](power-platform.md) · [OneDrive](onedrive.md) · SharePoint *(em breve)*

**Objetivo:** migrar listas de distribuição, grupos de segurança com e-mail, caixas compartilhadas e caixas de sala, entendendo o que muda quando o objeto nasceu **na nuvem** ou **no AD**, e provar que cada um chegou certo: membros, permissões e X500.

**Pré-requisitos:** usuários do piloto casados ([Contas](contas.md)), porque grupos e permissões apontam para eles. Toolkit do lab ([odm-lab-toolkit](../../scripts/odm-lab-toolkit/README.md)), opções 12, 14 e 15.

**Data do teste:** 08/12/2026.

---

## 1. A pergunta do teste

Num carve-out, nem tudo precisa ser migrado por ferramenta. Neste lab, a floresta `nexus.lab` sincroniza para **os dois tenants** ao mesmo tempo (`SRV-ADC-Acme` para a origem e `SRV-ADC-Nexus` para o destino). Então um objeto pode chegar ao destino por três caminhos:

| Onde nasce | Como chega ao destino | Quem trabalha |
|---|---|---|
| **Nuvem da origem** | Não chega sozinho | **ODM M365** cria no destino |
| **AD `nexus.lab`** | Já chega pela sincronização | **Ninguém migra.** O ODM só precisa casar (Match) |
| AD `acme.lab` | Só depois de ir para a `nexus.lab` | **Directory Sync**, e depois o Entra Connect *(próximo teste)* |

O erro clássico é a ferramenta **criar** no destino um objeto que também vai chegar pela sincronização: aparecem duplicados, e um deles fica órfão.

Para comparar, criamos objetos iguais nos dois primeiros lugares, com sufixos que dizem de onde vieram.

---

## 2. Os objetos de teste

| Objeto | Onde | Tipo | Detalhe |
|---|---|---|---|
| `LAB-DL-Cloud` | Nuvem da origem | Lista de distribuição | Membros: Teste Nexus 1 e 2 |
| `LAB-MESG-Cloud` | Nuvem da origem | Grupo de segurança com e-mail | Membros: Teste Nexus 2 e 3 |
| `LAB-Contato-Cloud` | Nuvem da origem | Contato de e-mail | `contato.lab@exemplo.com` |
| `LAB-Compartilhada-Cloud` | Nuvem da origem | Caixa compartilhada | FullAccess: Teste Nexus 1 · SendAs: Teste Nexus 2 |
| `LAB-Sala-Cloud` | Nuvem da origem | Caixa de sala | |
| `LAB-DL-NexusAD` | AD `nexus.lab` | Distribuição, universal, `mail` e `proxyAddresses` | Membros: Teste Nexus 1 e 2 |
| `LAB-MESG-NexusAD` | AD `nexus.lab` | Segurança, universal, `mail` e `proxyAddresses` | Membros: Teste Nexus 2 e 3 |
| `LAB-SG-NexusAD` | AD `nexus.lab` | Segurança, global, sem e-mail | Membros: Teste Nexus 1 e 3 |

**Como foram criados:**
- Nuvem: toolkit, opção **12 · Objetos do Exchange**, criar no tenant de origem.
- AD: toolkit, opção **14 · Grupos de teste no AD**. O toolkit roda o PowerShell **dentro do DC** pelo VMware Tools (`vmrun runProgramInGuest`), sem precisar de rede ou WinRM entre o PC e o domínio.
- Sincronização: toolkit, opção **15**, ciclo Delta nos dois Entra Connect.

Os grupos do AD ficaram em `CN=Users`, que já está no escopo dos dois Entra Connect (é onde estão os usuários de teste).

---

## 3. Como saber de onde veio um objeto

| Onde olhar | Criado na nuvem | Sincronizado do AD |
|---|---|---|
| Exchange Online, `IsDirSynced` | `False` | `True` |
| Graph, `onPremisesSyncEnabled` | vazio | `true` |
| ODM, coluna *Sync* | nuvem simples | nuvem com setas |
| Editar no portal | funciona | bloqueado ("edite no AD local") |

![Tipos de objeto no ODM](../img/g-01-accounts-tipos.png)

**Achado:** um grupo `ACME$$$` aparece sincronizado na origem. É o grupo técnico que a migração com SID History exige no domínio de origem (`<DOMÍNIO>$$$`). Ele não deve ser migrado e nem precisava estar na nuvem: vale tirar do escopo do Entra Connect ou registrar como exceção.

---

## 4. Grupos de e-mail no AD sem o esquema do Exchange

O AD do lab não tem o esquema do Exchange: não existem `extensionAttribute1-15` nem `mailNickname`. Mesmo assim, os grupos criados só com `mail` e `proxyAddresses` chegaram ao Exchange Online como grupos de e-mail de verdade, nos dois tenants.

| No AD | Na origem | No destino |
|---|---|---|
| `mail = lab-dl-nexusad@nexus.lab` | `MailUniversalDistributionGroup`, `lab-dl-nexusad@<origem>.onmicrosoft.com` | `MailUniversalDistributionGroup`, `lab-dl-nexusad@<destino>.onmicrosoft.com` |
| `mail = lab-mesg-nexusad@nexus.lab` | `MailUniversalSecurityGroup` | `MailUniversalSecurityGroup` |
| sem `mail` (`LAB-SG-NexusAD`) | Só no Entra (o Exchange não lista grupo sem e-mail) | Só no Entra |

**O domínio que não existe no tenant.** `nexus.lab` não está verificado em nenhum tenant. O Entra trocou o domínio pelo `.onmicrosoft.com` de cada tenant, mantendo a parte antes do `@`. Para grupos, quem faz isso nos dois lados é o próprio Entra. Para usuários, no destino, são as regras customizadas do `SRV-ADC-Nexus` ([Entra Connect](../entra-connect/regras-e-x500.md)).

**O alias.** Sem `mailNickname` no AD, o Entra montou o alias a partir do `mail`. Como o `mail` é um só, o alias saiu **igual nos dois tenants**. É isso que permite o Match na próxima seção.

---

## 5. Discovery e Match

**Discovery.** O Discovery completo da origem trouxe 7 dos 8 objetos LAB. O `LAB-SG-NexusAD`, que não aparece no Exchange, aparece no ODM: o ODM lê o Entra, onde todo grupo existe. O **contato não apareceu** (ver seção 10).

![Objetos LAB descobertos](../img/g-02-lab-discovered.png)

Todos ficaram como *Discovered*, inclusive os três `-NexusAD` que já existiam no destino. **O ODM não casa sozinho**: descobrir a origem e casar com o destino são passos separados.

**Match by attributes.** Na aba ACCOUNTS: marcar os objetos, **MATCH**. A tela *Account matching* tem *Clear existing matches* (desfaz casamentos) e *Match by attributes*, com um atributo da origem e um do destino.

![Atributos de Match](../img/g-03-match-atributos.png)

| Atributo | Serve para | Neste teste |
|---|---|---|
| `displayName` | Último recurso: repete e muda | Funcionaria, mas é frágil |
| `mail` | E-mail igual nos dois tenants | ❌ Muda o domínio |
| **`mailNickname`** | Grupos e caixas com o mesmo alias | ✅ **Escolhido** |
| `immutableId` | Usuários sincronizados do mesmo AD | ❌ Grupo não tem |
| `employeeId` | Usuários com matrícula do RH | ❌ Grupo não tem |

**Atributo ou arquivo.** O projeto típico casa a maioria por atributo, olha o que ficou sem par e resolve o resto com *Map from File* (arquivo aprovado pelo cliente). O *Map to new account* do arquivo serve para **criar** um objeto com outro nome no destino.

![Mapping from File](../img/g-06-mapping-from-file.png)

**Resultado.** Os eventos só registram quem **não** achou par:

![Eventos do Match](../img/g-04-match-eventos.png)

| Objeto | Evento | Estado |
|---|---|---|
| 4 objetos `-Cloud` | *The target account attribute 'mailNickname' ... was not found* (informativo) | Continuam *Discovered* |
| 3 objetos `-NexusAD` | Nenhum | **Matched**, inclusive o grupo sem e-mail |

![Objetos casados](../img/g-05-lab-matched.png)

**Por que os `-NexusAD` não passam pelo Migrate:** já existem no destino e são **mestres no AD**. O Migrate tentaria gravar atributos e membros, e o Exchange e o Entra recusariam (*on-premise mastered*). O Match basta para o ODM saber que o par existe, por exemplo para as permissões de outras caixas.

---

## 6. Migração de contas dos objetos de nuvem

Na aba ACCOUNTS, só os 4 objetos `-Cloud` → **MIGRATE**. **O Migrate cria no destino o que não tem par**, com o mesmo nome e o domínio escolhido. Os objetos casados seriam atualizados.

| Tela | Escolha | Por quê |
|---|---|---|
| Custom Target Domain | `<destino>.onmicrosoft.com` | É o único domínio do destino. Num cliente, o domínio da empresa. Não vale para grupos do Microsoft 365, que sempre nascem no domínio padrão |
| Set target PDL | Como está | Só tem efeito em tenant multi-geo |
| Custom Source Domain | Em branco | Domínio do encaminhamento de volta para a origem. O e-mail principal da origem já roteia |
| Synchronize x500 Addresses | Marcado | Ver a seção 9: para listas novas, não resolve sozinho |
| Migrate On-Prem Immutable Id | Marcado | Para objetos de nuvem não tem efeito. Serve quando o destino vai ser sincronizado depois pelo mesmo AD |

![Custom Target Domain](../img/g-07-conta-custom-target-domain.png)

![Migration Settings da conta](../img/g-08-conta-migration-settings.png)

![Objetos migrados](../img/g-09-lab-migrated.png)

**O resultado, conferido com o toolkit (opção 12):**
- Membros das duas listas: **iguais** nos dois tenants. O ODM reconstruiu os membros usando os usuários já casados.
- Caixa compartilhada: **sem FullAccess e sem SendAs** no destino.
- X500 das listas: **faltando** (seção 9).

---

## 7. Caixa compartilhada e sala: migração de caixa

"Migrated" na aba ACCOUNTS quer dizer **"existe no destino"**, não "está pronto para uso".

| Tarefa do ODM | O que leva |
|---|---|
| Migração de **contas** (ACCOUNTS) | Cria o objeto: caixa, lista, grupo, membros |
| Migração de **caixas** (MAILBOXES) | Conteúdo e **permissões** |

Na aba MAILBOXES, `LAB-Compartilhada-Cloud` e `LAB-Sala-Cloud` → **MIGRATE MAIL**, tarefa `Piloto | Onda 1 | E-mail | Compartilhada e Sala`. As telas são as do [guia de e-mail](email.md); o que muda:

| Tela | Escolha | Por quê |
|---|---|---|
| Licensing Plan | Desmarcado | Caixa compartilhada e sala não precisam de licença (até 50 GB) |
| Migration Options | Mail, Calendar, Contacts, Tasks/Notes | O **calendário** é o que importa na sala: as reservas ficam nele |
| Migration Settings | **Mailbox Delegation** com **Automapping**, **Folder Permissions**, Mailbox Rules, x500, Calendar Deletes | *Delegation* leva FullAccess, SendAs e SendOnBehalf. *Automapping* faz a caixa aparecer sozinha no Outlook de quem tem acesso |
| Auto Reply | Desmarcado | Só na passada final: senão a resposta automática fica ligada nos dois lados |
| Mail Flow | *From target to source* | Antes do corte, a origem é a caixa oficial. Para a **sala**, isso também mantém uma agenda só: a reserva que chega no destino é processada na origem |

![Delegation marcado](../img/g-10-caixa-delegation.png)

> [!WARNING]
> O template `Mail - Pré-carga padrão`, feito para caixas de usuário, vem com **Delegation desmarcado**. Usado aqui, a caixa compartilhada continuaria sem dono. Caixas compartilhadas e de recurso ganharam um template próprio: `Mail - Compartilhadas e recursos`.

**Confira o Summary inteiro.** Depois de voltar e avançar entre as telas, o Summary mostrou opções que estavam desmarcadas (Recoverable Items, Safe Sender, Refresh Accounts). Foi corrigido antes do Finish e do template ser salvo.

![Summary limpo](../img/g-11-caixa-summary.png)

**Resultado:** 2 caixas *Migrated* em 6 minutos, 189 eventos, **nenhum aviso**. Nas caixas de usuário toda passada gerava avisos de X500 (*on-premise mastered*); aqui não, porque as caixas são de nuvem no destino e o ODM consegue gravar.

![Tarefa da caixa compartilhada e sala](../img/g-12-caixa-tarefa.png)

As **regras de reserva da sala** (quem pode reservar, aceite automático, conflitos) ficam nas configurações de processamento de calendário do Exchange, não na delegação. Conferir num próximo teste.

---

## 8. A validação lado a lado

Toolkit, opção **12 → Só conferir → Os dois**: um login em cada tenant, uma tabela por tenant e o lado a lado com o que cada linha significa. Depois, para o que existe nos dois, a seção "Chegou certo?" compara membros, FullAccess, SendAs e X500.

```
LADO A LADO: ORIGEM X DESTINO
 Objeto                     Tipo                   Origem   Destino  O que significa
 LAB-Compartilhada-Cloud    Caixa compartilhada    Nuvem    Nuvem    existe nos dois (migrado ou criado nos dois)
 LAB-Contato-Cloud          Contato                Nuvem    -        falta migrar: trabalho do ODM M365
 LAB-DL-Cloud               Lista de distribuição  Nuvem    Nuvem    existe nos dois (migrado ou criado nos dois)
 LAB-DL-NexusAD             Lista de distribuição  AD       AD       já sincronizado: o ODM só casa (Match)
 LAB-MESG-Cloud             Grupo com e-mail       Nuvem    Nuvem    existe nos dois (migrado ou criado nos dois)
 LAB-MESG-NexusAD           Grupo com e-mail       AD       AD       já sincronizado: o ODM só casa (Match)
 LAB-Sala-Cloud             Sala                   Nuvem    Nuvem    existe nos dois (migrado ou criado nos dois)
 Teste Nexus 1              Usuário                AD       AD       já sincronizado: o ODM só casa (Match)

CHEGOU CERTO? (O QUE EXISTE NOS DOIS)   (resultado final, depois das correções da seção 9)
 LAB-Compartilhada-Cloud   [ OK ] FullAccess teste.nexus1 · [ OK ] SendAs teste.nexus2 · [ OK ] X500
 LAB-DL-Cloud              [ OK ] Membros Teste Nexus 1, Teste Nexus 2 · [ OK ] X500
 LAB-DL-NexusAD            [ OK ] Membros Teste Nexus 1, Teste Nexus 2 · [ OK ] X500
 LAB-MESG-Cloud            [ OK ] Membros Teste Nexus 2, Teste Nexus 3 · [ OK ] X500
 LAB-MESG-NexusAD          [ OK ] Membros Teste Nexus 2, Teste Nexus 3 · [ OK ] X500
 LAB-Sala-Cloud            [ OK ] FullAccess (nenhum) · [ OK ] SendAs (nenhum) · [ OK ] X500
 Teste Nexus 1             [ OK ] X500
```

Membros e acessos são comparados pelo nome antes do `@`, porque o domínio muda entre os tenants. O X500 é conferido assim: o LegacyExchangeDN do objeto na origem precisa estar como `X500:` no objeto do destino.

---

## 9. X500: quatro objetos, quatro caminhos

**O conceito** está no [guia do Entra Connect](../entra-connect/regras-e-x500.md): e-mails antigos guardam o endereço interno (LegacyExchangeDN) do objeto da origem. Sem esse endereço como X500 no destino, uma resposta a um e-mail antigo volta com **IMCEAEX**. Vale para caixas **e para listas e grupos**.

### 9.1 A descoberta: a migração de contas não cria o X500 das listas

Depois da migração de contas, com *Synchronize x500 Addresses* marcado, as duas listas `-Cloud` estavam **sem X500** no destino. O diagnóstico da opção 12:

```
LAB-DL-Cloud
   [ XX ] X500   falta no destino: respostas a e-mails antigos para este endereço vão voltar (IMCEAEX)
          origem: LegacyExchangeDN ...cn=...-LAB-DL-Clou · X500 que a origem já tinha: 0
          destino: X500 que tem hoje: 0
```

**Conclusão:** a opção da conta **copia os X500 que o objeto já tem** na origem, mas **não transforma o LegacyExchangeDN da origem em X500**. Lista nova não tinha nenhum, então nada chegou. Num cliente, listas antigas costumam ter X500 de migrações passadas, e esses vêm; o endereço **da origem atual**, que os e-mails mais recentes usam, não vem. As caixas não têm esse problema: quem grava o X500 delas é a migração de **caixa**.

**Correção:** como as listas são objetos **de nuvem** no destino, o X500 pode ser gravado por comando. A opção 12 oferece a correção e confirma antes:

```powershell
Set-DistributionGroup -Identity <grupo> -EmailAddresses @{ Add = "X500:<LegacyExchangeDN da origem>" } -BypassSecurityGroupManagerCheck
```

### 9.2 Grupos do AD: o X500 no próprio AD

Os grupos `-NexusAD` são mestres no AD, então o comando acima seria recusado. Dois caminhos:

| Caminho | Como | Decisão |
|---|---|---|
| **X500 nos `proxyAddresses` do grupo no AD** | `Set-ADGroup -Add @{ proxyAddresses = "X500:..." }`, e o Entra Connect leva | **Escolhido.** As regras customizadas do `SRV-ADC-Nexus` (UPN, `mail`, `proxyAddresses`) valem só para **usuários**, então os endereços dos grupos já passam |
| Igual aos usuários: `info` + regra inbound + Regra 3 | Copia a solução dos usuários | Mais regras para manter. Só se justifica quando os endereços do AD não podem passar, como nos usuários |

Efeito colateral do caminho escolhido: o grupo **da origem** também recebe o X500, que aponta para ele mesmo. É inofensivo.

A opção 14 do toolkit faz tudo: lê o LegacyExchangeDN dos grupos **na origem** (Exchange Online), grava o X500 **no AD** pelo DC (sem apagar o `SMTP:`) e mostra o resultado. Depois, opção 15 (sincronizar) e 12 (conferir).

```
LAB-DL-NexusAD     proxyAddresses : X500:/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT... | SMTP:lab-dl-nexusad@nexus.lab
LAB-MESG-NexusAD   proxyAddresses : X500:/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT... | SMTP:lab-mesg-nexusad@nexus.lab
```

### 9.3 Resumo: quem grava o X500 de quê

| Objeto no destino | Quem grava o X500 da origem |
|---|---|
| Caixa (usuário, compartilhada, sala) criada pelo ODM | **Migração de caixa** (*Synchronize x500*) |
| Lista ou grupo de nuvem criado pelo ODM | **Ninguém.** Comando `Set-DistributionGroup` (opção 12) |
| Grupo sincronizado do AD | **`proxyAddresses` no AD** (opção 14) |
| Usuário sincronizado do AD | **Regra do Entra Connect** a partir do `info` ([guia](../entra-connect/regras-e-x500.md)) |

A mesma necessidade pede soluções diferentes, por causa de **onde o objeto é mestre** e das **regras que já existem**.

---

## 10. O que ficou pendente

| Item | Situação | Próximo passo |
|---|---|---|
| `LAB-Contato-Cloud` | Não apareceu no Discovery de contas do ODM | Descobrir se o ODM M365 migra contatos de e-mail ou se fica com outra ferramenta ou script |
| Caminho da `acme.lab` | Não testado | Grupo na `acme.lab`, levado à `nexus.lab` pelo Directory Sync |
| Regras de reserva da sala | Não conferidas | Comparar o processamento de calendário nos dois tenants |
| `ACME$$$` na nuvem | Registrado | Tirar do escopo do Entra Connect de origem ou registrar como exceção |

---

## 11. Lições

1. **Nem tudo se migra por ferramenta.** Objeto que chega pela sincronização só precisa ser casado. Criar por cima gera duplicado.
2. **Descobrir não é casar.** O Match é um passo separado, e a chave muda com o tipo de objeto: `immutableId` para usuários, alias para grupos.
3. **Conta não é caixa.** A migração de contas cria o objeto; conteúdo e permissões vêm da migração de caixa com *Delegation*.
4. **Template não serve para tudo.** O de usuário não leva delegação. Caixas compartilhadas e de recurso precisam do seu.
5. **"Synchronize x500" não garante X500.** Para listas novas, o endereço da origem atual não vem. Confira por comando, e corrija.
6. **Onde o objeto é mestre decide a correção.** Nuvem: comando no Exchange Online. AD: no AD. Usuário com regras de bloqueio: regra no Entra Connect.
7. **Confira o Summary inteiro antes do Finish.** Opções mudam ao navegar entre as telas.
8. **Olhe o status da Quest antes de uma janela.** Em 08/12 havia manutenção na região EU das 15h às 21h (Brasília). A organização do lab é da região US, então não afetou.

---

## Resolução de problemas

| Sintoma | Causa | Solução |
|---|---|---|
| Caixa compartilhada *Migrated*, mas ninguém abre | Só a migração de **conta** foi feita | Migrar a caixa com *Mailbox Delegation* e *Folder Permissions* |
| Lista migrada sem X500 da origem | A migração de contas não cria X500 a partir do LegacyExchangeDN | `Set-DistributionGroup -EmailAddresses @{Add="X500:..."}` (opção 12) |
| Grupo do AD sem X500 no destino | Objeto mestre no AD: o ODM é recusado | `proxyAddresses` no AD (opção 14) e sincronizar |
| Grupo do AD *Discovered* sem par | O ODM não casa sozinho | Match por `mailNickname` |
| Grupo de segurança sem e-mail não aparece no Exchange | O Exchange só lista o que tem e-mail | Conferir pelo ODM ou pelo Entra |
| Filtro `-Filter "Name -like 'LAB-*-NexusAD'"` não acha nada | O OPATH do Exchange Online só aceita curinga no começo ou no fim | Buscar `LAB-*` e filtrar com `Where-Object` |
| Aviso vermelho *Major Service Outage* no ODM | Manutenção ou falha na plataforma | `status.quest-on-demand.com`: conferir se atinge a **região** da organização |

---

**ODM M365:** [Visão geral](README.md) · [Contas](contas.md) · [Rótulos](rotulos.md) · [E-mail](email.md) · **Grupos e objetos** · [Teams e grupos](teams-grupos.md) · [Power Platform](power-platform.md) · [OneDrive](onedrive.md) · SharePoint *(em breve)*
