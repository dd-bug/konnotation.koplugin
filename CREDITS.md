# Credits

English · [Português](CREDITS.pt-BR.md)

People, projects and institutions whose work KOnnotation Suite uses, adapts or takes inspiration from.
This list is updated every time something from outside enters the plugin.

## Icons that come with the plugin

| Who | What we use | License | Where it is |
|---|---|---|---|
| [Lucide](https://lucide.dev) (Lucide Icons and Contributors) | The note balloon and two margin symbols: Laugh and Swords | ISC | `icons/ui-message-circle-text.svg`, `icons/margin-laugh.svg`, `icons/margin-swords.svg`, `icons/LICENSE-lucide.txt` |
| [Phosphor Icons](https://phosphoricons.com) | The plugin's symbol (the filled highlighter), the other margin symbols (bold; the flag is filled), and the buttons: search, note, pin, trash, more, adjust passage, arrows, sticker, rotate | MIT | `icons/konnotation_highlighter.svg`, `icons/margin-*.svg`, `icons/ui-*.svg`, `icons/LICENSE-phosphor.txt` |
| [Noto Emoji](https://github.com/google/fonts/tree/main/ofl/notoemoji) (Google) | The sparkles of KS special (Sparkles ✨, in bold) | OFL 1.1 | `icons/preset-sparkles.svg`, `icons/LICENSE-noto-emoji.txt` |

## Stickers that come with the plugin

| Pack | Where it comes from | License | Where it is |
|---|---|---|---|
| The `reactions` pack (36 faces) | Unknown author. The images were found on Pinterest and prepared to work as stickers. **We are looking for who made them:** if it was you, open an issue to get the credit or to ask for them to be removed | Not stated. All rights belong to the artist, and the plugin's license does not cover them | `figurinhas/reactions/` |

## Images that only appear in the README screens

| Who | What we use | License | Where it is |
|---|---|---|---|
| Jane Austen, *Pride and Prejudice* (1813) | The text of the example book | Public domain | `docs/readme/` |
| [Nunito](https://fonts.google.com/specimen/Nunito) and [Atkinson Hyperlegible](https://fonts.google.com/specimen/Atkinson+Hyperlegible) (Google Fonts) | The fonts in the README images | OFL 1.1 | `docs/readme/` |

## Fonts that come with the plugin

| Who | What we use | License | Where it is |
|---|---|---|---|
| [Noto Emoji](https://github.com/google/fonts/tree/main/ofl/notoemoji) (Google) | The emojis in the Emojis tab of the note window. Bold only: the variable font was fixed at weight 700 (with fonttools) and marked as "Regular" on the inside, so KOReader accepts it as a fallback font | OFL 1.1 | `fonts/NotoEmoji-KOnnotation.ttf`, `fonts/LICENSE-noto-emoji.txt` |

## Programs and plugins KOnnotation Suite works with

| Who | Why |
|---|---|
| [KOReader](https://github.com/koreader/koreader) (KOReader community) | The reader the plugin runs on. The highlights are still KOReader's own. AGPL-3.0 |
| [ImSoRight](https://github.com/ImSoRight/KOReader.patches) | The `2-customize-highlight-colors` patch: the idea of giving each color a meaning, which led to the labels (the names given there inspired the ones in KS special), and the codes of 8 of the 10 colors (`konnotation/palette.lua`). Brown and gray don't come from there. AGPL-3.0 |
| [ZenOS](https://github.com/xZenLabs/zen-os) (xZenLabs) | The plugin uses Zen's icon pack, appears in Zen's tab and shows category › label in Zen's annotation list. GPL-3.0 |
| [Annotations Viewer](https://github.com/xblain/annotationsviewer.koplugin) (xblain) | The plugin adds category › label, masks and search by label to its cards. AGPL-3.0 |
| [BookOrbit](https://github.com/bookorbit/bookorbit) (BookOrbit) | Highlights go through its sync; the plugin brings back what the sync doesn't carry (the place of the stickers, brown and the preset). Nothing copied. AGPL-3.0 |
| [Bookends](https://github.com/AndyHazz/bookends.koplugin) (AndyHazz) | Tested together, no conflict. AGPL-3.0 |
| [pagenotes](https://github.com/toastiez/pagenotes.koplugin) (toastiez) | The idea of stickers on the page, tied to a word, and of cleaning up the image for e-ink screens. MIT. Its stickers are not used: the author says most of them are not their own |
| [FloatDict](https://github.com/imanubdesigner/FloatDict.koplugin) (imanubdesigner and contributors; from DisastrousPatience83's Floating Dictionary) | Ten masks adapted from its styles: thin and thick underline, thick outline, light and dense stripes, dots, waves, diagonal, grid and crosshatch. MIT (`konnotation/LICENSE-floatdict.txt`). Its highlight button opens the panel |
| [KOPencil](https://github.com/yanllsama/kopencil.koplugin) (yanllsama) | The idea of stickers that follow the font size. MIT |
| [Book Nook Charms](https://github.com/KitanaCode/booknookcharms.koplugin) (KitanaCode) | Tested together; the plugin redraws the bookmark's dog-ear when it erases it. MIT |
| [Icon Pack Manager](https://github.com/THE-XSX/iconpackmanager.koplugin) (THE-XSX) | The panel's buttons use the icon pack you already have. Nothing copied. AGPL-3.0 |

## Methods that inspired the presets

| Who | Work | Preset |
|---|---|---|
| Mortimer J. Adler | The essay "How to Mark a Book" (1941) and *How to Read a Book* (with Charles Van Doren, 1972) | How to Mark a Book inspired |
| Kylene Beers and Robert E. Probst | *Notice and Note: Strategies for Close Reading* (2012) | Notice and Note inspired |

The presets are dd-bug's take on these methods. They are not official or endorsed by the authors.

## Tools used in development (not included in the plugin)

| Who | What for |
|---|---|
| [busted](https://lunarmodules.github.io/busted/) (Lunar Modules) | Automated tests |
| [dkjson](http://dkolf.de/dkjson-lua/) (David Kolf) | Reading JSON in the tests |
| [fontTools](https://github.com/fonttools/fonttools) | Making the emoji font file with only the bold weight |

## Others

- Emoticons (kaomoji and classic): faces in common use, with no known author.
- "moqueca capixaba", in the mask samples: a delicious Brazilian dish. 🐟
