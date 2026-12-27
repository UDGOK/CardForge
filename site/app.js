// file name, design name, page color, text color
const finishes = [
  ["lapis", "Lapis", "#1a2a78", "#fff"],
  ["platinum-titanium", "Platinum Titanium", "#b9bdc4", "#17181b"],
  ["nero-marble", "Nero Oro", "#c9962f", "#17130a"],
  ["emerald-metallic", "Emerald Sunray", "#0b4f34", "#fff"],
  ["rose-gold", "Rose Gold", "#dfae9a", "#2a1610"],
  ["forged-carbon", "Forged Carbon", "#3a3d43", "#fff"],
  ["urushi", "Urushi", "#8d1519", "#fff"],
  ["damascus-bronze", "Damascus Bronze", "#6b3a1c", "#fff"],
  ["black-gold", "Midas Noir", "#2b2720", "#f0c65a"],
  ["mother-of-pearl", "Mother of Pearl", "#dcd6df", "#241f29"],
  ["guilloche-gold", "Maison d'Or", "#e0b850", "#211804"],
  ["neon-district", "Neon District", "#3a0f3d", "#fff"],
];
const root = document.documentElement, card = document.getElementById("card"), face = document.getElementById("face");
const tray = document.getElementById("finishes"), table = document.getElementById("table");

finishes.forEach(([file, name, ground, ink], i) => {
  const label = document.createElement("label");
  label.title = name;
  label.innerHTML = `<input type="radio" name="finish" ${i ? "" : "checked"}><img src="/img/${file}-s.webp" width="192" height="121" alt="${name}">`;
  label.firstChild.addEventListener("change", () => {
    face.src = `/img/${file}.webp`;
    face.alt = `${name} card design`;
    document.getElementById("name").value = name;
    root.style.setProperty("--ground", ground);
    root.style.setProperty("--ink", ink);
    document.querySelector("meta[name=theme-color]").content = ground;
  });
  tray.append(label);
});

if (!matchMedia("(prefers-reduced-motion: reduce)").matches) {
  const tilt = (x, y) => { card.style.setProperty("--x", x); card.style.setProperty("--y", y); };
  table.addEventListener("pointermove", (e) => {
    const r = table.getBoundingClientRect();
    tilt(((e.clientX - r.left) / r.width - .5) * 2, ((e.clientY - r.top) / r.height - .5) * 2);
  });
  table.addEventListener("pointerleave", () => tilt(0, 0));
}
