#!/usr/bin/env python3
"""Converte os presets escritos em Markdown (presets/*.md) para o JSON que o plugin lê.

Uso: python3 tools/md2json.py presets/ks-special.md konnotation.koplugin/presets/ks-special.json
"""
import json, re, sys

COLORS = ["red", "orange", "lilac", "yellow", "green", "pink", "blue", "turquoise", "brown", "gray"]
MASKS = {
    "marca-texto": "highlighter", "highlighter": "highlighter", "highlight": "highlighter",
    "sublinhado": "underline", "underline": "underline",
    "sublinhado duplo": "double", "double underline": "double",
    "sublinhado grosso": "thick", "thick underline": "thick",
    "barra lateral": "sidebar", "side bar": "sidebar",
    "ondulado": "wavy", "wavy": "wavy",
    "zigue-zague": "zigzag", "zigzag": "zigzag",
    "tracejado": "dashed", "dashed": "dashed",
    "pontilhado": "dotted", "dotted": "dotted",
    "riscado": "strike", "strikethrough": "strike", "strikeout": "strike",
    "contorno": "outline", "outline": "outline",
    "invertido": "invert", "invert": "invert",
    "nenhum": "none", "none": "none",
}
STORED = {"marca-texto": 1, "lighten": 1, "sublinhado": 2, "underscore": 2, "underline": 2,
          "riscado": 3, "strikeout": 3, "invertido": 4, "invert": 4}


def _icon_names():
    """Nomes dos ícones da margem nos dois idiomas, lidos dos arquivos de tradução do plugin."""
    import os
    here = os.path.dirname(os.path.abspath(__file__))
    names = {}
    for lang in ("pt", "en"):
        tr = json.load(open(os.path.join(here, "..", "konnotation.koplugin", "lang", lang + ".json"), encoding="utf-8"))
        for key, val in tr.items():
            if key.startswith("ic_") and key != "ic_mine":
                names[val.lower()] = key[3:]
                names[key[3:]] = key[3:]
    return names


ICONS = _icon_names()

KEYS = {
    "pt": dict(preset_name="Nome", desc="Descrição", icon="Ícone", author="Autoria", type="CATEGORIA",
               name="Nome", explanation="Sobre a categoria", mask="Disfarce",
               margin="Símbolo na margem", label="rótulo", support="texto",
               none="(sem rótulo)"),
    "en": dict(preset_name="Name", desc="Description", icon="Icon", author="Author", type="CATEGORY",
               name="Name", explanation="About the category", mask="Mask",
               margin="Margin symbol", label="label", support="text",
               none="(no label)"),
    "es": dict(preset_name="Nombre", desc="Descripción", icon="Icono", author="Autoría", type="CATEGORÍA",
               name="Nombre", explanation="Sobre la categoría", mask="Máscara",
               margin="Símbolo del margen", label="etiqueta", support="texto",
               none="(sin etiqueta)"),
    "fr": dict(preset_name="Nom", desc="Description", icon="Icône", author="Auteur", type="CATÉGORIE",
               name="Nom", explanation="À propos de la catégorie", mask="Masque",
               margin="Symbole de marge", label="étiquette", support="texte",
               none="(sans étiquette)"),
    "it": dict(preset_name="Nome", desc="Descrizione", icon="Icona", author="Autore", type="CATEGORIA",
               name="Nome", explanation="Sulla categoria", mask="Maschera",
               margin="Simbolo del margine", label="etichetta", support="testo",
               none="(senza etichetta)"),
}

# O título do bloco de cada idioma, na ordem em que os textos saem no JSON. Português e inglês são
# obrigatórios; os outros, opcionais. Neles, o disfarce e o símbolo são escritos com o nome em inglês.
HEADERS = {"en": "## English", "pt": "## Português", "es": "## Español", "fr": "## Français", "it": "## Italiano"}


def blocks(md):
    """Devolve {"pt": texto, "en": texto, ...} com o bloco de código de cada idioma do arquivo."""
    out = {}
    for lang, header in HEADERS.items():
        if lang not in ("pt", "en") and header not in md:
            continue
        i = md.index(header)
        a = md.index("```", i) + 3
        b = md.index("```", a)
        out[lang] = md[a:b]
    return out


def margin(value):
    v = value.strip().lower()
    if v in ("nenhum", "none", ""):
        return {"kind": "none"}
    for word in sorted(ICONS, key=len, reverse=True):
        if re.search(r"\b" + re.escape(word) + r"\b", v):
            return {"kind": "icon", "icon": ICONS[word]}
    m = re.search(r"etiqueta\s+(\S{1,3})|tag\s+(\S{1,3})", v)
    if m:
        return {"kind": "tag", "text": (m.group(1) or m.group(2)).upper()}
    raise ValueError("símbolo na margem desconhecido: " + value)


