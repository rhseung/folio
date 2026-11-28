// 노트 그림을 쓸 때 앱과 CLI가 JavaScriptCore로 부른다(FolioActions의 NoteFigureFinish). 어느 AI가 그려도 같은
// 모양이 되도록 그림에 스타일 표의 `<style>`과 화살촉 `<marker>`를 넣고, `$…$`를 LaTeX 글자 모양(path)으로 바꾸고,
// 라벨 겹침을 검사한다. 스타일 표는 FolioDomain의 FigureStyle이 JSON으로 넘긴다. 낱말 폭은 바깥이 준
// `folioMeasure(글, px, 굵기)`로 잰다. 노트는 그림을 이미지로 보여서 페이지의 글꼴과 CSS를 쓸 수 없다.
import "./jsc-global.js";
import { texToSVG, shareGlyphs } from "./tex-svg.js";
import { toTeX } from "./tex.js";
import { parse, serialize, attr, classes, local, setAttr, walk, elements, textOf, replace, ancestors, escapeText } from "./svg-tree.js";
import { identity, multiply, invert, apply, parseTransform, outline, along, inFill } from "./svg-geometry.js";
import { PLACE, PLACED, prepare, render, labelLines, labelPieces, monoPieces, mathBox } from "./mermaid-layout.js";

const OWN = "folio-figure", OWN_DEFS = "folio-figure-defs";
const SOURCE = "data-source";
// 그림 안의 다른 요소처럼 다루지 않는 묶음이다. 화살촉과 무늬는 그 도형을 그릴 때만 쓰인다.
const HIDDEN = new Set(["defs", "marker", "clipPath", "mask", "pattern", "symbol", "style", "title", "desc", "metadata"]);
const SHAPES = new Set(["line", "rect", "circle", "ellipse", "polyline", "polygon", "path"]);

// 마무리한 부분(우리 `<style>`과 `<defs>`, 수식 라벨)을 걷어 쓴 사람이 쓴 모양으로 되돌린다. 고쳐 쓸 때 다시 마무리한다.
// 펼친 원문 안에 다시 `data-source`가 있을 수 있어 더 펼칠 것이 없을 때까지 돈다. 한 번만 펼치면 쓰기 전 검사는 안쪽을
// 속성 글자로만 보고 넘기는데, 마무리가 한 번 더 펼쳐 검사하지 않은 `<script>`가 파일에 남는다. 펼친 원문은 속성보다
// 짧으므로 끝난다.
function unfinish(doc) {
  const root = elements(doc)[0];
  if (root) unsize(root);
  for (let changed = true; changed; ) {
    changed = false;
    for (const el of [...walk(doc)]) {
      if ((el.name === "style" && attr(el, "id") === OWN) || (el.name === "defs" && attr(el, "id") === OWN_DEFS)) replace(el);
      else if (el.name === "g" && attr(el, SOURCE) != null) {
        const original = elements(parse(attr(el, SOURCE)))[0];
        if (original) {
          replace(el, original);
          changed = true;
        }
      }
    }
  }
}

const mathRuns = (text) => {
  const parts = [];
  let last = 0;
  for (const m of text.matchAll(/(?<!\\)\$((?:\\\$|[^$])+?)(?<!\\)\$/g)) {
    if (m.index > last) parts.push({ word: text.slice(last, m.index) });
    parts.push({ tex: m[1].replace(/\\\$/g, "\\$") });
    last = m.index + m[0].length;
  }
  if (last < text.length) parts.push({ word: text.slice(last) });
  return parts.map((p) => (p.word != null ? { word: p.word.replace(/\\\$/g, "$") } : p));
};

const hasMath = (text) => mathRuns(text).some((p) => p.tex != null);

// 크기가 없는 SVG 이미지는 노트 열 전체 폭으로 늘어나서 작은 그림이 크게 보인다. 그래서 쓸 때 viewBox의 크기를 넣고,
// 노트는 열보다 넓은 그림만 열 폭으로 줄인다. 넣은 값은 viewBox와 같으므로 걷을 때 뺀다.
function size(root) {
  const box = viewBox(root);
  if (!box || !(box[2] > 0 && box[3] > 0)) return;
  const w = attr(root, "width"), h = attr(root, "height");
  if (w == null && h == null) {
    setAttr(root, "width", String(fmt(box[2])));
    setAttr(root, "height", String(fmt(box[3])));
  } else if (w == null && Number.isFinite(+h)) setAttr(root, "width", String(fmt((+h * box[2]) / box[3])));
  else if (h == null && Number.isFinite(+w)) setAttr(root, "height", String(fmt((+w * box[3]) / box[2])));
}

function unsize(root) {
  const v = (attr(root, "viewBox") ?? "").trim().split(/[\s,]+/).map(Number);
  if (v.length !== 4 || +attr(root, "width") !== fmt(v[2]) || +attr(root, "height") !== fmt(v[3])) return;
  root.attrs = root.attrs.filter(([k]) => k !== "width" && k !== "height");
}

