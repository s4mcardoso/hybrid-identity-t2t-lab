# Parte 1. O cenário e o desenho do lab

Anotações de revisão da primeira sessão de estudo. A ideia é ler, fechar o arquivo e tentar responder as perguntas do fim sem olhar.

## O cenário em uma frase

A Nexus faz parte do grupo Acme e usa o mesmo tenant de todo o grupo (Tenant Origem). Ela vai sair do grupo (**carve-out**) e ganhar um tenant próprio (Tenant B), levando contas e dados sem parar o trabalho das pessoas.

**Analogia.** Um prédio comercial (Tenant Origem) com uma portaria só para todas as empresas do grupo. A Nexus vai se mudar para um prédio próprio (Tenant B). Durante a mudança, o RH da Nexus (a floresta `nexus.lab`) manda a lista de funcionários para as duas portarias. O crachá funciona nos dois prédios até a mudança terminar.

## As peças

| Peça | O que faz | Na analogia |
|---|---|---|
| `acme.lab` e `nexus.lab` | Duas florestas do AD, cada uma com seu DC | O RH de cada empresa |
| `SRV-ADC-Acme` | Lê **as duas florestas** e envia para o Tenant Origem | A portaria do prédio antigo |
| `SRV-ADC-Nexus` | Lê **só a `nexus.lab`** e envia para o Tenant B | A portaria do prédio novo |
| Quest ODM M365 | Migra o que vive na nuvem: caixas, OneDrive, Teams, grupos de nuvem | O caminhão de mudança |
| Directory Sync / ODM AD | Migra o que vive no AD: contas, grupos, SID History, estações | O RH transferindo cadastros |

## Por que cada Entra Connect lê o que lê

- **O `SRV-ADC-Acme` continua lendo a `nexus.lab`** porque, até o corte, as pessoas da Nexus trabalham no Tenant Origem. O e-mail, o Teams e o OneDrive delas estão lá. Se ele parar de ler, as contas somem da origem antes de existir para onde ir.
- **O `SRV-ADC-Nexus` não lê a `acme.lab`** porque, se lesse, criaria funcionários da Acme no tenant de uma empresa que está saindo do grupo. É problema de segurança e até jurídico.

> **Para guardar:** a Acme lê a Nexus para manter as pessoas trabalhando até o corte; a Nexus não lê a Acme para não levar quem não faz parte da separação.

## O detalhe que mais confunde

Como a `nexus.lab` sincroniza para os dois tenants, tudo que nasce nela aparece nos dois lados **sem migração**. Isso tem dois efeitos:

- **O lado bom:** a âncora (`immutableId`) é igual nos dois tenants, o que deixa o casamento (Match) entre origem e destino seguro.
- **O lado chato:** o objeto no destino é **mestre no AD**. A nuvem não deixa outra ferramenta mudar o que o AD controla. Foi daí que veio o aviso do ODM *"on-premise mastered... unable to set the x500"*, e por isso o X500 dos usuários teve que ser feito por regra no `SRV-ADC-Nexus`.

## O Entra Connect é dono do que criou

Regra que vale para qualquer cliente: **se um objeto sai do escopo do Entra Connect, ele apaga esse objeto na nuvem.** Ele entende a saída do escopo como uma exclusão no AD.

Isso acontece quando:
- a floresta sai do conector;
- a OU deixa de ser sincronizada;
- o objeto muda para uma OU fora do filtro;
- uma regra de filtro passa a excluir o objeto.

### Cenário de erro: a "limpeza" que derruba a Nexus

Um analista tira a `nexus.lab` do escopo do `SRV-ADC-Acme`, achando que "a Nexus já tem o servidor dela". Nenhuma caixa foi migrada ainda.

**O que acontece no Tenant Origem:**
- as contas da Nexus vão para a lixeira (ficam lá por 30 dias);
- as pessoas não conseguem entrar: sem Outlook, sem Teams, sem OneDrive;
- os dados só existem na origem, então é o pior momento para isso acontecer;
- a lista de endereços da Acme também perde a Nexus, mas esse é o menor problema.

