/* toc.js — scroll-spy, search filter, collapse/expand, keyboard shortcut */
(function () {
  "use strict";

  // -------------------------------------------------------------------------
  // Scroll-spy via IntersectionObserver
  // -------------------------------------------------------------------------

  function initScrollSpy() {
    var sections = Array.prototype.slice.call(
      document.querySelectorAll("section[id].output-section")
    );
    if (sections.length === 0) return;

    var activeLinkId = null;

    var observer = new IntersectionObserver(
      function (entries) {
        entries.forEach(function (entry) {
          if (!entry.isIntersecting) return;
          var id = entry.target.id;
          if (id === activeLinkId) return;
          activeLinkId = id;

          // Remove all active classes
          var prev = document.querySelectorAll(".sidebar-toc a.active");
          prev.forEach(function (el) { el.classList.remove("active"); });

          // Activate matching TOC link
          var link = document.querySelector(
            '.sidebar-toc a[href="#' + CSS.escape(id) + '"]'
          );
          if (!link) return;
          link.classList.add("active");

          // Scroll TOC so active link is visible (if not already)
          var toc = document.getElementById("sidebar-toc");
          if (!toc) return;
          var linkRect = link.getBoundingClientRect();
          var tocRect  = toc.getBoundingClientRect();
          if (linkRect.top < tocRect.top || linkRect.bottom > tocRect.bottom) {
            link.scrollIntoView({ block: "nearest", behavior: "smooth" });
          }
        });
      },
      { rootMargin: "-15% 0px -70% 0px", threshold: 0 }
    );

    sections.forEach(function (s) { observer.observe(s); });
  }

  // -------------------------------------------------------------------------
  // TOC search / filter
  // -------------------------------------------------------------------------

  function initSearch() {
    var input = document.getElementById("toc-search");
    if (!input) return;

    input.addEventListener("input", function () {
      var q = this.value.trim().toLowerCase();

      var domains = document.querySelectorAll(".toc-domain");
      domains.forEach(function (domEl) {
        var items = domEl.querySelectorAll(".toc-output-item");
        var catItems = domEl.querySelectorAll(".toc-cat-item");

        if (!q) {
          // Restore everything
          items.forEach(function (el) { el.style.display = ""; });
          catItems.forEach(function (el) { el.style.display = ""; });
          domEl.style.display = "";
          var body = domEl.querySelector(".toc-domain-body");
          if (body) body.style.display = "";
          return;
        }

        var anyVisible = false;

        items.forEach(function (item) {
          var text = (item.textContent || "").toLowerCase();
          var visible = text.indexOf(q) !== -1;
          item.style.display = visible ? "" : "none";
          if (visible) anyVisible = true;
        });

        // Show categories that contain visible outputs
        catItems.forEach(function (catItem) {
          var visOut = catItem.querySelectorAll(
            '.toc-output-item:not([style*="none"])'
          );
          catItem.style.display = visOut.length > 0 ? "" : "none";
        });

        // Show/hide domain based on matches
        domEl.style.display = anyVisible ? "" : "none";
        var body = domEl.querySelector(".toc-domain-body");
        if (body && anyVisible) body.style.display = "";
      });
    });
  }

  // -------------------------------------------------------------------------
  // Collapse / expand domain sections
  // -------------------------------------------------------------------------

  function initCollapse() {
    var toggles = document.querySelectorAll(".toc-domain-toggle");
    toggles.forEach(function (btn) {
      btn.addEventListener("click", function (e) {
        e.preventDefault();
        var domEl = btn.closest(".toc-domain");
        if (!domEl) return;
        var body = domEl.querySelector(".toc-domain-body");
        if (!body) return;
        var isOpen = body.style.display !== "none";
        body.style.display = isOpen ? "none" : "";
        btn.classList.toggle("collapsed", isOpen);
        btn.setAttribute("aria-label", isOpen ? "expand" : "collapse");
        btn.innerHTML = isOpen ? "&#9654;" : "&#9660;";
      });
    });
  }

  // -------------------------------------------------------------------------
  // Keyboard shortcuts
  // -------------------------------------------------------------------------

  function initKeyboard() {
    document.addEventListener("keydown", function (e) {
      var tag = document.activeElement
        ? document.activeElement.tagName.toUpperCase()
        : "";
      var inInput = tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT";

      // "/" → focus search
      if (e.key === "/" && !inInput) {
        e.preventDefault();
        var input = document.getElementById("toc-search");
        if (input) {
          input.focus();
          input.select();
        }
        return;
      }

      // Escape → blur search & clear
      if (e.key === "Escape" && inInput) {
        var inp = document.getElementById("toc-search");
        if (inp && document.activeElement === inp) {
          inp.value = "";
          inp.dispatchEvent(new Event("input"));
          inp.blur();
        }
      }
    });
  }

  // -------------------------------------------------------------------------
  // Init
  // -------------------------------------------------------------------------

  function init() {
    initScrollSpy();
    initSearch();
    initCollapse();
    initKeyboard();
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
})();
