# Como criar um preset do KOnnotation Suite

Guia pra pensar em presets fora daqui (num caderno, noutro chat, com outra pessoa) e trazer prontos.

---

## 1. O que é um preset

Um preset é um **jeito de marcar livros**: um conjunto de categorias de destaque, rótulos e disfarces que combinam entre si.

O KOnnotation Suite vem com alguns presets prontos:

- **KS special**: ficção. O que você sentiu, as frases para guardar, a trama e o que retomar depois.
- **Notice and Note inspired**: ficção, a partir do método de Beers e Probst.
- **How to Mark a Book inspired**: não ficção e clássicos, a partir das marcas de Mortimer Adler.
- **Vanilla+**: o mais simples. As categorias têm o nome do disfarce que usam e os rótulos, o nome das cores do tema em uso. O "Começar em branco" parte dele.

A pessoa escolhe um preset padrão pra todos os livros e, se quiser, outro em cada livro.

Um preset leva nomes, rótulos, textos, disfarces e marcas na margem. Não leva livros nem destaques.

---

## 2. As regras que não mudam

Estas regras vêm do KOReader e não dá pra fugir delas.

| Regra | Por quê |
|---|---|
| **No máximo 4 categorias de destaque** | O KOReader guarda cada destaque com um de 4 estilos: marca-texto, sublinhado, riscado, invertido. Cada categoria usa um deles |
| **Cada categoria tem uma posição fixa** | Categoria 1 = gravada como marca-texto · Categoria 2 = sublinhado · Categoria 3 = riscado · Categoria 4 = invertido. A posição não aparece pra quem lê, mas define como o livro guarda o destaque |
| **A ordem no arquivo é a ordem das abas** | As categorias aparecem no painel na ordem em que estão escritas no arquivo. Dá pra escrever a Categoria 4 antes da Categoria 3, por exemplo, sem mudar como o livro guarda cada um |
| **Até 10 rótulos por categoria** | Um por cor |
| **As 10 cores são as mesmas em todas as categorias** | O que muda é o nome que cada cor ganha em cada categoria |
| **Dá pra usar menos de 4 categorias** | A categoria que sobrar fica desligada e não aparece no painel |
| **Dá pra usar menos de 10 rótulos** | A cor que sobrar fica sem rótulo e não aparece no painel. No plugin, ela continua em **Categorias e rótulos**, entre as desativadas, com o nome da cor: quem quiser usar dá um rótulo a ela |
| **Rótulo desativado, com o texto guardado** | No arquivo `.json`, um rótulo com `"enabled": false` não aparece no painel, mas o plugin guarda o nome e o texto. É o que acontece quando a pessoa segura uma cor em **Categorias e rótulos** |

**As 10 cores, sempre nesta ordem:**

| # | Cor | Exemplo do KS special (senti) |
|---|---|---|
| 1 | vermelho | aff! |
| 2 | laranja | oi?! |
| 3 | lilás | amei |
| 4 | amarelo | kkkk |
| 5 | verde | que fofo |
| 6 | rosa | aconchego |
| 7 | azul | ai, doeu |
| 8 | turquesa | me pegou |
| 9 | marrom | em choque |
| 10 | cinza | outro |

**Dica:** quando der, use a mesma cor para ideias parecidas em categorias diferentes. No KS special, o azul é "ai, doeu" no que você sentiu, "dolorida" na frase e "perda" na trama. Assim a cor já diz alguma coisa antes de você ler o rótulo.

---

## 3. O que preencher

### 3.1. O preset

| Campo | O que é | Tamanho |
|---|---|---|
| Nome | Aparece na lista de presets | Curto, até umas 3 palavras |
| Ícone (opcional) | Aparece ao lado do nome, na lista de presets e no guia. Um dos ícones da margem: aviso, estrela, coração, brilho, etc. | 1 palavra |
| Descrição | Uma frase que diz pra quem ou pra quê serve. Aparece na lista de presets | 1 frase |
| Autoria (opcional) | Seu **apelido** (ou @), nunca nome real ou e-mail: o preset pode ser compartilhado. Aparece como "por apelido" na lista de presets e na visão geral | Até 40 letras |

**Preset de outra pessoa:** quem criou continua como autoria e não sai. Quem adapta acrescenta o próprio apelido depois, com **feat.**: `por fulana feat. ciclano`. No arquivo: `"author": "fulana"` e `"feat": ["ciclano"]`. Preset sem autoria que alguém adaptou aparece como `por unknown feat. ciclano`.

