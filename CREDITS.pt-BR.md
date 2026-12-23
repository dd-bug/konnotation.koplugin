# Créditos

[English](CREDITS.md) · Português

Pessoas, projetos e instituições cujo trabalho o KOnnotation Suite usa, adapta ou em que se inspira.
Esta lista é atualizada a cada vez que algo de fora entra no plugin.

## Ícones que vêm dentro do plugin

| Quem | O que usamos | Licença | Onde está |
|---|---|---|---|
| [Lucide](https://lucide.dev) (Lucide Icons and Contributors) | O balão de nota e dois símbolos da margem: Laugh (gargalhada) e Swords (espadas) | ISC | `icons/ui-message-circle-text.svg`, `icons/margin-laugh.svg`, `icons/margin-swords.svg`, `icons/LICENSE-lucide.txt` |
| [Phosphor Icons](https://phosphoricons.com) | O símbolo do plugin (marca-texto cheio), os outros símbolos da margem (traço grosso; a bandeira é cheia), e os botões: buscar, nota, fixar, lixeira, mais, ajustar trecho, setas, figurinha, girar | MIT | `icons/konnotation_highlighter.svg`, `icons/margin-*.svg`, `icons/ui-*.svg`, `icons/LICENSE-phosphor.txt` |
| [Noto Emoji](https://github.com/google/fonts/tree/main/ofl/notoemoji) (Google) | O brilho do KS special (Sparkles ✨, em negrito) | OFL 1.1 | `icons/preset-sparkles.svg`, `icons/LICENSE-noto-emoji.txt` |

## Figurinhas que vêm dentro do plugin

| Pacote | De onde vem | Licença | Onde está |
|---|---|---|---|
| Pacote `reactions` (36 carinhas) | Autoria desconhecida, imagens encontradas no Pinterest e preparadas para virar figurinhas. **Procuramos quem fez:** se for você, abra uma issue para receber o crédito ou pedir a retirada | Não informada. Os direitos são de quem criou, e a licença do plugin não vale para elas | `figurinhas/reactions/` |

## Imagens que só aparecem nas telas do README

| Quem | O que usamos | Licença | Onde está |
|---|---|---|---|
| Jane Austen, *Pride and Prejudice* (1813) | O texto do livro de exemplo | Domínio público | `docs/readme/` |
| [Nunito](https://fonts.google.com/specimen/Nunito) e [Atkinson Hyperlegible](https://fonts.google.com/specimen/Atkinson+Hyperlegible) (Google Fonts) | As letras das imagens do README | OFL 1.1 | `docs/readme/` |

## Fontes que vêm dentro do plugin

| Quem | O que usamos | Licença | Onde está |
|---|---|---|---|
| [Noto Emoji](https://github.com/google/fonts/tree/main/ofl/notoemoji) (Google) | Os emojis da aba Emojis da janela de nota. Só o negrito: a fonte variável foi fixada no peso 700 (com fonttools) e marcada como "Regular" por dentro, pro KOReader aceitar como fonte de reserva | OFL 1.1 | `fonts/NotoEmoji-KOnnotation.ttf`, `fonts/LICENSE-noto-emoji.txt` |

## Programas e plugins com que o KOnnotation Suite trabalha

| Quem | Por quê |
|---|---|
| [KOReader](https://github.com/koreader/koreader) (KOReader community) | O leitor onde o plugin roda. Os destaques continuam sendo os dele. AGPL-3.0 |
| [ImSoRight](https://github.com/ImSoRight/KOReader.patches) | O patch `2-customize-highlight-colors`: a ideia de associar um significado a cada cor, que deu origem aos rótulos (os nomes dados lá inspiraram os do KS special), e os códigos de 8 das 10 cores (`konnotation/palette.lua`). O marrom e o cinza não vêm de lá. AGPL-3.0 |
| [ZenOS](https://github.com/xZenLabs/zen-os) (xZenLabs) | O plugin usa o pacote de ícones do Zen, aparece na aba do Zen e mostra categoria › rótulo na lista de anotações do Zen. GPL-3.0 |
| [Annotations Viewer](https://github.com/xblain/annotationsviewer.koplugin) (xblain) | O plugin acrescenta categoria › rótulo, disfarces e busca por rótulo nos cartões dele. AGPL-3.0 |
| [BookOrbit](https://github.com/bookorbit/bookorbit) (BookOrbit) | Os destaques passam pela sincronização dele; o plugin devolve o que ela não leva (lugar das figurinhas, marrom e preset). Nada copiado. AGPL-3.0 |
| [Bookends](https://github.com/AndyHazz/bookends.koplugin) (AndyHazz) | Testado junto, sem conflito. AGPL-3.0 |
| [pagenotes](https://github.com/toastiez/pagenotes.koplugin) (toastiez) | Ideia das figurinhas na página, presas à palavra, e da limpeza da imagem para tela de tinta. MIT. As figurinhas dele não são usadas: o autor diz que a maioria não é dele |
| [FloatDict](https://github.com/imanubdesigner/FloatDict.koplugin) (imanubdesigner e colaboradores; a partir do Floating Dictionary, de DisastrousPatience83) | Dez disfarces adaptados dos estilos dele: sublinhado fino e grosso, contorno grosso, listras leves e densas, pontinhos, ondas, diagonal, quadriculado e trama. MIT (`konnotation/LICENSE-floatdict.txt`). O botão de destacar dele abre o painel |
| [KOPencil](https://github.com/yanllsama/kopencil.koplugin) (yanllsama) | Ideia de a figurinha acompanhar o tamanho da letra. MIT |
| [Book Nook Charms](https://github.com/KitanaCode/booknookcharms.koplugin) (KitanaCode) | Testado junto; o plugin redesenha a orelhinha do marcador quando ele apaga. MIT |
| [Icon Pack Manager](https://github.com/THE-XSX/iconpackmanager.koplugin) (THE-XSX) | Os botões do painel usam o pacote de ícones que a pessoa tem. Nada copiado. AGPL-3.0 |

## Métodos que inspiraram os presets

| Quem | Obra | Preset |
|---|---|---|
| Mortimer J. Adler | Ensaio "How to Mark a Book" (1941) e *How to Read a Book* / *Como ler livros* (com Charles Van Doren, 1972) | How to Mark a Book inspired |
| Kylene Beers e Robert E. Probst | *Notice and Note: Strategies for Close Reading* (2012) | Notice and Note inspired |

Os presets são ideias de dd-bug a partir desses métodos; não são oficiais nem endossados pelos autores.

## Ferramentas usadas no desenvolvimento (não vão no plugin)

| Quem | Pra quê |
|---|---|
| [busted](https://lunarmodules.github.io/busted/) (Lunar Modules) | Testes automáticos |
| [dkjson](http://dkolf.de/dkjson-lua/) (David Kolf) | Ler JSON nos testes |
| [fontTools](https://github.com/fonttools/fonttools) | Gerar o arquivo da fonte de emojis só com o negrito |

## Outros

- Emoticons (kaomoji e clássicos): carinhas de uso comum, sem autor conhecido.
- "moqueca capixaba", nas amostras de disfarce: um prato brasileiro delicioso. 🐟
