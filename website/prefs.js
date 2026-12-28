// Runs in the head, before the page is drawn, so that a saved choice does not flash.
try {
  const theme = localStorage.getItem("theme");
  if (theme) document.documentElement.dataset.theme = theme;

  // English pages name their Japanese page in data-japanese. Send Japanese readers there, unless they
  // chose a language.
  // Without storage the choice could not be kept, and the reader could never get back to English.
  const language = localStorage.getItem("language") || navigator.language.slice(0, 2);
  const { japanese } = document.currentScript.dataset;
  if (japanese && language === "ja") location.replace(japanese);
} catch {
  // Storage is blocked: follow the system and stay on this page.
}
