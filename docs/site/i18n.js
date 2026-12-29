/* BT Devices (Open-Source Edition) — Site Config, Bilingual (ZH/EN) & Theme Controller */
(function () {
  "use strict";

  /* ── Single Source of Truth for Release URLs ─────────────────────────────
   * Fill any field below once published; empty fields gracefully stay hidden
   * or show clean status badges instead of disabled placeholder buttons.
   */
  var SITE_CONFIG = {
    appStoreUrl: "",          // e.g. "https://apps.apple.com/app/id..."
    siblingSiteUrl: "https://weivea.github.io/bt-devices-pro/",
    supportEmail: ""          // Optional public support email, e.g. "support@example.com"
  };

  var LANG_STORAGE_KEY = "btdevices.open.site.lang";
  var THEME_STORAGE_KEY = "btdevices.open.site.theme";
  var docEl = document.documentElement;

  function normalizeLang(raw) {
    if (!raw) return null;
    var lower = String(raw).toLowerCase();
    if (lower.indexOf("zh") === 0) return "zh";
    if (lower.indexOf("en") === 0) return "en";
    return null;
  }

  function detectInitialLang() {
    try {
      var params = new URLSearchParams(window.location.search);
      var fromQuery = normalizeLang(params.get("lang"));
      if (fromQuery) return fromQuery;
    } catch (_) {}

    try {
      var saved = normalizeLang(window.localStorage.getItem(LANG_STORAGE_KEY));
      if (saved) return saved;
    } catch (_) {}

    var navLangs = Array.isArray(navigator.languages) && navigator.languages.length
      ? navigator.languages
      : [navigator.language || "en"];

    for (var i = 0; i < navLangs.length; i++) {
      var candidate = normalizeLang(navLangs[i]);
      if (candidate) return candidate;
    }
    return "en";
  }

  function applySiteConfig() {
    document.querySelectorAll("[data-config-link]").forEach(function (el) {
      var key = el.getAttribute("data-config-link");
      var val = key && SITE_CONFIG[key] ? String(SITE_CONFIG[key]).trim() : "";
      if (val) {
        if (el.tagName === "A") {
          el.setAttribute("href", key === "supportEmail" ? "mailto:" + val : val);
        }
        el.hidden = false;
      } else {
        el.hidden = true;
      }
    });

    document.querySelectorAll("[data-config-fallback]").forEach(function (el) {
      var key = el.getAttribute("data-config-fallback");
      var val = key && SITE_CONFIG[key] ? String(SITE_CONFIG[key]).trim() : "";
      el.hidden = Boolean(val);
    });

    document.querySelectorAll("[data-config-text]").forEach(function (el) {
      var key = el.getAttribute("data-config-text");
      var val = key && SITE_CONFIG[key] ? String(SITE_CONFIG[key]).trim() : "";
      if (val) el.textContent = val;
    });
  }

  function applyLang(lang, persist) {
    var resolved = lang === "zh" ? "zh" : "en";
    docEl.setAttribute("data-lang", resolved);
    docEl.setAttribute("lang", resolved === "zh" ? "zh-Hans" : "en");

    if (persist) {
      try {
        window.localStorage.setItem(LANG_STORAGE_KEY, resolved);
      } catch (_) {}
    }

    var body = document.body;
    if (body) {
      var title = body.getAttribute(resolved === "zh" ? "data-title-zh" : "data-title-en");
      if (title) document.title = title;

      var desc = body.getAttribute(resolved === "zh" ? "data-desc-zh" : "data-desc-en");
      var metaDesc = document.querySelector('meta[name="description"]');
      if (desc && metaDesc) metaDesc.setAttribute("content", desc);
    }

    document.querySelectorAll("[data-set-lang]").forEach(function (btn) {
      var active = btn.getAttribute("data-set-lang") === resolved;
      btn.setAttribute("aria-pressed", active ? "true" : "false");
    });

    document.querySelectorAll("[data-copy-target]").forEach(function (btn) {
      var label = btn.getAttribute(resolved === "zh" ? "data-label-zh" : "data-label-en");
      if (label) btn.textContent = label;
    });

    updateThemeButtonLabel();
  }

  function detectInitialTheme() {
    try {
      var saved = window.localStorage.getItem(THEME_STORAGE_KEY);
      if (saved === "light" || saved === "dark" || saved === "system") {
        return saved;
      }
    } catch (_) {}
    return "system";
  }

  function applyTheme(mode, persist) {
    var resolved = mode === "light" || mode === "dark" ? mode : "system";
    if (resolved === "system") {
      docEl.removeAttribute("data-theme");
    } else {
      docEl.setAttribute("data-theme", resolved);
    }
    if (persist) {
      try {
        window.localStorage.setItem(THEME_STORAGE_KEY, resolved);
      } catch (_) {}
    }
    updateThemeButtonLabel();
  }

  function updateThemeButtonLabel() {
    var btn = document.querySelector("[data-theme-toggle]");
    if (!btn) return;
    var lang = docEl.getAttribute("data-lang") || "zh";
    var mode = docEl.getAttribute("data-theme") || "system";
    var labels = {
      zh: { system: "跟随系统", light: "浅色", dark: "深色" },
      en: { system: "Auto", light: "Light", dark: "Dark" }
    };
    var icons = { system: "◐", light: "☀", dark: "☾" };
    btn.textContent = icons[mode] + " " + labels[lang][mode];
    btn.setAttribute(
      "aria-label",
      lang === "zh" ? "切换外观主题：" + labels.zh[mode] : "Switch theme: " + labels.en[mode]
    );
  }

  function bindCopyButtons() {
    document.querySelectorAll("[data-copy-target]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        var targetId = btn.getAttribute("data-copy-target");
        var el = targetId ? document.getElementById(targetId) : null;
        if (!el) return;
        var text = el.textContent || "";
        var lang = docEl.getAttribute("data-lang") || "zh";
        var doneLabel = lang === "zh" ? "已复制 ✓" : "Copied ✓";

        function flash() {
          btn.textContent = doneLabel;
          window.setTimeout(function () {
            var cur = docEl.getAttribute("data-lang") || "zh";
            var label = btn.getAttribute(cur === "zh" ? "data-label-zh" : "data-label-en");
            btn.textContent = label || (cur === "zh" ? "复制命令" : "Copy");
          }, 1600);
        }

        if (navigator.clipboard && navigator.clipboard.writeText) {
          navigator.clipboard.writeText(text).then(flash).catch(function () {
            fallbackCopy(text);
            flash();
          });
        } else {
          fallbackCopy(text);
          flash();
        }
      });
    });
  }

  function fallbackCopy(text) {
    var ta = document.createElement("textarea");
    ta.value = text;
    ta.setAttribute("readonly", "");
    ta.style.position = "fixed";
    ta.style.opacity = "0";
    document.body.appendChild(ta);
    ta.select();
    try {
      document.execCommand("copy");
    } catch (_) {}
    document.body.removeChild(ta);
  }

  var initialLang = detectInitialLang();
  var initialTheme = detectInitialTheme();
  docEl.setAttribute("data-lang", initialLang);
  docEl.setAttribute("lang", initialLang === "zh" ? "zh-Hans" : "en");
  if (initialTheme !== "system") {
    docEl.setAttribute("data-theme", initialTheme);
  }

  document.addEventListener("DOMContentLoaded", function () {
    applySiteConfig();
    applyLang(initialLang, false);
    applyTheme(initialTheme, false);

    document.querySelectorAll("[data-set-lang]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        applyLang(btn.getAttribute("data-set-lang"), true);
      });
    });

    var themeBtn = document.querySelector("[data-theme-toggle]");
    if (themeBtn) {
      themeBtn.addEventListener("click", function () {
        var cur = docEl.getAttribute("data-theme") || "system";
        var next = cur === "system" ? "dark" : cur === "dark" ? "light" : "system";
        applyTheme(next, true);
      });
    }

    bindCopyButtons();

    document.querySelectorAll("summary a.win-guide-tag").forEach(function (link) {
      link.addEventListener("click", function (ev) {
        ev.stopPropagation();
      });
    });
  });
})();