def parse(text, lang):
    k = KEYS[lang]
    lines = text.strip("\n").split("\n")
    preset = {"types": []}
    cur = None
    i = 0
    while i < len(lines):
        line = lines[i]
        s = line.strip()
        m = re.match(r"^%s (\d)\s*\((?:gravado como|stored as|guardado como|enregistré comme|salvato come)\s+([^)]+)\)" % k["type"], s)
        if m:
            # O número é a ordem da aba; a posição vem do estilo em que o KOReader grava.
            cur = {"slot": STORED[m.group(2).strip().lower()], "labels": []}
            preset["types"].append(cur)
        elif cur is None and s.startswith(k["preset_name"] + ":"):
            preset["name"] = s.split(":", 1)[1].strip()
        elif cur is None and s.startswith(k["author"] + ":"):
            preset["author"] = s.split(":", 1)[1].strip()
        elif cur is None and s.startswith(k["icon"] + ":"):
            preset["icon"] = ICONS[s.split(":", 1)[1].strip().lower()]
        elif cur is None and s.startswith(k["desc"] + ":"):
            preset["description"] = s.split(":", 1)[1].strip()
        elif cur is not None:
            for field in ("name", "explanation"):
                if s.startswith(k[field] + ":"):
                    cur[field] = s.split(":", 1)[1].strip()
            if s.startswith(k["mask"] + ":"):
                d = s.split(":", 1)[1].strip().lower()
                cur["mask"] = MASKS[d]
            if s.startswith(k["margin"] + ":"):
                cur["margin"] = margin(s.split(":", 1)[1])
            m = re.match(r"^(\d+)\s+\S+\s*\|\s*(.*)$", s)
            if m:
                n = int(m.group(1))
                rest = m.group(2).strip()
                label = {"color": COLORS[n - 1]}
                if rest != k["none"]:
                    for part in rest.split(" | "):
                        if ":" not in part:
                            continue
                        key, val = part.split(":", 1)
                        key, val = key.strip(), val.strip()
                        for field in ("label", "support"):
                            if key == k[field] and val:
                                label[field] = val
                cur["labels"].append(label)
        i += 1
    return preset


def merge(langs, pid):
    """Junta os idiomas ({"en": preset, "pt": preset, ...}) num preset só. Só os textos podem mudar entre eles."""
    def texts(parts, field):
        return {lang: p[field] for lang, p in parts.items() if p.get(field)}

    def same(parts, field):
        values = [p.get(field) for p in parts.values()]
        assert all(v == values[0] for v in values), (pid, field, values)
        return values[0]

    out = {"format": 1, "id": pid, "name": texts(langs, "name")}
    if same(langs, "author"):
        out["author"] = same(langs, "author")
    out.update({"description": texts(langs, "description"), "types": []})
    if same(langs, "icon"):
        out["icon"] = same(langs, "icon")
    assert all(len(p["types"]) == 4 for p in langs.values()), pid
    # A ordem dos tipos no arquivo é a ordem das abas no painel.
    for tab in range(1, 5):
        cat = {lang: p["types"][tab - 1] for lang, p in langs.items()}
        slot = same(cat, "slot")
        t = {"slot": slot, "tab": tab, "enabled": True,
             "name": texts(cat, "name"),
             "explanation": texts(cat, "explanation"),
             "mask": same(cat, "mask"), "margin": same(cat, "margin"), "labels": []}
        assert all(len(c["labels"]) == 10 for c in cat.values()), (pid, slot)
        for i in range(10):
            label = {lang: c["labels"][i] for lang, c in cat.items()}
            assert len({"label" in l for l in label.values()}) == 1, (pid, slot, i + 1)
            if "label" not in label["en"]:
                continue
            lab = {"color": same(label, "color")}
            for field in ("label", "support"):
                v = texts(label, field)
                if v:
                    lab[field] = v
            t["labels"].append(lab)
        out["types"].append(t)
    return out


if __name__ == "__main__":
    src, dst = sys.argv[1], sys.argv[2]
    md = open(src, encoding="utf-8").read()
    b = blocks(md)
    pid = re.sub(r"\.md$", "", src.split("/")[-1])
    data = merge({lang: parse(text, lang) for lang, text in b.items()}, pid)
    with open(dst, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(dst, sum(len(t["labels"]) for t in data["types"]), "rótulos")