**O que fazer:**
1. Parar o agendador para não piorar:
   ```powershell
   Set-ADSyncScheduler -SyncCycleEnabled $false
   ```
2. Voltar a `nexus.lab` para o escopo do `SRV-ADC-Acme` e rodar uma sincronização completa.
3. Conferir se as contas voltaram. Como o `immutableId` é o mesmo, elas se religam ao objeto antigo. O que não voltar, restaurar pela lixeira dentro dos 30 dias.
4. Religar o agendador:
   ```powershell
   Set-ADSyncScheduler -SyncCycleEnabled $true
   ```

**Ordem para guardar:** estancar, confirmar, corrigir, provar.

### Por que pausar o agendador primeiro

O agendador é um despertador: a cada 30 minutos ele lê o AD e envia as diferenças para a nuvem, sem ninguém aprovar. Pausar é como fechar o registro antes de procurar o furo no cano. Com ele ligado:

- **o estrago cresce:** se mais OUs saírem do escopo, o próximo ciclo apaga mais gente;
- **a correção sai pela metade:** se o ciclo rodar enquanto você mexe no filtro, ele envia o estado errado;
- **você perde o controle da hora:** com ele pausado, você decide quando enviar, depois de conferir.

Pausar não desfaz nada que já foi apagado. E tem custo: alterações legítimas também ficam paradas, então a pausa é curta.

> **Para guardar:** pausar não conserta, só impede que piore enquanto você conserta.

### Depois de corrigir o filtro

"Esperar o próximo ciclo automático" não funciona: o agendador está pausado, então ele nunca vai rodar sozinho.

1. Mudou filtro de OU, o ciclo tem que ser completo:
   ```powershell
   Start-ADSyncSyncCycle -PolicyType Initial
   ```
   O `Delta` olha só o que mudou nos objetos e pode não reavaliar quem voltou para o escopo.
2. Conferir: contas fora da lixeira, login no Outlook e no Teams funcionando, nenhuma exclusão nova no export, **nos dois tenants**.
3. Religar o agendador. Esquecer isso é erro clássico: dias depois, contas novas "não aparecem na nuvem".

**Proteção que existe (mas não basta):** o *prevent accidental deletes* do Entra Connect trava o envio quando há mais de 500 exclusões de uma vez (valor padrão). Num cliente grande, ele seguraria o estrago. Num ambiente pequeno, como o lab, ele nunca dispara. Por isso não se confia só nele: qualquer mudança de escopo é feita com o agendador pausado e conferindo o que vai ser exportado antes.

### Cada Entra Connect decide sozinho

Se um usuário da `nexus.lab` vai para uma OU que o `SRV-ADC-Nexus` não sincroniza, mas o `SRV-ADC-Acme` sincroniza:

- **Tenant Origem:** nada muda.
- **Tenant B:** a conta vai para a lixeira do Entra ID. Se ela já estava casada no ODM, a migração dela falha até a conta voltar.

Cada servidor olha só o próprio escopo. A mesma mudança no AD pode ter efeitos diferentes em cada tenant.

### Quando o usuário volta para o escopo

| Tempo fora | O que acontece |
|---|---|
| Até 30 dias | O Entra Connect manda o mesmo `immutableId`, o Entra ID acha a conta na lixeira com essa âncora e **restaura**, com caixa e OneDrive |
| Mais de 30 dias | A conta já foi apagada para sempre, junto com a caixa e o OneDrive. Volta uma **conta nova e vazia**, com o mesmo `immutableId`. Numa migração, a origem ainda tem os dados: refazer o Match e migrar de novo com *Reset Migration* |

> **Para guardar:** dentro de 30 dias, a âncora traz a conta de volta da lixeira; depois disso, volta uma conta nova e vazia.

A âncora é uma ligação, não a conta em si. Enquanto o objeto está na lixeira, ela encontra ele. Depois de 30 dias, o objeto foi destruído e a âncora não tem mais nada para encontrar. Analogia: a âncora é o endereço, não a casa. Se a casa foi demolida, o endereço é o mesmo, mas a casa construída lá é nova.

### O que volta ao restaurar da lixeira (até 30 dias)

