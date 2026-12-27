const save = (key, value) => {
  try {
    if (value) localStorage.setItem(key, value);
    else localStorage.removeItem(key);
  } catch {
    // Storage is blocked: the choice lasts until the page closes.
  }
};

for (const link of document.querySelectorAll(".languages a")) {
  link.addEventListener("click", () => save("language", link.lang));
}

// Theme

const root = document.documentElement;
const themeButton = document.querySelector(".theme");
const systemDark = matchMedia("(prefers-color-scheme: dark)");
const systemTheme = () => (systemDark.matches ? "dark" : "light");
const currentTheme = () => root.dataset.theme || systemTheme();

function showTheme() {
  const dark = currentTheme() === "dark";
  themeButton.classList.toggle("dark-now", dark);
  themeButton.ariaLabel = themeButton.title = dark ? themeButton.dataset.toLight : themeButton.dataset.toDark;
}

themeButton.addEventListener("click", () => {
  const theme = currentTheme() === "dark" ? "light" : "dark";
  // Choosing what the system uses anyway goes back to following it.
  if (theme === systemTheme()) {
    delete root.dataset.theme;
    save("theme", null);
  } else {
    root.dataset.theme = theme;
    save("theme", theme);
  }
  showTheme();
});
systemDark.addEventListener("change", showTheme);
themeButton.hidden = false;
showTheme();

// Animation

const demo = document.querySelector(".demo");
const captions = demo.querySelectorAll(".caption span");
const playButton = demo.querySelector(".play");
const rows = [...demo.querySelectorAll(".row")];
const keys = Object.fromEntries([...demo.querySelectorAll(".key")].map((key) => [key.dataset.key, key]));
const windows = [...demo.querySelectorAll(".window")].map((element) => {
  const copy = element.cloneNode(true);
  copy.classList.add("copy");
  copy.ariaHidden = "true";
  return { element, copy, title: element.querySelector(".bar").textContent.trim() };
});
demo.querySelector(".windows").append(...windows.map((window) => window.copy));

// order: windows from front to back. rising: the window that is coming to the front, or null.
const state = { order: [0, 1, 2], rising: null, selected: 1, open: true, option: true, shift: false, tab: false, showShift: true, caption: "next", playing: false };

function update(changes) {
  Object.assign(state, changes);
  const front = state.rising ?? state.order[0];
  windows.forEach(({ element, copy }, index) => {
    const shown = index === state.rising || index === state.order[0];
    for (const layer of [element, copy]) {
      layer.classList.toggle("front", index === front);
      layer.classList.toggle("rising", index === state.rising);
    }
    element.classList.toggle("covered", shown);
    copy.classList.toggle("shown", shown);
    element.style.zIndex = 3 - state.order.indexOf(index);
  });
  state.order.forEach((index, row) => { rows[row].firstElementChild.textContent = windows[index].title; });
  demo.style.setProperty("--selected-row", state.selected);
  demo.classList.toggle("open", state.open);
  demo.classList.toggle("no-shift", !state.showShift);
  for (const [name, key] of Object.entries(keys)) key.classList.toggle("pressed", state[name]);
  for (const caption of captions) caption.classList.toggle("on", caption.dataset.caption === state.caption);
  playButton.textContent = state.playing ? playButton.dataset.pause : playButton.dataset.play;
}

// Once a window has risen, make it the first in the list.
function settle() {
  if (state.rising === null) return;
  update({ order: [state.rising, ...state.order.filter((index) => index !== state.rising)], rising: null });
}

// Each step makes its changes, then waits for the given milliseconds. A caption comes before its key.
const steps = [
  [1500, () => ({ option: false, shift: false, tab: false, showShift: false, open: false, selected: 1, caption: "idle" })],
  [1100, () => ({ option: true, caption: "hold" })],
  [800, () => ({ caption: "next" })],
  [320, () => ({ tab: true, open: true })],
  [1100, () => ({ tab: false })],
  [320, () => ({ tab: true, selected: 2 })],
  [750, () => ({ tab: false })],
  [320, () => ({ tab: true, selected: 3 })],
  [1000, () => ({ tab: false })],
  [1200, () => ({ showShift: true, caption: "back" })],
  [450, () => ({ shift: true })],
  [320, () => ({ tab: true, selected: 2 })],
  [800, () => ({ tab: false })],
  [350, () => ({ shift: false })],
  [700, () => ({ showShift: false })],
  [1000, () => ({ caption: "release" })],
  [2650, () => ({ option: false, open: false, rising: state.order[2] })],
];
let timer;

function play(step = 0) {
  clearTimeout(timer);
  settle();
  const [wait, changes] = steps[step];
  update({ playing: true, ...changes() });
  timer = setTimeout(play, wait, (step + 1) % steps.length);
}

function pause(changes) {
  clearTimeout(timer);
  settle();
  update({ playing: false, showShift: true, ...changes });
}

const still = () => pause({ open: true, option: true, shift: false, tab: false, caption: "next" });

function press(back) {
  const start = state.open ? state.selected : 0;
  const selected = (start + (back ? rows.length - 1 : 1)) % rows.length;
  pause({ open: true, option: true, tab: true, shift: back, selected, caption: back ? "back" : "next" });
  timer = setTimeout(update, 220, { tab: false, shift: false });
}

function release(row) {
  // The last two rows stand for windows on another screen, which are not drawn here.
  const drawn = row < windows.length;
  const rising = drawn && row > 0 ? state.order[row] : null;
  pause({ open: false, option: false, shift: false, tab: false, rising, caption: drawn ? "release" : "elsewhere" });
  timer = setTimeout(settle, 850);
}

keys.tab.addEventListener("click", () => press(false));
keys.shift.addEventListener("click", () => press(true));
keys.option.addEventListener("click", () => { if (state.open) release(state.selected); });
rows.forEach((row, index) => row.addEventListener("click", () => release(index)));
playButton.addEventListener("click", () => (state.playing ? still() : play()));
playButton.hidden = false;

const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
const start = () => (reducedMotion.matches ? still() : play());
reducedMotion.addEventListener("change", start);
start();
