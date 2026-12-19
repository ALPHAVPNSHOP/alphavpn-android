(() => {
  const app = document.getElementById('app');
  const ring = document.getElementById('ring');
  const tagText = document.getElementById('tagText');
  const action = document.getElementById('action');
  const sub = document.getElementById('sub');
  const trafficText = document.getElementById('trafficText');
  const trafficBar = document.getElementById('trafficBar');
  const toast = document.getElementById('toast');

  let status = 'off';
  let used = 3.2;
  const total = 10;
  let timer = null;

  const say = text => {
    toast.textContent = text;
    toast.classList.add('show');
    clearTimeout(say.t);
    say.t = setTimeout(() => toast.classList.remove('show'), 2200);
  };

  function paint() {
    app.classList.toggle('on', status === 'on');
    app.classList.toggle('busy', status === 'connecting');
    trafficText.textContent = `${used.toFixed(1).replace('.', ',')} ГБ из ${total} ГБ`;
    trafficBar.style.width = Math.min(100, (used / total) * 100) + '%';

    if (status === 'on') {
      tagText.textContent = 'Защищено';
      action.textContent = 'Отключить';
      sub.textContent = 'амстердам · 42 мс';
    } else if (status === 'connecting') {
      tagText.textContent = 'Подключение';
      action.textContent = 'Подождите';
      sub.textContent = 'проверка туннеля';
    } else {
      tagText.textContent = 'Не защищено';
      action.textContent = 'Подключить';
      sub.textContent = 'бесплатная';
    }
  }

  ring.addEventListener('click', () => {
    if (status === 'onnecting') return;
    if (status === 'on') {
      clearInterval(timer);
      status = 'off';
      paint();
      say('VPN отключён');
      return;
    }
    status = 'connecting';
    paint();
    setTimeout(() => {
      status = 'on';
      paint();
      say('Защищено · Амстердам · 42 мс');
      timer = setInterval(() => {
        used = Math.min(total, used + 0.01);
        paint();
      }, 2000);
    }, 1500);
  });

  // навигация
  function openScreen(id) {
    document.querySelectorAll('nav button').forEach(b => b.classList.toggle('on', b.dataset.go === id));
    document.querySelectorAll('.screen').forEach(s => s.classList.toggle('active', s.id === id));
    history.replaceState(null, '', '#' + id);
  }
  document.querySelectorAll('nav button').forEach(b =>
    b.addEventListener('click', () => openScreen(b.dataset.go)),
  );
  document.getElementById('toQuests').addEventListener('click', () => openScreen('v-quests'));
  if (location.hash.length > 1) openScreen(location.hash.slice(1));

  // сегменты
  document.querySelectorAll('.seg button').forEach(b =>
    b.addEventListener('click', () => {
      document.querySelectorAll('.seg button').forEach(x => x.classList.toggle('on', x === b));
    }),
  );

  // список серверов
  const servers = [
    ['NL', 'Нидерланды', 'Амстердам', 457],
    ['DE', 'Германия', 'Франкфурт', 421],
    ['FI', 'Финляндия', 'Хельсинки', 398],
    ['TR', 'Турция', 'Стамбул', 312],
    ['SG', 'Сингапур', 'Сингапур', 184],
    ['US', 'США', 'Нью-Йорк', 268],
  ];
  const list = document.getElementById('srvList');
  list.innerHTML = servers
    .map(
      ([code, name, city, mbps]) => `
      <button class="row">
        <span class="flag">${code}</span>
        <span class="grow"><b>${name}</b><small>${city}</small></span>
        <span class="mbps">${mbps}<small> MBPS</small></span>
      </button>`,
    )
    .join('');

  document.getElementById('srvSearch').addEventListener('input', e => {
    const q = e.target.value.trim().toLowerCase();
    [...list.children].forEach(row => {
      row.style.display = row.textContent.toLowerCase().includes(q) ? '' : 'none';
    });
  });

  // тема
  const swTheme = document.getElementById('swTheme');
  function applyTheme(theme) {
    const next = theme === 'light' ? 'light' : 'dark';
    app.dataset.theme = next;
    swTheme.classList.toggle('on', next === 'dark');
    swTheme.setAttribute('aria-checked', String(next === 'dark'));
    try {
      localStorage.setItem('alphavpn_theme4', next);
    } catch (e) {}
  }
  swTheme.addEventListener('click', () => applyTheme(app.dataset.theme === 'dark' ? 'light' : 'dark'));
  const requested = new URLSearchParams(location.search).get('theme');
  let saved = requested;
  if (!saved) {
    try {
      saved = localStorage.getItem('alphavpn_theme4') || 'dark';
    } catch (e) {
      saved = 'dark';
    }
  }
  applyTheme(saved);

  // ручки
  const tap = (id, text) => {
    const el = document.getElementById(id);
    if (el) el.addEventListener('click', () => say(text));
  };
  tap('watchAd', 'Запрос ролика Start.io…');
  tap('inviteFriend', 'Ссылка скопирована: alphavpn://ref?code=ALPHA7');
  tap('rateApp2', 'Откроется Google Play');
  tap('buyUnlimited', 'Откроется оплата подписки');
  tap('boost', 'Лимит резервного доступа увеличен');
  tap('allPlatforms', 'Android, iOS, Windows, macOS');
  tap('splitTunnel', '3 приложения в обход VPN');
  tap('supportRow', 'Чат поддержки');
  tap('bugRow', 'Форма отправки логов');
  tap('privacyRow', 'Политика конфиденциальности');
  tap('qrBtn', 'QR-код для быстрой настройки');
  tap('serverRow', 'Открыт список серверов');
  document.getElementById('serverRow').addEventListener('click', () => openScreen('v-servers'));
  document.getElementById('rowAdvanced').addEventListener('click', () => openScreen('v-settings'));
  tap('rowAuto', 'Выбран ближайший узел: Амстердам');

  const swKill = document.getElementById('swKill');
  swKill.addEventListener('click', () => {
    const on = swKill.classList.toggle('on');
    swKill.setAttribute('aria-checked', String(on));
    say(on ? 'Kill Switch включён' : 'Kill Switch выключен');
  });

  // предпросмотр состояния: ?state=on
  if (new URLSearchParams(location.search).get('state') === 'on') {
    status = 'on';
    used = 4.6;
  }
  paint();
})();
