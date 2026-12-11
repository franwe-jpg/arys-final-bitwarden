#!/usr/bin/env python3
"""Convierte un Markdown simple a ODT (LibreOffice Writer).

Soporta títulos (#, ##, ###), párrafos, listas con guiones, tablas, bloques de
código, separadores (---), **negrita**, *cursiva* y `código`.

Uso: python3 scripts/md2odt.py docs/borrador.md docs/borrador.odt
Requiere: python3-odf (odfpy).
"""
import re
import sys

from odf.opendocument import OpenDocumentText
from odf.style import (FontFace, ParagraphProperties, Style,
                       TableCellProperties, TextProperties)
from odf.table import Table, TableCell, TableColumn, TableRow
from odf.text import H, List, ListItem, P, Span

if len(sys.argv) != 3:
    sys.exit(f"uso: {sys.argv[0]} <origen.md> <destino.odt>")
origen, destino = sys.argv[1], sys.argv[2]

doc = OpenDocumentText()
doc.fontfacedecls.addElement(FontFace(name="Liberation Sans", fontfamily="'Liberation Sans'"))
doc.fontfacedecls.addElement(FontFace(name="Liberation Mono", fontfamily="'Liberation Mono'"))


def estilo(nombre, familia="paragraph", texto=None, parrafo=None, celda=None, auto=False):
    s = Style(name=nombre, family=familia)
    if texto:
        s.addElement(TextProperties(**texto))
    if parrafo:
        s.addElement(ParagraphProperties(**parrafo))
    if celda:
        s.addElement(TableCellProperties(**celda))
    (doc.automaticstyles if auto else doc.styles).addElement(s)
    return s


SANS = "Liberation Sans"
cuerpo = estilo("Cuerpo", texto={"fontname": SANS, "fontsize": "11pt"},
                parrafo={"margintop": "0cm", "marginbottom": "0.25cm", "lineheight": "130%"})
titulos = {
    1: estilo("Titulo1", texto={"fontname": SANS, "fontsize": "20pt", "fontweight": "bold"},
              parrafo={"margintop": "0.4cm", "marginbottom": "0.3cm"}),
    2: estilo("Titulo2", texto={"fontname": SANS, "fontsize": "16pt", "fontweight": "bold",
                                "color": "#1f4e79"},
              parrafo={"margintop": "0.6cm", "marginbottom": "0.25cm"}),
    3: estilo("Titulo3", texto={"fontname": SANS, "fontsize": "13pt", "fontweight": "bold"},
              parrafo={"margintop": "0.4cm", "marginbottom": "0.2cm"}),
}
codigo = estilo("Codigo", texto={"fontname": "Liberation Mono", "fontsize": "9pt"},
                parrafo={"backgroundcolor": "#f2f2f2", "marginleft": "0.3cm",
                         "margintop": "0cm", "marginbottom": "0cm"})
separador = estilo("Separador", parrafo={"borderbottom": "0.5pt solid #999999",
                                         "marginbottom": "0.4cm"})
texto_tabla = estilo("TextoTabla", texto={"fontname": SANS, "fontsize": "10pt"})
celda = estilo("Celda", "table-cell", celda={"border": "0.5pt solid #999999",
                                             "padding": "0.1cm"}, auto=True)
celda_cab = estilo("CeldaCab", "table-cell", celda={"border": "0.5pt solid #999999",
                                                    "padding": "0.1cm",
                                                    "backgroundcolor": "#dde6f0"}, auto=True)
negrita = estilo("Negrita", "text", texto={"fontweight": "bold"}, auto=True)
cursiva = estilo("Cursiva", "text", texto={"fontstyle": "italic"}, auto=True)
mono = estilo("Mono", "text", texto={"fontname": "Liberation Mono", "fontsize": "10pt"}, auto=True)

TOKEN = re.compile(r"(\*\*[^*]+\*\*|`[^`]+`|\*[^*]+\*)")


def en_linea(elemento, texto):
    """Agrega texto con formato en línea (negrita, cursiva, código)."""
    for trozo in TOKEN.split(texto):
        if not trozo:
            continue
        if trozo.startswith("**"):
            elemento.addElement(Span(stylename=negrita, text=trozo[2:-2]))
        elif trozo.startswith("`"):
            elemento.addElement(Span(stylename=mono, text=trozo[1:-1]))
        elif trozo.startswith("*") and len(trozo) > 2:
            elemento.addElement(Span(stylename=cursiva, text=trozo[1:-1]))
        else:
            elemento.addText(trozo)


lineas = open(origen, encoding="utf-8").read().splitlines()
i, parrafo, lista, n_tablas = 0, [], None, 0


def cerrar_parrafo():
    global parrafo
    if parrafo:
        p = P(stylename=cuerpo)
        en_linea(p, " ".join(parrafo))
        doc.text.addElement(p)
        parrafo = []


while i < len(lineas):
    linea = lineas[i]
    if linea.startswith("```"):
        cerrar_parrafo(); lista = None
        i += 1
        while i < len(lineas) and not lineas[i].startswith("```"):
            p = P(stylename=codigo)
            p.addText(lineas[i] or " ")
            doc.text.addElement(p)
            i += 1
    elif linea.startswith("|"):
        cerrar_parrafo(); lista = None
        filas = []
        while i < len(lineas) and lineas[i].startswith("|"):
            if not re.match(r"^\|[\s:|-]+\|$", lineas[i]):
                filas.append([c.strip() for c in lineas[i].strip().strip("|").split("|")])
            i += 1
        i -= 1
        n_tablas += 1
        t = Table(name=f"Tabla{n_tablas}")
        t.addElement(TableColumn(numbercolumnsrepeated=len(filas[0])))
        for k, fila in enumerate(filas):
            tr = TableRow()
            for c in fila:
                tc = TableCell(stylename=celda_cab if k == 0 else celda)
                p = P(stylename=texto_tabla)
                en_linea(p, f"**{c}**" if k == 0 else c)
                tc.addElement(p)
                tr.addElement(tc)
            t.addElement(tr)
        doc.text.addElement(t)
    elif m := re.match(r"^(#{1,3}) (.*)", linea):
        cerrar_parrafo(); lista = None
        nivel = len(m.group(1))
        h = H(outlinelevel=nivel, stylename=titulos[nivel])
        en_linea(h, m.group(2))
        doc.text.addElement(h)
    elif linea.strip() == "---":
        cerrar_parrafo(); lista = None
        doc.text.addElement(P(stylename=separador))
    elif m := re.match(r"^- (.*)", linea):
        cerrar_parrafo()
        if lista is None:
            lista = List()
            doc.text.addElement(lista)
        texto = m.group(1)
        while i + 1 < len(lineas) and lineas[i + 1].startswith("  ") and lineas[i + 1].strip():
            i += 1
            texto += " " + lineas[i].strip()
        item = ListItem()
        p = P(stylename=cuerpo)
        en_linea(p, "• " + texto)
        item.addElement(p)
        lista.addElement(item)
    elif not linea.strip():
        cerrar_parrafo(); lista = None
    else:
        lista = None
        parrafo.append(linea.strip())
    i += 1
cerrar_parrafo()
doc.save(destino)
