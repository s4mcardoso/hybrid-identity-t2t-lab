# Parte 2. Identidade: como origem e destino reconhecem a mesma pessoa

Anotações de revisão da sessão de estudo. Leia, feche o arquivo e tente responder as perguntas do fim sem olhar.

> **Status:** em estudo. Este arquivo vai sendo completado durante a parte.

## O conceito

Antes de mover qualquer dado, a ferramenta precisa saber: **"o João da origem é qual João do destino?"** Essa ligação é o **Match** (casamento). Sem ele, o ODM não sabe para onde levar a caixa, o OneDrive ou o Teams de ninguém.

**Analogia:** cadastro num hospital novo. Procurar pelo **nome** pode achar outro "João Silva". Procurar pelo **endereço** falha quando a pessoa se muda. O que nunca muda e nunca se repete é o **CPF**.

| Atributo | Na analogia | Força | Cuidado |
|---|---|---|---|
| `immutableId` | CPF | O mais forte: único e não muda | Grupo não tem |
| `mailNickname` | Apelido combinado dos dois lados | Bom | Precisa ser igual nos dois tenants |
| `mail` | Endereço de casa | Médio | Muda quando o domínio muda |
| `employeeId` | Matrícula do RH | Bom | Só se o RH mantém nos dois lados. Grupo não tem |
| `displayName` | Nome | O mais fraco | Repete e muda |

## Ligando ao lab

- O `immutableId` na nuvem (`onPremisesImmutableId`) vem do `ms-DS-ConsistencyGuid` do AD. Como o mesmo usuário da `nexus.lab` vai para os dois tenants, ele tem **o mesmo `immutableId` nos dois lados** (print `07-immutableid-lado-a-lado`).
- No ODM, os usuários foram casados por `immutableId` (prints `53-odm-match-atributos` e `56-odm-contas-casadas`).
- Grupo não tem `immutableId` nem `employeeId`. Por isso os grupos `-NexusAD` casaram por `mailNickname` (ver Parte 4).
- O que sobra sem par se resolve por **arquivo**, o *Map from File* (print `54-odm-map-csv`), aprovado pelo cliente.

## Por que o `displayName` é a chave mais fraca

| Falha | O que acontece no Match | Estrago |
|---|---|---|
| **Repete:** dois "João Silva" | Casa a pessoa **errada** | A caixa de um vai parar na conta do outro: vazamento de dados |
| **Muda:** "Ana Souza" virou "Ana Souza Lima" | **Não casa** | O Migrate cria uma conta nova e a pessoa fica duplicada |
| **Formato diferente:** "Silva, João" x "João Silva", sufixo "(Nexus)", acento | **Não casa** | Mesmo efeito: conta duplicada |

> **Para guardar:** nome repetido casa errado; nome mudado não casa.

## O Match errado é o erro mais grave

Pior do que um erro que trava tudo, porque ninguém percebe:

- **Casou errado:** dados de uma pessoa vão para a conta de outra. Só aparece quando o usuário abre um e-mail que não é dele.
- **Não casou:** o Migrate cria uma conta nova no destino.

Por isso se usa sempre a chave mais forte disponível, e o que sobra é tratado com um arquivo revisado pelo cliente, nunca com "parece ser o mesmo".

## O que o Migrate faz com quem não casou

O Migrate de contas olha cada conta da origem:

- **tem par:** usa a conta do destino que já existe;
- **não tem par:** **cria uma conta nova** no destino.

Ele não sabe diferenciar "essa pessoa não existe no destino" de "existe, mas eu não achei".

**Analogia:** uma mudança com caixas etiquetadas pelo nome do quarto. Para cada caixa sem etiqueta, o motorista monta um quarto novo em vez de colocar no quarto certo.

### Cenário: "roda em todo mundo, depois a gente vê"

3.000 usuários, 2.985 casaram por `immutableId` e 15 ficaram sem par. Se rodar o Migrate em todos, os 15 que já existiam no destino:

- ficam com **duas contas** no destino;
- têm caixa, OneDrive e Teams migrados para a conta **nova**, e entram pela outra sem achar nada;
- consomem licença à toa;
- dão muito mais trabalho para desfazer do que teria dado esperar.

**O que fazer no lugar:**

1. Rodar o Migrate **só nos 2.985 casados**. O prazo não para.
2. Descobrir por que cada um não casou. Motivos comuns:
   - conta criada direto na nuvem (não tem `immutableId`);
   - conta recriada no AD (âncora nova);
   - ex-funcionário;
   - alguém de fora da separação que entrou no escopo por engano.
3. Decidir caso a caso:
   - existe no destino → casar por arquivo (*Map from File*);
   - não deve ir → excluir da migração;
   - precisa ir com outro nome → *Map to new account*.
4. O cliente aprova o arquivo antes de rodar.

> **Para guardar:** sem par, o Migrate cria. Quem não casou não migra até alguém decidir o que ele é.

## Perguntas para treinar

1. Por que o `displayName` é a chave mais fraca? Dê dois exemplos e o estrago de cada um.
2. De onde vem o `immutableId` de um usuário sincronizado, e por que ele é igual nos dois tenants no lab?
3. Por que os grupos não casam por `immutableId`? Por qual atributo eles casaram no lab?
4. O que o Migrate de contas faz com uma conta que não casou? Por que isso é um problema se a pessoa já existe no destino?
5. Sobraram 15 contas sem par e o prazo está apertado. O que você faz?
6. Quando você usaria *Map to new account*?
