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
}


def blocks(md):
    """Devolve {"pt": texto, "en": texto} com o bloco de código de cada idioma."""
    out = {}
    for lang, header in (("pt", "## Português"), ("en", "## English")):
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
        m = re.match(r"^%s (\d)\s*\((?:gravado como|stored as)\s+([^)]+)\)" % k["type"], s)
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


def merge(pt, en, pid):
    def both(a, b):
        d = {}
        if b: d["en"] = b
        if a: d["pt"] = a
        return d
    out = {"format": 1, "id": pid,
           "name": both(pt.get("name"), en.get("name"))}
    if pt.get("author") or en.get("author"):
        assert pt.get("author") == en.get("author"), pid
        out["author"] = pt["author"]
    out.update({
           "description": both(pt.get("description"), en.get("description")),
           "types": []})
    if pt.get("icon") or en.get("icon"):
        assert pt.get("icon") == en.get("icon"), pid
        out["icon"] = pt["icon"]
    assert len(pt["types"]) == len(en["types"]) == 4, pid
    # A ordem dos tipos no arquivo é a ordem das abas no painel.
    for tab, (tp, te) in enumerate(zip(pt["types"], en["types"]), 1):
        assert tp["slot"] == te["slot"] and tp["mask"] == te["mask"] and tp["margin"] == te["margin"], (pid, tp["slot"])
        t = {"slot": tp["slot"], "tab": tab, "enabled": True,
             "name": both(tp.get("name"), te.get("name")),
             "explanation": both(tp.get("explanation"), te.get("explanation")),
             "mask": tp["mask"], "margin": tp["margin"], "labels": []}
        assert len(tp["labels"]) == len(te["labels"]) == 10, (pid, tp["slot"])
        for lp, le in zip(tp["labels"], te["labels"]):
            assert ("label" in lp) == ("label" in le), (pid, tp["slot"], lp["color"])
            if "label" not in lp:
                continue
            lab = {"color": lp["color"]}
            for field in ("label", "support"):
                v = both(lp.get(field), le.get(field))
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
    data = merge(parse(b["pt"], "pt"), parse(b["en"], "en"), pid)
    with open(dst, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(dst, sum(len(t["labels"]) for t in data["types"]), "rótulos")