### 3.2. Cada categoria de destaque (até 4)

| Campo | O que é | Tamanho |
|---|---|---|
| Nome | Aparece nas abas do painel | 1 palavra, de preferência curta (cabem 4 lado a lado) |
| Sobre a categoria | Na visão geral e no guia do preset: o que entra nesta categoria e pra que serve | 2 ou 3 frases, até 270 caracteres |
| Disfarce | Como aparece no texto | Um da lista abaixo |
| Símbolo na margem | Opcional | Nenhum, um ícone ou uma etiqueta |

**Disfarces possíveis:** marca-texto · barra lateral · sublinhado · sublinhado duplo · ondulado · zigue-zague · tracejado · pontilhado · riscado · contorno · contorno grosso · sublinhado fino · sublinhado grosso · listras leves · listras densas · pontinhos · ondas · diagonal · quadriculado · trama · invertido · nenhum.

**Nenhum disfarce:** a marcação não aparece no texto. Por isso vale pôr um ícone ou uma etiqueta na margem para essa categoria: tocar nele mostra o trecho destacado (fica cinza) e abre o painel.

O disfarce muda só a aparência: o livro continua guardando o estilo da posição da categoria. Qualquer categoria pode usar qualquer disfarce.

**Ícones possíveis na margem** (os nomes ficam em inglês): warning · spoiler · heart · broken heart · laugh · star · sparkles · gem · key · lightning · fire · flag · pin · place · character · footprints · swords · puzzle · magnifier · question · light bulb · eye · quotes · asterisk. A pessoa também pode usar um ícone próprio.

**Etiqueta na margem:** texto de até 3 caracteres, como TW, CW, +18.

Use símbolo na margem só no que precisa ser achado de longe, folheando, como avisos e favoritos. Se toda categoria tiver símbolo, nenhum se destaca.

### 3.3. Cada rótulo (até 10 por categoria)

| Campo | Onde aparece | Tamanho | Obrigatório? |
|---|---|---|---|
| Rótulo | No botãozinho colorido do painel | 1 ou 2 palavras, até uns 12 caracteres | Sim |
| Texto | No guia, na visão geral do preset e ao segurar o dedo no rótulo | 1 ou 2 frases dizendo quando usar, até 100 caracteres | Não |

Pode ter emoji ou pontuação no rótulo (como "!!!!!!!!" ou ":O"), mas teste se fica legível pequeno.

### 3.4. Idiomas

- **Um idioma basta.** Escolha o idioma em que vai escrever entre os idiomas que o KOReader oferece (os mesmos do menu de idioma dele).
- **Traduções são opcionais**, um extra, e só se fazem no criador de presets (a página), não dentro do plugin. (Só os quatro presets que vêm com o plugin já têm cinco idiomas.) Dá pra acrescentar outros idiomas depois, no mesmo formato (em inglês os campos são Name, About the category, label, text).
- No arquivo, cada idioma usa o código curto de duas letras: `pt`, `en`, `es`, `fr`, `de`, `zh`... "Português do Brasil" e "Português" ficam os dois em `pt`.
- O nome do preset pode ser o mesmo em todos os idiomas.
- Se faltar um texto no idioma de quem lê, o plugin mostra o inglês; se não tiver inglês, o primeiro que tiver.

### 3.5. Campo em branco nunca fica sem nome

Se uma categoria ou um rótulo ficar sem nome (ou a categoria estiver desligada), ele é gravado com o nome de exemplo: o do disfarce (Realce, Sublinhado, Riscado, Invertido...) e o da cor (vermelho, laranja...). Enquanto ninguém muda, o plugin mostra o nome da cor no tema em uso e o do disfarce escolhido. Assim nada fica sem nome, e dá pra trocar depois.

---

## 4. Perguntas pra pensar antes de começar

1. **Pra quem é?** Pra qual leitor e qual tipo de livro?
2. **O que a pessoa quer encontrar depois?** Um preset bom nasce do que você quer reler, citar, resenhar ou estudar.
3. **Quais são as 2 ou 4 grandes razões pra marcar?** Essas razões viram as categorias.
4. **As categorias se confundem?** Se você hesita entre duas categorias ao marcar, eles estão parecidos demais.
5. **Os rótulos de uma mesma categoria se confundem?** Se dois rótulos servem pro mesmo trecho, junte ou deixe um mais específico.
6. **Precisa mesmo de 10?** Menos rótulos marcam mais rápido. 5 ou 6 bons valem mais que 10 confusos.
7. **Tem um "outro"?** Costuma ser útil ter uma última cor (o cinza) pra "outro, escrevo na nota".
8. **O disfarce combina com a categoria?** Disfarce forte (marca-texto cheio) pra o que é frequente e importante; disfarce leve (sublinhado, pontilhado) pra o que é frequente e pequeno; disfarce raro e marcante (sublinhado duplo, contorno) pra o que é raro.

