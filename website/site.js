// tact.my – Farbwelt umschalten, Texte und Videos beim Hereinscrollen starten.
(() => {
  const root = document.documentElement;
  const de = root.lang === "de";
  const calm = matchMedia("(prefers-reduced-motion: reduce)");

  // Farbwelten: zwei Farben für den Punkt, dann der Name auf Deutsch und Englisch.
  // Weiß kommt zuerst; ohne eigene Wahl richtet sich die Seite nach hell/dunkel des Systems (Skript im Kopf).
  const themes = {
    weiss: ["#ffffff", "#c6c9d6", "Weiß", "White"],
    glut: ["#ff8a3d", "#7a1cff", "Glut", "Ember"],
    lagune: ["#19d6f0", "#e0408a", "Lagune", "Lagoon"],
    lavendel: ["#e9e4ff", "#6c55ff", "Lavendel", "Lavender"],
    violett: ["#8e6bff", "#1d1670", "Violett", "Violet"],
    nacht: ["#3ad6c0", "#2a2f9e", "Nacht", "Night"],
  };
  const current = () => root.dataset.theme || "glut";

  function choose(name) {
    const apply = () => {
      if (name === "glut") delete root.dataset.theme; else root.dataset.theme = name;
      document.querySelectorAll(".swatches button").forEach(b => b.setAttribute("aria-pressed", String(b.dataset.theme === name)));
    };
    try { localStorage.setItem("tact-theme", name); } catch {}
    if (name === current()) return;
    // Ein Überblenden der ganzen Seite. Vorher wechselte der Text sofort, der Hintergrund aber
    // erst nach und nach – bei Weiß stand kurz dunkle Schrift auf Dunkel.
    if (!document.startViewTransition || calm.matches || document.hidden) return apply();
    const t = document.startViewTransition(apply);
    // Wird die Seite währenddessen verlassen, bricht der Übergang ab; das ist kein Fehler.
    for (const p of [t.ready, t.finished, t.updateCallbackDone]) p.catch(() => {});
  }

  document.querySelectorAll(".swatches").forEach(box => {
    for (const [name, [a, b, nameDe, nameEn]] of Object.entries(themes)) {
      const button = document.createElement("button");
      button.type = "button";
      button.dataset.theme = name;
      button.style.setProperty("--sa", a);
      button.style.setProperty("--sb", b);
      button.title = de ? nameDe : nameEn;
      button.setAttribute("aria-label", de ? "Farbwelt " + nameDe : nameEn + " colours");
      button.setAttribute("aria-pressed", String(name === current()));
      button.addEventListener("click", () => choose(name));
      box.append(button);
    }
  });

  // Texte blenden ein, sobald ihr Abschnitt ins Bild kommt – auch bei Abschnitten,
  // die höher sind als der Bildschirm (früher blieben die leer).
  const reveal = new IntersectionObserver(entries => {
    for (const e of entries) if (e.isIntersecting) { e.target.classList.add("on"); reveal.unobserve(e.target); }
  }, { rootMargin: "0px 0px -12% 0px" });
  document.querySelectorAll("[data-reveal]").forEach(el => reveal.observe(el));

  // Videos: spielen, wenn man zu ihnen kommt, und halten an, wenn man weiterscrollt.
  // Mit Abstand zwischen Start und Halt, und von vorn nur, wenn das Video ganz weg war:
  // Am Rand hin und her zu scrollen ließ es sonst ständig neu anfangen und flackern.
  const inView = new Set();
  const play = v => { if (!document.hidden) v.play().catch(() => {}); };
  const seen = new IntersectionObserver(entries => {
    for (const e of entries) {
      const v = e.target;
      if (!e.isIntersecting) { v.pause(); v.dataset.away = "1"; inView.delete(v); continue; }
      if (e.intersectionRatio >= .5) {
        if (v.dataset.away && v.dataset.restart !== undefined) v.currentTime = 0;
        delete v.dataset.away;
        inView.add(v);
        play(v);
      } else if (e.intersectionRatio < .15) {
        v.pause();
        inView.delete(v);
      }
    }
  }, { threshold: [0, .15, .5] });
  document.querySelectorAll("video[data-auto]").forEach(v => {
    v.muted = true;
    if (calm.matches) { v.removeAttribute("autoplay"); return; }   // Bewegung reduziert: nur das Standbild
    seen.observe(v);
  });
  document.addEventListener("visibilitychange", () => {
    for (const v of inView) document.hidden ? v.pause() : play(v);
  });

  // Extras: Knöpfe zum Weiterblättern, am Ende abgeschaltet
  const rail = document.querySelector(".rail");
  if (rail) {
    const prev = document.querySelector('[data-rail="prev"]');
    const next = document.querySelector('[data-rail="next"]');
    const ends = () => {
      if (prev) prev.disabled = rail.scrollLeft < 8;
      if (next) next.disabled = rail.scrollLeft + rail.clientWidth > rail.scrollWidth - 8;
    };
    [prev, next].forEach(b => b && b.addEventListener("click", () => {
      const card = rail.querySelector(".card");
      const step = card ? card.getBoundingClientRect().width + 20 : 400;
      rail.scrollBy({ left: b === next ? step : -step, behavior: calm.matches ? "auto" : "smooth" });
    }));
    rail.addEventListener("scroll", ends, { passive: true });
    addEventListener("resize", ends);
    ends();
  }

  // Vergleich: macOS-Dock gegen tact, mit einem Schieber
  document.querySelectorAll(".compare").forEach(c => {
    const input = c.querySelector("input");
    const set = () => c.style.setProperty("--x", input.value + "%");
    input.addEventListener("input", set); set();
  });

  // Lupe: Bilder und Videos groß ansehen, mit dem Logo oben
  const box = document.querySelector(".lightbox");
  if (box) {
    const stage = box.querySelector(".lightbox__stage");
    const closeButton = box.querySelector(".lightbox__close");
    let timer = 0;
    let opener = null;
    const close = () => {
      box.classList.remove("open");
      clearTimeout(timer);
      timer = setTimeout(() => { box.hidden = true; stage.replaceChildren(); }, 350);
      if (opener) opener.focus({ preventScroll: true });
    };
    document.addEventListener("click", e => {
      const el = e.target.closest("[data-zoom]");
      if (!el || box.contains(el)) return;
      e.preventDefault();
      let node;
      if (el.tagName === "VIDEO") {
        node = document.createElement("video");
        node.src = el.currentSrc || el.querySelector("source")?.src;
        node.poster = el.poster;
        Object.assign(node, { muted: true, loop: true, playsInline: true, autoplay: !calm.matches, controls: true });
      } else {
        node = document.createElement("img");
        node.src = el.dataset.full || el.currentSrc || el.src;
        node.alt = el.alt || "";
      }
      clearTimeout(timer);                   // schnell wieder geöffnet: nicht leeren
      opener = el;
      if (!el.hasAttribute("tabindex")) el.tabIndex = -1;
      stage.replaceChildren(node);
      box.hidden = false;
      void box.offsetWidth;                  // erst sichtbar machen, dann einblenden
      box.classList.add("open");
      closeButton.focus({ preventScroll: true });
    });
    box.addEventListener("click", e => { if (e.target === box || e.target.closest(".lightbox__close")) close(); });
    document.addEventListener("keydown", e => { if (e.key === "Escape" && !box.hidden) close(); });
  }
})();
