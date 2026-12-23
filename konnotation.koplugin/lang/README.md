# Translations / Traduções

Each file here is one language of the plugin's menus and screens.
English (`en.json`) is the base: anything missing in another file shows in English.

**To add a language**

1. Copy `en.json` and name the copy with the two-letter language code (`es.json`, `fr.json`, `de.json`…).
2. Change `_language_name` to the language's own name (`Español`, `Français`…).
3. Translate the texts on the right side. Keep the keys on the left, and keep `%1`, `%2`, `\n` as they are.
4. Put the file in `konnotation.koplugin/lang/` and restart KOReader: the language shows up in *Plugin language*.

Preset texts (categories, labels, texts) live in the preset files, not here.

---

Cada arquivo aqui é um idioma dos menus e telas do plugin. O inglês (`en.json`) é a base: o que faltar
em outro arquivo aparece em inglês. Pra traduzir, copie `en.json` com o código de duas letras do idioma,
troque `_language_name` e os textos da direita (sem mexer nas chaves, nem em `%1`, `%2`, `\n`) e reinicie
o KOReader.
