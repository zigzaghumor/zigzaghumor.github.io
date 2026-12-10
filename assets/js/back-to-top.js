(function () {
  'use strict';

  var button = document.getElementById('back-to-top');
  if (!button) {
    return;
  }

  function getScrollTop() {
    return window.scrollY || document.documentElement.scrollTop || 0;
  }

  function updateVisibility() {
    button.hidden = getScrollTop() < 1;
  }

  function focusTopTarget() {
    var target = document.getElementById('main-content') || document.querySelector('.skip-link');
    if (!target) {
      return;
    }

    if (target.id === 'main-content' && !target.hasAttribute('tabindex')) {
      target.setAttribute('tabindex', '-1');
    }

    try {
      target.focus({ preventScroll: true });
    } catch (e) {
      target.focus();
    }
  }

  button.addEventListener('click', function () {
    var prefersReducedMotion =
      typeof window.matchMedia === 'function' &&
      window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    var behavior = prefersReducedMotion ? 'auto' : 'smooth';

    try {
      window.scrollTo({ top: 0, behavior: behavior });
    } catch (e) {
      window.scrollTo(0, 0);
    }

    focusTopTarget();
  });

  window.addEventListener('scroll', updateVisibility, { passive: true });
  updateVisibility();
})();