// 코드 클래스는 `<g class="mono">`에서도 물려받는다.
const isMono = (el, style) => [el, ...ancestors(el)].some((a) => classes(a).includes(style.mono));

// 글자색 클래스도 부모 `<g>`에서 물려받는다. 수식 조각은 자기 색을 class로 받으므로 원래 `<text>`가 실제로 보이는 색을 찾는다.
const inkOf = (el, style) => [el, ...ancestors(el)].map((a) => classes(a).find((c) => style.fills.includes(c))).find(Boolean) ?? style.ink;

// 고정폭 글꼴(Menlo, SF Mono)의 한 글자 폭이다. folioMeasure는 시스템 산세리프로만 잰다.
const MONO_EM = 0.6;

// 글자 크기와 굵기는 낱말 폭을 정한다. style 속성이나 쓴 사람의 CSS 규칙에서 온 값을 빠뜨리면 낱말을 좁게 재서 뒤의
// 수식이 낱말에 붙거나 겹친다.
function font(el, style) {
  const size = property(el, "font-size", style, (a) => {
    const named = classes(a).find((c) => style.sizes[c]);
    return named ? String(style.sizes[named]) : null;
  });
  const px = parseFloat(size);
  return Number.isFinite(px) ? px : style.sizes[""];
}

function weight(el, style) {
  const w = property(el, "font-weight", style, (a) => (classes(a).includes(style.bold) ? "700" : null));
  return w === "bold" || w === "bolder" ? 700 : +w || 400;
}

// 정렬은 물려받는 속성이라 부모 `<g>`나 쓴 사람의 CSS 규칙에서 올 수 있다. 렌더러와 같은 순서로 찾아야 배치와 검사가
// 보이는 자리와 맞는다.
const anchor = (el, style = { rules: new Map() }) => property(el, "text-anchor", style) ?? "start";

const firstNumber = (v) => parseFloat((v ?? "0").trim().split(/[\s,]+/)[0]) || 0;
const shift = { start: 0, middle: 0.5, end: 1 };
const fmt = (n) => +n.toFixed(2);

// `$…$`가 든 `<text>`를 낱말 `<text>`와 수식 `<svg>`를 늘어놓은 `<g>`로 바꾼다. 원래 `<text>`는 고쳐 쓸 수 있게
// `data-source`에 남긴다.
function typeset(el, style, glyphs, problems) {
  const px = font(el, style), bold = weight(el, style), mpx = px * style.mathScale;
  const runs = [];
  for (const part of mathRuns(textOf(el))) {
    if (part.word != null) {
      if (part.word) runs.push({ word: part.word, width: folioMeasure(part.word, px, bold) });
      continue;
    }
    try {
      const svg = texToSVG(part.tex);
      runs.push({ svg, width: (svg.box[2] / 1000) * mpx });
    } catch (error) {
      problems.push({ kind: "tex", tex: part.tex, reason: String(error.message ?? error) });
      return;
    }
  }
  lay(el, style, runs, { px, bold, mpx }, glyphs);
}

// 코드 라벨을 mermaid 도식의 코드와 같이 `\texttt` path로 바꾼다. `\texttt`로 쓸 수 없는 글자(`\`, `^`, `~`)는 고정폭
// 글꼴의 낱말로 남는다. 공백은 폭만 차지한다.
function typesetMono(el, style, glyphs) {
  const px = font(el, style), mpx = px * style.mathScale;
  const preserve = [el, ...ancestors(el)].some((a) => attr(a, "xml:space") === "preserve");
  const text = preserve ? textOf(el) : textOf(el).replace(/\s+/g, " ").trim();
  if (!text) return;
  const { pieces } = monoPieces([["", text]], 0, "start", px, style.mathScale, style.monoEm, (t, size) => t.length * size * MONO_EM);
  const runs = pieces.map((p) => (p.tex ? { svg: texToSVG(p.tex), width: p.width } : p.word ? { word: p.word, width: p.width } : { width: p.width }));
  lay(el, style, runs, { px, bold: weight(el, style), mpx }, glyphs);
}

