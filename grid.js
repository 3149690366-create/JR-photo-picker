// Keep one stable grid position per photo so grouping, keyboard navigation and
// range selection use the full list even when most photo controls are unmounted.
function photoSlot(rec, burstSize = 0) {
  return `<div class="card" data-slot="${burstSize}" data-id="${rec.id}"></div>`;
}

const pendingImages = new Set();
const loadingImages = new WeakSet();
let frame = 0;
let loadingCount = 0;

function fillSlot(slot) {
  if (!slot.hasAttribute('data-slot') || slot.firstElementChild) return;
  const id = slot.dataset.id;
  if (!byId[id]) return;
  const template = document.createElement('template');
  template.innerHTML = card(byId[id], Number(slot.dataset.slot));
  const content = template.content.firstElementChild;
  slot.className = content.className;
  slot.onmouseenter = () => focusCard(id);
  slot.replaceChildren(...content.childNodes);
  slot.classList.toggle('picked', selected.has(id));
  slot.querySelector('.pick-box').checked = selected.has(id);
}

function queueImages() {
  if (!frame) frame = requestAnimationFrame(loadNearby);
}

function loadNearby() {
  frame = 0;
  if (loadingCount >= 4) return;
  const candidates = [];
  for (const image of pendingImages) {
    if (!image.isConnected || image.hasAttribute('src') || loadingImages.has(image)) {
      pendingImages.delete(image);
      continue;
    }
    const rect = image.getBoundingClientRect();
    const distance = Math.max(0, rect.top-innerHeight, -rect.bottom, rect.left-innerWidth, -rect.right);
    candidates.push({image,distance});
  }
  candidates.sort((a,b) => a.distance-b.distance);
  for (const {image} of candidates) {
    if (loadingCount >= 4) break;
    pendingImages.delete(image);
    loadingImages.add(image);
    loadingCount++;
    const done = () => {
      image.removeEventListener('load',done);
      image.removeEventListener('error',done);
      image.removeEventListener('jr-released',done);
      loadingImages.delete(image);
      loadingCount--;
      if (!frame && pendingImages.size) queueMicrotask(loadNearby);
    };
    image.addEventListener('load',done);
    image.addEventListener('error',done);
    image.addEventListener('jr-released',done);
    jrWeb.image(image,image.dataset.src);
  }
}

let gridObserver;
function setupLazy() {
  gridObserver?.disconnect();
  pendingImages.clear();
  const scope = photoScope();
  const slots = scope.querySelectorAll('.card');
  gridObserver = new IntersectionObserver((entries, observer) => {
    if (observer !== gridObserver) return;
    for (const {target,isIntersecting} of entries) {
      if (!target.isConnected) continue;
      if (isIntersecting) {
        fillSlot(target);
        const image = target.querySelector('img[data-src]:not([src])');
        if (image && !loadingImages.has(image)) pendingImages.add(image);
      } else if (target.firstElementChild) {
        const image = target.querySelector('img');
        if (image) pendingImages.delete(image);
        if (target.hasAttribute('data-slot') && !target.contains(document.activeElement)) {
          target.replaceChildren();
          target.className = 'card';
          target.onmouseenter = null;
        }
      }
    }
    queueImages();
  },{rootMargin:'380px'});
  for (const slot of slots) gridObserver.observe(slot);
}
