<div align="center">

<img src="docs/readme/hero.webp" width="900" alt="KOnnotation Suite: uma suíte de leitura ativa para o KOReader. Dois leitores mostram uma página com destaques e o painel">

[English](README.md) · Português

[O que ele faz](#o-que-ele-faz) · [Passo a passo](#passo-a-passo) · [ZenOS e Annotations Viewer](#funciona-com-o-zenos-e-o-annotations-viewer) · [Presets](#presets) · [Criadores de presets e figurinhas](#crie-presets-e-figurinhas-no-navegador) · [Instalar](#instalar) · [Wiki](https://dd-bug.github.io/wiki/) · [O que foi testado](#o-que-foi-testado) · [Agradecimentos](#agradecimentos)

</div>

O **KOnnotation Suite** é uma **suíte de leitura ativa** (*active reading suite*) para o [KOReader](https://github.com/koreader/koreader): você lê conversando com o livro, e o que sentiu e pensou fica guardado na página.

- **Destaques com sentido.** Cada um ganha uma **categoria** (o que você sentiu, uma frase, a trama) e um **rótulo** ("kkkk", "favorita", "virada").
- **Notas fáceis de ver.** Toque num destaque e a nota abre ali mesmo, ao lado do texto.
- **Emojis e figurinhas.** Ponha emojis nas notas e cole figurinhas na página, cada uma ligada à sua nota.

Funciona no KOReader puro e com o [ZenOS](https://github.com/xZenLabs/zen-os): quase todas as telas são iguais nos dois; onde muda, aparecem lado a lado. As imagens estão em inglês, mas o plugin fala português, inglês, espanhol, francês e italiano.

Esta página é o passeio. Para o passo a passo de cada coisa, há uma [wiki](https://dd-bug.github.io/wiki/), nos mesmos cinco idiomas.

<img src="docs/readme/idea.webp" width="900" alt="A mesma página sem o plugin e com ele">

## O que ele faz

| Você pode… | Como |
|---|---|
| **Marcar** | Categoria e rótulo num painel pequeno, ao lado do texto |
| **Anotar** | Notas com emojis, kaomoji e emoticons clássicos |
| **Guardar palavras** | Uma palavra do dicionário fica no livro com o significado, a um toque de distância |
| **Colar figurinhas** | Em qualquer lugar da página. Elas acompanham o texto quando a letra muda |
| **Encolher para caber** | O *Auto* encolhe a figurinha para ela caber na margem e não cobrir o texto |
| **Abrir espaço** | As margens do livro também podem aumentar para caber as figurinhas |
| **Reconhecer de longe** | 21 disfarces, 24 símbolos na margem, etiquetas e ícones seus |
| **Mudar as cores** | Nove temas de cores, com nomes de livros |
| **Ler sem depender da cor** | Um símbolo para cada cor, se algumas parecem iguais para você ou se a sua tela não tem cor |
| **Escolher um preset** | Quatro incluídos, cinco exemplos para copiar, ou o seu. Um por livro, se quiser |
| **Ter mais figurinhas** | Uma [biblioteca com 14 pacotes grátis](https://dd-bug.github.io/#/biblioteca), prontos para baixar |
| **Criar no navegador** | Um [criador de presets e um de figurinhas](https://dd-bug.github.io/), sem instalar nada |
| **Reencontrar** | Busca e filtro por categoria ou rótulo |
| **Exportar** | Os destaques saem do KOReader com a categoria e o rótulo |
| **Combinar com outros** | Entra no ZenOS e no Annotations Viewer, se você usar |
| **Sincronizar com o BookOrbit** | Destaques e notas passam pela sincronização dele, e as figurinhas voltam junto |
| **Sair quando quiser** | Os destaques são do próprio KOReader. Sem o plugin, eles continuam no livro |

> **Situação: a caminho da 1.0.** Uso no meu Kindle, e cada versão é testada no emulador do KOReader.

## Passo a passo

### Primeira vez

Na primeira vez que você abre um livro depois de instalar, aparece uma configuração curta. Você escolhe o idioma, um preset (o KS special já vem marcado como sugestão), as categorias e os disfarces que quer, e o que acontece ao selecionar um trecho. No fim dá para treinar, sem mexer no livro. Numa tela sem cor, um passo a mais oferece um símbolo para cada cor.

Sem tempo agora? *Usar o padrão* deixa tudo funcionando com o Vanilla+. Nada ali é definitivo: dá para mudar tudo depois, no menu do plugin.

<img src="docs/readme/setup.webp" width="900" alt="A configuração rápida">

### Marcar, reler, anotar

Tudo começa com o gesto que você já conhece: segurar uma palavra, arrastar e tocar em Destacar. Em vez de só uma cor, abre um painel pequeno ao lado do texto.

<img src="docs/readme/walk-mark.webp" width="900" alt="Cinco passos: selecionar, abrir o painel, escolher categoria e rótulo, voltar ao destaque, escrever uma nota">

1. **Selecione o texto** e toque em Destacar, no menu que você já usa.
2. **O painel abre** com a última combinação usada, sem cobrir o trecho. Quer menos toques? Em *Ao marcar* › *Ao selecionar um trecho*, o painel pode abrir direto, ou o *Smart Highlight* pode marcar na hora com a sua última combinação. Quando o painel abre sozinho, o trecho só vira destaque quando você toca num rótulo: antes disso, dá para ajustar, traduzir ou desistir. Se você for direto para a nota ou a figurinha, ele é marcado com a última combinação, e dá para trocar depois.
3. **Escolha a categoria e o rótulo.** A categoria responde "por que marquei?" e o rótulo, "o que achei?". O trecho muda enquanto você toca.
4. **Volte quando quiser:** toque no destaque e a ficha dele abre, com a nota. *Trocar* abre os rótulos de novo, e a lixeira apaga, com a opção de desfazer. Se ainda não há nota, os rótulos já aparecem abertos.
5. **Escreva uma nota**, se quiser: toque no lápis. O botão Emoji tem emojis, kaomoji e emoticons clássicos, e lembra os que você mais usa. Escolheu o errado? O botão de apagar, no canto, tira da nota, e a janela continua aberta.

### Palavras e significados

Procurou uma palavra? Guarde com o significado, ali mesmo onde você a encontrou.

<img src="docs/readme/words.webp" width="900" alt="Dois passos: o dicionário com o botão Guardar com significado e a palavra guardada, com o significado na ficha">

No dicionário, toque em **Guardar com significado** (no ZenOS, fica embaixo dos ícones). A palavra ganha um contorno só dela, diferente dos seus destaques, e o significado vai para a nota. Toque na palavra quando quiser reler. Para desligar: menu do plugin › *Dicionário e plugins* › *Guardar palavras com o significado*. As palavras já guardadas continuam no livro.

### Figurinhas

Tem trecho que não precisa de palavras. A figurinha responde com uma expressão, direto na página, como num livro de papel.

<img src="docs/readme/walk-sticker.webp" width="900" alt="Oito passos para colar e ajustar uma figurinha">

1. **Toque no botão de figurinha**, no painel ou na ficha.
2. **Escolha uma.** Cada aba é um pacote, e a estrela guarda as recentes e as mais usadas. Ela já aparece na página, ao lado do trecho.
3. **Leve para onde quiser:** na margem, entre linhas ou em cima do texto. Toque no lugar, arraste ou use as setas para acertar. Enquanto você arrasta, o cartão sai da frente.
4. **Ajuste no mesmo cartão.** P, M e G são uma, duas e três linhas de texto. Os botões − e + acertam o tamanho aos poucos, e as setas curvas giram. A *Transparência* deixa o texto aparecer por baixo: para usar, segure o cadeado.
5. **Toque em Pronto.** Nada é guardado antes disso, e Cancelar desfaz tudo. A figurinha fica presa à palavra mais próxima e acompanha o texto quando a letra muda.
6. **Não coube na margem?** O plugin pergunta uma vez por livro o que fazer em cada lado. Você também pode responder para todos os livros.
7. **Ela faz parte da nota:** abra o destaque e ela está lá.
8. **E aparece nas listas**, como a do Annotations Viewer.

### Figurinhas e margens

Cada livro tem uma margem, e a figurinha que fica ótima em um pode cobrir as palavras em outro. Há dois jeitos de resolver, e eles funcionam juntos: a figurinha se ajusta à margem, ou a margem se ajusta à figurinha.

#### A figurinha encolhe para caber

<img src="docs/readme/auto.webp" width="900" alt="A mesma figurinha em margem estreita, média e larga">

A figurinha está sempre em **G** (L, em inglês). Na margem estreita ela encolhe para não cobrir o texto, e o **Auto** acende. Quando a margem aumenta, ela volta a crescer. Se nem o menor tamanho couber, vale o que você escolheu.

**Quando o Auto acende:** as três coisas precisam acontecer juntas.

1. A figurinha está colada na margem, e não em cima do texto.
2. A opção daquele lado é *Diminuir a figurinha*.
3. O tamanho que você escolheu não cabe ali.

O Auto é um aviso, não um botão de ligar: toque nele para ver o que significa. Ele nunca muda a margem do livro. Para escolher outra opção para cada lado: menu do plugin › *Figurinhas* › *Figurinha maior que a margem*.

#### A margem aumenta para caber as figurinhas

<img src="docs/readme/room.webp" width="900" alt="Três passos: página com margens estreitas, a pergunta sobre abrir espaço e a página com margens maiores e a figurinha ao lado do texto">

1. **Você cola uma figurinha que não cabe na margem.** Depois do Pronto, o plugin pergunta o que fazer. É uma vez por livro, com os dois lados juntos, e uma página pequena mostra como fica cada escolha.
2. **Você escolhe para cada lado:** *Abrir espaço na margem*, *Diminuir a figurinha* ou *Deixar como está*. Marque *Usar esta resposta em todos os livros*, e ele não pergunta mais.
3. **A margem abre só o necessário** para aquela figurinha, e só do lado em que você colou. O texto se rearruma e seu destaque continua no lugar.

**Se você apagar todas as figurinhas de um lado**, a margem dele continua aberta, para a página não mudar de surpresa. Prefere que ela volte? Escolha *Voltar ao que era* na mesma pergunta, ou ligue depois no menu.

Só abrir um livro não muda nada. Para trocar a resposta: menu do plugin › *Figurinhas* › *Figurinha maior que a margem*, neste livro ou em todos.

**Mais figurinhas:** a [biblioteca de figurinhas](https://dd-bug.github.io/#/biblioteca) tem 14 pacotes grátis. Escolha um, baixe o `.zip` e copie para `koreader/konnotation/figurinhas/`.

**Seus pacotes:** uma pasta com imagens já é um pacote. Ponha a pasta, ou um `.zip`, em `koreader/konnotation/figurinhas/` e abra a janela de figurinhas. O [criador de figurinhas](https://dd-bug.github.io/#/figurinhas) prepara as imagens e o `.zip` para você. Veja o [guia](docs/guia-para-criar-figurinhas.md).

### Reencontrar

É aqui que os rótulos fazem diferença. Meses depois, a lista não mostra só o que você marcou: mostra por quê.

<img src="docs/readme/find.webp" width="900" alt="A lista de destaques no Annotations Viewer e no ZenOS">

Quer as partes engraçadas? Busque "kkkk". Só as frases que guardou? Filtre pela categoria.

## Funciona com o ZenOS e o Annotations Viewer

O KOnnotation Suite funciona sozinho, no KOReader puro. Se você também usa um destes dois plugins, ele reconhece e entra junto, sem precisar configurar nada.

<img src="docs/readme/works.webp" width="900" alt="O KOnnotation Suite na barra de seleção, no menu e na lista do ZenOS, e nos cartões, detalhes e filtros do Annotations Viewer">

| | [ZenOS](https://github.com/xZenLabs/zen-os) | [Annotations Viewer](https://github.com/xblain/annotationsviewer.koplugin) |
|---|---|---|
| **Marcar** | O ícone de marcador na barra de seleção do Zen abre o painel | — |
| **Menu** | O plugin ganha uma aba junto dos ícones do Zen | — |
| **Lista** | Categoria › rótulo, disfarce e figurinha em cada destaque | O mesmo, em cada cartão |
| **Busca** | Encontra categorias e rótulos | Encontra categorias e rótulos |
| **Filtros** | Os estilos aparecem com os nomes das suas categorias | Os estilos aparecem com os nomes das suas categorias |
| **Detalhes** | — | Estilos e cores aparecem com os nomes do seu preset |

Cada livro usa o preset dele, também nas listas. Prefere como era antes? No menu do plugin, abra *Dicionário e plugins* e desligue *Rótulos no Annotations Viewer*; vale para os dois.

## Funciona com o BookOrbit

O [BookOrbit](https://github.com/bookorbit/bookorbit) é uma biblioteca que você mesmo hospeda, e o plugin dele para KOReader sincroniza destaques e notas. O KOnnotation Suite usa os destaques do próprio KOReader, então eles sincronizam como qualquer outro. Os emojis são parte do texto da nota e vão junto.

O BookOrbit não guarda as imagens das figurinhas, e nem precisa. Uma figurinha é uma linha curta no fim da nota, como `[sticker: reactions/enchanted]`. Essa linha viaja com a nota e, onde o KOnnotation Suite estiver instalado, vira figurinha de novo.

| O que aconteceu | O que você vê quando o KOnnotation Suite volta |
|---|---|
| Você removeu o plugin, continuou lendo e marcando, e instalou de novo | Cada figurinha no lugar exato. Os destaques novos ganham categoria e rótulo |
| Você apagou o livro e o BookOrbit trouxe de volta | Cada figurinha no lugar exato, cada destaque na sua cor, e o preset que você escolheu para aquele livro |
| Você abriu o livro em outro aparelho | As figurinhas aparecem na margem, ao lado do trecho. Mova para onde quiser |

Bom saber:

- Enquanto o plugin está fora, a linha da figurinha aparece como texto na nota. Deixe ali: se você apagar, a figurinha vai junto.
- Os lugares exatos ficam no seu aparelho, em `koreader/konnotation/`. Mantenha essa pasta quando remover o plugin.
- Figurinhas dos seus pacotes precisam do pacote no aparelho. Sem ele, aparece o nome da figurinha.
- As cores sincronizam normalmente, com uma exceção: o marrom. É uma cor que o plugin acrescenta ao KOReader, então o BookOrbit não a conhece e devolve amarelo. Se você marcou algo de marrom, o plugin faz voltar a ser marrom. Se um dia quiser trocar um destaque marrom por amarelo, faça no aparelho, não no site do BookOrbit.

## Deixe com a sua cara

O plugin tem uma aba própria no menu de leitura. É ali que você escolhe o preset de cada livro e muda nomes, rótulos, disfarces e símbolos.

<img src="docs/readme/yours.webp" width="900" alt="O menu, os presets, as categorias e rótulos e os ajustes de uma categoria">

O **disfarce** é como a categoria aparece no texto: sublinhado, ondulado, moldura, listras. O **símbolo** na margem ajuda a achar o trecho folheando o livro, e tocar nele abre o destaque. Juntos, eles separam as categorias até numa tela preto e branco.

<img src="docs/readme/masks.webp" width="900" alt="A lista de disfarces e os símbolos da margem">

### Cores e acessibilidade

<img src="docs/readme/colors.webp" width="900" alt="Os temas de cores, a prévia de um tema, um símbolo para cada cor, e a mesma página com símbolos, em preto e branco e no modo escuro">

Os **temas de cores** mudam as dez cores de uma vez: Wonderland, Emma, Dorian Gray, Oz, Wuthering Heights, Don Quixote, Moby Dick, Walden e Secret Garden. A prévia usa as suas categorias e conta onde cada tema funciona melhor e no que prestar atenção. Só as cores mudam: categorias, rótulos e notas continuam iguais.

Os **símbolos das cores** dão um símbolo para cada cor, o mesmo em todas as categorias e presets, na margem e no painel. Escolha entre *Figuras*, *Formas simples* e [ColorSym](https://colorsym.com). Eles ajudam se algumas cores parecem iguais para você, ou se a sua tela não tem cor. Enquanto estão ligados, os símbolos das categorias não aparecem, e valem as cores do próprio plugin. Ao desligar, tudo volta a ser como era.

### Todas as configurações, e onde ficam

| No menu do plugin | O que dá para mudar |
|---|---|
| **Preset deste livro** | O preset do livro aberto, ou *Seguir o padrão*. Também ficam aqui: o padrão para os livros novos, *Usar um arquivo meu…*, *Salvar como meu preset* e *Voltar ao original* |
| **Categorias e rótulos** | O nome do preset, as categorias, os rótulos e o texto curto que explica cada um |
| **Disfarces e símbolos** | Para cada categoria: o disfarce e o que vai na margem (um dos 24 símbolos, um ícone seu, uma etiqueta de até 3 letras, ou nada), em preto ou na cor do rótulo. Dá também para desligar uma categoria que você não usa. *Altura dos disfarces em faixa*, para os que cobrem o texto (marca-texto, invertido, listras e padrões): *Grossa* (a linha inteira), *Média* (aparece o espaço entre as linhas) ou *Fina*. *Espaço para os símbolos* (automático, sempre ou nunca) |
| **Reorganizar destaques** | Mudou o preset, ou mudou de ideia? Troque a categoria e o rótulo dos destaques deste livro, em grupos ou um a um. Dá para desfazer |
| **Cores e acessibilidade** | *Temas de cores*, *Símbolos das cores* e *Ajustar cores para leitura* (já vem ligado: as cores que você trocou no ZenOS ou com um patch só mudam onde atrapalham a leitura) |
| **Ao marcar** | *Ao selecionar um trecho* (mostrar o menu, abrir o painel, ou *Smart Highlight*, que marca na hora) · *“Mais” sempre aberto* (no painel, na ficha ou nos dois) · *Botões do “Mais”* (a ordem, e quais ficam fora de Outros) · *Aviso de desfazer ao apagar* |
| **Dicionário e plugins** | *Guardar palavras com o significado* · *Exportar com categoria e rótulo* · *Rótulos no Annotations Viewer* · *Mostrar a aba no Zen mode*, se você usa o ZenOS · as opções do FloatDict, se você usa |
| **Figurinhas** | *Figurinha maior que a margem* (para cada lado, neste livro ou em todos), como adicionar um pacote e quais pacotes aparecem. Segure o nome de um pacote para ver ou editar o crédito |
| **Letra e notas** | A letra do plugin · as notas na ficha (letra, tamanho, alinhamento e quantas linhas aparecem) · a fonte de emojis |
| **Configuração e ajuda** | *Configuração rápida* (as primeiras telas de novo) · *O que há de novo* (um guia curto) · o idioma · *Procurar atualização* · *Verificar Annotations Viewer e Zen* (se os rótulos não aparecerem nas listas) · *Recomeçar do zero* |

Ficou em dúvida sobre alguma opção? Segure qualquer item do menu e ele se explica. No painel, segure uma categoria ou um rótulo para ler o texto dele.

O painel e a ficha também deixam ajustar onde o trecho começa e termina. Toque nas setas de *Início* e *Fim* para andar uma palavra por vez: a ficha mostra o trecho enquanto ele muda, *Pronto* guarda e *Cancelar* volta ao que era. Num trecho longo, abra *Mais › Estender trecho* e segure a palavra até onde ele deve ir, mesmo em outra página. Se você apagar um destaque, um aviso pequeno deixa desfazer; dá para desligar em *Ao marcar*. Com o ZenOS, dá ainda para fixar a página.

Prefere um gesto? No gerenciador de gestos do KOReader, *KOnnotation Suite: categorias e rótulos* mostra o seu preset inteiro, e *KOnnotation Suite: símbolos das cores* liga e desliga os símbolos.

## Presets

Um preset é um jeito de ler: categorias, rótulos, disfarces e símbolos que combinam entre si. Quatro vêm com o plugin: **KS special**, para ler ficção com o coração; **Notice and Note inspired**, para prestar atenção na história; **How to Mark a Book inspired**, para estudar; e **Vanilla+**, o mais simples. No Vanilla+, cada categoria tem o nome de um estilo do KOReader e cada rótulo tem o nome de uma cor. É dele que parte o *Começar em branco*, e é ele que você recebe se pular a configuração.

No KS special, cada cor mantém um sentido em todas as categorias. O azul é sempre algo triste: *ai, doeu* é o que você sentiu, *dolorida* é como a frase soa, *perda* é o que aconteceu na trama. Os tons suaves de todos os presets vêm do patch *customize highlight colors*, de ImSoRight, que inspirou este plugin. No KS special, os nomes que o patch dá às cores (irritante, engraçado, fofo, triste…) inspiraram também os rótulos.

<img src="docs/readme/presets.webp" width="900" alt="Os quatro presets que vêm com o plugin">

Eles são só o começo. Uma categoria pode ser qualquer coisa: um personagem, um gênero, uma pergunta para o clube do livro. Aqui vão cinco exemplos para usar ou mudar:

<img src="docs/readme/preset-ideas.webp" width="900" alt="Cinco presets de exemplo">

| Exemplo | A ideia |
|---|---|
| **Who’s who** | Cada categoria é um personagem, e cada cor diz a mesma coisa para todos |
| **Genre shelf** | Cada categoria é um gênero, com os momentos típicos dele |
| **Book club** | O que conversar, o que ler em voz alta e o que valeu a nota |
| **Language learner** | Palavras, expressões, gramática e cultura |
| **Writer’s eye** | Como o autor fez, e não só o que aconteceu |

O preset muda o jeito de ver a mesma página. Este é o primeiro capítulo de *Orgulho e Preconceito* com três deles:

<img src="docs/readme/preset-pages.webp" width="900" alt="A mesma página com três presets diferentes">

**Para usar um exemplo:** baixe o arquivo em [`docs/presets-de-exemplo`](docs/presets-de-exemplo), copie para `koreader/konnotation/presets/` e escolha no menu do plugin.

**Para criar o seu:** mude um deles no plugin, ou use o [criador de presets](#criador-de-presets), logo abaixo. Veja o [guia](docs/guia-para-criar-presets.md).

## Crie presets e figurinhas no navegador

Digitar no Kindle pede paciência. Em **[dd-bug.github.io](https://dd-bug.github.io/)** você faz isso no computador ou no celular, e leva o arquivo pronto para o aparelho. Não precisa instalar nada, e o site fala os mesmos cinco idiomas do plugin.

Lá também ficam uma [biblioteca](#biblioteca-de-figurinhas) de figurinhas prontas e a [wiki](https://dd-bug.github.io/wiki/), tudo no mesmo lugar.

### Criador de presets

<img src="docs/readme/maker-presets.webp" width="900" alt="Quatro passos no criador de presets: escolher por onde começar, montar as categorias, dar nome às cores e ver o painel antes de salvar">

Comece de um preset em branco, de um dos que vêm com o plugin ou de um arquivo que alguém compartilhou. O painel ao lado muda enquanto você escreve, e a página avisa se faltar alguma coisa. Para compartilhar com mais gente, dá para acrescentar traduções.

**Quando terminar:** salve o arquivo `.json`, copie para `koreader/konnotation/presets/` e escolha no menu do plugin.

### Criador de figurinhas

<img src="docs/readme/maker-stickers.webp" width="900" alt="Quatro passos no criador de figurinhas: soltar as imagens, dar nomes, ver no livro e baixar o pacote">

Solte as imagens e a página faz a parte chata: recorta a sobra, ajusta o tamanho e, se você quiser, tira o fundo branco e põe uma borda branca. Você escolhe os nomes, a capa e a ordem.

**Quando terminar:** copie o `.zip` para `koreader/konnotation/figurinhas/` e abra a janela de figurinhas. O próprio KOReader descompacta, sem reiniciar.

### Biblioteca de figurinhas

<img src="docs/readme/library.webp" width="900" alt="A biblioteca de figurinhas: seis pacotes, cada um com as figurinhas, o tema, a autoria, a licença e o botão de baixar">

Não quer criar as suas? São 14 pacotes grátis, de carinhas e balões de fala a dragões, gatos e xícaras de chá. Filtre por tema, abra um pacote para ver todas as figurinhas e baixe os que você gostar. Eles se instalam como qualquer outro pacote, e cada um mostra quem fez a arte e a licença.

**Você desenha?** Eu adoraria ter suas figurinhas lá, com todo o crédito. [Abra uma issue](https://github.com/dd-bug/konnotation.koplugin/issues) e me conte sobre elas.

### Seus arquivos ficam com você

Nos criadores, tudo acontece no seu navegador: nenhum texto e nenhuma imagem é enviada para lugar nenhum. Ao compartilhar, assine com um apelido e use só imagens suas ou que você possa usar. Os pacotes de figurinhas feitos ali saem com a licença CC BY 4.0: qualquer pessoa pode usar e mudar, dando o crédito.

## Como funciona

O KOReader já guarda um estilo e uma cor em cada destaque. O KOnnotation Suite não cria outro tipo de destaque: ele lê essas duas coisas e mostra com os nomes e a aparência do seu preset. Por isso nada se perde se você remover o plugin.

<img src="docs/readme/how.webp" width="900" alt="Três fluxogramas: a primeira vez, o dia a dia, e o que o livro guarda e o que você vê">

<details>
<summary><b>Mais detalhes</b></summary>

| O KOReader guarda | Você vê (KS special) |
|---|---|
| marca-texto + lilás | frase › favorita |
| sublinhado + amarelo | senti › kkkk |
| invertido + turquesa | trama › hora H |

- São até 4 categorias porque o KOReader tem 4 estilos de destaque.
- Os rótulos não são gravados no livro. Mude o nome de um no preset e todos os livros acompanham.
- A figurinha é uma linha curta no fim da nota, como `[sticker: reactions/enchanted]`. O lugar dela fica guardado no destaque.
- O marrom é uma cor acrescentada pelo plugin.
- Livros que já tinham destaques abrem como **Legacy**: ficam como o KOReader mostra, até você escolher um preset. Para voltar, escolha **Legacy** de novo em **Preset deste livro**.

</details>

## Instalar

1. Abra a [versão mais recente](../../releases/latest) e baixe o `konnotation.koplugin.zip`.
2. Descompacte e copie a pasta `konnotation.koplugin` inteira para `koreader/plugins/`.
   **Cuidado com uma pasta dentro da outra:** alguns programas criam uma pasta a mais ao descompactar. Se você abrir a `konnotation.koplugin` e encontrar outra `konnotation.koplugin` dentro, copie só a de dentro, senão o KOReader não encontra o plugin.
3. Reinicie o KOReader e abra um livro. A configuração rápida aparece uma vez.

| Para… | Faça isto |
|---|---|
| **Atualizar** | Menu do plugin › *Configuração e ajuda* › *Procurar atualização* |
| **Recomeçar** | Mesmo menu › *Recomeçar do zero*. Apaga presets, ícones e figurinhas seus, e mantém destaques e notas |
| **Remover** | Apague a pasta. Destaques e notas ficam no livro; disfarces, rótulos e imagens deixam de aparecer |

## O que foi testado

Estas são as versões testadas junto com o KOnnotation Suite. Com o FloatDict, toque no botão Highlight dele para marcar na hora, ou segure para abrir o painel. O botão Save também pode marcar a palavra no livro, com o significado.

<img src="docs/readme/tested.webp" width="900" alt="A janela do FloatDict com os botões, e uma palavra guardada por ele, com o significado na ficha">

| Com | Versão | Resultado |
|---|---|---|
| [KOReader](https://github.com/koreader/koreader) | 2026.07 | Tudo o que está nesta página |
| [ZenOS](https://github.com/xZenLabs/zen-os) | 4.4.2 | Usa os ícones, a barra de seleção e a lista de anotações do Zen |
| [Annotations Viewer](https://github.com/xblain/annotationsviewer.koplugin) | 0.6 | Categoria › rótulo, disfarces, figurinhas e busca |
| [FloatDict](https://github.com/imanubdesigner/FloatDict.koplugin) | 6.4.1 | Os botões Highlight e Save combinam com o painel e as palavras guardadas |
| [Bookends](https://github.com/AndyHazz/bookends.koplugin) | 6.0.1 | Lado a lado, sem conflito |
| [Book Nook Charms](https://github.com/KitanaCode/booknookcharms.koplugin) | 1.1.0 | Lado a lado, sem conflito |
| [BookOrbit](https://github.com/bookorbit/bookorbit) | dezembro de 2026 | As figurinhas voltam nos três casos acima. Testado com o código do próprio plugin dele, ainda não com um servidor de verdade |
| [Pencil](https://github.com/mysticknits/pencil.koplugin) | 14 de dezembro de 2026 | O trecho destacado com a caneta ganha a categoria e o rótulo certos. A borracha apaga o destaque com a figurinha |
| [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) | 4.8.0 | O trecho destacado com a caneta ganha a categoria e o rótulo certos. A nota à mão fica na ficha, em *Mais › Handwritten note* |
| [Tomedown](https://github.com/imanubdesigner/tomedown.koplugin) | 3.5.0-beta.3 | O arquivo exportado leva categoria, rótulo, nota e figurinha. Para o nome sair, deixe ligada a opção de cor do Tomedown |
| [Aleph](https://github.com/lara-2-ko/aleph.koplugin) | 1.5.18 | O botão Highlight dele abre o painel, e as bolinhas de cor marcam direto |
| [Appearance](https://github.com/Euphoriyy/appearance.koplugin) | 1.10.0 | As cores ficam iguais nos dois, também quando você muda em um deles |
| [Seekquel](https://github.com/sabristratos/seekquel-koreader-plugin) | 25 de dezembro de 2026 | O nome do rótulo vai junto. A categoria ainda não vai, e a figurinha aparece como texto. Testado sem uma conta conectada |

**Nenhum conflito encontrado** com mais 14 plugins: [AirPlaneMode](https://github.com/kodermike/airplanemode.koplugin) 2.0.1 · [Bookshelf](https://github.com/AndyHazz/bookshelf.koplugin) 7.0.2 · [Incognito](https://github.com/Craftwork2720/incognito.koplugin) 1.3 · [KOPencil](https://github.com/yanllsama/kopencil.koplugin) 1.03 · [Ligature](https://github.com/Pixxel123/ligature.koplugin) 1.0.3 · [Meguru](https://github.com/Craftwork2720/meguru) 1.10.1 · [Murdoku](https://github.com/ratherDashing/murdoku.koplugin) 1.3.0 · [OrbitShelf](https://github.com/BrownTigerz/orbitshelf.koplugin) 2.2.17 · [Reading Log](https://github.com/stevenzamora1/reading-log) 1.5.3 · [Reading style](https://github.com/omer-faruq/readingstyle.koplugin) 1.2.0 · [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin) 3.2.1 · [Vocábulo](https://github.com/beater-studios/vocabulo_game.koplugin) 1.3.0 · [ZenFM](https://github.com/xZenLabs/zen-fm) 1.2.2 · [ZenPM](https://github.com/xZenLabs/zen-pm) 1.8.0.

Testado com a versão 0.11.0, no emulador do KOReader. Pencil e Ink Away foram testados sem uma caneta de verdade. Os plugins sem conflito foram testados um de cada vez e, depois, juntos, em grupos. O teste marca um trecho, escolhe categoria e rótulo, digita uma nota, cola uma figurinha, muda o tamanho da letra, vai à biblioteca e abre o livro de novo. Ele cobre o que o KOnnotation Suite faz, não todos os recursos dos outros plugins.

As telas vêm do emulador do KOReader, no tamanho de um Kindle Paperwhite e em cores. Num aparelho preto e branco as cores viram cinza: quem separa as categorias são os disfarces e os símbolos. Se uma versão nova do Annotations Viewer ou do ZenOS mudar demais, os extras se desligam e o resto continua funcionando.

Para quem programa: `busted` na pasta principal roda os testes automáticos.

## Agradecimentos

O KOnnotation Suite existe porque outras pessoas compartilharam o trabalho delas.

Feito com o [Claude Code](https://claude.com/claude-code). Feito primeiro em português do Brasil. 🇧🇷

**Ideias e código**

- [KOReader](https://github.com/koreader/koreader) e a comunidade: o leitor em que tudo isto se apoia.
- [ImSoRight](https://github.com/ImSoRight/KOReader.patches), que fez o patch *customize highlight colors*: foi dali que veio a ideia de dar um significado a cada cor. Os tons suaves de todos os presets também vêm de lá, e os nomes que o patch dá às cores inspiraram os rótulos do KS special (AGPL-3.0).
- [ZenOS](https://github.com/xZenLabs/zen-os), de xZenLabs, e [Annotations Viewer](https://github.com/xblain/annotationsviewer.koplugin), de xblain: os plugins que este complementa.
- [FloatDict](https://github.com/imanubdesigner/FloatDict.koplugin), de imanubdesigner e colaboradores, a partir do Floating Dictionary de DisastrousPatience83: dez disfarces são adaptados dos estilos dele (MIT).
- [pagenotes](https://github.com/toastiez/pagenotes.koplugin), de toastiez: a ideia de figurinhas na página, presas a uma palavra (MIT).
- [KOPencil](https://github.com/yanllsama/kopencil.koplugin), de yanllsama: a ideia de figurinhas que acompanham o tamanho da letra (MIT).

**Métodos de leitura**

- Mortimer J. Adler, "How to Mark a Book" (1941) e *Como ler livros* (com Charles Van Doren, 1972).
- Kylene Beers e Robert E. Probst, *Notice and Note* (2012).

Os presets são a leitura de dd-bug sobre esses métodos. Não são oficiais nem endossados pelos autores.

**Ícones, fonte e imagens**

- [Lucide](https://lucide.dev) (ISC) e [Phosphor Icons](https://phosphoricons.com) (MIT).
- [ColorSym](https://colorsym.com): um dos três conjuntos de símbolos das cores (CC BY-SA 4.0).
- [Noto Emoji](https://github.com/googlefonts/noto-emoji), do Google: a fonte de emojis (OFL 1.1).
- Figurinhas "Reactions": veja a observação abaixo.

**Sobre as figurinhas "Reactions"**

Encontrei estas 36 ilustrações no Pinterest e não sei quem as fez. Só as preparei para funcionarem como figurinhas. Os direitos são de quem criou, e a licença do plugin não vale para elas. **Foi você quem fez, ou sabe quem foi?** Abra uma issue neste repositório: quero muito dar o crédito, e retiro as figurinhas se você preferir.

A lista completa, com as licenças, está em [CREDITS.pt-BR.md](CREDITS.pt-BR.md).

## Licença

AGPL-3.0. Veja [LICENSE](LICENSE). Ícones, fontes e imagens mantêm as licenças deles.