function lay(el, style, runs, { px, bold, mpx }, glyphs) {
  const color = inkOf(el, style);
  const total = runs.reduce((sum, r) => sum + r.width, 0);
  const y = firstNumber(attr(el, "y"));
  let x = firstNumber(attr(el, "x")) - total * (shift[anchor(el, style)] ?? 0);
  const keep = new Set(["x", "y", "dx", "dy", "text-anchor", "transform", "id", "opacity", "style"]);
  const quote = (v) => v.replace(/&/g, "&amp;").replace(/"/g, "&quot;");
  const own = el.attrs.filter(([k]) => !keep.has(k)).map(([k, v]) => ` ${k}="${quote(v)}"`).join("");
  // 조각은 원래 `<text>`의 자리에 놓여 그 부모의 정렬을 물려받는다. 정렬은 위에서 이미 x에 셈했으므로 낱말 조각은 왼쪽
  // 정렬이어야 한다. 그렇지 않으면 낱말만 다시 가운데로 옮겨져, 정렬을 따르지 않는 수식 `<svg>`와 겹친다. 쓴 사람의 CSS
  // 규칙은 표시 속성보다 우선하므로 style 속성으로 준다.
  const inline = (attr(el, "style") ?? "").split(";").map((d) => d.trim()).filter((d) => d && !/^text-anchor\s*:/.test(d));
  const pieceStyle = ` style="${quote([...inline, "text-anchor:start"].join(";"))}"`;
  let body = "";
  for (const r of runs) {
    if (r.word != null) body += `<text x="${fmt(x)}" y="${fmt(y)}"${own}${pieceStyle} xml:space="preserve">${escapeText(r.word)}</text>`;
    else if (r.svg) {
      const [bx, by, bw, bh] = r.svg.box;
      body += `<svg x="${fmt(x)}" y="${fmt(y + (by / 1000) * mpx)}" width="${fmt(r.width)}" height="${fmt((bh / 1000) * mpx)}" `
        + `viewBox="${bx} ${by} ${bw} ${bh}" overflow="visible"><g class="${color}">${shareGlyphs(r.svg.body, glyphs)}</g></svg>`;
    }
    x += r.width;
  }
  const group = elements(parse(`<g>${body}</g>`))[0];
  for (const k of ["transform", "id", "opacity"]) if (attr(el, k) != null) setAttr(group, k, attr(el, k));
  group.attrs.push([SOURCE, serialize(el)]);
  group.size = { px, bold };
  replace(el, group);
}

export function finish(source, styleJSON) {
  const style = JSON.parse(styleJSON);
  let doc;
  try {
    doc = parse(source);
  } catch {
    // 올바른 XML이 아니면 Swift의 XMLParser가 줄 번호와 함께 알린다.
    return JSON.stringify({ svg: source, problems: [] });
  }
  const root = elements(doc)[0];
  if (!root || local(root.name) !== "svg") return JSON.stringify({ svg: source, problems: [] });
  unfinish(doc);
  size(root);

  const problems = [], glyphs = new Map();
  const ruled = { ...style, rules: rules(root) };
  for (const el of [...walk(root)]) {
    if (el.name !== "text" || ancestors(el).some((a) => HIDDEN.has(a.name))) continue;
    const children = el.kids.filter((k) => k.t === "el");
    if (isMono(el, ruled) && !children.length) {
      typesetMono(el, ruled, glyphs);
      continue;
    }
    if (children.length) {
      if (children.some((c) => hasMath(textOf(c)))) problems.push({ kind: "tspan", text: textOf(el).trim() });
      continue;
    }
    if (hasMath(textOf(el))) typeset(el, ruled, glyphs, problems);
  }

  const used = new Set();
  for (const el of walk(root)) {
    for (const [k, v] of el.attrs) {
      if (!/^marker(-start|-mid|-end)?$/.test(k) && k !== "style") continue;
      for (const m of v.matchAll(/url\(\s*#([\w-]+)\s*\)/g)) if (style.markers[m[1]]) used.add(m[1]);
    }
  }
  // 쓴 사람이 같은 id로 둔 촉은 표의 촉으로 바꾼다.
  for (const el of [...walk(root)]) if (el.name === "marker" && used.has(attr(el, "id"))) replace(el);
  const defs = [...used].sort().map((id) => style.markers[id]).join("") + [...glyphs.values()].join("");
  const added = parse(`<style id="${OWN}">${style.css}</style>` + (defs ? `<defs id="${OWN_DEFS}">${defs}</defs>` : ""));
  for (const n of added.kids) n.parent = root;
  root.kids.unshift(...added.kids);

  problems.push(...overlaps(root, style, true), ...throughs(root));
  return JSON.stringify({ svg: serialize(doc), problems });
}

export function source(text) {
  try {
    const doc = parse(text);
    unfinish(doc);
    return serialize(doc);
  } catch {
    return text;
  }
}

// 정리 노트의 문제집은 노트의 수식을 TeX로 PDF에 넣는다(`NoteFigureFinish.tex(asciimath:)`와 `BookletDraft.theorems`가 부른다). AsciiMath 노트는 미리보기와 같은
// 변환기로 바꿔야 노트에서 본 수식과 PDF의 수식이 같다.
export function asciimath(source) {
  return toTeX(source, "asciimath");
}

// MARK: mermaid 도식

// 노트 본문의 mermaid 블록을 앱 미리보기(mermaid.js)와 같은 배치로 그리고 그림과 같은 겹침 검사를 한다. 미리보기는 DOM에서
// 라벨을 바꾸지만 여기에는 DOM이 없어서, 같은 배치 함수(mermaid-layout.js)로 라벨 자리만 나무에 옮긴다.
export function diagram(source, styleJSON) {
  const style = JSON.parse(styleJSON);
  const { text, maths } = prepare(source, style.mathScale);
  let root;
  try {
    root = elements(parse(render(text)))[0];
  } catch (error) {
    return JSON.stringify({ problems: [{ kind: "diagram", reason: String(error.message ?? error) }] });
  }
  settle(root, style);
  const spell = (s) => s.replace(new RegExp(PLACED.source + "+", "g"), (run) => `$${maths[run.charCodeAt(0) - PLACE]}$`);
  for (const el of [...walk(root)]) {
    if (el.name !== "text" || ancestors(el).some((a) => HIDDEN.has(a.name))) continue;
    const groups = diagramLabel(el, maths, style).map(({ name, body }) => {
      const g = elements(parse(`<g>${body}</g>`))[0];
      g.attrs.push([SOURCE, `<text>${escapeText(spell(name))}</text>`]);
      return g;
    });
    replace(el, ...groups);
  }
  return JSON.stringify({ problems: overlaps(root, style) });
}

// mermaid.js의 restyle 중 자리와 칠에 닿는 부분이다. 종이색이 되는 변수는 그림 스타일의 종이색으로 둬서, 그림처럼 노드
// 안의 라벨은 테두리(선)로만 보고 선 라벨 바탕은 그 밑의 선을 가리는 조각으로 본다.
const PAPER = new Set(["var(--bg)", "var(--_node-fill)", "var(--_group-fill)", "var(--_group-hdr)"]);
function settle(root, style) {
  for (const el of walk(root)) {
    if (attr(el, "fill") === "var(--bg)" && attr(el, "stroke") === "var(--_inner-stroke)") setAttr(el, "stroke", "none");
    if (attr(el, "fill") === "var(--_node-fill)" && attr(el, "stroke-width") === "0.75") setAttr(el, "stroke-width", "1.1");
    if (PAPER.has(attr(el, "fill"))) setAttr(el, "fill", style.paper);
  }
}

function baseline(el, px) {
  const dy = attr(el, "dy") ?? "0";
  return firstNumber(attr(el, "y")) + (dy.endsWith("em") ? parseFloat(dy) * px : parseFloat(dy) || 0);
}

// 라벨 하나를 줄마다 `{name, body}`로 돌려준다. body는 낱말 `<text>`와 수식 자리 `<svg>`다.
function diagramLabel(el, maths, style) {
  const px = parseFloat(attr(el, "font-size")) || 14, w = attr(el, "font-weight") ?? 400;
  const at = anchor(el), x = firstNumber(attr(el, "x")), content = textOf(el);
  const line = (t, lx, y, a) =>
    `<text x="${fmt(lx)}" y="${fmt(y)}" font-size="${px}" font-weight="${w}" text-anchor="${a}">${escapeText(t)}</text>`;
  const math = (tex, p, y, mpx) => {
    const b = mathBox(tex, p.x, y, mpx);
    return `<svg x="${fmt(b.x)}" y="${fmt(b.y)}" width="${fmt(b.width)}" height="${fmt(b.height)}"/>`;
  };
  if (classes(el).includes("mono")) {
    const y = baseline(el, px), spans = elements(el).filter((k) => k.name === "tspan");
    const parts = (spans.length ? spans : [el]).map((k) => ["", textOf(k)]);
    // folioMeasure는 시스템 산세리프로만 잰다. 고정폭 글꼴(Menlo)의 한 글자는 0.6em이다.
    const { pieces, mpx } = monoPieces(parts, x, at, px, style.mathScale, style.monoEm, (t, size) => t.length * size * 0.6);
    return [{ name: content, body: pieces.map((p) => (p.tex ? math(p.tex, p, y, mpx) : p.word ? line(p.word, p.x, y, "start") : "")).join("") }];
  }
  const spans = elements(el).filter((k) => k.name === "tspan" && attr(k, "x") != null)
    .map((k) => ({ x: firstNumber(attr(k, "x")), dy: parseFloat(attr(k, "dy") ?? "0") || 0, content: textOf(k) }));
  return labelLines(content, x, baseline(el, px), spans).flatMap((l) => {
    if (!l.content.trim()) return [];
    if (!PLACED.test(l.content)) return [{ name: l.content, body: line(l.content, l.x, l.y, at) }];
    const { pieces, mpx } = labelPieces(l.content, l.x, at, px, w, maths, style.mathScale, folioMeasure);
    return [{ name: l.content, body: pieces.map((p) => (p.tex != null ? math(p.tex, p, l.y, mpx) : line(p.word, p.x, l.y, "start"))).join("") }];
  });
}

// MARK: 겹침 검사

// SF Pro의 hhea 값이다. WebKit의 getBBox도 글자 상자를 이 높이로 잡는다.
const ASCENT = 0.95, DESCENT = 0.24;
const PAD = 1, GAP = 1.5;

function ctm(el) {
  let m = identity;
  for (const a of [...ancestors(el)].reverse().concat(el)) {
    if (a.name === "svg" && a.parent?.t === "el") m = multiply(m, [1, 0, 0, 1, firstNumber(attr(a, "x")), firstNumber(attr(a, "y"))]);
    m = multiply(m, parseTransform(attr(a, "transform")));
  }
  return m;
}

function textBox(el, text, style, x, y) {
  const px = font(el, style);
  const w = style.mono && isMono(el, style) ? text.length * px * MONO_EM : folioMeasure(text, px, weight(el, style));
  const left = x - w * (shift[anchor(el, style)] ?? 0);
  return { x: left, y: y - ASCENT * px, w, h: (ASCENT + DESCENT) * px };
}

function union(boxes) {
  const x = Math.min(...boxes.map((b) => b.x)), y = Math.min(...boxes.map((b) => b.y));
  return { x, y, w: Math.max(...boxes.map((b) => b.x + b.w)) - x, h: Math.max(...boxes.map((b) => b.y + b.h)) - y };
}

const labelName = (text, m, box) => {
  const [x, y] = apply(m, [box.x, box.y]);
  return `${text.trim().slice(0, 24) || "$"} @(${Math.round(x)}, ${Math.round(y)})`;
};

// 수식이 든 라벨 하나의 조각(낱말 `<text>`, 수식 `<svg>`)이 실제로 놓인 상자다. 조각은 원래 라벨을 나눈 순서대로 있다.
function pieces(group, style) {
  const runs = mathRuns(textOf(parse(attr(group, SOURCE)))).filter((p) => p.tex != null || p.word);
  const kids = elements(group);
  return kids.map((k, i) => ({
    box: k.name === "text"
      ? textBox(k, textOf(k), style, firstNumber(attr(k, "x")), firstNumber(attr(k, "y")))
      : { x: firstNumber(attr(k, "x")), y: firstNumber(attr(k, "y")), w: firstNumber(attr(k, "width")), h: firstNumber(attr(k, "height")) },
    text: k.name === "text" ? textOf(k) : runs.length === kids.length ? `$${runs[i].tex}$` : "$",
  }));
}

function labels(root, style) {
  const out = [];
  const push = (el, box, text) => {
    const m = ctm(el);
    out.push({ el, box, m, inv: invert(m), name: labelName(text, m, box) });
  };
  for (const el of walk(root)) {
    if (ancestors(el).some((a) => HIDDEN.has(a.name) || attr(a, SOURCE) != null)) continue;
    if (el.name === "g" && attr(el, SOURCE) != null) {
      const boxes = pieces(el, style).map((p) => p.box);
      if (boxes.length) push(el, union(boxes), textOf(parse(attr(el, SOURCE))).replace(/\$/g, ""));
      continue;
    }
    if (el.name !== "text") continue;
    const placed = elements(el).filter((k) => attr(k, "x") != null || attr(k, "y") != null);
    if (placed.length) {
      for (const k of placed) {
        const text = textOf(k);
        if (text.trim()) push(el, textBox(k, text, style, firstNumber(attr(k, "x") ?? attr(el, "x")), firstNumber(attr(k, "y") ?? attr(el, "y"))), text);
      }
      continue;
    }
    const text = textOf(el);
    if (text.trim()) push(el, textBox(el, text, style, firstNumber(attr(el, "x")), firstNumber(attr(el, "y"))), text);
  }
  return out;
}

// 쓴 사람의 `<style>`에서 `.이름{…}`과 `요소{…}` 꼴의 규칙만 읽는다. 색은 표의 class로만 칠하지만, `fill:none`이나
// 선 굵기는 자기 class로 둘 수 있다.
function rules(root) {
  const out = new Map();
  for (const el of walk(root)) {
    if (el.name !== "style" || attr(el, "id") === OWN) continue;
    for (const [, selectors, body] of textOf(el).replace(/\/\*[\s\S]*?\*\//g, "").matchAll(/([^{}@]+)\{([^{}]*)\}/g)) {
      const props = Object.fromEntries([...body.matchAll(/([\w-]+)\s*:\s*([^;]+)/g)].map((m) => [m[1], m[2].trim()]));
      for (const selector of selectors.split(",").map((x) => x.trim())) {
        if (/^\.?[\w-]+$/.test(selector)) out.set(selector, { ...out.get(selector), ...props });
      }
    }
  }
  return out;
}

// CSS 규칙이 표시 속성보다 우선하므로 style 속성, class, 속성 순으로 본다. 위에서 받은 값도 따라간다.
function property(el, prop, style, own = (a) => null) {
  for (const a of [el, ...ancestors(el)]) {
    const inline = new RegExp(`(?:^|;)\\s*${prop}\\s*:\\s*([^;]+)`).exec(attr(a, "style") ?? "")?.[1]?.trim();
    if (inline) return inline;
    const named = own(a);
    if (named) return named;
    for (const c of classes(a)) if (style.rules.get("." + c)?.[prop]) return style.rules.get("." + c)[prop];
    if (style.rules.get(a.name)?.[prop]) return style.rules.get(a.name)[prop];
    const value = attr(a, prop);
    if (value) return value.trim();
  }
  return null;
}

const paint = (el, prop, style) =>
  property(el, prop, style, (a) => classes(a).find((c) => (prop === "fill" ? style.fills : style.strokes).includes(c)))
  ?? (prop === "fill" ? "black" : "none");

function number(el, prop, style, fallback) {
  const v = parseFloat(property(el, prop, style));
  return Number.isFinite(v) ? v : fallback;
}

const opaque = (el, style) => number(el, "fill-opacity", style, 1) === 1 && number(el, "opacity", style, 1) === 1;
const describe = (el) => el.name + classes(el).map((c) => "." + c).join("");

function inside(label, p, gap) {
  const [x, y] = apply(label.inv, p), b = label.box;
  return x > b.x - gap && x < b.x + b.w + gap && y > b.y - gap && y < b.y + b.h + gap;
}

function grid(label, nx = 8, ny = 4) {
  const out = [], b = label.box;
  for (let i = 0; i <= nx; i++)
    for (let j = 0; j <= ny; j++) out.push(apply(label.m, [b.x + PAD + ((b.w - 2 * PAD) * i) / nx, b.y + PAD + ((b.h - 2 * PAD) * j) / ny]));
  return out;
}

// 한 라벨의 조각은 왼쪽부터 맞닿게 놓인다. 라벨끼리만 견주면 조각끼리 겹쳐 그려진 라벨을 놓친다.
function crowded(root, style) {
  const found = [];
  for (const el of walk(root)) {
    if (el.name !== "g" || attr(el, SOURCE) == null || ancestors(el).some((a) => HIDDEN.has(a.name) || attr(a, SOURCE) != null)) continue;
    const m = ctm(el), all = pieces(el, style);
    for (let a = 0; a < all.length; a++)
      for (let c = a + 1; c < all.length; c++) {
        const p = all[a].box, q = all[c].box;
        const across = Math.min(p.x + p.w, q.x + q.w) - Math.max(p.x, q.x);
        const down = Math.min(p.y + p.h, q.y + q.h) - Math.max(p.y, q.y);
        if (across > PAD && down > PAD) found.push({ kind: "labels", a: labelName(all[a].text, m, p), b: labelName(all[c].text, m, q) });
      }
  }
  return found;
}

function overlaps(root, given, figure = false) {
  const style = { ...given, rules: rules(root) };
  const found = crowded(root, style);
  const all = labels(root, style);
  for (let a = 0; a < all.length; a++)
    for (let c = a + 1; c < all.length; c++)
      if (grid(all[c]).some((p) => inside(all[a], p, -PAD)) || grid(all[a]).some((p) => inside(all[c], p, -PAD)))
        found.push({ kind: "labels", a: all[a].name, b: all[c].name });

  const shapes = [];
  for (const el of walk(root)) {
    if (!SHAPES.has(el.name) || ancestors(el).some((a) => HIDDEN.has(a.name) || attr(a, SOURCE) != null || (a.name === "svg" && a !== root)))
      continue;
    const m = ctm(el);
    const runs = outline(el).map((r) => ({ closed: r.closed, points: r.points.map((p) => apply(m, p)) }));
    const fill = el.name === "line" ? "none" : paint(el, "fill", style);
    const filled = fill !== "none" && fill !== "transparent";
    const stroke = paint(el, "stroke", style), width = number(el, "stroke-width", style, 1);
    const grid = classes(el).includes(style.grid) || ancestors(el).some((a) => classes(a).includes(style.grid));
    shapes.push({ el, runs, fill, filled, cover: filled && opaque(el, style), stroke: stroke !== "none" && width > 0, width, grid, hits: new Set() });
  }
  // 불투명하게 칠한 도형(종이색 정점 원과 상자)은 먼저 그린 선을 가린다. 가린 선 조각은 겹침이 아니다.
  const hidden = (k, p) => shapes.some((s, j) => j > k && s.cover && inFill(s.runs, p));
  shapes.forEach((s, k) => {
    if (s.grid) return;
    const hits = s.hits;
    if (s.stroke) {
      const gap = GAP + s.width / 2;
      for (const p of along(s.runs)) for (const label of all) if (!hits.has(label) && inside(label, p, gap) && !hidden(k, p)) hits.add(label);
      for (const label of hits) found.push({ kind: "line", a: label.name, shape: describe(s.el) });
    }
    // 라벨이 칠한 면 안에 다 들어가면 상자 속 라벨이다. 경계에 걸칠 때만 겹침이다.
    if (s.filled && s.fill !== style.paper && s.el.name !== "polyline") {
      for (const label of all) {
        if (hits.has(label)) continue;
        const ins = grid(label).map((p) => inFill(s.runs, p));
        if (ins.some(Boolean) && !ins.every(Boolean)) {
          hits.add(label);
          found.push({ kind: "fill", a: label.name, shape: describe(s.el) });
        }
      }
    }
  });

  const box = viewBox(root);
  if (box) {
    for (const label of all) {
      if (grid(label, 2, 1).some(([x, y]) => x < box[0] || y < box[1] || x > box[0] + box[2] || y > box[1] + box[3]))
        found.push({ kind: "outside", a: label.name });
    }
  }
  // mermaid 도식의 칸과 선은 라이브러리가 놓으므로 그림에만 본다.
  if (figure) found.push(...outOfCells(shapes, all, style), ...looseEnds(shapes));
  return found;
}

// MARK: 칸과 변

const SLACK = 1;
const bounds = (points) => {
  const xs = points.map((p) => p[0]), ys = points.map((p) => p[1]);
  return { x: Math.min(...xs), y: Math.min(...ys), w: Math.max(...xs) - Math.min(...xs), h: Math.max(...ys) - Math.min(...ys) };
};
const at = ([x, y]) => `@(${Math.round(x)}, ${Math.round(y)})`;
const named = (el) => describe(el) + (attr(el, "id") ? "#" + attr(el, "id") : "");

// 여러 칸 그림의 칸은 테두리나 칠이 보이는 rect다. 라벨과 도형은 가운데가 든 가장 작은 칸에 속하고, 그 칸의 테두리를
// 넘으면 칸 밖으로 나간 것이다. 칸 사이를 잇는 선은 두 끝이 다른 칸에 있으므로, 선은 두 끝이 같은 칸에 있을 때만 본다.
// 칸의 테두리나 칠한 면에 걸린 라벨은 위의 검사가 이미 알렸으므로 다시 알리지 않는다. 칸의 테두리에 걸쳐 그린 rect(프로세스
// 경계의 소켓, 겹쳐 그린 집합)는 일부러 그린 것이어서 보지 않는다.
function outOfCells(shapes, labels, style) {
  const cells = shapes.filter((s) => s.el.name === "rect" && !s.grid && (s.stroke || (s.filled && s.fill !== style.paper)))
    .map((s) => {
      const b = bounds(s.runs.flatMap((r) => r.points));
      return { ...s, area: b.w * b.h };
    });
  if (!cells.length) return [];
  const out = (cell, p) => !inFill(cell.runs, p) && distance(cell.runs, p) > SLACK + cell.width / 2;
  const home = (p, self, area) =>
    cells.filter((c) => c.el !== self && c.area > area && inFill(c.runs, p)).sort((a, b) => a.area - b.area)[0];
  const found = [];
  for (const label of labels) {
    const b = label.box, center = apply(label.m, [b.x + b.w / 2, b.y + b.h / 2]);
    const cell = home(center, null, 0);
    if (cell && !cell.hits.has(label) && grid(label, 2, 1).some((p) => out(cell, p)))
      found.push({ kind: "cell", a: label.name, b: `${named(cell.el)} ${at([bounds(cell.runs[0].points).x, bounds(cell.runs[0].points).y])}` });
  }
  for (const s of shapes) {
    if (s.grid || !s.runs.length || s.el.name === "rect") continue;
    const points = [...along(s.runs, 2)];
    const open = s.runs.every((r) => !r.closed);
    let cell;
    if (open) {
      const ends = s.runs.filter((r) => r.points.length).flatMap((r) => [r.points[0], r.points[r.points.length - 1]]);
      const homes = new Set(ends.map((p) => home(p, s.el, 0)));
      if (homes.size !== 1) continue;
      cell = [...homes][0];
    } else {
      const b = bounds(points);
      cell = home([b.x + b.w / 2, b.y + b.h / 2], s.el, b.w * b.h);
    }
    if (!cell) continue;
    const outside = points.find((p) => out(cell, p));
    if (outside) {
      const box = bounds(cell.runs[0].points);
      found.push({ kind: "cell", a: `${named(s.el)} ${at(outside)}`, b: `${named(cell.el)} ${at([box.x, box.y])}` });
    }
  }
  return found;
}

// 그래프의 변은 정점(작은 circle, ellipse)의 경계나 중심에서 끝나야 한다. 정점을 향해 가다가 가까이에서 멈춘 끝은 변이
// 허공에서 끊긴 그림이고, 먼저 그린 정점 안으로 조금 들어간 끝은 정점 안에 선이 보이는 그림이다. 뒤에 그린 불투명한
// 정점이 가린 끝은 경계에서 끝난 것으로 보인다. 정점을 향하지 않는 끝(정점 옆을 나란히 지나는 벡터, 정점 위에 그은 X
// 표시)과 정점보다 큰 원(집합, 영역)은 보지 않는다.
const VERTEX = 30, NEAR = 6, TOUCH = 2;
// 촉 끝은 선 끝보다 선 굵기의 0.8배 앞에 있고, 촉 앞에 선 굵기만큼 띄우는 것(TikZ의 shorten)은 흔한 모양이다.
const ARROW_REACH = 2;

function looseEnds(shapes) {
  const vertices = shapes.flatMap((s, k) => {
    if ((s.el.name !== "circle" && s.el.name !== "ellipse") || s.grid || !s.runs.length) return [];
    const b = bounds(s.runs[0].points), r = Math.max(b.w, b.h) / 2;
    return r > VERTEX ? [] : [{ ...s, k, r, center: [b.x + b.w / 2, b.y + b.h / 2] }];
  });
  const marked = (el, end) => attr(el, `marker-${end}`) != null || attr(el, "marker") != null;
  const found = [];
  shapes.forEach((s, k) => {
    if (!["line", "polyline", "path"].includes(s.el.name) || !s.stroke || s.grid) return;
    for (const run of s.runs) {
      // 점이 하나인 run(`M`만 있는 조각)은 변의 방향을 알 수 없다.
      if (run.closed || run.points.length < 2) continue;
      const pts = run.points, n = pts.length;
      for (const [end, from, arrow] of [[pts[n - 1], pts[n - 2], marked(s.el, "end")], [pts[0], pts[1], marked(s.el, "start")]]) {
        const reach = TOUCH + s.width / 2 + (arrow ? ARROW_REACH * s.width : 0);
        let nearest = null, touches = false;
        for (const v of vertices) {
          const edge = distance(v.runs, end), inside = inFill(v.runs, end);
          if (edge <= reach || Math.hypot(end[0] - v.center[0], end[1] - v.center[1]) <= TOUCH || (inside && v.cover && v.k > k)) {
            touches = true;
            break;
          }
          if (edge >= NEAR || (inside ? pts.every((p) => inFill(v.runs, p)) : !heading(from, end, v))) continue;
          if (!nearest || edge < nearest.edge) nearest = { v, edge };
        }
        if (!touches && nearest)
          found.push({ kind: "loose", a: `${describe(s.el)} ${at(end)}`, b: `${named(nearest.v.el)} ${at(nearest.v.center)}`, text: nearest.edge.toFixed(1) });
      }
    }
  });
  return found;
}

// 끝 선분을 앞으로 늘이면 정점을 지나는가.
function heading(from, end, v) {
  const length = Math.hypot(end[0] - from[0], end[1] - from[1]);
  if (!length) return false;
  const d = [(end[0] - from[0]) / length, (end[1] - from[1]) / length], w = [v.center[0] - end[0], v.center[1] - end[1]];
  return w[0] * d[0] + w[1] * d[1] > 0 && Math.abs(w[0] * d[1] - w[1] * d[0]) < v.r;
}

// 광선이 초점을, 접선이 접점을 지나야 하는 그림은 눈대중으로 그린 좌표가 몇 px만 어긋나도 틀린 그림이 된다. 그래서 쓴 사람이
// 선에 `data-through="점 id …"`로 지날 점을 적으면, 그 점(id를 단 circle이나 ellipse의 중심)과 선 사이 거리를 잰다.
const THROUGH = "data-through", REACH = 1.5;

function throughs(root) {
  const found = [], points = new Map();
  for (const el of walk(root)) if ((el.name === "circle" || el.name === "ellipse") && attr(el, "id")) points.set(attr(el, "id"), el);
  for (const el of walk(root)) {
    const want = (attr(el, THROUGH) ?? "").trim().split(/\s+/).filter(Boolean);
    if (!want.length) continue;
    const m = ctm(el);
    const runs = outline(el).map((r) => ({ closed: r.closed, points: r.points.map((p) => apply(m, p)) }));
    for (const id of want) {
      const point = points.get(id);
      if (!point) {
        found.push({ kind: "point", a: describe(el), b: id });
        continue;
      }
      const at = apply(ctm(point), [firstNumber(attr(point, "cx")), firstNumber(attr(point, "cy"))]);
      const gap = distance(runs, at);
      if (gap > REACH) found.push({ kind: "through", a: describe(el), b: id, text: gap.toFixed(1) });
    }
  }
  return found;
}

function distance(runs, [x, y]) {
  let best = Infinity;
  for (const { points, closed } of runs) {
    const pts = closed ? [...points, points[0]] : points;
    for (let k = 0; k < pts.length; k++) {
      const [ax, ay] = pts[Math.max(0, k - 1)], [bx, by] = pts[k];
      const len = (bx - ax) ** 2 + (by - ay) ** 2;
      const t = len ? Math.min(1, Math.max(0, ((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / len)) : 0;
      best = Math.min(best, Math.hypot(ax + t * (bx - ax) - x, ay + t * (by - ay) - y));
    }
  }
  return best;
}

function viewBox(root) {
  const v = (attr(root, "viewBox") ?? "").trim().split(/[\s,]+/).map(Number);
  if (v.length === 4 && v.every(Number.isFinite)) return v;
  const w = parseFloat(attr(root, "width")), h = parseFloat(attr(root, "height"));
  return Number.isFinite(w) && Number.isFinite(h) ? [0, 0, w, h] : null;
}
