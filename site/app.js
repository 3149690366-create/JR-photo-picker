const byId = id => document.getElementById(id);
const folderInput = byId('folder');
const grid = byId('grid');
const preview = byId('preview');
const image = byId('previewImage');
const storageKey = 'jr-pwa-marks-v1';
const batchSize = 96;
const photoTypes = new Set(['jpg', 'jpeg', 'png', 'webp', 'avif', 'gif', 'bmp']);
const rawTypes = new Set(['nef', 'nrw', 'cr2', 'cr3', 'arw', 'dng', 'raf', 'orf', 'rw2', 'raw']);
const pageUrls = new Set();
let records = [];
let filtered = [];
let displayed = 0;
let active = null;
let previewUrl = '';
let marks = readMarks();

function readMarks() {
  try {
    return new Map(JSON.parse(localStorage.getItem(storageKey) || '[]'));
  } catch {
    return new Map();
  }
}

function notice(message) {
  byId('notice').textContent = message;
  byId('notice').hidden = !message;
}

function importFiles(files) {
  const pairs = new Map();
  for (const file of files) {
    const path = file.webkitRelativePath || file.name;
    const dot = path.lastIndexOf('.');
    if (dot <= path.lastIndexOf('/')) continue;
    const extension = path.slice(dot + 1).toLowerCase();
    if (!photoTypes.has(extension) && !rawTypes.has(extension)) continue;
    if (path.split('/').some(part => part.startsWith('.'))) continue;
    const stem = path.slice(0, dot);
    if (!pairs.has(stem)) pairs.set(stem, {stem, files: [], previews: []});
    const record = pairs.get(stem);
    record.files.push({file, path, extension});
    if (photoTypes.has(extension)) record.previews.push({file, path, extension});
  }
  for (const record of pairs.values()) {
    record.files.sort((a, b) => a.path.localeCompare(b.path));
    record.previews.sort((a, b) => Number(!/^jpe?g$/.test(a.extension)) - Number(!/^jpe?g$/.test(b.extension)) || a.path.localeCompare(b.path));
    record.cover = record.previews[0];
    const primary = record.cover || record.files[0];
    record.date = primary.file.lastModified;
    record.id = JSON.stringify([primary.path, primary.file.size, record.date]);
    record.name = record.stem.split('/').at(-1);
    record.types = [...new Set(record.files.map(item => item.extension.toUpperCase()))].join(' · ');
  }
  return [...pairs.values()].sort((a, b) => b.date - a.date || a.stem.localeCompare(b.stem, undefined, {numeric: true}));
}

for (const id of ['pick', 'emptyPick']) byId(id).addEventListener('click', () => folderInput.click());
folderInput.addEventListener('change', () => {
  const files = [...folderInput.files];
  if (!files.length) return;
  if (preview.open) preview.close();
  records = importFiles(files);
  folderInput.value = '';
  byId('folderName').textContent = files[0].webkitRelativePath.split('/')[0] || '所选照片';
  byId('empty').hidden = Boolean(records.length);
  byId('workspace').hidden = !records.length;
  byId('search').value = '';
  byId('filter').value = 'all';
  notice(records.length ? '' : '这个文件夹里没有找到支持的照片。');
  redraw();
});

function showCounts() {
  let keep = 0;
  let skip = 0;
  for (const {id} of records) {
    if (marks.get(id) === 'keep') keep++;
    if (marks.get(id) === 'skip') skip++;
  }
  byId('counts').textContent = `共 ${records.length} 张 · 已标星 ${keep} · 已略过 ${skip} · 当前 ${filtered.length} 张`;
  byId('export').disabled = !keep && !skip;
}

function redraw() {
  const query = byId('search').value.trim().toLowerCase();
  const filter = byId('filter').value;
  filtered = records.filter(({stem, id}) =>
    stem.toLowerCase().includes(query) &&
    (filter === 'all' || (marks.get(id) || 'undecided') === filter));
  grid.replaceChildren();
  for (const url of pageUrls) URL.revokeObjectURL(url);
  pageUrls.clear();
  displayed = 0;
  byId('noMatches').hidden = Boolean(filtered.length);
  appendPage();
  showCounts();
}

