(function () {
  var BASE = '/parso-voxglass';
  var PATHS = {
    'en': '/', 'en-GB': '/en-gb/', 'de': '/de/', 'fr': '/fr/', 'es': '/es/',
    'it': '/it/', 'pt-BR': '/pt-br/', 'nl': '/nl/', 'ja': '/ja/',
    'zh-Hans': '/zh-hans/', 'zh-Hant': '/zh-hant/', 'ru': '/ru/', 'pl': '/pl/',
    'he': '/he/', 'fi': '/fi/', 'el': '/el/'
  };
  var AVAILABLE = { 'en': true, 'en-GB': true, 'de': true, 'fr': true, 'es': true, 'it': true, 'pt-BR': true, 'nl': true, 'pl': true, 'fi': true, 'ja': true, 'he': true, 'fa': true, 'zh-Hans': true, 'zh-Hant': true };

  function normalize(tag) {
    if (!tag) return null;
    var value = String(tag).replace('_', '-').toLowerCase();
    if (value === 'en-gb') return 'en-GB';
    if (value.indexOf('zh-hant') === 0 || value === 'zh-tw' || value === 'zh-hk') return 'zh-Hant';
    if (value.indexOf('zh') === 0) return 'zh-Hans';
    if (value.indexOf('pt') === 0) return 'pt-BR';
    if (value.indexOf('de') === 0) return 'de';
    if (value.indexOf('fr') === 0) return 'fr';
    if (value.indexOf('es') === 0) return 'es';
    if (value.indexOf('it') === 0) return 'it';
    if (value.indexOf('nl') === 0) return 'nl';
    if (value.indexOf('ja') === 0) return 'ja';
    if (value.indexOf('ru') === 0) return 'ru';
    if (value.indexOf('pl') === 0) return 'pl';
    if (value.indexOf('he') === 0 || value.indexOf('iw') === 0) return 'he';
    if (value.indexOf('fi') === 0) return 'fi';
    if (value.indexOf('el') === 0) return 'el';
    if (value.indexOf('en') === 0) return 'en';
    return null;
  }

  function storedLanguage() {
    try { return localStorage.getItem('voxglass.lang'); } catch (error) { return null; }
  }

  var path = location.pathname.replace(/\/index\.html$/, '').replace(/\/+$/, '');
  var isRoot = path === BASE || path === BASE + '/index.html';
  var stored = storedLanguage();
  if (isRoot && !stored) {
    var candidates = navigator.languages || [navigator.language || 'en'];
    for (var i = 0; i < candidates.length; i++) {
      var match = normalize(candidates[i]);
      if (match && AVAILABLE[match] && match !== 'en') {
        try { localStorage.setItem('voxglass.lang', match); } catch (error) {}
        location.replace(BASE + PATHS[match]);
        return;
      }
    }
    try { localStorage.setItem('voxglass.lang', 'en'); } catch (error) {}
  }

  document.querySelectorAll('[data-lang]').forEach(function (link) {
    link.addEventListener('click', function () {
      try { localStorage.setItem('voxglass.lang', link.getAttribute('data-lang')); } catch (error) {}
    });
  });

  document.querySelectorAll('.lang-select').forEach(function (select) {
    select.addEventListener('change', function () {
      var option = select.options[select.selectedIndex];
      var language = option ? option.getAttribute('data-lang') : select.getAttribute('data-lang');
      try { localStorage.setItem('voxglass.lang', language); } catch (error) {}
      location.href = select.value;
    });
  });
})();
