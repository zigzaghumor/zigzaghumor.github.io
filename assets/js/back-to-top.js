(function () {
  'use strict';

  var button = document.getElementById('back-to-top');
  var configEl = document.getElementById('site-ui-data');
  var uiConfig = null;
  if (configEl) {
    try {
      uiConfig = JSON.parse(configEl.textContent);
    } catch (e) {
      uiConfig = null;
    }
  }

  function currentLang() {
    var lang = (document.documentElement.getAttribute('lang') || 'en').trim();
    return lang === 'zh-CN' ? 'zh-CN' : 'en';
  }

  function prefersReducedMotion() {
    return (
      typeof window.matchMedia === 'function' &&
      window.matchMedia('(prefers-reduced-motion: reduce)').matches
    );
  }

  function getScrollTop() {
    return window.scrollY || document.documentElement.scrollTop || 0;
  }

  function scrollToTop() {
    var behavior = prefersReducedMotion() ? 'auto' : 'smooth';
    try {
      window.scrollTo({ top: 0, behavior: behavior });
    } catch (e) {
      window.scrollTo(0, 0);
    }
    var target = document.getElementById('main-content') || document.querySelector('.skip-link');
    if (!target) return;
    if (target.id === 'main-content' && !target.hasAttribute('tabindex')) {
      target.setAttribute('tabindex', '-1');
    }
    try {
      target.focus({ preventScroll: true });
    } catch (e) {
      target.focus();
    }
  }

  if (button) {
    var updateVisibility = function () {
      button.hidden = getScrollTop() < 1;
    };
    button.addEventListener('click', scrollToTop);
    window.addEventListener('scroll', updateVisibility, { passive: true });
    updateVisibility();
  }

  /* ─── Context-aware browser theme-color synchronization ─── */
  if (typeof window.matchMedia === 'function') {
    var darkQuery = window.matchMedia('(prefers-color-scheme: dark)');
    var themeMeta = document.querySelector('meta[name="theme-color"]');
    var syncThemeColor = function () {
      if (themeMeta) {
        themeMeta.setAttribute('content', darkQuery.matches ? '#0f1f3a' : '#13294B');
      }
    };
    syncThemeColor();
    if (darkQuery.addEventListener) {
      darkQuery.addEventListener('change', syncThemeColor);
    } else if (darkQuery.addListener) {
      darkQuery.addListener(syncThemeColor);
    }
  }

  /* ─── Optimistic feedback on language switch ─── */
  var langLink = document.querySelector('.topnav .language-link');
  if (langLink) {
    langLink.addEventListener('click', function () {
      langLink.classList.add('is-switching');
    });
  }

  /* ─── Spatial continuity & context highlight for #contact anchor ─── */
  var contactPanel = document.getElementById('contact');
  var navContact = document.querySelector('.topnav .nav-contact-link');
  var highlightTimer = null;

  function pulseContactTarget() {
    if (!contactPanel) return;
    contactPanel.classList.add('is-targeted');
    if (navContact) navContact.classList.add('is-context-active');
    if (highlightTimer) window.clearTimeout(highlightTimer);
    highlightTimer = window.clearTimeout(highlightTimer) || window.setTimeout(function () {
      contactPanel.classList.remove('is-targeted');
    }, 1400);
  }

  function syncHashContext() {
    var isContactHash = window.location.hash === '#contact';
    if (navContact) {
      navContact.classList.toggle('is-context-active', Boolean(contactPanel && isContactHash));
    }
    if (isContactHash) {
      pulseContactTarget();
    }
  }

  if (navContact && contactPanel) {
    navContact.addEventListener('click', function () {
      window.setTimeout(pulseContactTarget, 80);
    });
  }
  window.addEventListener('hashchange', syncHashContext);
  if (window.location.hash === '#contact') {
    syncHashContext();
  }

  /* ─── Non-blocking optimistic status & undo toast ─── */
  var toastEl = null;
  var toastTextEl = null;
  var toastUndoEl = null;
  var toastTimer = null;
  var activeUndoFn = null;

  function ensureToast() {
    if (toastEl) return;
    toastEl = document.createElement('div');
    toastEl.className = 'site-toast';
    toastEl.setAttribute('role', 'status');
    toastEl.setAttribute('aria-live', 'polite');
    toastEl.hidden = true;

    toastTextEl = document.createElement('span');
    toastUndoEl = document.createElement('button');
    toastUndoEl.type = 'button';
    toastUndoEl.className = 'site-toast-undo';
    toastUndoEl.hidden = true;
    toastUndoEl.addEventListener('click', function () {
      var fn = activeUndoFn;
      activeUndoFn = null;
      hideToast();
      if (typeof fn === 'function') fn();
    });

    toastEl.appendChild(toastTextEl);
    toastEl.appendChild(toastUndoEl);
    document.body.appendChild(toastEl);
  }

  function hideToast() {
    if (toastTimer) {
      window.clearTimeout(toastTimer);
      toastTimer = null;
    }
    if (toastEl) {
      toastEl.hidden = true;
    }
  }

  function showToast(message, options) {
    ensureToast();
    var opts = options || {};
    toastTextEl.textContent = message;
    if (typeof opts.onUndo === 'function' && opts.undoLabel) {
      activeUndoFn = opts.onUndo;
      toastUndoEl.textContent = opts.undoLabel;
      toastUndoEl.hidden = false;
    } else {
      activeUndoFn = null;
      toastUndoEl.hidden = true;
    }
    toastEl.hidden = false;
    if (toastTimer) window.clearTimeout(toastTimer);
    toastTimer = window.setTimeout(hideToast, opts.duration || 3200);
  }

  /* ─── Optimistic Copy Email ─── */
  function writeClipboard(text) {
    if (navigator.clipboard && typeof navigator.clipboard.writeText === 'function') {
      return navigator.clipboard.writeText(text).catch(function () {
        fallbackCopy(text);
      });
    }
    fallbackCopy(text);
    return Promise.resolve();
  }

  function fallbackCopy(text) {
    var area = document.createElement('textarea');
    area.value = text;
    area.setAttribute('readonly', '');
    area.style.position = 'fixed';
    area.style.opacity = '0';
    document.body.appendChild(area);
    area.select();
    try {
      document.execCommand('copy');
    } catch (e) {}
    document.body.removeChild(area);
  }

  function copyEmailOptimistic(chipEl) {
    var addr = (chipEl && chipEl.getAttribute('data-copy-email')) || (uiConfig && uiConfig.email) || '';
    if (!addr) return;
    var lang = currentLang();
    var dict = uiConfig && uiConfig.i18n && uiConfig.i18n[lang];
    var copiedMsg =
      (chipEl && chipEl.getAttribute('data-label-copied')) ||
      (dict && dict.copiedEmail) ||
      'Copied';

    /* Optimistic immediate UI update before async clipboard resolves */
    if (chipEl) {
      var actionSpan = chipEl.querySelector('.email-copy-action');
      var defaultLabel = chipEl.getAttribute('data-label-default') || (actionSpan && actionSpan.textContent) || '';
      chipEl.setAttribute('data-state', 'copied');
      if (actionSpan) actionSpan.textContent = '✓ ' + copiedMsg;
      window.setTimeout(function () {
        chipEl.removeAttribute('data-state');
        if (actionSpan && defaultLabel) actionSpan.textContent = defaultLabel;
      }, 2200);
    }
    showToast(copiedMsg + ': ' + addr);
    writeClipboard(addr);
  }

  document.querySelectorAll('.email-copy-chip').forEach(function (chip) {
    chip.addEventListener('click', function () {
      copyEmailOptimistic(chip);
    });
  });

  if (!uiConfig || !uiConfig.i18n) return;

  /* ─── Keyboard-first Command Palette (<dialog>) ─── */
  var isMac = /Mac|iPhone|iPad|iPod/i.test(navigator.platform || '');
  var shortcutDisplay = isMac ? '⌘K' : 'Ctrl+K';
  var dialog = null;
  var searchInput = null;
  var listEl = null;
  var emptyEl = null;
  var emptyTextEl = null;
  var resetBtn = null;
  var lastFocused = null;
  var activeIndex = 0;
  var filteredCommands = [];

  function buildCommands() {
    var lang = currentLang();
    var dict = uiConfig.i18n[lang] || uiConfig.i18n.en;
    var routes = uiConfig.routes[lang] || uiConfig.routes.en;
    var cmds = [];
    var navGroup = dict.commands.group_navigate;
    var actGroup = dict.commands.group_actions;

    cmds.push({
      id: 'home',
      label: dict.nav.home,
      group: navGroup,
      kbd: '1',
      keywords: 'home index 首页 主页',
      run: function () { window.location.href = routes.home; }
    });

    ['about', 'skills', 'education'].forEach(function (secId) {
      var el = document.getElementById(secId);
      if (el) {
        var key = 'jump_' + secId;
        cmds.push({
          id: 'sec-' + secId,
          label: dict.commands[key] || el.textContent,
          group: navGroup,
          kbd: '#',
          keywords: secId + ' ' + (dict.commands[key] || ''),
          run: function () {
            el.scrollIntoView({ behavior: prefersReducedMotion() ? 'auto' : 'smooth' });
          }
        });
      }
    });

    cmds.push({
      id: 'experience',
      label: dict.nav.experience,
      group: navGroup,
      kbd: '2',
      keywords: 'experience work resume 工作经历 履历',
      run: function () { window.location.href = routes.experience; }
    });

    cmds.push({
      id: 'honors',
      label: dict.nav.honors,
      group: navGroup,
      kbd: '3',
      keywords: 'honors awards prizes 荣誉奖项 获奖',
      run: function () { window.location.href = routes.honors; }
    });

    cmds.push({
      id: 'contact',
      label: dict.nav.contact,
      group: navGroup,
      kbd: '4',
      keywords: 'contact email hire collaboration 联系我 合作 招聘',
      run: function () {
        if (contactPanel) {
          contactPanel.scrollIntoView({ behavior: prefersReducedMotion() ? 'auto' : 'smooth' });
          pulseContactTarget();
        } else {
          window.location.href = routes.contact;
        }
      }
    });

    if (uiConfig.email) {
      cmds.push({
        id: 'copy-email',
        label: dict.commands.copy_email + ' (' + uiConfig.email + ')',
        group: actGroup,
        kbd: 'C',
        keywords: 'copy email mail 复制邮箱 邮件 ' + uiConfig.email,
        run: function () {
          copyEmailOptimistic(document.querySelector('.email-copy-chip'));
        }
      });
    }

    if (uiConfig.cv) {
      cmds.push({
        id: 'open-cv',
        label: dict.commands.open_cv,
        group: actGroup,
        kbd: 'V',
        keywords: 'cv resume pdf 简历',
        run: function () {
          window.open(uiConfig.cv, '_blank', 'noopener,noreferrer');
        }
      });
    }

    var sw = document.querySelector('.topnav .language-link');
    if (sw) {
      cmds.push({
        id: 'switch-lang',
        label: dict.commands.switch_lang,
        group: actGroup,
        kbd: 'L',
        keywords: 'language english chinese 语言 中文 英文 switch',
        run: function () {
          sw.click();
        }
      });
    }

    cmds.push({
      id: 'blog',
      label: dict.nav.blog + ' ↗',
      group: navGroup,
      kbd: 'B',
      keywords: 'blog posts articles 博客 文章',
      run: function () {
        window.open(uiConfig.blog, '_blank', 'noopener,noreferrer');
      }
    });

    if (getScrollTop() > 40) {
      cmds.push({
        id: 'top',
        label: dict.backToTop,
        group: actGroup,
        kbd: 'T',
        keywords: 'top scroll 返回顶部',
        run: scrollToTop
      });
    }

    return cmds;
  }

  function renderCommandList(query) {
    var all = buildCommands();
    var q = (query || '').trim().toLowerCase();
    filteredCommands = !q
      ? all
      : all.filter(function (cmd) {
          return (
            cmd.label.toLowerCase().indexOf(q) !== -1 ||
            cmd.keywords.toLowerCase().indexOf(q) !== -1
          );
        });

    if (activeIndex >= filteredCommands.length) {
      activeIndex = 0;
    }

    listEl.innerHTML = '';
    if (filteredCommands.length === 0) {
      listEl.hidden = true;
      emptyEl.hidden = false;
      return;
    }

    listEl.hidden = false;
    emptyEl.hidden = true;

    filteredCommands.forEach(function (cmd, idx) {
      var li = document.createElement('li');
      li.setAttribute('role', 'none');
      var btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'cmd-item';
      btn.setAttribute('role', 'option');
      btn.setAttribute('aria-selected', idx === activeIndex ? 'true' : 'false');

      var left = document.createElement('span');
      var title = document.createElement('span');
      title.className = 'cmd-item-label';
      title.textContent = cmd.label;
      var grp = document.createElement('span');
      grp.className = 'cmd-item-group';
      grp.textContent = cmd.group;
      left.appendChild(title);
      left.appendChild(grp);

      var kbd = document.createElement('kbd');
      kbd.className = 'cmd-kbd';
      kbd.textContent = cmd.kbd;

      btn.appendChild(left);
      btn.appendChild(kbd);

      btn.addEventListener('mouseenter', function () {
        setActiveIndex(idx);
      });
      btn.addEventListener('click', function () {
        closePalette();
        cmd.run();
      });

      li.appendChild(btn);
      listEl.appendChild(li);
    });
  }

  function setActiveIndex(nextIdx) {
    if (!filteredCommands.length) return;
    activeIndex = (nextIdx + filteredCommands.length) % filteredCommands.length;
    var items = listEl.querySelectorAll('.cmd-item');
    items.forEach(function (item, idx) {
      var selected = idx === activeIndex;
      item.setAttribute('aria-selected', selected ? 'true' : 'false');
      if (selected && typeof item.scrollIntoView === 'function') {
        item.scrollIntoView({ block: 'nearest' });
      }
    });
  }

  function ensureDialog() {
    if (dialog) return dialog;
    if (typeof HTMLDialogElement === 'undefined') return null;

    dialog = document.createElement('dialog');
    dialog.id = 'site-cmd-dialog';
    dialog.className = 'cmd-dialog';

    var head = document.createElement('div');
    head.className = 'cmd-dialog-head';

    searchInput = document.createElement('input');
    searchInput.type = 'search';
    searchInput.className = 'cmd-search-input';
    searchInput.setAttribute('autocomplete', 'off');
    searchInput.setAttribute('spellcheck', 'false');

    var escBadge = document.createElement('kbd');
    escBadge.className = 'cmd-kbd';
    escBadge.textContent = 'Esc';

    head.appendChild(searchInput);
    head.appendChild(escBadge);

    listEl = document.createElement('ul');
    listEl.className = 'cmd-list';
    listEl.setAttribute('role', 'listbox');

    emptyEl = document.createElement('div');
    emptyEl.className = 'cmd-empty';
    emptyEl.hidden = true;
    emptyTextEl = document.createElement('span');
    resetBtn = document.createElement('button');
    resetBtn.type = 'button';
    resetBtn.className = 'inline-undo-btn';
    resetBtn.addEventListener('click', function () {
      searchInput.value = '';
      activeIndex = 0;
      renderCommandList('');
      searchInput.focus();
    });
    emptyEl.appendChild(emptyTextEl);
    emptyEl.appendChild(resetBtn);

    dialog.appendChild(head);
    dialog.appendChild(listEl);
    dialog.appendChild(emptyEl);

    searchInput.addEventListener('input', function () {
      activeIndex = 0;
      renderCommandList(searchInput.value);
    });

    dialog.addEventListener('keydown', function (event) {
      if (event.key === 'ArrowDown') {
        event.preventDefault();
        setActiveIndex(activeIndex + 1);
      } else if (event.key === 'ArrowUp') {
        event.preventDefault();
        setActiveIndex(activeIndex - 1);
      } else if (event.key === 'Home' && filteredCommands.length) {
        event.preventDefault();
        setActiveIndex(0);
      } else if (event.key === 'End' && filteredCommands.length) {
        event.preventDefault();
        setActiveIndex(filteredCommands.length - 1);
      } else if (event.key === 'Enter' && filteredCommands[activeIndex]) {
        event.preventDefault();
        var targetCmd = filteredCommands[activeIndex];
        closePalette();
        targetCmd.run();
      } else if (event.key === 'Escape') {
        event.preventDefault();
        closePalette();
      }
    });

    dialog.addEventListener('click', function (event) {
      if (event.target === dialog) {
        closePalette();
      }
    });

    dialog.addEventListener('close', function () {
      if (lastFocused && typeof lastFocused.focus === 'function') {
        try {
          lastFocused.focus({ preventScroll: true });
        } catch (e) {
          lastFocused.focus();
        }
      }
    });

    document.body.appendChild(dialog);
    return dialog;
  }

  function openPalette() {
    var dlg = ensureDialog();
    if (!dlg || typeof dlg.showModal !== 'function') return;
    var dict = uiConfig.i18n[currentLang()] || uiConfig.i18n.en;
    dlg.setAttribute('aria-label', dict.commands.dialog_title);
    searchInput.setAttribute('placeholder', dict.commands.search_placeholder);
    searchInput.setAttribute('aria-label', dict.commands.search_placeholder);
    listEl.setAttribute('aria-label', dict.commands.dialog_title);
    emptyTextEl.textContent = dict.commands.empty_state;
    resetBtn.textContent = dict.commands.reset_filter;

    lastFocused = document.activeElement;
    searchInput.value = '';
    activeIndex = 0;
    renderCommandList('');
    if (!dlg.open) {
      dlg.showModal();
    }
    searchInput.focus();
  }

  function closePalette() {
    if (dialog && dialog.open) {
      dialog.close();
    }
  }

  /* ─── Subtle progressive-disclosure command pill in page footer flow ─── */
  var mainSection = document.querySelector('main section');
  if (mainSection && typeof HTMLDialogElement !== 'undefined') {
    var bar = document.createElement('div');
    bar.className = 'cmd-trigger-bar';
    var openBtn = document.createElement('button');
    openBtn.type = 'button';
    openBtn.className = 'cmd-open-btn';

    var syncTriggerLabel = function () {
      var dict = uiConfig.i18n[currentLang()] || uiConfig.i18n.en;
      openBtn.innerHTML = '';
      var labelSpan = document.createElement('span');
      labelSpan.textContent = dict.commands.trigger_label;
      var kbdEl = document.createElement('kbd');
      kbdEl.className = 'cmd-kbd';
      kbdEl.textContent = shortcutDisplay;
      openBtn.appendChild(labelSpan);
      openBtn.appendChild(kbdEl);
    };
    syncTriggerLabel();
    openBtn.addEventListener('click', openPalette);
    bar.appendChild(openBtn);
    mainSection.appendChild(bar);

    if (typeof MutationObserver !== 'undefined') {
      new MutationObserver(syncTriggerLabel).observe(document.documentElement, {
        attributes: true,
        attributeFilter: ['lang']
      });
    }
  }

  document.addEventListener('keydown', function (event) {
    if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === 'k') {
      event.preventDefault();
      if (dialog && dialog.open) {
        closePalette();
      } else {
        openPalette();
      }
      return;
    }

    var tag = event.target && event.target.tagName ? event.target.tagName.toLowerCase() : '';
    var editable =
      tag === 'input' ||
      tag === 'textarea' ||
      tag === 'select' ||
      (event.target && event.target.isContentEditable);
    if (editable || event.metaKey || event.ctrlKey || event.altKey) return;
    if (dialog && dialog.open) return;

    if (event.key === '?') {
      event.preventDefault();
      openPalette();
    }
  });
})();
