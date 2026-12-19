(() => {
  const app = document.getElementById('app');
  const stateText = document.getElementById('stateText');
  const stateRow = document.getElementById('stateRow');
  const heroTitle = document.getElementById('heroTitle');
  const heroTime = document.getElementById('heroTime');
  const dial = document.getElementById('dial');
  const trafficText = document.getElementById('trafficText');
  const trafficBar = document.getElementById('trafficBar');
  const toast = document.getElementById('toast');

  let status = 'off';
  let seconds = 0;
  let usedGb = 1.84;
  const totalGb = 3;
  let tick = null;
  let connTimer = null;

  const say = text => {
    toast.textContent = text;
    toast.classList.add('show');
    clearTimeout(say.t);
    say.t = setTimeout(() => toast.classList.remove('show'), 2200);
  };

  const clock = s =>
    [Math.floor(s / 3600), Math.floor(s / 60) % 60, s % 60]
      .map(v => String(v).padStart(2, '0'))
      .join(':');

  function paintTraffic() {
    trafficText.textContent = `${usedGb.toFixed(2).replace('.', ',')} ГБ из ${totalGb} ГБ`;
    trafficBar.style.width = Math.min(100, (usedGb / totalGb) * 100).toFixed(1) + '%';
  }

  function paint() {
    app.classList.toggle('on', status === 'on');
    app.classList.toggle('busy', status === 'connecting');
    stateRow.classList.toggle('on', status === 'on');
    stateText.textContent =
      status === 'on' ? 'Защищено' : status === 'connecting' ? 'Подключение…' : 'Не подключено';
    heroTitle.textContent =
      status === 'on' ? 'Отключиться' : status === 'connecting' ? 'Подождите' : 'Подключиться';
    heroTime.textContent = clock(seconds);
    paintTraffic();
  }

  function toggle() {
    if (status === 'on') {
      clearInterval(tick);
      status = 'off';
      seconds = 0;
      paint();
      say('VPN отключён');
      return;
    }
    if (status === 'connecting') return;
    status = 'connecting';
    paint();
    clearTimeout(connTimer);
    connTimer = setTimeout(() => {
      status = 'on';
      paint();
      say('Готово · Амстердам · 42 мс');
      tick = setInterval(() => {
        seconds++;
        usedGb = Math.min(totalGb, usedGb + 0.004);
        paint();
      }, 1000);
    }, 1700);
  }

  dial.addEventListener('click', toggle);

  // навигация
  function openScreen(id) {
    document.querySelectorAll('nav button').forEach(b => b.classList.toggle('on', b.dataset.go === id));
    document.querySelectorAll('.screen').forEach(s => s.classList.toggle('active', s.id === id));
    history.replaceState(null, '', '#' + id);
  }
  document.querySelectorAll('nav button').forEach(b =>
    b.addEventListener('click', () => openScreen(b.dataset.go)),
  );
  document.getElementById('openQuests').addEventListener('click', () => openScreen('v-quests'));
  document.getElementById('questsBack').addEventListener('click', () => openScreen('v-vpn'));
  if (location.hash.length > 1) openScreen(location.hash.slice(1));

  // тема
  const swTheme = document.getElementById('swTheme');
  function applyTheme(theme) {
    const next = theme === 'dark' ? 'dark' : 'light';
    app.dataset.theme = next;
    swTheme.classList.toggle('on', next === 'dark');
    swTheme.setAttribute('aria-checked', String(next === 'dark'));
    document.querySelector('meta[name="theme-color"]').setAttribute('content', next === 'dark' ? '#0f1113' : '#ffffff');
    try {
      localStorage.setItem('alphavpn_theme3', next);
    } catch (e) {}
  }
  swTheme.addEventListener('click', () => applyTheme(app.dataset.theme === 'dark' ? 'light' : 'dark'));

  const requested = new URLSearchParams(location.search).get('theme');
  let saved = 'light';
  try {
    saved = requested || localStorage.getItem('alphavpn_theme3') || 'light';
  } catch (e) {
    saved = requested || 'light';
  }
  applyTheme(saved);

  // тарифы
  const cta = document.getElementById('cta');
  document.querySelectorAll('.plan').forEach(p =>
    p.addEventListener('click', () => {
      document.querySelectorAll('.plan').forEach(x => x.classList.toggle('on', x === p));
      cta.textContent =
        p.dataset.plan === 'year' ? 'Подключить за 1590 ₽ в год' : 'Подключить за 299 ₽ в месяц';
    }),
  );
  cta.addEventListener('click', () => say('Откроется оплата'));

  // реферал
  document.getElementById('enterPromo').addEventListener('click', () => say('Поле промокода'));
  document.getElementById('sharePromo').addEventListener('click', () => say('Ссылка скопирована: alphavpn://ref?code=ALPHA7'));
  document.getElementById('howItWorks').addEventListener('click', () => say('Друг вводит ваш код — вы получаете 3 дня'));

  // квесты
  document.getElementById('watchAd').addEventListener('click', () => {
    say('Запрос ролика Start.io…');
    setTimeout(() => say('Награда начислена: +1 день'), 2000);
  });

  // настройки
  const swAuto = document.getElementById('swAuto');
  swAuto.addEventListener('click', () => {
    const on = swAuto.classList.toggle('on');
    swAuto.setAttribute('aria-checked', String(on));
    say(on ? 'Автоподключение включено' : 'Автоподключение выключено');
  });
  document.getElementById('rateApp').addEventListener('click', () => say('Откроется Google Play'));
  document.getElementById('support').addEventListener('click', () => say('Чат поддержки'));
  document.getElementById('community').addEventListener('click', () => say('Канал проекта'));
  document.getElementById('privacy').addEventListener('click', () => say('Политика конфиденциальности'));

  document.getElementById('rowAdvanced').addEventListener('click', () => openScreen('v-plans'));
  document.getElementById('rowAuto').addEventListener('click', () => say('Выбран ближайший сервер: Амстердам'));

  // быстрый просмотр состояния по ссылке: ?state=on
  if (new URLSearchParams(location.search).get('state') === 'on') {
    status = 'on';
    seconds = 754;
    usedGb = 2.12;
  }
  paint();
})();
