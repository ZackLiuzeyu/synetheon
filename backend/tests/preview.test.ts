/**
 * Previews for files the client cannot show itself: images through the system converters,
 * documents and containers as HTML. Seen live: a TIFF figure showed as bytes in the text view.
 */
import { describe, expect, test } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { spawnSync } from "node:child_process";
import { imagePng, fileHtml } from "../dashboard/preview.ts";

const dir = fs.mkdtempSync(path.join(os.tmpdir(), "syn-preview-"));
const py = (code: string) => spawnSync("python3", ["-c", code], { cwd: dir }).status === 0;

// A 2×2 PNG
const PNG = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFklEQVR4nGP4z8DAwMDAxMDAwMDAAAANHQEDb9iYJQAAAABJRU5ErkJggg==", "base64");

describe("images", () => {
  test.skipIf(process.platform !== "darwin")("a TIFF becomes a PNG (cached on the second call)", () => {
    const png = path.join(dir, "a.png");
    fs.writeFileSync(png, PNG);
    const tif = path.join(dir, "figure.tiff");
    spawnSync("sips", ["-s", "format", "tiff", png, "--out", tif]);
    const out = imagePng(tif, 512);
    expect(fs.readFileSync(out).subarray(1, 4).toString()).toBe("PNG");
    expect(imagePng(tif, 512)).toBe(out);
  });

  test("a file no converter can read is refused with a reason", () => {
    const junk = path.join(dir, "junk.tiff");
    fs.writeFileSync(junk, "not an image");
    expect(() => imagePng(junk, 256)).toThrow(/Cannot convert|No image converter/);
  });
});

describe("documents and containers as HTML", () => {
  test("a spreadsheet: sheet names, shared strings, numbers, booleans", () => {
    expect(py(`
import zipfile
z=zipfile.ZipFile('t.xlsx','w')
z.writestr('xl/workbook.xml','<workbook><sheets><sheet name="Cohorts" sheetId="1" r:id="rId1"/></sheets></workbook>')
z.writestr('xl/_rels/workbook.xml.rels','<Relationships><Relationship Id="rId1" Target="worksheets/sheet1.xml"/></Relationships>')
z.writestr('xl/sharedStrings.xml','<sst><si><t>GSE110169</t></si><si><t>AUC</t></si></sst>')
z.writestr('xl/worksheets/sheet1.xml','<worksheet><sheetData><row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c></row><row r="2"><c r="B2"><v>0.933</v></c><c r="C2" t="b"><v>1</v></c></row></sheetData></worksheet>')
z.close()`)).toBe(true);
    const html = fileHtml(path.join(dir, "t.xlsx"));
    expect(html).toContain("Cohorts");
    expect(html).toContain("GSE110169");
    expect(html).toContain("0.933");
    expect(html).toContain("TRUE");
  });

  test("slides: each slide's title and text", () => {
    expect(py(`
import zipfile
z=zipfile.ZipFile('d.pptx','w')
for i,(t,b) in enumerate([("Background","IFN dominates"),("Results","No increment")],1):
    z.writestr(f'ppt/slides/slide{i}.xml',f'<p:sld><a:p><a:r><a:t>{t}</a:t></a:r></a:p><a:p><a:r><a:t>{b}</a:t></a:r></a:p></p:sld>')
z.close()`)).toBe(true);
    const html = fileHtml(path.join(dir, "d.pptx"));
    expect(html.indexOf("Background")).toBeLessThan(html.indexOf("Results"));
    expect(html).toContain("No increment");
  });

  test("a notebook: code, text output and images", () => {
    fs.writeFileSync(path.join(dir, "n.ipynb"), JSON.stringify({ cells: [
      { cell_type: "markdown", source: ["# QC"] },
      { cell_type: "code", execution_count: 1, source: "print(1<2)", outputs: [{ output_type: "stream", text: ["True\n"] }, { output_type: "display_data", data: { "image/png": PNG.toString("base64") } }] },
    ] }));
    const html = fileHtml(path.join(dir, "n.ipynb"));
    expect(html).toContain("print(1&lt;2)");
    expect(html).toContain("In [1]");
    expect(html).toContain("data:image/png;base64,");
  });

  test("a zip archive lists its entries", () => {
    expect(py(`
import zipfile
z=zipfile.ZipFile('a.zip','w'); z.writestr('results/summary.md','x'*2048); z.writestr('figures/','') ; z.close()`)).toBe(true);
    const html = fileHtml(path.join(dir, "a.zip"));
    expect(html).toContain("results/summary.md");
    expect(html).toContain("2.0 KB");
  });

  test.skipIf(process.platform !== "darwin")("RTF through textutil", () => {
    fs.writeFileSync(path.join(dir, "r.rtf"), "{\\rtf1\\ansi Hello {\\b lupus} cohort}");
    expect(fileHtml(path.join(dir, "r.rtf"))).toContain("lupus");
  });

  test("an unknown kind is refused", () => {
    fs.writeFileSync(path.join(dir, "x.qqq"), "x");
    expect(() => fileHtml(path.join(dir, "x.qqq"))).toThrow(/No preview/);
  });
});
