import {createHash} from 'node:crypto';
import {mkdir, readFile, readdir, rm, writeFile} from 'node:fs/promises';

const source = new URL('./site/', import.meta.url);
const output = new URL('./dist/', import.meta.url);
const worker = await readFile(new URL('./sw.template.js', import.meta.url), 'utf8');
const hash = createHash('sha256').update(worker);
const assets = new Map();
for (const name of (await readdir(source)).sort()) {
  if (name !== 'index.html' && name !== 'style.css') assets.set(name, await readFile(new URL(name, source)));
}

const desktop = await readFile(new URL('../sorter/sorter.py', import.meta.url), 'utf8');
const start = 'PAGE = r"""';
const offset = desktop.indexOf(start);
if (offset < 0) throw new Error('Cannot locate the desktop interface');
let html = desktop.slice(offset + start.length).split('"""')[0];
function replace(text, next) {
  const found = typeof text === 'string' ? html.includes(text) : text.test(html);
  if (!found) throw new Error('Desktop interface changed: ' + String(text).slice(0, 90));
  html = html.replace(text, next);
}
replace('<title>JR挑片铺</title>', `<title>JR挑片铺</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="theme-color" content="#171b20">
<meta http-equiv="Content-Security-Policy" content="default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' blob: data:; object-src 'none'; base-uri 'none'; connect-src 'self'">
<link rel="manifest" href="./manifest.webmanifest">
<link rel="icon" href="./icon-192.png">
<link rel="apple-touch-icon" href="./icon-192.png">`);
replace('</style></head>', `
.bar{display:grid;grid-template-columns:auto minmax(0,1fr) auto;align-items:start}
.bar b{align-self:center}
.web-actions{display:flex;flex-wrap:wrap;gap:10px;align-items:center}
#body .card[data-slot]{min-height:272px}
#body.view-large .card[data-slot]{min-height:332px}
#body .card[data-slot] .fn{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
#body .card[data-slot]:empty{background:var(--image-bg);box-shadow:none}
#webInstall:not([hidden]){display:inline-flex;align-items:center;justify-content:center;gap:8px;
  padding:10px 17px;min-height:42px;color:#352005;background:#ffbf59;border:1px solid #d38b20;
  font-size:15px;font-weight:750;white-space:nowrap;box-shadow:0 3px 10px #d68b2229}
#webInstall:hover{background:#ffd180;box-shadow:0 4px 14px #d68b2240}
.install-icon{position:relative;width:19px;height:14px;border:2px solid currentColor;border-radius:3px;margin-bottom:4px}
.install-icon::before{content:"";position:absolute;bottom:-6px;left:3px;width:9px;border-bottom:2px solid}
.install-icon::after{content:"+";position:absolute;inset:0;text-align:center;font:700 13px/10px system-ui}
@media(max-width:940px){
  .bar{grid-template-columns:1fr auto}
  .web-actions{grid-area:2/1/3/-1}
  #webInstall{grid-area:1/2}
}
@media(max-width:420px){
  .bar{padding:0 12px;gap:10px}
  .bar b{font-size:17px}
  #webInstall:not([hidden]){padding:8px 11px;font-size:14px}
}
@media(display-mode:standalone){#webInstall:not([hidden]){display:none}}
</style></head>`);
replace(/<b>JR挑片铺<\/b>[\s\S]*?(?=<button class="gray" onclick="openTrash\(\)">)/, `<b>JR挑片铺</b>
<div class="web-actions">
<input type="hidden" id="dir"><select id="dirSel" hidden></select><input id="dirManual" hidden>
<input id="webFolder" type="file" webkitdirectory multiple hidden>
<button class="primary" id="webPick">打开照片文件夹</button>
<button class="gray" id="webWrite" hidden>授权移动原片</button>
`);
replace('  </select>\n</div>\n<div class="rules">', `  </select>
</div>
<button type="button" id="webInstall"><span class="install-icon" aria-hidden="true"></span>安装到桌面</button>
</div>
<dialog id="installHelp" class="batch-dialog" aria-labelledby="installHeading">
  <form method="dialog">
    <h2 id="installHeading">安装 JR挑片铺</h2>
    <p id="installSteps"></p>
    <div class="dialog-actions"><button autofocus>知道了</button></div>
  </form>
</dialog>
<div class="rules">`);
replace('<div class="rules">好片子点⭐存铺子里；不喜欢的照片放到回收小屋，代存14天</div>', `<div class="rules" id="webStatus" role="status">照片在本机处理。请选择 DCIM 或照片文件夹。</div>
<div class="rules" id="webUpdate" hidden>新版已就绪。<button id="webApplyUpdate">更新并重开</button></div>`);
replace('  <h2 id="welcomeTitle">给一起拍照的朋友</h2>', '  <h2 id="welcomeTitle">给一起拍照的朋友</h2><p>打开照片文件夹即可选片。要移动原片或恢复照片，请在支持的浏览器里授权读写。</p>');
replace(/<script>\s*(let pairs=\[\][\s\S]*?)<\/script><\/body>/, '<script type="module" src="./app.js"></script></body>');
const code = desktop.slice(offset + start.length).match(/<script>\s*(let pairs=\[\][\s\S]*?)<\/script><\/body>/)?.[1];
if (!code) throw new Error('Cannot locate desktop JavaScript');
let ui = code.replaceAll("fetch('/api/", "jrWeb.request('/api/");
const gridCode = await readFile(new URL('./grid.js', import.meta.url), 'utf8');
const renderStart = ui.indexOf('function render(){');
const lazyStart = ui.indexOf('let lazyIO=', renderStart);
const lazyEnd = ui.indexOf('function renderSessionStats()', lazyStart);
if (renderStart < 0 || lazyStart < 0 || lazyEnd < 0) throw new Error('Cannot locate grid rendering');
const render = ui.slice(renderStart, lazyStart).replaceAll('html+=card(', 'html+=photoSlot(');
ui = ui.slice(0, renderStart) + render + gridCode + '\n' + ui.slice(lazyEnd);
const substitutions = [
  ['  img.src=url;', '  jrWeb.image(img,url);'],
  ["const boxes=g.querySelectorAll('.pick-box');", "const boxes=g.querySelectorAll('.card');"],
  ['const all=[...boxes].every(b=>b.checked);', 'const all=[...boxes].every(b=>selected.has(b.dataset.id));'],
  ["const all=[...document.querySelectorAll('.pick-box')]; pa.checked=all.length>0&&all.every(b=>b.checked);", "pa.checked=visibleOrder.length>0&&visibleOrder.every(id=>selected.has(id));"],
  ['if(box){box.checked=!box.checked;togglePick(current,box);}', 'togglePick(current,{checked:!selected.has(current)});'],
  ['  cards[next].scrollIntoView', '  fillSlot(cards[next]);\n  cards[next].scrollIntoView'],
  ['  selected.clear();\n  pickAnchor=null; rangeBase=null;', "  selected.clear();\n  document.querySelectorAll('.card.picked').forEach(el=>el.classList.remove('picked'));\n  pickAnchor=null; rangeBase=null;"],
  ['  img.src=next;', '  jrWeb.image(img,next);'],
  ['<img src="${esc(preview)}" data-next-preview=', '<img data-web-preview="${esc(preview)}" data-next-preview='],
  ['await refreshTrashCount(); renderTrash(); syncSelInfo();', 'await refreshTrashCount(); renderTrash(); jrWeb.observeTrash(); syncSelInfo();'],
  ["  if(!html) html='<div class=\"empty\">铺子今天没开张，相册里还没有照片</div>';", "  if(!html) html='<div class=\"empty\">请打开照片文件夹，或调整筛选条件</div>';"],
  ['if(!store.get(\'jr_skip_welcome_letter\',false))openWelcomeLetter();\ninit();', `for(const [id,value] of [['q',query],['fFilter',filter],['sFilter',sFilter],['sortKey',sortKey],['sortDir',sortDir],['groupMode',groupMode]])document.getElementById(id).value=value;
jrWeb.start(doScan);`],
  ["function thumbErr(img){ const d=document.createElement('div'); d.className='ph'; d.textContent='RAW 还没长出预览图'; img.replaceWith(d); }", "function thumbErr(img){ const d=document.createElement('div'); d.className='ph'; d.textContent='暂时无法预览'; d.onclick=img.onclick; img.replaceWith(d); }"],
];
for (const [text, next] of substitutions) {
  if (text === next) continue;
  if (!ui.includes(text)) throw new Error('Desktop JavaScript changed: ' + text.slice(0, 90));
  ui = ui.replace(text, next);
}
// Desktop keeps asking for the current directory; the adapter uses the chosen browser handle.
ui = ui.replace(/function toggleGroup\(stems,checked\)\{[\s\S]*?(?=function syncPickBoxes\()/, `function toggleGroup(stems,checked){
  for(const id of stems.split(','))if(id)checked?selected.add(id):selected.delete(id);
  syncPickBoxes();refreshBatch();
}
function toggleAllPick(checked){
  for(const id of visibleOrder)checked?selected.add(id):selected.delete(id);
  syncPickBoxes();refreshBatch();
}
`);
ui = ui.replace("document.querySelectorAll('.card').forEach(el=>{", "document.querySelectorAll('.card:not(:empty)').forEach(el=>{");
ui = ui.replace("  const dir=document.getElementById('dir').value.trim();", "  const dir=jrWeb.directory();");
// Keep the previous release's working cache until the new shell has been fetched.
assets.set('index.html', Buffer.from(html));
assets.set('desktop-ui.js', Buffer.from(ui));
await mkdir(output, {recursive: true});
await rm(new URL('style.css', output), {force: true});
for (const [name, content] of assets) {
  hash.update(name).update(content);
  await writeFile(new URL(name, output), content);
}
const release = hash.digest('hex').slice(0, 16);
await writeFile(new URL('sw.js', output), worker.replace('__RELEASE__', release).replace('/* ASSETS */ []', JSON.stringify([...assets.keys()])));
console.log(`JR挑片铺 PWA · ${release}`);
