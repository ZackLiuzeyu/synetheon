#!/usr/bin/env python3
r"""Markdown manuscript -> .docx in the house style (references/house-style.md).

Standard library only. Usage:
    python3 md2docx.py manuscript.md manuscript.docx

Markdown it understands (see manuscript-skeleton.md):
  # Title                      -> "Title:" (bold label) + the title, as on the reference title page
  **Label** / **Label:** text  -> title-page blocks (Authors, Addresses, Correspondence, …), a blank
                                  line between blocks as in the reference manuscript
  ## Abstract                  -> starts on a new page (the title page is its own section);
                                  its paragraphs (**Background:** …) are not indented, 5 pt after
  ## 1. Introduction           -> Heading 1
  ### 2.1 Subsection           -> Heading 2
  paragraphs                   -> body: Times New Roman 10 pt, justified, 1.5 lines,
                                  first-line indent (no indent before the first heading 1)
  Fig. 1 Title. (A) ...        -> caption: "Fig. 1" bold, 1.15 lines
  Table 1 Title                -> caption (bold label), then a pipe table -> three-line table, 8.5 pt
  ![Fig. 1](figures/fig1.png)  -> picture at full text width (PNG or JPEG)
  under "References":          -> numbered entries, single-spaced, hanging indent
  **bold**  *italic*  ^sup^  ~sub~  \* (a literal asterisk)
Line numbers run continuously; page numbers in the footer; A4.
"""
import re
import struct
import sys
import zipfile
from pathlib import Path
from xml.sax.saxutils import escape

TEXT_WIDTH_EMU = int(14.65 / 2.54 * 914400)  # A4 minus 3.17 cm margins

