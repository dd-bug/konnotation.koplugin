# For developers

What KOnnotation Suite saves, and how your plugin or app can read it. Checked against version 0.11.0.

- [In one minute](#in-one-minute)
- [What is saved in each highlight](#what-is-saved-in-each-highlight)
- [Category and label: `kn_label`](#category-and-label-kn_label)
- [Stickers: the note and `kn_sticker`](#stickers-the-note-and-kn_sticker)
- [Saved words and brown](#saved-words-and-brown)
- [Making highlights from another plugin](#making-highlights-from-another-plugin)
- [Export](#export)
- [Preset files](#preset-files)
- [Sticker packs](#sticker-packs)
- [Running the tests](#running-the-tests)

## In one minute

KOnnotation Suite doesn't have its own kind of highlight. It uses KOReader's `annotations`, with the same style
(`drawer`) and color (`color`), and shows them with the names of the reader's preset. Everything else is an extra field
that starts with `kn_`. KOReader ignores those fields, so highlights and notes stay if the plugin is removed.

To show the name of a highlight, this is all you need:

```lua
local function name_of(a)
    local n = a.kn_label
    if type(n) ~= "table" or n.drawer ~= a.drawer or n.color ~= a.color then return nil end
    return n.category, n.label -- label may be nil
end
```

## What is saved in each highlight

| Field | Who writes it | What it is |
|---|---|---|
| `drawer`, `color`, `text`, `note`, `pos0`, `pos1`… | KOReader | The highlight itself |
| `kn_label` | KOnnotation Suite | The names of the category and label |
| `kn_sticker` | KOnnotation Suite | Where the sticker is on the page |

If your app copies highlights somewhere else and back, please keep the `kn_` fields.

## Category and label: `kn_label`

```lua
kn_label = {
    category = "felt",       -- as the reader sees it, in the plugin's language
    label = "lol",           -- may be missing
    drawer = "underscore",   -- the style and color the highlight had when the name was saved
    color = "yellow",
}
```

- **Compare `drawer` and `color` with the highlight's own.** If they don't match, the highlight was changed without the
  plugin: ignore the name.
- **A color with no label** saves the name of the color, as shown in the plugin.
- **`color` is KOReader's id**, not the shade on screen. The colors of a theme are not saved here.
- **Books highlighted before the plugin** and still on the Legacy preset have no categories: they save KOReader's own
  names, the style as the category and the color as the label ("Underline", "Red").
- **When it is saved:** when you highlight and when you change a highlight. If a label, the preset or the language
  changes, the open book is updated at once, and other books the next time they are opened.
- **`datetime_updated` never changes** because of a name, so sync tools don't see it as an edit.

## Stickers: the note and `kn_sticker`

**Which sticker** is written in the note, so any app can read it:

```
What a scene
[sticker: reactions/enchanted]
```

It is `pack/name`. Notes written before 0.11.0 with the plugin in Portuguese say `figurinha`
instead of `sticker`, and they still work: please read both. The pack may be missing. Only the first one in a note counts. This Lua pattern finds it:

```lua
"%[%s*(%a+)%s*:%s*([^%[%]\n]+)%]" -- then check that the word is "sticker" or "figurinha"
```

**Where it is** goes in `kn_sticker`. Without this field, the sticker shows next to the highlighted text.

| Field | What it is |
|---|---|
| `size` | Height, in lines of text |
| `rot` | Rotation, in degrees |
| `flip` | `true` when mirrored, applied before the rotation |
| `fade` | Transparency, in %. Missing or 0% means solid |
| `pos0`, `pos1`, `dx`, `dy` | In books with flowing text: the nearest word, and the distance from it to the middle of the sticker, in lines |
| `side`, `mx` | In the margin: `"left"` or `"right"`, and the point across that margin, from 0 to 1 |
| `page`, `x`, `y`, `lh` | In PDFs: the page, the point on it, and the height of a line |

## Saved words and brown

Three color ids are not KOReader's:

| `color` | What it is |
|---|---|
| `kn_brown` | Brown, the color the plugin adds |
| `kn_word` | A word saved from KOReader's dictionary |
| `kn_word_fd` | A word saved from FloatDict |

A saved word is an underline whose note is the meaning. In `kn_label`, its category is "Meaning" (in the plugin's language)
and its label is "KOReader" or "FloatDict".

## Making highlights from another plugin

Add the highlight as KOReader does and send KOReader's own event:

```lua
local index = self.ui.annotation:addItem(item)
self.ui:handleEvent(Event:new("AnnotationsModified", { item, nb_highlights_added = 1, index_modified = index }))
```

KOnnotation Suite listens to it and writes `kn_label` from the style and color. You don't need to check whether the plugin is
installed, and you don't need to write `kn_label` yourself.

## Export

In KOReader's exporter, the category and label go at the top of the note ("felt › lol"), and the sticker goes as its name
instead of the code. The exporter gets copies: the highlights in the book don't change. The reader can turn this off.

## Preset files

A preset is a `.json` file in `koreader/konnotation/presets/`. It never runs code: anything outside the format is refused,
with a message that says what is wrong. This is a complete one:

```json
{
  "format": 1,
  "id": "my-preset",
  "name": "My preset",
  "types": [
    {
      "slot": 2,
      "name": "felt",
      "mask": "wavy",
      "margin": { "kind": "none" },
      "labels": [ { "color": "yellow", "label": "lol", "support": "It made me laugh." } ]
    }
  ]
}
```

- **`types`** are the categories, up to 4, because KOReader has 4 highlight styles and each category uses one.
- **`slot`** is the style this category uses in the book. It is not the order on the panel (that is `tab`), and not the
  look on the page (that is `mask`). Two categories can't share a slot.

  | `slot` | Style in KOReader | `drawer` in the book |
  |---|---|---|
  | 1 | Highlight | `lighten` |
  | 2 | Underline | `underscore` |
  | 3 | Strikethrough | `strikeout` |
  | 4 | Invert | `invert` |

- **Texts** can be one text or one per language: `{ "en": "felt", "pt": "senti" }`.
- **Keep category names and labels up to 10 characters**, so they fit on the panel. Longer ones still open.
- **Every mask, icon and field** is in the [preset guide](guia-para-criar-presets.md) (in Portuguese), and the
  [preset maker](https://dd-bug.github.io/#/presets) writes the file for you.

The preset of each book is in the book's own settings, under `konnotation_preset`. When it is missing, the book uses
`konnotation_default_preset`, in KOReader's settings.

## Sticker packs

A folder of images in `koreader/konnotation/figurinhas/` is already a pack. A `pack.json` is optional and adds the name, author,
license and order. The format is in the [sticker guide](guia-para-criar-figurinhas.md) (in Portuguese).

## Running the tests

In the root folder, with [busted](https://lunarmodules.github.io/busted/) installed:

```bash
busted
```

They run without KOReader. Found something wrong here, or need a field that is missing? Open an
[issue](https://github.com/dd-bug/konnotation.koplugin/issues).
