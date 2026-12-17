// Tact – Website: Farbwelt umschalten, Texte und Videos beim Hereinscrollen starten.
(() => {
  const root = document.documentElement;
  const themes = {
    glut: ["#ff8a3d", "#7a1cff"],
    lagune: ["#19d6f0", "#e0408a"],
    lavendel: ["#e9e4ff", "#6c55ff"],
    violett: ["#8e6bff", "#1d1670"],
    nacht: ["#3ad6c0", "#2a2f9e"],
  };

  // Farbwelt: kleine Punkte in der Leiste, die Wahl bleibt gespeichert
  const box = document.querySelector(".swatches");
  if (box) {
    const current = root.dataset.theme || "glut";
    for (const [name, [a, b]] of Object.entries(themes)) {
      const button = document.createElement("button");
      button.type = "button";
      button.style.setProperty("--sa", a);
      button.style.setProperty("--sb", b);
      button.setAttribute("aria-label", (root.lang === "de" ? "Farbwelt " : "Colour ") + name[0].toUpperCase() + name.slice(1));
      button.setAttribute("aria-pressed", String(name === current));
      button.addEventListener("click", () => {
        if (name === "glut") delete root.dataset.theme; else root.dataset.theme = name;
        try { localStorage.setItem("tact-theme", name); } catch {}
        box.querySelectorAll("button").forEach(x => x.setAttribute("aria-pressed", String(x === button)));
      });
      box.append(button);
    }
  }

  // Texte blenden langsam ein, sobald ihr Abschnitt ins Bild kommt
  const reveal = new IntersectionObserver(entries => {
    for (const e of entries) if (e.isIntersecting) { e.target.classList.add("on"); reveal.unobserve(e.target); }
  }, { threshold: .25 });
  document.querySelectorAll("[data-reveal]").forEach(el => reveal.observe(el));

  // Videos: spielen von vorn, wenn man zu ihnen kommt, und halten an, wenn man weiterscrollt
  const seen = new IntersectionObserver(entries => {
    for (const e of entries) {
      const v = e.target;
      if (e.isIntersecting) {
        if (v.dataset.restart !== undefined && v.paused) v.currentTime = 0;
        v.play().catch(() => {});
      } else {
        v.pause();
      }
    }
  }, { threshold: .45 });
  document.querySelectorAll("video[data-auto]").forEach(v => { v.muted = true; seen.observe(v); });

  // Pfeil nach unten: zum nächsten Abschnitt
  document.querySelectorAll("[data-next]").forEach(a => a.addEventListener("click", e => {
    const here = a.closest("section");
    let next = here?.nextElementSibling;
    while (next && next.tagName !== "SECTION") next = next.nextElementSibling;
    if (next) { e.preventDefault(); next.scrollIntoView({ behavior: "smooth", block: "start" }); }
  }));

  // Extras: Knöpfe zum Weiterblättern
  const rail = document.querySelector(".rail");
  document.querySelectorAll("[data-rail]").forEach(b => b.addEventListener("click", () => {
    const card = rail.querySelector(".card");
    const step = card ? card.getBoundingClientRect().width + 20 : 400;
    rail.scrollBy({ left: b.dataset.rail === "next" ? step : -step, behavior: "smooth" });
  }));

  // Vergleich: macOS-Dock gegen Tact, mit einem Schieber
  document.querySelectorAll(".compare").forEach(c => {
    const input = c.querySelector("input");
    const set = () => c.style.setProperty("--x", input.value + "%");
    input.addEventListener("input", set); set();
  });

  // Lupe: Bilder und Videos groß ansehen, mit dem tact.-Logo oben
  const box2 = document.querySelector(".lightbox");
  if (box2) {
    const stage = box2.querySelector(".lightbox__stage");
    const close = () => { box2.classList.remove("open"); setTimeout(() => { stage.innerHTML = ""; }, 350); };
    document.addEventListener("click", e => {
      const el = e.target.closest("[data-zoom]");
      if (!el) return;
      e.preventDefault();
      let node;
      if (el.tagName === "VIDEO") {
        node = document.createElement("video");
        node.src = el.currentSrc || el.querySelector("source")?.src;
        Object.assign(node, { muted: true, loop: true, playsInline: true, autoplay: true, controls: true });
      } else {
        node = document.createElement("img");
        node.src = el.dataset.full || el.currentSrc || el.src;
        node.alt = el.alt || "";
      }
      stage.replaceChildren(node);
      box2.classList.add("open");
      box2.querySelector(".lightbox__close").focus();
    });
    box2.addEventListener("click", e => { if (e.target === box2 || e.target.closest(".lightbox__close")) close(); });
    document.addEventListener("keydown", e => { if (e.key === "Escape" && box2.classList.contains("open")) close(); });
  }
})();
