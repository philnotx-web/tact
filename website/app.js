// Tact – website. Three small things: the snapping demo, the look switcher and the copy buttons.
// Everything works without JavaScript too; this only makes the demos respond.

(() => {
    // Snapping: a key moves the window in the little screen.
    const snap = document.querySelector(".snap");
    if (snap) {
        const keys = snap.querySelectorAll("[data-key]");
        keys.forEach((button) => {
            button.addEventListener("click", () => {
                snap.dataset.snap = button.dataset.key;
                keys.forEach((k) => k.setAttribute("aria-pressed", String(k === button)));
            });
        });
    }

    // Looks: a swatch dresses the preview in its material.
    const preview = document.querySelector(".look-preview");
    const name = document.querySelector("[data-look-name]");
    const note = document.querySelector("[data-look-note]");
    const swatches = document.querySelectorAll(".swatch");
    swatches.forEach((swatch) => {
        swatch.addEventListener("click", () => {
            if (!preview) return;
            preview.dataset.look = swatch.dataset.look;
            if (name) name.textContent = swatch.dataset.name;
            if (note) note.textContent = swatch.dataset.note;
            swatches.forEach((s) => s.setAttribute("aria-pressed", String(s === swatch)));
        });
    });

    // Copy buttons for the build commands.
    document.querySelectorAll(".copy").forEach((button) => {
        let timer;
        button.addEventListener("click", async () => {
            try {
                await navigator.clipboard.writeText(button.dataset.copy);
                button.textContent = "Kopiert";
            } catch {
                const code = button.parentElement.querySelector("code");
                if (code) window.getSelection().selectAllChildren(code);
                button.textContent = "Markiert";
            }
            button.classList.add("is-done");
            clearTimeout(timer);
            timer = setTimeout(() => {
                button.textContent = "Kopieren";
                button.classList.remove("is-done");
            }, 1600);
        });
    });
})();
