# Parte 3. Nuvem x AD: os três caminhos de um objeto até o destino

Anotações de revisão do teste de 08/12/2026, com objetos criados na nuvem da origem e no AD `nexus.lab`. Leia, feche o arquivo e tente responder as perguntas do fim sem olhar.

> **Status:** em estudo. Este arquivo vai sendo completado durante a parte.

## O que foi criado no teste

| Onde | Objetos |
|---|---|
| Nuvem da origem | `LAB-DL-Cloud` (lista de distribuição), `LAB-MESG-Cloud` (grupo de segurança com e-mail), `LAB-Contato-Cloud` (contato), `LAB-Compartilhada-Cloud` (caixa compartilhada com FullAccess e SendAs), `LAB-Sala-Cloud` (sala) |
| AD `nexus.lab` (sincroniza para os dois tenants) | `LAB-DL-NexusAD` e `LAB-MESG-NexusAD` (universais, só com `mail` e `proxyAddresses`), `LAB-SG-NexusAD` (segurança global, sem e-mail) |

## O conceito: quem é o dono manda

Todo objeto tem um dono: ou nasceu na nuvem, ou nasceu no AD e foi sincronizado.

**Analogia: documento original x cópia autenticada.** O objeto do AD é um documento registrado em cartório: o original fica no AD e a nuvem recebe uma cópia autenticada. Não se rasura a cópia; muda-se o original. O objeto criado na nuvem só existe ali e pode ser editado direto.

## Os três caminhos

| Onde nasceu | Exemplo | Como chega ao Tenant B | Quem trabalha |
|---|---|---|---|
| Nuvem da origem | `LAB-DL-Cloud` | Não chega sozinho | **ODM**: o Migrate cria no destino |
| AD `nexus.lab` | `LAB-DL-NexusAD` | Já chega pela sincronização | **Ninguém migra.** O ODM só casa (Match) |
| AD `acme.lab` | (próximo teste) | Só depois de ir para a `nexus.lab` | **Directory Sync**, e depois o Entra Connect |

**Por que foi assim:**
- Os `-NexusAD` nasceram na `nexus.lab`, que o `SRV-ADC-Nexus` lê. Chegaram ao Tenant B antes do ODM. Migrar seria escrever numa cópia autenticada; o ODM só precisou saber que já existiam (Match por `mailNickname`).
- Os `-Cloud` só existiam na nuvem da origem. Sem par no destino, o Migrate criou (Parte 2: sem par, o Migrate cria). Aqui, criar era o que se queria.

## Como provar de onde veio um objeto

| Onde olhar | Nuvem | AD |
|---|---|---|
| Exchange Online, `IsDirSynced` | `False` | `True` |
| Graph, `onPremisesSyncEnabled` | vazio | `true` |
| ODM, coluna *Sync* | nuvem simples | nuvem com setas |
| Editar no portal | funciona | bloqueado ("edite no AD") |

```powershell
Get-Recipient LAB-DL-NexusAD | Select-Object Name, RecipientTypeDetails, IsDirSynced
```

No Graph, `Get-MgUser` e `Get-MgGroup` só trazem a propriedade se ela for pedida: `-Property OnPremisesSyncEnabled`.

## O que dá errado num cliente

| Situação | O que está por trás |
|---|---|
| "A ferramenta não migrou metade dos grupos" | Esses grupos já chegaram pela sincronização; o ODM só casou |
| Grupo duplicado no destino | O Match rodou antes de a sincronização trazer o grupo; sem par, o Migrate criou um. Depois chegou o original. Ordem certa: primeiro a sincronização, depois o Match |
| "Não consigo editar o grupo no portal" | O grupo é mestre no AD; a alteração é feita no AD |

> **Para guardar:** nasceu no AD, o AD manda e a sincronização entrega; nasceu na nuvem, o ODM leva.

## Perguntas para treinar

1. Por que os grupos `-NexusAD` não precisaram ser migrados pelo ODM, e os `-Cloud` precisaram?
2. Como você prova, por comando, que um grupo veio do AD?
3. O que dá errado se o Match rodar antes de a sincronização trazer um grupo do AD?
4. Um cliente diz que não consegue editar um grupo no portal depois da migração. O que você responde?
