const legalLanguageButtons = document.querySelectorAll('[data-lang]');
const legalPanels = document.querySelectorAll('[data-language-panel]');

function setLegalLanguage(next, updateUrl = true) {
  const language = next === 'es' ? 'es' : 'en';
  document.documentElement.lang = language;
  legalPanels.forEach((panel) => {
    panel.hidden = panel.dataset.languagePanel !== language;
  });
  legalLanguageButtons.forEach((button) => {
    button.setAttribute('aria-pressed', String(button.dataset.lang === language));
  });
  document.querySelectorAll('[data-copy-en]').forEach((node) => {
    node.textContent = language === 'es' ? node.dataset.copyEs : node.dataset.copyEn;
  });
  document.querySelectorAll('[data-legal-link]').forEach((link) => {
    const url = new URL(link.getAttribute('href'), window.location.href);
    url.searchParams.set('lang', language);
    link.setAttribute('href', `${url.pathname.split('/').pop()}${url.search}`);
  });
  const title = document.body.dataset.titleEs && language === 'es'
    ? document.body.dataset.titleEs
    : document.body.dataset.titleEn;
  if (title) document.title = title;
  if (updateUrl) {
    const url = new URL(window.location.href);
    url.searchParams.set('lang', language);
    history.replaceState(null, '', url);
  }
  try { localStorage.setItem('mo6ki-language', language); } catch {}
}

legalLanguageButtons.forEach((button) => {
  button.addEventListener('click', () => setLegalLanguage(button.dataset.lang));
});

let savedLanguage = 'en';
try { savedLanguage = localStorage.getItem('mo6ki-language') || 'en'; } catch {}
setLegalLanguage(new URLSearchParams(window.location.search).get('lang') || savedLanguage, false);
document.querySelectorAll('[data-year]').forEach((node) => {
  node.textContent = new Date().getFullYear();
});