function appendPage() {
  const fragment = document.createDocumentFragment();
  for (const record of filtered.slice(displayed, displayed + batchSize)) {
    fragment.append(createCard(record));
  }
  displayed = Math.min(filtered.length, displayed + batchSize);
  grid.append(fragment);
  byId('more').hidden = displayed === filtered.length;
}

function button(label, onClick, className) {
  const element = document.createElement('button');
  element.type = 'button';
  element.textContent = label;
  if (className) element.className = className;
  element.addEventListener('click', onClick);
  return element;
}

function createCard(record) {
  const card = document.createElement('article');
  card.className = 'card';
  const open = button('', () => openPreview(record), 'photo');
  open.setAttribute('aria-label', `预览 ${record.name}`);
  const placeholder = document.createElement('span');
  placeholder.textContent = record.cover ? '正在预览…' : 'RAW · 无可显示预览';
  open.append(placeholder);
  if (record.cover) {
    const thumbnail = document.createElement('img');
    thumbnail.alt = '';
    thumbnail.loading = 'lazy';
    thumbnail.decoding = 'async';
    const url = URL.createObjectURL(record.cover.file);
    pageUrls.add(url);
    thumbnail.addEventListener('load', () => placeholder.remove(), {once: true});
    thumbnail.addEventListener('error', () => {
      thumbnail.remove();
      placeholder.textContent = '预览不可用';
    }, {once: true});
    thumbnail.src = url;
    open.append(thumbnail);
  }
  const details = document.createElement('div');
  details.className = 'details';
  const name = document.createElement('strong');
  name.className = 'name';
  name.title = record.stem;
  name.textContent = record.name;
  const meta = document.createElement('div');
  meta.className = 'meta';
  meta.textContent = `${record.types} · ${record.stem.split('/').slice(0, -1).join('/') || '所选文件夹'}`;
  const actions = document.createElement('div');
  actions.className = 'mark-buttons';
  const keep = button('☆ 标星', () => mark(record, 'keep', card, keep, skip));
  const skip = button('略过', () => mark(record, 'skip', card, keep, skip));
  actions.append(keep, skip);
  details.append(name, meta, actions);
  card.append(open, details);
  updateMark(record, keep, skip, card);
  return card;
}

function updateMark(record, keep, skip, card) {
  const value = marks.get(record.id);
  keep.textContent = value === 'keep' ? '★ 已标星' : '☆ 标星';
  skip.textContent = value === 'skip' ? '已略过' : '略过';
  keep.setAttribute('aria-pressed', String(value === 'keep'));
  skip.setAttribute('aria-pressed', String(value === 'skip'));
  if (card) card.dataset.mark = value || '';
}

function mark(record, value, card, keep, skip) {
  if (marks.get(record.id) === value) marks.delete(record.id);
  else marks.set(record.id, value);
  try {
    localStorage.setItem(storageKey, JSON.stringify([...marks]));
  } catch {
    notice('当前浏览器无法保存标记，关闭页面前请导出清单。');
  }
  if (card && byId('filter').value === 'all') {
    updateMark(record, keep, skip, card);
    showCounts();
  } else redraw();
  if (preview.open && active) updateMark(active, byId('previewKeep'), byId('previewSkip'));
}

function releasePreview() {
  image.removeAttribute('src');
  if (previewUrl) URL.revokeObjectURL(previewUrl);
  previewUrl = '';
}

function openPreview(record) {
  active = record;
  if (!preview.open) preview.showModal();
  byId('previewName').textContent = record.stem;
  releasePreview();
  const message = byId('previewMessage');
  image.hidden = true;
  message.hidden = false;
  message.textContent = record.cover ? '正在加载…' : '仅有 RAW 文件，当前网页版无法预览。';
  if (record.cover) {
    previewUrl = URL.createObjectURL(record.cover.file);
    image.src = previewUrl;
  }
  updateMark(record, byId('previewKeep'), byId('previewSkip'));
}

