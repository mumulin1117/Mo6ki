const panels = document.querySelectorAll('[data-language-panel]');
const description = document.querySelector('meta[name="description"]');
const englishDescription = description.content;

setupLanguage(language => {
  const spanish = language === 'es';
  panels.forEach(panel => {
    panel.hidden = panel.dataset.languagePanel !== language;
  });
  document.querySelectorAll('[data-copy-en]').forEach(node => {
    node.textContent = spanish ? node.dataset.copyEs : node.dataset.copyEn;
  });
  document.querySelector('.legal-nav').setAttribute('aria-label', spanish ? 'Navegación del sitio' : 'Site navigation');
  document.title = spanish ? document.body.dataset.titleEs : document.body.dataset.titleEn;
  description.content = spanish ? description.dataset.descriptionEs : englishDescription;
});

document.querySelector('[data-year]').textContent = new Date().getFullYear();