- **Volta:** todas as propriedades, o ObjectID, os grupos, as funções, as licenças e os aplicativos atribuídos. A caixa e o OneDrive voltam a ficar ligados à conta.
- **Cuidado com licença:** as licenças voltam mesmo que não haja nenhuma disponível. O cliente pode ficar com mais licenças em uso do que comprou.
- **Conta sincronizada se restaura pelo AD:** o Entra ID não é a fonte de autoridade dela. O jeito certo é voltar a conta para o escopo e deixar o Entra Connect restaurar. Restaurar pelo portal sem corrigir o AD não adianta: o próximo ciclo apaga de novo.
- **Não volta:** os e-mails que chegaram enquanto a conta estava excluída foram devolvidos ao remetente.
- **Depois de 30 dias:** nem o administrador nem o suporte da Microsoft conseguem restaurar.

> **Para guardar:** até 30 dias volta quase tudo; conta sincronizada se restaura pelo AD; e-mail que chegou nesse meio-tempo não volta.

Fonte: [Restore or remove a recently deleted user](https://learn.microsoft.com/entra/fundamentals/users-restore) e [Recover from deletions](https://learn.microsoft.com/entra/architecture/recover-from-deletions), Microsoft Learn.

## O Entra Connect precisa de trust para ler outra floresta?

**Não.** Ele usa uma conta de conector para cada floresta e entra em cada uma com a credencial dela. Precisa de:

- **DNS** para achar o DC da outra floresta;
- **rede** até o DC (LDAP 389, Kerberos 88, DNS 53, RPC);
- **a conta do conector** naquela floresta, com permissão de leitura (e mais, se usar writeback).

**Analogia:** o Entra Connect é um entregador com um crachá de cada prédio. A trust é um acordo entre os prédios para que um funcionário de um entre no outro com o crachá de origem.

**A prova no lab:** os dois Entra Connect já sincronizavam desde a montagem. A trust só foi criada na Fase 9, para o SID History: a Quest grava o SID antigo sem trust, mas, para o usuário migrado usar esse SID nos recursos da Acme, a Acme precisa confiar na Nexus.

> **Para guardar:** Entra Connect lê florestas com contas; trust serve para pessoas de uma floresta usarem recursos da outra.

## Por que o desenho importa num cliente real

O desenho é a primeira coisa que se confere, antes de abrir qualquer ferramenta. Sem saber **quem sincroniza o quê para onde**, os problemas aparecem depois e parecem bug:

| Sintoma | Causa no desenho |
|---|---|
| Grupo duplicado no destino | O ODM criou um grupo que também chegou pela sincronização |
| "A ferramenta não migrou" | O objeto é mestre no AD e a nuvem recusou a escrita |
| Usuários perdem acesso no meio do projeto | Alguém mexeu no escopo de um Entra Connect |
| Domínio não pode ser adicionado no destino | Um domínio só fica verificado em um tenant por vez |

## Perguntas para treinar

1. Por que o `SRV-ADC-Acme` lê duas florestas e o `SRV-ADC-Nexus` só uma? O que aconteceria se fosse diferente?
2. O que o Entra Connect faz com um usuário na nuvem quando esse usuário sai do escopo dele? Por quê?
3. Alguém tirou a `nexus.lab` do escopo do `SRV-ADC-Acme` antes do corte. Quais são os passos para recuperar?
4. Por que o *prevent accidental deletes* não protegeria o lab?
5. O que acontece com a floresta `nexus.lab` no fim do carve-out?
6. Qual produto da Quest migra uma caixa de correio? E um grupo do AD?
7. Por que pausar o agendador antes de ter certeza da causa?
8. O Entra Connect da Acme precisou de trust para ler a `nexus.lab`? Para que a trust serviu no lab?
9. Depois de corrigir um filtro de OU com o agendador pausado, qual ciclo você roda e o que não pode esquecer no fim?
10. Um usuário sai do escopo só do `SRV-ADC-Nexus`. O que acontece em cada tenant?
11. Esse usuário volta para o escopo depois de uma semana. E depois de 40 dias. O que muda?
12. O que volta e o que não volta quando um usuário é restaurado da lixeira? Por que restaurar pelo portal uma conta sincronizada pode não adiantar?