image.addEventListener('load', () => {
  image.hidden = false;
  byId('previewMessage').hidden = true;
});
image.addEventListener('error', () => { byId('previewMessage').textContent = '这张照片暂时无法预览。'; });
preview.addEventListener('close', () => {
  if (preview.open) return;
  active = null;
  releasePreview();
});

function step(direction) {
  const items = filtered.includes(active) ? filtered : records;
  if (!items.length) return;
  const index = items.indexOf(active);
  openPreview(items[Math.max(0, Math.min(items.length - 1, index + direction))]);
}

byId('previous').addEventListener('click', () => step(-1));
byId('next').addEventListener('click', () => step(1));
byId('previewKeep').addEventListener('click', () => { if (active) mark(active, 'keep'); });
byId('previewSkip').addEventListener('click', () => { if (active) mark(active, 'skip'); });
byId('search').addEventListener('input', redraw);
byId('filter').addEventListener('change', redraw);
byId('more').addEventListener('click', appendPage);
document.addEventListener('keydown', event => {
  if (event.isComposing || event.altKey) return;
  if (preview.open && !event.ctrlKey && !event.metaKey && ['ArrowLeft', 'ArrowRight'].includes(event.key)) {
    event.preventDefault();
    step(event.key === 'ArrowLeft' ? -1 : 1);
  } else if (!preview.open && !byId('workspace').hidden && (event.ctrlKey || event.metaKey) && event.key === 'f') {
    event.preventDefault();
    byId('search').focus();
    byId('search').select();
  }
});

function csvCell(value) {
  const text = String(value);
  const safe = /^[\s]*[=+@-]|^[\t\r\n]/.test(text) ? "'" + text : text;
  return '"' + safe.replaceAll('"', '""') + '"';
}

byId('export').addEventListener('click', () => {
  const rows = [['文件路径', '标记', '格式']];
  for (const record of records) {
    if (!marks.has(record.id)) continue;
    for (const item of record.files) rows.push([item.path, marks.get(record.id) === 'keep' ? '标星' : '略过', item.extension.toUpperCase()]);
  }
  const file = new Blob(['\uFEFF', rows.map(row => row.map(csvCell).join(',')).join('\r\n')], {type: 'text/csv;charset=utf-8'});
  const link = document.createElement('a');
  const url = URL.createObjectURL(file);
  link.href = url;
  link.download = 'JR挑片铺-选片清单.csv';
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
});

let installPrompt;
window.addEventListener('beforeinstallprompt', event => {
  event.preventDefault();
  installPrompt = event;
  byId('install').hidden = false;
});
byId('install').addEventListener('click', async () => {
  if (!installPrompt) return;
  await installPrompt.prompt();
  installPrompt = null;
  byId('install').hidden = true;
});
window.addEventListener('appinstalled', () => { byId('install').hidden = true; });

if ('serviceWorker' in navigator) {
  const initiallyControlled = Boolean(navigator.serviceWorker.controller);
  let applying = false;
  navigator.serviceWorker.register('./sw.js', {updateViaCache: 'none'}).then(registration => {
    const showUpdate = () => {
      if (registration.waiting && navigator.serviceWorker.controller) byId('update').hidden = false;
    };
    registration.addEventListener('updatefound', () => {
      registration.installing?.addEventListener('statechange', showUpdate);
    });
    byId('applyUpdate').addEventListener('click', () => {
      if (!registration.waiting) {
        location.reload();
        return;
      }
      applying = true;
      byId('applyUpdate').disabled = true;
      registration.waiting.postMessage('apply-update');
    });
    navigator.serviceWorker.addEventListener('controllerchange', () => {
      if (applying) location.reload();
      else if (initiallyControlled) byId('update').hidden = false;
    });
    const check = () => { if (navigator.onLine) registration.update().catch(() => {}); };
    window.addEventListener('online', check);
    document.addEventListener('visibilitychange', () => { if (!document.hidden) check(); });
    setInterval(check, 15 * 60_000);
    showUpdate();
    check();
  }).catch(() => notice('离线安装暂不可用，仍可打开本机照片。'));
}
