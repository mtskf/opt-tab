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
