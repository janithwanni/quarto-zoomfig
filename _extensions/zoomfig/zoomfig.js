// zoomfig.js — interactive zoom figures for Quarto.
//
// A figure's state is the index of the open close-up (-1 = none). The state
// can be set by clicking a hotspot or a close-up, by pressing Escape, or by
// the slide's zoomfig fragments when used inside revealjs.
(function () {
  "use strict";

  if (window.quartoZoomfigLoaded) return;
  window.quartoZoomfigLoaded = true;

  function closeupsOf(fig) {
    return fig.querySelectorAll(".zoomfig-closeup");
  }

  function focusHotspot(fig, idx) {
    var hotspot = fig.querySelector('.zoomfig-hotspot[data-idx="' + idx + '"]');
    if (hotspot) hotspot.focus({ preventScroll: true });
  }

  function setState(fig, idx, options) {
    idx = Number(idx);
    var active = Number.isInteger(idx) && idx >= 0;

    fig.dataset.active = String(active ? idx : -1);
    fig.classList.toggle("is-zoomed", active);

    closeupsOf(fig).forEach(function (closeup) {
      var open = active && Number(closeup.dataset.idx) === idx;
      closeup.classList.toggle("is-open", open);
      // inert keeps the hidden close-up out of the tab order and the
      // accessibility tree without preventing the opening transition.
      if (open) {
        closeup.removeAttribute("inert");
      } else {
        closeup.setAttribute("inert", "");
      }
    });

    fig.querySelectorAll(".zoomfig-hotspot").forEach(function (hotspot) {
      var expanded = active && Number(hotspot.dataset.idx) === idx;
      hotspot.setAttribute("aria-expanded", expanded ? "true" : "false");
    });

    if (options && options.focus === "close" && active) {
      var closeButton = fig.querySelector(
        '.zoomfig-closeup[data-idx="' + idx + '"] .zoomfig-close'
      );
      if (closeButton) closeButton.focus({ preventScroll: true });
    } else if (options && options.focus === "hotspot") {
      focusHotspot(fig, active ? idx : (options.idx ?? -1));
    }
  }

  function closeFigure(fig, returnFocus) {
    var idx = Number(fig.dataset.active);
    setState(fig, -1);
    if (returnFocus && idx >= 0) focusHotspot(fig, idx);
  }

  // In revealjs the state is driven by the last visible fragment step.
  function syncFromFragments(fig) {
    var shown = fig.querySelectorAll(
      ".zoomfig-step.visible, .zoomfig-step.current-fragment"
    );
    var last = shown[shown.length - 1];
    setState(fig, last ? Number(last.dataset.idx) : -1);
  }

  function syncSlide(slide) {
    if (!slide) return;
    slide.querySelectorAll(".zoomfig").forEach(syncFromFragments);
  }

  document.addEventListener("click", function (event) {
    var hotspot = event.target.closest(".zoomfig-hotspot");
    if (hotspot) {
      var fig = hotspot.closest(".zoomfig");
      var idx = Number(hotspot.dataset.idx);
      var isOpen = Number(fig.dataset.active) === idx;
      if (isOpen) {
        closeFigure(fig, true);
      } else {
        setState(fig, idx, { focus: "close" });
      }
      event.stopPropagation();
      return;
    }

    var closeButton = event.target.closest(".zoomfig-close");
    if (closeButton) {
      closeFigure(closeButton.closest(".zoomfig"), true);
      event.stopPropagation();
      return;
    }

    var closeup = event.target.closest(".zoomfig-closeup.is-open");
    if (closeup) {
      closeFigure(closeup.closest(".zoomfig"), true);
      event.stopPropagation();
    }
  });

  document.addEventListener("keydown", function (event) {
    if (event.key !== "Escape") return;
    var fig = document.querySelector(".zoomfig.is-zoomed");
    if (!fig) return;
    closeFigure(fig, true);
    event.stopPropagation();
  });

  function onFragment(event) {
    var fragments = event.fragments || [event.fragment];
    fragments.forEach(function (fragment) {
      if (fragment && fragment.classList.contains("zoomfig-step")) {
        syncFromFragments(fragment.closest(".zoomfig"));
      }
    });
  }

  function initInteractions() {
    document.querySelectorAll(".zoomfig").forEach(function (fig) {
      if (!fig.hasAttribute("data-active")) setState(fig, -1);
    });
  }

  function initReveal() {
    if (!window.Reveal || typeof window.Reveal.on !== "function") return false;
    Reveal.on("fragmentshown", onFragment);
    Reveal.on("fragmenthidden", onFragment);
    Reveal.on("slidechanged", function (event) {
      syncSlide(event.currentSlide);
    });
    Reveal.on("ready", function (event) {
      syncSlide(event.currentSlide);
    });
    if (Reveal.isReady && Reveal.isReady()) {
      syncSlide(Reveal.getCurrentSlide());
    }
    return true;
  }

  function init() {
    initInteractions();
    if (initReveal()) return;

    // Reveal may not be on the page yet (the script can run before reveal.js
    // has finished loading), so retry briefly before settling for plain HTML.
    var attempts = 0;
    var timer = setInterval(function () {
      attempts += 1;
      if (initReveal() || attempts > 100) {
        clearInterval(timer);
      }
    }, 50);
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }

  window.addEventListener("beforeprint", function () {
    document.querySelectorAll(".zoomfig.is-zoomed").forEach(function (fig) {
      setState(fig, -1);
    });
  });
})();
