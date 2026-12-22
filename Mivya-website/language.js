// 首页和文档页共用语言选择。链接自带语言参数，直接打开本地文件时也能跨页保留选择。
function setupLanguage(render) {
  const buttons = document.querySelectorAll('[data-lang]');
  const sectionPrefix = /^#(en|es)-/;
  const page = new URL(location.href);
  const requested = page.searchParams.get('lang');
  let initial = 'en';
  try {
    // 保留老用户的语言偏好，新选择写入新品牌对应的键。
    const saved = localStorage.getItem('mivya-language') || localStorage.getItem('mo6ki-language');
    if (saved === 'es') initial = 'es';
  } catch {}
  const section = page.hash.match(sectionPrefix);
  if (section) initial = section[1];
  if (requested === 'en' || requested === 'es') initial = requested;

  function setLanguage(language, updateUrl) {
    document.documentElement.lang = language;
    buttons.forEach(button => {
      button.setAttribute('aria-pressed', String(button.dataset.lang === language));
    });
    document.querySelector('.language').setAttribute('aria-label', language === 'es' ? 'Idioma' : 'Language');
    document.querySelectorAll('.brand').forEach(brand => {
      brand.setAttribute('aria-label', language === 'es' ? 'Inicio de Mivya' : 'Mivya home');
    });
    render(language);

    // 只处理站内页面，保留邮件主题、下载链接和当前页的目录锚点。
    document.querySelectorAll('a[data-legal-link]').forEach(link => {
      const url = new URL(link.href);
      url.searchParams.set('lang', language);
      url.hash = url.hash.replace(sectionPrefix, '#' + language + '-');
      link.setAttribute('href', url.pathname.split('/').pop() + url.search + url.hash);
    });

    const url = new URL(location.href);
    const hash = url.hash.replace(sectionPrefix, '#' + language + '-');
    const changedSection = hash !== url.hash;
    if (updateUrl || changedSection) {
      url.searchParams.set('lang', language);
      url.hash = hash;
      try { history.replaceState(null, '', url); } catch {}
    }
    if (changedSection) document.getElementById(hash.slice(1))?.scrollIntoView();
    try { localStorage.setItem('mivya-language', language); } catch {}
  }

  buttons.forEach(button => {
    button.addEventListener('click', () => setLanguage(button.dataset.lang, true));
  });
  setLanguage(initial, false);
}
