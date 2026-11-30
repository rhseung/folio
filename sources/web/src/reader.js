import { renderMath } from "./math.js";
import { highlightBlocks } from "./code.js";
import { renderDiagrams } from "./mermaid.js";
import { preview } from "./preview.js";
import { figures } from "./figures.js";

// 미리보기는 블록을 페이지에 넣기 전에 조판하므로 `root`가 문서에 붙어 있지 않을 수 있다. 임베드한 노트는 자기
// 상자에 수식 문법을 따로 두며, 그 문법은 페이지의 문법과 다를 수 있다.
export function typeset(root) {
  const page = document.body.dataset.math ?? "latex";
  for (const el of root.querySelectorAll(".math")) {
    const syntax = el.closest("[data-math]:not(body)")?.dataset.math ?? page;
    el.innerHTML = renderMath(el.textContent, el.classList.contains("display"), syntax);
  }
  renderDiagrams(root);
  highlightBlocks(root);
}

// Claude 패널의 대화는 말풍선마다 `data-id`를 가진다. 답을 쓰는 동안 0.5초마다 같은 대화가 다시 오므로, 통째로 바꾸지 않고
// 바뀐 말풍선만 갈아끼운다. 통째로 바꾸면 스크롤 상자가 새로 만들어져 위로 올린 스크롤이 맨 아래로 끌려가고, 펼친
// `<details>`와 고른 글이 풀린다. 조판하면 말풍선의 HTML이 달라지므로, 바뀌었는지는 넣을 때 적어 둔 원래 HTML로 견준다.
const sources = new WeakMap();
function remember() {
  for (const el of document.querySelectorAll("body > .chat > [data-id]")) sources.set(el, el.outerHTML);
}
function patchChat(html) {
  const old = document.querySelector("body > .chat");
  if (!old) return false;
  const next = document.createElement("template");
  next.innerHTML = html;
  const chat = next.content.querySelector(".chat");
  // 스타일이 바뀌었으면 통째로 바꾼다.
  if (!chat || next.content.querySelector("style")?.textContent !== document.querySelector("body > style")?.textContent) return false;
  const kept = new Map([...old.children].map((el) => [el.dataset.id, el]));
  let before = old.firstElementChild;
  for (const el of [...chat.children]) {
    const source = el.outerHTML;
    const same = kept.get(el.dataset.id);
    kept.delete(el.dataset.id);
    if (same && sources.get(same) === source) {
      if (same === before) before = before.nextElementSibling;
      else old.insertBefore(same, before);
      continue;
    }
    if (same === before) before = before.nextElementSibling;
    sources.set(el, source);
    old.insertBefore(el, before);
    same?.remove();
    typeset(el);
  }
  for (const gone of kept.values()) gone.remove();
  return true;
}

function first() {
  remember();
  typeset(document.body);
}
if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", first);
else first();

// Claude 패널의 대화는 문서가 아니라 자기 `.chat` 상자 안에서 스크롤되므로, 문서의 스크롤만 보면 움직임을 알 수 없다.
// scroll 이벤트는 버블링되지 않으므로 capture로 받는다. 상자는 통째로 바꿀 때 새로 만들어지므로 상자에 리스너를 달지 않는다.
function markEdges(el) {
  const max = el.scrollHeight - el.clientHeight;
  // `column-reverse`는 끝에서 시작하고, scrollTop은 맨 위의 -max에서 맨 아래의 0까지 움직인다.
  const reversed = getComputedStyle(el).flexDirection === "column-reverse";
  const fromStart = reversed ? max + el.scrollTop : el.scrollTop;
  el.classList.toggle("past-start", fromStart > 1);
  el.classList.toggle("past-end", fromStart < max - 1);
}
const markAll = () => document.querySelectorAll(".edge-fade").forEach(markEdges);
// 콜아웃을 접거나 KaTeX 글꼴이 늦게 도착해 내용이 스크롤 없이 커지거나 줄어도 스크롤 상자의 높이는 그대로이므로, 상자
// 대신 자식들을 관찰한다. 업데이트마다 관찰을 처음부터 다시 시작한다. 이전 상자와 자식은 이미 사라졌고, 콜백 안에서
// 모두 다시 관찰하면 콜백이 끝없이 다시 호출된다.
const grown = new ResizeObserver((entries) => {
  new Set(entries.map((e) => e.target.closest(".edge-fade"))).forEach((el) => el && markEdges(el));
});
function watch() {
  grown.disconnect();
  for (const el of document.querySelectorAll(".edge-fade")) for (const child of el.children) grown.observe(child);
  markAll();
}
document.addEventListener("scroll", (e) => e.target.classList?.contains("edge-fade") && markEdges(e.target), { capture: true, passive: true });
document.addEventListener("load", markAll, { capture: true });
document.addEventListener("toggle", (e) => { const el = e.target.closest?.(".edge-fade"); if (el) markEdges(el); }, { capture: true });
addEventListener("resize", markAll);
if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", watch);
else watch();

// WebKit은 SVG 그림(`<img>`) 안의 `prefers-color-scheme`을 그림을 다 받은 순간에 한 번 정하고, 그 값을 그때 그 그림을
// 그리고 있는 요소에게 묻는다. HTML을 넣고 레이아웃을 하기 전에는 그리는 요소가 없어서, 그 사이에 그림이 도착하면 다크
// 페이지에서도 테마를 바꿀 때까지 라이트 색으로 남는다. 받은 데이터는 실행 중인 스크립트가 끝난 뒤에 처리되므로, 그림을
// 넣은 스크립트가 끝나기 전에 레이아웃을 해 둔다. 조판이 길수록 그림이 먼저 도착한다.
const layoutNow = () => void document.body.offsetHeight;

window.folioReader = {
  update(html) {
    if (!patchChat(html)) {
      document.body.innerHTML = html;
      first();
    }
    watch();
    layoutNow();
  },
};

window.folioPreview = preview({ typeset, redraw: () => renderDiagrams(document.body), layoutNow });
window.folioFigures = figures({ closed: () => window.webkit?.messageHandlers?.folioPreview?.postMessage({ type: "figureClosed" }) });
