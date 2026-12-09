# ODM Lab Toolkit

Menu em PowerShell para preparar, popular, diagnosticar e validar os tenants de um laboratório de migração tenant-to-tenant com o Quest On Demand Migration (ODM).

Nasceu do meu lab ([Entra Connect + Quest ODM no VMware](../../README.md)) para juntar num lugar só as tarefas que eu repetia toda hora: conferir licenças, preparar a conta de serviço do Power Platform, criar grupos de teste, padronizar senhas e validar o que migrou.

> Use só em tenant de laboratório ou com aprovação do cliente.

## O que tem no menu

| Opção | O que faz | Altera o tenant? |
|---|---|---|
| 1. Diagnóstico do tenant | Sincronização do AD, licenças livres, usuários (nuvem, sincronizados, convidados), administradores globais, status do Power Platform, apps da Quest e apps temporários esquecidos | Não |
| 2. Power Platform: Preparar | Service principal "Power Platform API", conta de serviço `svc-odm-pp`, licença (com opção de liberar uma de usuário de demonstração) e as roles Power Platform Administrator e Privileged Role Administrator | Sim |
| 3. Power Platform: Consentimentos opcionais | Confere e concede `PowerApps.Apps.Update` (origem, para a remediação automática) e `UserManagement.Users.Apply` (destino, para criar no Dataverse os usuários de co-owners e compartilhamentos) | Sim |
| 4. Power Platform: Verificar | Confere tudo o que o ODM precisa nos dois tenants, com resumo Origem x Destino | Não |
| 5. Power Platform: Ambientes | Lista os ambientes com tipo, Dataverse e estado, e avisa o que pode travar a migração (Trial, sem Dataverse, capacidade, Default do destino sem Dataverse) | Não |
| 6. Power Platform: Diagnóstico BAP | Mostra o que a API administrativa do Power Platform (BAP) devolve para os ambientes escolhidos, marca os campos vazios, confere se o Default do destino tem Dataverse e salva o JSON completo em `.\diagnosticos` | Não |
| 7. Usuários de teste | Cria e remove usuários cloud-only em lote, com prefixo e numeração | Sim |
| 8. Grupos e Teams do piloto | Team privado com canal Geral, canal padrão Projetos e canal privado (cada um com conversa, resposta e arquivo), grupo do Microsoft 365 sem Team (conversa e arquivo) e grupo de segurança | Sim |
| 12. Objetos do Exchange | Lista de distribuição, grupo de segurança com e-mail, contato, caixa compartilhada (FullAccess e SendAs) e caixa de sala, todos com o sufixo -Cloud. No fim, mostra todos os LAB-* e se cada um veio da nuvem ou do AD | Sim |
| 13. VMs do lab | Painel com as VMs da biblioteca do VMware Workstation (estado, IP, RAM, resumo do lab) e histórico das ações em `logs\vm-historico.log`. Liga, reinicia ou desliga na ordem do lab: DCs primeiro na subida (esperando o AD), por último na descida. Tudo, só os DCs, as escolhidas ou todas de uma vez. Tira e lista snapshots, sugerindo desligar antes. Liga em segundo plano, pula o que já está no estado pedido, deixa templates fora do lote, confere a RAM, avisa de VM suspensa (hora atrasada) e de trava .lck, e oferece desligar à força | Sim |
| 14. Grupos de teste no AD | Cria, no `CN=Users` da floresta escolhida, uma lista de distribuição e um grupo de segurança universais com `mail` e `proxyAddresses`, e um grupo de segurança global sem e-mail (sufixo -NexusAD ou -AcmeAD). Roda dentro do DC pelo VMware Tools (`vmrun runProgramInGuest`), sem rede nem WinRM entre o PC e o domínio | Sim |
| 15. Sincronizar Entra Connect | Roda o ciclo Delta no SRV-ADC escolhido (ou nos dois), espera terminar e mostra o resultado de cada conector, também de dentro da VM | Sim |
| 9. Senhas: Nuvem | Padroniza a senha das contas de nuvem, com nível de risco e alerta em cada uma | Sim |
| 10. Senhas: AD local | Padroniza a senha no AD (rodar no controlador de domínio) | Sim |
| 11. Kit de validação | Cria conteúdo conhecido nas contas de teste e valida a migração em 6 camadas, com relatório HTML | Depende do modo |

Na primeira execução sem `-Origem` e `-Destino`, o toolkit pergunta os dois tenants. A tecla `T` no menu troca os tenants a qualquer momento.

## Regras que valem para tudo

