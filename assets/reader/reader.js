(() => {
  'use strict';
  const byId = id => document.getElementById(id);
  const root = document.body;
  const template = byId('reader');
  const source = byId('content');
  const title = document.querySelector('#header h1');
  const chapters = Array.from(source.children).filter(el => el.classList.contains('sect1'));
  if (!chapters.length || !title || !Array.prototype.findLastIndex ||
      !window.ResizeObserver || !window.HTMLDialogElement) return;

  // Keep the Asciidoctor document readable on its own and in continuous mode.
  document.currentScript.remove();
  root.append(template.content);
  template.remove();
  const track = byId('track');
  const spread = byId('spread');
  const contents = byId('contents');
  const edition = document.querySelector('.edition').textContent.trim();
  const proof = edition === 'Reading proof';
  const name = title.textContent;
  const el = (tag, cls, text) => {
    const element = document.createElement(tag);
    element.className = cls;
    if (text) element.textContent = text;
    return element;
  };
  // The boards sit outside the page track. They never shift a saved passage
  // or occupy the other half of a two-page spread.
  const front = byId('front-cover');
  const back = byId('back-cover');
  const coverLabels = new Map();
  if (front) {
    byId('window').before(front);
    coverLabels.set(front, 'Front cover');
    const opening = byId('preamble');
    if (opening && !opening.querySelector('.sectionbody')?.children.length) opening.remove();
  }
  if (back) {
    byId('window').after(back);
    coverLabels.set(back, 'Back cover');
  }
  for (const [board, label] of coverLabels) {
    board.setAttribute('role', 'region');
    board.setAttribute('aria-label', label);
  }
  const splitTitle = heading => {
    const match = heading?.textContent.match(/^(\d+)\s+(.+)$/);
    if (match) heading.replaceChildren(el('span', '', match[1]), ' ' + match[2]);
  };
  splitTitle(front?.querySelector('.cover-title p'));
  const halfTitle = el('section', 'flow half-title');
  halfTitle.id = 'title-page';
  const titleBlock = el('div', 'title-block');
  splitTitle(title);
  const subtitle = proof ? 'A typographic specimen' : front?.querySelector('.cover-subtitle')?.textContent.trim() || edition;
  const subtext = proof ? '' : front?.querySelector('.cover-subtitle-subtext')?.textContent.trim() || '';
  titleBlock.append(title, el('div', 'ornament', '◆'));
  if (subtitle) titleBlock.append(el('div', 'subtitle', subtitle));
  if (subtext) titleBlock.append(el('div', 'subtitle-subtext', subtext));
  halfTitle.append(titleBlock);
  track.append(halfTitle);
  const parts = [halfTitle];
  const labels = ['Title page'];
  for (const child of [...source.children]) {
    child.classList.add('flow');
    const heading = child.querySelector('h2');
    if (heading) {
      const opener = el('header', 'opener');
      const match = heading.id.match(/^chapter-(\d+)$/);
      const label = child.classList.contains('epilogue') ? 'Epilogue'
        : child.classList.contains('soundtrack') ? 'Soundtrack'
        : child.classList.contains('appendix') ? 'Index'
        : 'Chapter ' + (match ? match[1] : chapters.indexOf(child) + 1);
      opener.append(el('div', 'chapter-label', label));
      heading.before(opener);
      opener.append(heading);
      child.classList.add('chapter');
    }
    labels.push(child.classList.contains('epilogue') ? 'Epilogue' : heading?.textContent || 'Opening');
    track.append(child);
    parts.push(child);
  }
  byId('header').remove();
  source.remove();

  const key = 'book:' + location.pathname + (proof ? ':proof' : ':reading');
  let saved = {};
  try { saved = JSON.parse(localStorage.getItem(key)) || {}; } catch {}
  const clamp = (n, min, max) => Math.max(min, Math.min(max, n));
  let size = clamp(Number(saved.size) || 0, -3, 5);
  let anchor = Array.isArray(saved.anchor) && parts[saved.anchor[0]] ? saved.anchor : [0, 0];
  let cover = saved.anchor ? null : front;
  if (saved.cover === 'front-cover') cover = front;
  if (saved.cover === 'back-cover') cover = back;
  let start = 0, sides = 1, width = 0, total = 0, busy = false;
  let first = [];
  const night = byId('night');
  const mode = byId('mode');
  const next = byId('next');
  const previous = byId('previous');
  const cornerPrev = byId('corner-prev');
  const cornerNext = byId('corner-next');
  const persist = () => {
    try {
      localStorage.setItem(key, JSON.stringify({
        anchor, cover: cover?.id, size, night: root.classList.contains('night')
      }));
    } catch {}
  };

  // Store a text position within a chapter. Page numbers change with the measure.
  function textNodes(part) {
    const walker = document.createTreeWalker(part, NodeFilter.SHOW_TEXT);
    const nodes = [];
    while (walker.nextNode()) {
      if (walker.currentNode.data.trim()) nodes.push(walker.currentNode);
    }
    return nodes;
  }
  function glyph(node, offset) {
    const range = document.createRange();
    range.setStart(node, offset);
    range.setEnd(node, offset + 1);
    return range.getBoundingClientRect();
  }
  const partAt = page => first.findLastIndex(n => n <= page);
  function firstCharacter(index, reached) {
    let offset = 0;
    for (const node of textNodes(parts[index])) {
      if (reached(glyph(node, node.length - 1))) {
        let low = 0, high = node.length - 1;
        while (low < high) {
          const mid = Math.floor((low + high) / 2);
          if (reached(glyph(node, mid))) high = mid;
          else low = mid + 1;
        }
        return [index, offset + low];
      }
      offset += node.length;
    }
    return [index, Math.max(0, offset - 1)];
  }
  function bookmark(page) {
    const index = partAt(page);
    if (page === first[index]) return [index, 0];
    const left = parts[index].getBoundingClientRect().left + (page - first[index]) * width;
    const position = firstCharacter(index, rect => rect.left >= left - 1);
    const delta = page - pageOf(position);
    if (!delta) return position;

    // A full-page plate has no character to bookmark. Follow the image across
    // reflows, or retain the distance to the nearest text for an empty column.
    const image = [...parts[index].querySelectorAll('img')].findIndex(img => {
      const rect = img.getBoundingClientRect();
      return rect.width && rect.left >= left - 1 && rect.left < left + width - 1;
    });
    return [...position, image >= 0 ? { image } : { delta }];
  }
  function locationOf([index, offset, extra]) {
    if (extra?.image != null) {
      const image = parts[index].querySelectorAll('img')[extra.image];
      if (image) return image.getBoundingClientRect();
    }
    if (!offset) return parts[index].getBoundingClientRect();
    for (const node of textNodes(parts[index])) {
      if (offset < node.length) return glyph(node, offset);
      offset -= node.length;
    }
    return parts[index].getBoundingClientRect();
  }
  function pageOf(position) {
    const [index] = position;
    const left = locationOf(position).left - parts[index].getBoundingClientRect().left;
    const column = Math.floor((left + 1) / width) + (position[2]?.delta || 0);
    return clamp(first[index] + column, first[index], (first[index + 1] ?? total) - 1);
  }

  // Keep the same passage when moving between scrolling text and facing pages.
  let scrollPosition = 0;
  function scrollToPassage() {
    const rect = cover ? cover.getBoundingClientRect() : locationOf(anchor);
    window.scrollBy(0, rect.top - 64);
    scrollPosition = scrollY;
  }
  function rememberScroll() {
    if (!root.classList.contains('continuous') || scrollY === scrollPosition) return;
    scrollPosition = scrollY;
    cover = front && front.getBoundingClientRect().bottom > 64 ? front : null;
    if (back && (back.getBoundingClientRect().top <= 64 ||
        scrollY + innerHeight >= document.documentElement.scrollHeight - 1)) cover = back;
    if (cover) {
      persist();
      return;
    }
    const index = parts.findIndex(part => part.getBoundingClientRect().bottom > 48);
    if (index < 0) return;
    anchor = firstCharacter(index, rect => rect.bottom > 48);
    persist();
  }
  window.addEventListener('scrollend', rememberScroll);
  window.addEventListener('pagehide', rememberScroll);

  function leaf(page, side, copy = false) {
    const paper = el('div', 'leaf ' + side);
    if (page >= total) return paper;
    const i = partAt(page);
    if (page > first[i]) paper.append(el('div', 'running', side === 'left' ? name : labels[i]));
    const quiet = page === first[i] &&
      parts[i].matches('.opening-question, .epilogue, #preamble');
    if (page && !quiet) paper.append(el('div', 'folio', String(page)));
    if (copy) {
      const slice = el('div', 'slice');
      const part = parts[i].cloneNode(true);
      part.removeAttribute('id');
      part.querySelectorAll('[id]').forEach(node => node.removeAttribute('id'));
      part.style.left = (first[i] - page) * width + 'px';
      slice.append(part);
      paper.append(slice);
    }
    return paper;
  }
  let deferredPage = null;
  function paint(page) {
    deferredPage = null;
    start = Math.floor(clamp(page, 0, total - 1) / sides) * sides;
    const heads = byId('heads');
    heads.replaceChildren();
    root.classList.toggle('double', sides === 2 && !cover);
    if (cover) spread.dataset.cover = cover.id;
    else delete spread.dataset.cover;
    previous.disabled = cornerPrev.hidden = cover ? cover === front : start === 0 && !front;
    next.disabled = cornerNext.hidden = cover ? cover === back : start + sides >= total && !back;
    if (cover) {
      byId('position').textContent = coverLabels.get(cover);
      return;
    }
    if (sides === 2) heads.append(leaf(start, 'left'));
    heads.append(leaf(start + sides - 1, 'right'));
    track.style.transform = 'translateX(' + -start * width + 'px)';
    const last = Math.min(total - 1, start + sides - 1);
    const range = start > 0 && last > start ? start + '–' + last : last;
    byId('position').textContent = last ? range + ' of ' + (total - 1) : 'Title page';
  }
  function layout() {
    if (root.classList.contains('continuous')) return;
    const area = byId('volume');
    const available = area.clientWidth;
    const height = Math.min(940, area.clientHeight - 14);
    sides = available >= 860 && height >= 430 ? 2 : 1;
    width = Math.floor(Math.min((available - (sides === 2 ? 64 : 24)) / sides,
      sides === 2 ? height * .79 : 710));
    const inset = Math.round(width * (width < 420 ? .078 : .115));
    const sizes = {
      'book-width': width * sides, 'book-height': height, leaf: width, inset,
      top: Math.round(height * (height < 440 ? .065 : .105)),
      bottom: Math.round(height * .10),
      base: clamp(width / 29, 16.5, 21), 'title-size': Math.min(width / 21, height / 20)
    };
    for (const [property, value] of Object.entries(sizes)) root.style.setProperty('--' + property, value + 'px');
    // Native columns keep paragraphs, italics and line breaking under browser control.
    const counts = parts.map(part => Math.max(1, Math.round((part.scrollWidth + inset * 2) / width)));
    first = [];
    total = 0;
    parts.forEach((part, i) => {
      part.style.left = total * width + 'px';
      first.push(total);
      total += counts[i];
    });
    paint(pageOf(anchor));
  }

  function goToEdge(last, outside = true) {
    cover = outside ? (last ? back : front) : null;
    paint(last ? total - 1 : 0);
    anchor = bookmark(start);
    persist();
  }

  // Only the turning leaf is animated. Its reverse is the next left-hand page.
  function turn(step) {
    const to = start + step * sides;
    if (busy || !root.classList.contains('paged') || (step > 0 ? next : previous).disabled) return;
    if (cover || to < 0 || to >= total) {
      goToEdge(cover ? cover === back : to >= total, !cover);
      return;
    }
    anchor = bookmark(to);
    persist();
    if (matchMedia('(prefers-reduced-motion: reduce)').matches || !spread.animate) {
      paint(to);
      return;
    }
    busy = true;
    spread.classList.add('turning');
    const forward = step > 0;
    const two = sides === 2;
    const sheet = el('div', 'turn');
    sheet.inert = true;
    const face = leaf(two ? start + (forward ? 1 : 0) : (forward ? start : to),
      two && !forward ? 'left' : 'right', true);
    sheet.append(face);
    if (two) {
      const reverse = leaf(to + (forward ? 0 : 1), forward ? 'left' : 'right', true);
      reverse.classList.add('back');
      sheet.append(reverse);
      if (!forward) {
        sheet.style.left = '0';
        sheet.style.transformOrigin = 'right';
      }
    }
    const under = two ? leaf(start + (forward ? 0 : 1), forward ? 'left' : 'right', true) : null;
    if (under) {
      under.inert = true;
      under.classList.add('under');
      spread.append(under);
    }
    spread.append(sheet);
    // Only a single-page backward turn needs to keep the old page underneath.
    // A new layout or navigation during the animation supersedes that turn.
    if (two || forward) paint(to);
    else deferredPage = to;
    const end = two ? -180 * step : -94;
    const animation = sheet.animate(
      [{ transform: 'rotateY(0deg)' }, { transform: 'rotateY(' + end + 'deg)' }],
      { duration: two ? 460 : 320, easing: 'cubic-bezier(.28,.1,.24,1)', direction: !two && !forward ? 'reverse' : 'normal' }
    );
    animation.finished.finally(() => {
      sheet.remove();
      under?.remove();
      busy = false;
      spread.classList.remove('turning');
      if (deferredPage !== null) paint(deferredPage);
    });
  }

  function setType() {
    root.style.setProperty('--type', 1 + size * .1);
    byId('smaller').disabled = size <= -3;
    byId('larger').disabled = size >= 5;
    if (root.classList.contains('continuous')) scrollToPassage();
    else layout();
  }
  function setNight(enabled) {
    root.classList.toggle('night', enabled);
    night.setAttribute('aria-pressed', String(enabled));
  }
  previous.onclick = () => turn(-1);
  next.onclick = () => turn(1);
  cornerPrev.onclick = () => turn(-1);
  cornerNext.onclick = () => turn(1);
  byId('smaller').onclick = () => { size--; setType(); persist(); };
  byId('larger').onclick = () => { size++; setType(); persist(); };
  night.onclick = () => { setNight(!root.classList.contains('night')); persist(); };
  byId('menu').onclick = () => {
    rememberScroll();
    const chaptersNav = byId('chapters');
    chaptersNav.replaceChildren();
    const addItem = (label, i, board = null) => {
      const button = el('button', '', label);
      if (!board && first[i] && root.classList.contains('paged')) button.append(el('span', '', String(first[i])));
      button.setAttribute('aria-current', String(cover ? board === cover : !board && i === anchor[0]));
      button.onclick = () => {
        contents.close();
        cover = board;
        anchor = [i, 0];
        persist();
        if (root.classList.contains('continuous')) scrollToPassage();
        else paint(first[i]);
      };
      chaptersNav.append(button);
    };
    if (front) addItem(coverLabels.get(front), 0, front);
    labels.forEach((label, i) => addItem(label, i));
    if (back) addItem(coverLabels.get(back), parts.length - 1, back);
    contents.showModal();
  };
  mode.onclick = () => {
    contents.close();
    const scrolling = root.classList.toggle('continuous');
    root.classList.toggle('paged', !scrolling);
    mode.textContent = scrolling ? 'Turn pages' : 'Continuous reading';
    if (scrolling) {
      track.style.transform = '';
      scrollToPassage();
    } else {
      window.scrollTo(0, 0);
      layout();
      persist();
    }
  };
  document.addEventListener('keydown', event => {
    if (contents.open || !root.classList.contains('paged') || event.altKey || event.ctrlKey || event.metaKey) return;
    if (event.key === ' ' && event.target.closest('button, a')) return;
    if (['ArrowLeft', 'PageUp'].includes(event.key)) turn(-1);
    else if (['ArrowRight', 'PageDown', ' '].includes(event.key)) turn(1);
    else if (['Home', 'End'].includes(event.key)) {
      goToEdge(event.key === 'End');
    } else return;
    event.preventDefault();
  });
  let touch;
  spread.addEventListener('pointerdown', event => {
    if (event.isPrimary && event.button === 0 && !event.target.closest('a,button'))
      touch = { x: event.clientX, y: event.clientY };
  });
  spread.addEventListener('pointercancel', () => { touch = null; });
  spread.addEventListener('pointerup', event => {
    if (!touch || !root.classList.contains('paged')) return;
    const dx = event.clientX - touch.x, dy = event.clientY - touch.y;
    touch = null;
    if (!window.getSelection().isCollapsed) return;
    if (Math.abs(dx) > 42 && Math.abs(dx) > Math.abs(dy) * 1.5) turn(dx < 0 ? 1 : -1);
    if (Math.abs(dx) < 7 && Math.abs(dy) < 7) {
      const x = (event.clientX - spread.getBoundingClientRect().left) / spread.clientWidth;
      if (cover) turn(cover === front ? 1 : -1);
      else if (x < .25) turn(-1);
      else if (x > .75 || (start === 0 && sides === 1)) turn(1);
    }
  });
  setNight(typeof saved.night === 'boolean' ? saved.night : matchMedia('(prefers-color-scheme: dark)').matches);
  root.classList.add('paged');
  setType();
  document.fonts.ready.then(layout);
  track.querySelectorAll('img').forEach(img => {
    if (!img.complete) img.addEventListener('load', layout, { once: true });
  });
  new ResizeObserver(layout).observe(byId('volume'));
})();