---

## 5. Modelo pra preencher

Copie e preencha. Deixe em branco o que não for usar.

```
PRESET
Nome:
Autoria:
Ícone:
Descrição:

CATEGORIA 1 (gravado como marca-texto)
Nome:
Sobre a categoria:
Disfarce:
Símbolo na margem:
Rótulos:
  1 vermelho   | rótulo: | texto:
  2 laranja    | rótulo: | texto:
  3 lilás      | rótulo: | texto:
  4 amarelo    | rótulo: | texto:
  5 verde      | rótulo: | texto:
  6 rosa       | rótulo: | texto:
  7 azul       | rótulo: | texto:
  8 turquesa   | rótulo: | texto:
  9 marrom     | rótulo: | texto:
 10 cinza      | rótulo: | texto:

CATEGORIA 2 (gravado como sublinhado)
(igual à categoria 1)

CATEGORIA 3 (gravado como riscado)
(igual à categoria 1)

CATEGORIA 4 (gravado como invertido)
(igual à categoria 1)

ENGLISH
(tudo de novo, em inglês, no mesmo formato)
```

Exemplos completos neste formato: os arquivos dos presets How to Mark a Book inspired e Notice and Note inspired.

---

## 6. Exemplo completo: KS special

### As 4 categorias

| Posição | Nome | Disfarce | Margem |
|---|---|---|---|
| 2 · sublinhado | senti | ondulado | nenhum |
| 1 · marca-texto | frase | marca-texto | nenhum |
| 4 · invertido | trama | sublinhado grosso | ícone Star |
| 3 · riscado | retomar | pontilhado | ícone Question |

### Rótulos de cada categoria

| Cor | senti | frase | trama | retomar |
|---|---|---|---|---|
| vermelho | aff! | afiada | conflito | debater |
| laranja | oi?! | enigmática | mistério | entender |
| lilás | amei | favorita | romance | reler |
| amarelo | kkkk | sagaz |  | mostrar |
| verde | que fofo | charmosa | amizade |  |
| rosa | aconchego | carinhosa | gentileza |  |
| azul | ai, doeu | dolorida | perda |  |
| turquesa | me pegou | essencial | hora H | pesquisar |
| marrom | em choque |  | virada | teoria |
| cinza | outro | outra | outro | outro |

### Uma categoria inteira, com todos os campos: frase

O preset completo, com as 4 categorias e os textos em português e inglês, está no arquivo `presets/ks-special.md`.

| Cor | Rótulo | Texto |
|---|---|---|
| vermelho | afiada | Diz algo duro em poucas palavras, e acerta em cheio. |
| laranja | enigmática | Esconde alguma coisa. Sinto que significa mais do que diz. |
| lilás | favorita | O tipo de frase que eu escreveria na primeira página de um caderno. |
| amarelo | sagaz | Humor inteligente: uma resposta rápida, uma piada bem colocada. |
| verde | charmosa | Conquista pela leveza e por um jeito só dela de dizer as coisas. |
| rosa | carinhosa | Afeto em forma de palavras, com cuidado e calor. |
| azul | dolorida | Tristeza, saudade ou perda, ditas de um jeito bonito. |
| turquesa | essencial | Se eu só pudesse guardar uma frase para explicar o livro, talvez fosse esta. |
| cinza | outra | Vale guardar por outro motivo. Explico na nota. |

---

## 7. Se for pensar junto com outra IA

Cole este guia inteiro numa conversa nova e acrescente, por exemplo:

> Quero criar um preset do KOnnotation Suite para **[quem / que tipo de livro]**. Siga as regras do guia (até 4 categorias, até 10 rótulos por categoria, as 10 cores na ordem). Primeiro me proponha só as categorias (nome, sobre a categoria e disfarce) e espere eu aprovar. Depois proponha os rótulos de uma categoria por vez, com o texto de cada um. No fim, me entregue tudo preenchido no modelo da seção 5, primeiro em português e depois em inglês, seguindo a seção 3.4.

Quando trouxer o modelo preenchido, é só colar aqui que eu transformo no arquivo do preset.