- **Confere o tenant em todo login.** Os dois tenants Developer do lab se chamam "Contoso" e o Windows mostra todas as contas em cache na janela de login. Se o login cair no tenant errado, o toolkit para antes de mudar qualquer coisa.
- **Modo simulação.** Tecla `S` no menu, ou `-Simular`. Faz login e lê o tenant, mas só mostra o que faria.
- **Confirmação antes de mudar.** Remoção de usuários pede para digitar `EXCLUIR`.
- **Senhas não ficam gravadas.** São pedidas na hora, ocultas, com checagem de complexidade.
- **Pode rodar de novo.** Grupos, roles, licenças e service principal são conferidos antes; o que já existe é mantido.
- **Log de tudo** em `.\logs`.

### Senhas: níveis de risco

As opções de senha mostram todas as contas, separadas por cor:

| Nível | Quem | Como entra na troca |
|---|---|---|
| Comum (verde) | Usuário sem role administrativa | Opção "Só as comuns" |
| Admin (amarelo) | Qualquer role administrativa no Entra, ou `adminCount = 1` no AD | Opção "Comuns e admins", com aviso |
| Crítica (vermelho) | A conta em uso, a conta delegada do ODM e os Global Administrators (no AD, administradores do domínio) | Só em "Todas" ou escolhendo na lista, digitando `CONFIRMO` |

Cada conta crítica mostra o motivo do alerta. A conta delegada do ODM, por exemplo, avisa que depois da troca é preciso fazer o Re-Grant Consent do Power Platform no On Demand.

Ficam de fora sempre, porque não dá ou quebra o ambiente:

| Onde | Fica de fora |
|---|---|
| Nuvem | Usuários sincronizados do AD (a senha vem do Password Hash Sync: troque no AD) e convidados (a senha é do tenant deles) |
| AD | `krbtgt` (troca fora de hora quebra os tickets Kerberos) e as contas do Entra Connect (`MSOL_`, `AAD_`, `Sync_`) |

Nas outras opções, liberar licença e remover usuários continuam ignorando administradores, sincronizados e a conta delegada do ODM.

## Como usar

```powershell
# uma vez, depois de baixar
Unblock-File .\odm-lab-toolkit.ps1

.\odm-lab-toolkit.ps1

# outros tenants
.\odm-lab-toolkit.ps1 -Origem contoso.onmicrosoft.com -Destino fabrikam.onmicrosoft.com

# começar em simulação
.\odm-lab-toolkit.ps1 -Simular
```

Se a política de execução bloquear: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`.

Os módulos `Microsoft.Graph.Authentication` e `Microsoft.PowerApps.Administration.PowerShell` são instalados na primeira vez que forem necessários. A opção 10 usa o módulo `ActiveDirectory` do controlador de domínio.

## Estrutura

Um arquivo só, `odm-lab-toolkit.ps1`, dividido em seções: configuração, funções comuns, diagnóstico, Power Platform, usuários, senhas, grupos e Teams, kit de validação e menu. O kit roda dentro de uma função, então as funções internas dele não se misturam com as do toolkit. As pastas `logs` e `diagnosticos` são criadas na primeira execução, ao lado do script, e ficam fora do Git (`.gitignore`). O JSON do diagnóstico tem o ID do tenant e IDs internos: trate como dado do cliente.

## O que continua manual no Power Platform

- Primeiro login da conta de serviço, registro do MFA e o consentimento **Migration - Power Platform** no On Demand (Tenants > Edit Consents), feito com a conta de serviço. Os consentimentos opcionais ficam na opção 3.
- A security role **System Administrator** da conta de serviço dentro de cada ambiente. É uma role do Dataverse, não do Entra. A opção 5 lista os ambientes com o link direto para cada um no Power Platform admin center.

## Lições do lab que viraram regra no código

- Conferir o tenant depois do login, sempre, quando há mais de um tenant na mesma máquina.
- O `New-MgServicePrincipal` do "Power Platform API" devolve 409 quando ele já existe. O toolkit consulta antes e trata o 409 como "já existe".
- Tenant Developer costuma estar com as licenças todas distribuídas. Conta de serviço precisa de licença prevista no planejamento.
- Usuário sincronizado do AD tem a senha controlada pelo Password Hash Sync: trocar na nuvem não adianta.
- Senha da conta delegada definida antes do consentimento, porque trocar depois obriga a reconceder no ODM.
- O Default do **destino** sem Dataverse quebra o Validate de soluções com app model-driven. As opções 5 e 6 avisam quando encontram isso.

## Ver também

- [Guia ODM M365: Power Platform](../../docs/odm-m365/power-platform.md), onde o toolkit aparece nos pré-requisitos.
- [Passo 7 do guia](../../docs/odm-m365/power-platform.md#passo-7-validate-): a investigação do erro *"() BAP returned unusable environment metadata"* que deu origem à opção 6.