STYLES = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:eastAsia="SimSun" w:cs="Times New Roman"/><w:sz w:val="20"/><w:szCs w:val="20"/><w:lang w:val="en-US" w:eastAsia="zh-CN"/></w:rPr></w:rPrDefault><w:pPrDefault/></w:docDefaults>
<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/><w:pPr><w:spacing w:after="0" w:line="360" w:lineRule="auto"/><w:jc w:val="both"/></w:pPr></w:style>
<w:style w:type="paragraph" w:styleId="BodyText"><w:name w:val="Body Text"/><w:basedOn w:val="Normal"/><w:qFormat/><w:pPr><w:ind w:firstLine="400"/></w:pPr></w:style>
<w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/><w:pPr><w:keepNext/><w:spacing w:after="200"/><w:jc w:val="left"/></w:pPr></w:style>
<w:style w:type="paragraph" w:styleId="AbstractText"><w:name w:val="Abstract Text"/><w:basedOn w:val="Normal"/><w:qFormat/><w:pPr><w:spacing w:after="100"/></w:pPr></w:style>
<w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/><w:next w:val="BodyText"/><w:qFormat/><w:pPr><w:keepNext/><w:keepLines/><w:spacing w:before="160" w:after="100"/><w:jc w:val="left"/><w:outlineLvl w:val="0"/></w:pPr><w:rPr><w:b/></w:rPr></w:style>
<w:style w:type="paragraph" w:styleId="Heading2"><w:name w:val="heading 2"/><w:basedOn w:val="Normal"/><w:next w:val="BodyText"/><w:qFormat/><w:pPr><w:keepNext/><w:keepLines/><w:spacing w:before="100" w:after="100"/><w:jc w:val="left"/><w:outlineLvl w:val="1"/></w:pPr><w:rPr><w:b/></w:rPr></w:style>
<w:style w:type="paragraph" w:styleId="Caption"><w:name w:val="caption"/><w:basedOn w:val="Normal"/><w:qFormat/><w:pPr><w:spacing w:after="100" w:line="276" w:lineRule="auto"/><w:jc w:val="both"/></w:pPr></w:style>
<w:style w:type="paragraph" w:styleId="Bibliography"><w:name w:val="EndNote Bibliography"/><w:basedOn w:val="Normal"/><w:pPr><w:spacing w:line="240" w:lineRule="auto"/><w:ind w:left="720" w:hanging="720"/></w:pPr></w:style>
<w:style w:type="paragraph" w:styleId="TableText"><w:name w:val="Table Text"/><w:basedOn w:val="Normal"/><w:pPr><w:spacing w:line="240" w:lineRule="auto"/><w:jc w:val="center"/></w:pPr><w:rPr><w:sz w:val="17"/><w:szCs w:val="17"/></w:rPr></w:style>
<w:style w:type="paragraph" w:styleId="Figure"><w:name w:val="Figure"/><w:basedOn w:val="Normal"/><w:pPr><w:keepNext/><w:spacing w:before="100" w:after="100" w:line="240" w:lineRule="auto"/><w:jc w:val="center"/></w:pPr></w:style>
<w:style w:type="paragraph" w:styleId="Footer"><w:name w:val="footer"/><w:basedOn w:val="Normal"/><w:pPr><w:jc w:val="center"/></w:pPr></w:style>
<w:style w:type="table" w:default="1" w:styleId="TableNormal"><w:name w:val="Normal Table"/><w:tblPr><w:tblInd w:w="0" w:type="dxa"/><w:tblCellMar><w:left w:w="80" w:type="dxa"/><w:right w:w="80" w:type="dxa"/></w:tblCellMar></w:tblPr></w:style>
</w:styles>"""

NS = ('xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"')

INLINE = re.compile(r"(\*\*.+?\*\*|\*[^*\s][^*]*?\*|\^[^^]+\^|~[^~]+~)")


STAR = "\ue000"  # stands in for an escaped \* while inline markup is parsed


def runs(text, bold=False, size=None):
    out = []
    # \* is a literal asterisk (significance stars in legends: \*FDR < 0.05, \*\* < 0.01)
    text = text.replace("\\*", STAR)
    for part in INLINE.split(text):
        if not part:
            continue
        b, i, va, t = bold, False, None, part
        if part.startswith("**") and part.endswith("**") and len(part) > 4:
            b, t = True, part[2:-2]
        elif part.startswith("*") and part.endswith("*") and len(part) > 2:
            i, t = True, part[1:-1]
        elif part.startswith("^") and part.endswith("^") and len(part) > 2:
            va, t = "superscript", part[1:-1]
        elif part.startswith("~") and part.endswith("~") and len(part) > 2:
            va, t = "subscript", part[1:-1]
        rpr = ("<w:b/>" if b else "") + ("<w:i/>" if i else "") + (f'<w:vertAlign w:val="{va}"/>' if va else "")
        if size:
            rpr += f'<w:sz w:val="{size}"/><w:szCs w:val="{size}"/>'
        out.append(f'<w:r>{"<w:rPr>" + rpr + "</w:rPr>" if rpr else ""}<w:t xml:space="preserve">{escape(t.replace(STAR, "*"))}</w:t></w:r>')
    return "".join(out)


def para(style, inner, extra_ppr=""):
    return f'<w:p><w:pPr><w:pStyle w:val="{style}"/>{extra_ppr}</w:pPr>{inner}</w:p>'


CAPTION = re.compile(r"^(\*\*)?((?:Fig\.|Figure|Table|Supplementary (?:Fig\.|Figure|Table)) ?S?\d+[A-Za-z]?\.?)(\*\*)?\s*(.*)$")


def caption(line):
    m = CAPTION.match(line)
    return para("Caption", runs(m.group(2), bold=True) + runs(" " + m.group(4)))


def table(rows):
    cells = [[c.strip() for c in r.strip().strip("|").split("|")] for r in rows]
    cells = [r for r in cells if not all(re.fullmatch(r":?-{2,}:?", c) for c in r)]
    ncol = max(len(r) for r in cells)
    width = 9000 // ncol
    edge = '<w:{0} w:val="single" w:sz="8" w:space="0" w:color="000000"/>'
    out = ['<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/><w:jc w:val="center"/><w:tblLayout w:type="autofit"/></w:tblPr>',
           "<w:tblGrid>" + f'<w:gridCol w:w="{width}"/>' * ncol + "</w:tblGrid>"]
    for ri, r in enumerate(cells):
        out.append("<w:tr>" + ('<w:trPr><w:tblHeader/></w:trPr>' if ri == 0 else ""))
        for ci in range(ncol):
            borders = ""
            if ri == 0:
                borders = edge.format("top") + edge.format("bottom")
            elif ri == len(cells) - 1:
                borders = edge.format("bottom")
            text = r[ci] if ci < len(r) else ""
            out.append(f'<w:tc><w:tcPr><w:tcW w:w="{width}" w:type="dxa"/><w:tcBorders>{borders}</w:tcBorders><w:vAlign w:val="center"/></w:tcPr>'
                       + para("TableText", runs(text, bold=ri == 0, size=17)) + "</w:tc>")
        out.append("</w:tr>")
    out.append("</w:tbl>")
    return "".join(out) + para("Normal", "")


def image_size(data):
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return struct.unpack(">II", data[16:24])
    if data[:2] == b"\xff\xd8":
        i = 2
        while i < len(data):
            if data[i] != 0xFF:
                i += 1
                continue
            marker = data[i + 1]
            if 0xC0 <= marker <= 0xCF and marker not in (0xC4, 0xC8, 0xCC):
                h, w = struct.unpack(">HH", data[i + 5:i + 9])
                return w, h
            i += 2 + struct.unpack(">H", data[i + 2:i + 4])[0]
    raise ValueError("only PNG and JPEG pictures are supported")


def convert(md_text, base_dir):
    body, media, front = [], [], True
    lines = md_text.splitlines()
    in_refs = False
    in_abstract = False
    front_blocks = 0
    i = 0
    while i < len(lines):
        line = lines[i].rstrip()
        s = line.strip()
        if s.startswith("<!--"):
            while "-->" not in lines[i] and i + 1 < len(lines):
                i += 1
            i += 1
            continue
        if not s:
            i += 1
            continue
        if s.startswith("|"):
            rows = []
            while i < len(lines) and lines[i].strip().startswith("|"):
                rows.append(lines[i])
                i += 1
            body.append(table(rows))
            continue
        img = re.match(r"^!\[(.*?)\]\((.+?)\)$", s)
        if s.startswith("# "):
            body.append(para("Title", runs("**Title:** " + s[2:].strip())))
        elif s.startswith("## "):
            title = s[3:].strip()
            in_abstract = bool(re.match(r"^Abstract$", title, re.I))
            # The title page is its own section in the reference: the abstract starts a new page
            brk = "<w:pageBreakBefore/>" if front and in_abstract else ""
            front = False
            in_refs = bool(re.match(r"^(\d+\.\s*)?References$", title, re.I))
            body.append(para("Heading1", runs(title), brk))
        elif s.startswith("### "):
            body.append(para("Heading2", runs(s[4:].strip())))
        elif img:
            path = (base_dir / img.group(2)).resolve()
            data = path.read_bytes()
            w, h = image_size(data)
            n = len(media) + 1
            ext = "png" if data[:4] == b"\x89PNG" else "jpeg"
            media.append((f"media/image{n}.{ext}", data))
            cx = TEXT_WIDTH_EMU
            cy = int(cx * h / w)
            body.append(para("Figure", (
                f'<w:r><w:drawing><wp:inline><wp:extent cx="{cx}" cy="{cy}"/><wp:docPr id="{n}" name="Picture {n}" descr="{escape(img.group(1))}"/>'
                f'<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic>'
                f'<pic:nvPicPr><pic:cNvPr id="{n}" name="image{n}.{ext}"/><pic:cNvPicPr/></pic:nvPicPr>'
                f'<pic:blipFill><a:blip r:embed="rIdImg{n}"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
                f'<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="{cx}" cy="{cy}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
                f'</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r>')))
        elif in_refs:
            # EndNote's numbering as in the reference manuscript: "1.Author …"
            text = re.sub(r"^\[?(\d+)[\].]\s*", r"\1.", s)
            body.append(para("Bibliography", runs(text)))
        elif in_abstract:
            body.append(para("AbstractText", runs(s)))
        elif CAPTION.match(s) and not front:
            body.append(caption(s))
        else:
            text = s
            if text.startswith(("- ", "* ")):
                text = "• " + text[2:]
            if front and re.match(r"^\*\*[^*]+\*\*:?\s*$|^\*\*(Authors|Addresses|Correspondence)", text) or (front and text.startswith("†")):
                # A new title-page block: a blank line before it, as in the reference
                if front_blocks:
                    body.append(para("Normal", ""))
                front_blocks += 1
            body.append(para("Normal" if front or text.startswith("•") or re.match(r"^\*\*[^*]+:?\*\*", text) else "BodyText", runs(text)))
        i += 1
    sect = ('<w:sectPr><w:footerReference w:type="default" r:id="rIdFooter"/><w:pgSz w:w="11906" w:h="16838"/>'
            '<w:pgMar w:top="1440" w:right="1800" w:bottom="1440" w:left="1800" w:header="851" w:footer="992" w:gutter="0"/>'
            '<w:lnNumType w:countBy="1" w:restart="continuous"/><w:cols w:space="425"/></w:sectPr>')
    doc = f'<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document {NS}><w:body>{"".join(body)}{sect}</w:body></w:document>'
    return doc, media


FOOTER = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:ftr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
          '<w:p><w:pPr><w:pStyle w:val="Footer"/></w:pPr><w:r><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:instrText xml:space="preserve"> PAGE </w:instrText></w:r>'
          '<w:r><w:fldChar w:fldCharType="separate"/></w:r><w:r><w:t>1</w:t></w:r><w:r><w:fldChar w:fldCharType="end"/></w:r></w:p></w:ftr>')
SETTINGS = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:settings xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
            '<w:defaultTabStop w:val="420"/><w:compat><w:compatSetting w:name="compatibilityMode" w:uri="http://schemas.microsoft.com/office/word" w:val="15"/></w:compat></w:settings>')


def write_docx(doc, media, out):
    rels = ['<Relationship Id="rIdStyles" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>',
            '<Relationship Id="rIdSettings" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings" Target="settings.xml"/>',
            '<Relationship Id="rIdFooter" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer" Target="footer1.xml"/>']
    for n, (name, _) in enumerate(media, 1):
        rels.append(f'<Relationship Id="rIdImg{n}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="{name}"/>')
    types = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
             '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>'
             '<Default Extension="png" ContentType="image/png"/><Default Extension="jpeg" ContentType="image/jpeg"/>'
             '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
             '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
             '<Override PartName="/word/settings.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/>'
             '<Override PartName="/word/footer1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/></Types>')
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("[Content_Types].xml", types)
        z.writestr("_rels/.rels", '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                   '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>')
        z.writestr("word/_rels/document.xml.rels", '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' + "".join(rels) + "</Relationships>")
        z.writestr("word/document.xml", doc)
        z.writestr("word/styles.xml", STYLES)
        z.writestr("word/settings.xml", SETTINGS)
        z.writestr("word/footer1.xml", FOOTER)
        for name, data in media:
            z.writestr("word/" + name, data)


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    doc, media = convert(src.read_text(encoding="utf-8"), src.parent)
    write_docx(doc, media, out)
    print(f"wrote {out} ({len(media)} figure(s))")


if __name__ == "__main__":
    main()
