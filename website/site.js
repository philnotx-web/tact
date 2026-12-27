// tact.my – Farbwelt umschalten, Texte und Videos beim Hereinscrollen starten.
(() => {
  const root = document.documentElement;
  const de = root.lang === "de";
  const calm = matchMedia("(prefers-reduced-motion: reduce)");

  // Farbwelten: zwei Farben für den Punkt, dann der Name auf Deutsch und Englisch.
  // Weiß ist der Standard und steht ohne data-theme; die anderen setzen es (Skript im Kopf).
  const themes = {
    weiss: ["#ffffff", "#c6c9d6", "Weiß", "White"],
    glut: ["#ff8a3d", "#7a1cff", "Glut", "Ember"],
    lagune: ["#19d6f0", "#e0408a", "Lagune", "Lagoon"],
    lavendel: ["#e9e4ff", "#6c55ff", "Lavendel", "Lavender"],
    violett: ["#8e6bff", "#1d1670", "Violett", "Violet"],
    nacht: ["#3ad6c0", "#2a2f9e", "Nacht", "Night"],
  };
  const current = () => root.dataset.theme || "weiss";

  function choose(name) {
    const apply = () => {
      if (name === "weiss") delete root.dataset.theme; else root.dataset.theme = name;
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

  // Kapitel: Knöpfe unter einem Video. Der laufende füllt sich, ein Tipp springt hin.
  const center = (row, el) => {
    if (row.scrollWidth <= row.clientWidth) return;
    row.scrollTo({ left: el.offsetLeft - (row.clientWidth - el.offsetWidth) / 2, behavior: calm.matches ? "auto" : "smooth" });
  };
  document.querySelectorAll("[data-chapters]").forEach(row => {
    const v = row.closest("section").querySelector("video");
    const buttons = [...row.querySelectorAll("button")];
    const starts = buttons.map(b => +b.dataset.t);
    const total = +row.dataset.chapters;
    let now = -1;
    const paint = () => {
      const t = v.currentTime;
      let i = starts.length - 1;
      while (i > 0 && starts[i] > t + .02) i--;
      if (i !== now) {
        buttons[now]?.removeAttribute("aria-current");
        buttons[i].setAttribute("aria-current", "true");
        if (now >= 0) center(row, buttons[i]);
        now = i;
      }
      const end = starts[i + 1] ?? total;
      buttons[i].style.setProperty("--p", Math.min(1, Math.max(0, (t - starts[i]) / (end - starts[i]))).toFixed(3));
    };
    let frame = 0;
    const run = () => { paint(); frame = v.paused ? 0 : requestAnimationFrame(run); };
    v.addEventListener("playing", () => { if (!frame) run(); });
    v.addEventListener("seeked", paint);
    buttons.forEach((b, i) => b.addEventListener("click", () => {
      // Ein Hauch nach dem Übergang, damit nicht noch das alte Bild aufblitzt
      const jump = () => { v.currentTime = starts[i] + (i ? .12 : 0); };
      if (v.readyState) jump(); else { v.preload = "auto"; v.addEventListener("loadedmetadata", jump, { once: true }); v.load(); }
      if (!calm.matches) { inView.add(v); play(v); }
    }));
  });

  // Looks: Die Bühne wechselt von selbst, bis jemand einen Look antippt.
  document.querySelectorAll(".looks").forEach(box => {
    const stage = box.querySelector(".looks__stage");
    const row = box.querySelector(".looks__row");
    const buttons = [...row.querySelectorAll("button")];
    const alt = stage.querySelector("img").dataset.alt;
    const load = b => { const i = new Image(); i.src = b.dataset.look; return i; };
    let at = 0, turn = 0, timer = 0, visible = false, own = false;
    async function show(i) {
      if (i === at) return;
      at = i;
      const mine = ++turn;
      buttons.forEach((b, k) => b.setAttribute("aria-pressed", String(k === i)));
      center(row, buttons[i]);
      const img = load(buttons[i]);
      img.alt = alt.replace("{}", buttons[i].textContent);
      try { await img.decode(); } catch { return; }
      if (mine !== turn) return;               // inzwischen ist schon ein anderer dran
      img.className = "next";
      const old = [...stage.children];
      stage.append(img);
      // Das alte Bild bleibt darunter liegen, bis das neue ganz da ist
      const done = () => old.forEach(o => o.remove());
      if (calm.matches) done(); else img.addEventListener("animationend", done, { once: true });
    }
    const tick = () => {
      clearTimeout(timer);
      if (own || !visible || calm.matches || document.hidden) return;
      load(buttons[(at + 1) % buttons.length]);      // das nächste Bild schon holen
      timer = setTimeout(() => { show((at + 1) % buttons.length); tick(); }, 2200);
    };
    buttons.forEach((b, i) => b.addEventListener("click", () => { own = true; clearTimeout(timer); show(i); }));
    row.addEventListener("keydown", e => {
      const step = { ArrowRight: 1, ArrowLeft: -1 }[e.key];
      if (!step) return;
      e.preventDefault();
      const next = buttons[(buttons.indexOf(document.activeElement) + step + buttons.length) % buttons.length];
      next.focus(); next.click();
    });
    new IntersectionObserver(([e]) => { visible = e.isIntersecting; tick(); }, { threshold: .4 }).observe(stage);
    document.addEventListener("visibilitychange", tick);
  });

  // Vergleich: hell gegen dunkel, mit einem Schieber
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
        node.src = el.currentSrc || el.querySelector("source:last-of-type")?.src;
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
