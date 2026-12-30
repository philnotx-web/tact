// tact.my – Farbwelt, Gliederung, Vergleichsregler, Hauptfunktionen und Studio.
(() => {
  const root = document.documentElement;
  const de = root.lang === "de";
  const calm = matchMedia("(prefers-reduced-motion: reduce)");
  const $ = (s, el = document) => el.querySelector(s);
  const $$ = (s, el = document) => [...el.querySelectorAll(s)];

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
      // Der gewählte Punkt klappt die anderen auf, für alle ohne Maus
      button.addEventListener("click", () => { box.classList.toggle("auf", name === current() && !box.classList.contains("auf")); choose(name); });
      box.append(button);
    }
    document.addEventListener("click", e => { if (!box.contains(e.target)) box.classList.remove("auf"); });
  });

  // Hereingleiten: Jeder Teil eines Kapitels bekommt .da, sobald er zu sehen ist (style.css).
  // Was beim Laden schon über dem Fenster liegt, ist einfach da.
  // Die Linie erscheint schon am unteren Rand, der Rest erst ein Stück weiter oben.
  const auftritt = (was, rand) => {
    const io = new IntersectionObserver(es => {
      for (const { target, isIntersecting, boundingClientRect: r } of es) {
        if (!isIntersecting && r.bottom > 0) continue;
        target.classList.add("da");
        io.unobserve(target);
      }
    }, { rootMargin: "0px 0px " + rand });
    $$(was).forEach(x => io.observe(x));
  };
  auftritt(".kapitel", "0px");
  auftritt(".kapitel > *, .log section", "-14%");

  // Leiste: Das Logo kommt erst, wenn das im Einstieg weggescrollt ist
  const nav = $(".nav"), logo = $(".start h1");
  if (logo) new IntersectionObserver(([e]) => nav.classList.toggle("nav--oben", e.isIntersecting), { rootMargin: "-56px 0px 0px" }).observe(logo);

  // Logo auf der Startseite: nach oben, statt dieselbe Seite neu zu laden
  if (logo) document.addEventListener("click", e => {
    const a = e.target.closest("a");
    if (!a || a.hash || a.origin !== location.origin || a.pathname !== location.pathname || e.metaKey || e.ctrlKey || e.shiftKey) return;
    e.preventDefault();
    history.replaceState(null, "", location.pathname);
    scrollTo({ top: 0, behavior: calm.matches ? "instant" : "smooth" });
  });

  // Der Punkt aus dem Logo wandert auf der Linie zu dem Kapitel, das man gerade sieht.
  // Bei den Hauptfunktionen ist es die, die aufgeklappt ist.
  let punkten = () => {};
  if (logo) {
    const punkt = document.createElement("i"), links = $$(".nav__agenda a");
    const kapitel = $$("main > .kapitel").reverse();
    punkt.className = "nav__punkt";
    nav.append(punkt);
    punkten = () => {
      const k = kapitel.find(x => x.getBoundingClientRect().top < innerHeight * .45);
      const id = k?.id === "functions" ? $("[aria-expanded='true']", k)?.closest(".fn").id : k?.id;
      const a = links.find(x => x.hash === "#" + id);
      for (const x of links) if (x === a) x.setAttribute("aria-current", "true"); else x.removeAttribute("aria-current");
      if (a) {
        const r = a.getBoundingClientRect();
        punkt.style.setProperty("--x", (r.left + r.width / 2).toFixed(1) + "px");
      }
      punkt.classList.toggle("da", !!a);
    };
    let wartet = 0;
    const bald = () => { wartet ||= requestAnimationFrame(() => { wartet = 0; punkten(); }); };
    addEventListener("scroll", bald, { passive: true });
    addEventListener("resize", bald);
    punkten();
  }

  // Videos laufen nur, solange man sie sieht.
  const sichtbar = new Set();
  const play = v => { if (!document.hidden && !calm.matches) v.play().catch(() => {}); };
  document.addEventListener("visibilitychange", () => { for (const v of sichtbar) document.hidden ? v.pause() : play(v); });
  $$("video[data-auto]").forEach(v => {
    v.muted = true;
    v.addEventListener("playing", () => v.classList.add("da"), { once: true });   // bis dahin steht das Bild darunter
    new IntersectionObserver(([e]) => {
      if (e.isIntersecting) { sichtbar.add(v); play(v); } else { sichtbar.delete(v); v.pause(); }
    }).observe(v);
  });

  // Vergleich: macOS gegen tact
  $$(".regler").forEach(box => {
    const input = $("input", box);
    const set = x => box.style.setProperty("--x", x + "%");
    let eigen = calm.matches;
    input.addEventListener("input", () => { eigen = true; set(input.value); });
    input.addEventListener("pointerdown", () => { eigen = true; });
    set(input.value);
    // Einmal von selbst hin und her, damit man sieht, dass er sich bewegen lässt
    const wink = new IntersectionObserver(([e]) => {
      if (!e.isIntersecting) return;
      wink.disconnect();
      const t0 = performance.now() + 900;        // erst hereingleiten, dann winken
      const lauf = t => {
        if (eigen) return;
        const u = Math.min(1, Math.max(0, (t - t0) / 2600));
        input.value = 50 + 26 * Math.sin(u * Math.PI * 2) * (1 - u * .4);
        set(input.value);
        if (u < 1) requestAnimationFrame(lauf);
      };
      requestAnimationFrame(lauf);
    }, { threshold: .6 });
    if (!eigen) wink.observe(box);
  });

  // Hauptfunktionen: Eine ist aufgeklappt, daneben läuft ihr Video. Die Teile springen darin.
  const teil = $("#functions");
  if (teil) {
    const buehne = $(".buehne", teil);
    const fns = $$(".fn", teil).map(el => {
      const ul = $("ul", el), bild = $('[data-fn="' + el.id + '"]', buehne);
      return { el, knopf: $("h3 button", el), bild, video: bild.tagName === "VIDEO" ? bild : null,
        teile: $$("button[data-t]", ul).map(b => ({ li: b.parentElement, b, t: +b.dataset.t })), dauer: +ul.dataset.dauer };
    });
    let an = fns[0], gesehen = false, bildlauf = 0;

    const malen = f => {
      if (!f.teile.length) return;
      const t = f.video.currentTime;
      let i = f.teile.length - 1;
      while (i > 0 && f.teile[i].t > t + .02) i--;
      f.teile.forEach((x, k) => {
        x.li.classList.toggle("an", k === i);
        if (k === i) x.b.setAttribute("aria-current", "true"); else x.b.removeAttribute("aria-current");
      });
      const ende = f.teile[i + 1]?.t ?? f.dauer;
      f.teile[i].li.style.setProperty("--p", Math.min(1, Math.max(0, (t - f.teile[i].t) / (ende - f.teile[i].t))).toFixed(3));
    };
    const lauf = () => { malen(an); bildlauf = an.video && !an.video.paused ? requestAnimationFrame(lauf) : 0; };
    const los = () => {
      for (const f of fns) if (f.video && (f !== an || !gesehen)) { f.video.pause(); sichtbar.delete(f.video); }
      if (an.video && gesehen) { sichtbar.add(an.video); play(an.video); }
    };
    const oeffnen = (f, umschalten) => {
      const zu = umschalten && f === an && f.knopf.getAttribute("aria-expanded") === "true";
      fns.forEach(x => x.knopf.setAttribute("aria-expanded", String(x === f && !zu)));
      punkten();
      if (f === an) return;
      an = f;
      fns.forEach(x => x.bild.classList.toggle("an", x === f));
      if (f.video?.readyState) f.video.currentTime = 0;
      malen(f);
      los();
    };
    for (const f of fns) {
      f.knopf.addEventListener("click", () => oeffnen(f, true));
      if (!f.video) continue;
      f.video.muted = true;
      f.video.addEventListener("playing", () => { if (!bildlauf) lauf(); });
      f.video.addEventListener("seeked", () => { if (f === an) malen(f); });
      f.teile.forEach((x, i) => x.b.addEventListener("click", () => {
        // Ein Hauch nach dem Übergang, damit nicht noch das alte Bild aufblitzt
        const spring = () => { f.video.currentTime = x.t + (i ? .15 : 0); };
        if (f.video.readyState) spring();
        else { f.video.addEventListener("loadedmetadata", spring, { once: true }); f.video.preload = "auto"; f.video.load(); }
        play(f.video);
      }));
    }
    malen(an);
    new IntersectionObserver(([e]) => { gesehen = e.isIntersecting; los(); }, { threshold: .25 }).observe(buehne);

    // #dock, #widgets … klappen ihre Funktion auf und zeigen den ganzen Abschnitt
    const ziel = (hash, sanft) => {
      const f = fns.find(x => "#" + x.el.id === hash);
      if (!f) return false;
      oeffnen(f);
      teil.scrollIntoView({ behavior: sanft && !calm.matches ? "smooth" : "instant" });
      return true;
    };
    document.addEventListener("click", e => {
      const a = e.target.closest('a[href^="#"]');
      if (a && ziel(a.hash, true)) { e.preventDefault(); history.replaceState(null, "", a.hash); }
    });
    addEventListener("hashchange", () => ziel(location.hash, false));
    if (location.hash) addEventListener("load", () => ziel(location.hash, false), { once: true });
  }

  // Studio: eine Seite nach der anderen im selben Fenster
  $$(".studio").forEach(box => {
    const rahmen = $(".studio__bild", box), knoepfe = $$("[data-bild]", box);
    let zug = 0;
    knoepfe.forEach(b => b.addEventListener("click", async () => {
      const mein = ++zug, img = new Image();
      knoepfe.forEach(x => x.setAttribute("aria-pressed", String(x === b)));
      img.src = b.dataset.bild;
      img.alt = b.dataset.alt;
      try { await img.decode(); } catch { return; }
      if (mein !== zug) return;                 // inzwischen ist schon ein anderes dran
      const alt = [...rahmen.children];
      img.className = "neu";
      rahmen.append(img);
      setTimeout(() => alt.forEach(x => x.remove()), 450);
    }));
  });
})();
