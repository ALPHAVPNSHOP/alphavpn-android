(() => {
  const app = document.getElementById('app');
  const pill = document.getElementById('statusPill');
  const pillText = document.getElementById('statusText');
  const timerEl = document.getElementById('timer');
  const connectBtn = document.getElementById('connect');
  const connectLabel = document.getElementById('connectLabel');
  const speedEl = document.getElementById('speed');
  const toast = document.getElementById('toast');

  let status = 'off';
  let seconds = 0;
  let down = 0;
  let up = 0;
  let tick = null;
  let connTimer = null;

  const say = text => {
    toast.textContent = text;
    toast.classList.add('show');
    clearTimeout(say.t);
    say.t = setTimeout(() => toast.classList.remove('show'), 2500);
  };

  const fmt = s =>
    [Math.floor(s / 3600), Math.floor(s / 60) % 60, s % 60]
      .map(v => String(v).padStart(2, '0'))
      .join(':');

  function paint() {
    app.classList.toggle('on', status === 'on');
    pill.className = 'status-pill' + (status === 'on' ? ' on' : status === 'connecting' ? ' busy' : '');
    pillText.textContent =
      status === 'on' ? 'Защищено' : status === 'connecting' ? 'Подключение…' : 'Не подключено';
    connectLabel.textContent =
      status === 'on' ? 'Отключить' : status === 'connecting' ? 'Подождите' : 'Подключить';
    timerEl.textContent = fmt(seconds);
    document.getElementById('down').textContent = down.toFixed(1) + ' МБ';
    document.getElementById('up').textContent = up.toFixed(1) + ' МБ';
  }

  function toggleConnection() {
    if (status === 'on') {
      clearInterval(tick);
      status = 'off';
      seconds = 0;
      down = 0;
      up = 0;
      speedEl.textContent = '0 КБ/с';
      paint();
      say('VPN отключён');
      return;
    }
    if (status === 'connecting') return;
    status = 'connecting';
    paint();
    say('Подключаемся к ' + document.getElementById('sName').textContent + '…');
    clearTimeout(connTimer);
    connTimer = setTimeout(() => {
      status = 'on';
      paint();
      say('Готово · 42 мс');
      tick = setInterval(() => {
        seconds++;
        down += 0.1 + Math.random() * 0.22;
        up += 0.02 + Math.random() * 0.06;
        paint();
      }, 1000);
    }, 1800);
  }

  // график
  const line = document.getElementById('line');
  const area = document.getElementById('area');
  const series = Array.from({ length: 40 }, (_, i) => 6 + Math.sin(i / 3) * 4 + Math.random() * 3);

  function draw(level) {
    if (level !== undefined) {
      series.push(level);
      series.shift();
    }
    const W = 400;
    const H = 88;
    const step = W / (series.length - 1);
    const pts = series.map((v, i) => [i * step, H - 10 - Math.min(v, 60) * 1.05]);
    const d = pts.map((p, i) => (i ? 'L' : 'M') + p[0].toFixed(1) + ' ' + p[1].toFixed(1)).join(' ');
    line.setAttribute('d', d);
    area.setAttribute('d', d + ` L${W} ${H} L0 ${H} Z`);
  }
  draw(6);

  setInterval(() => {
    const base = status === 'on' ? 14 + Math.random() * 30 : 3 + Math.random() * 4;
    draw(base);
    if (status === 'on') speedEl.textContent = (base * 4).toFixed(0) + ' КБ/с';
  }, 900);

  // тема
  const seg = document.getElementById('themeSeg');
  const themeName = document.getElementById('themeName');

  function applyTheme(theme) {
    const next = theme === 'light' ? 'light' : 'dark';
    app.dataset.theme = next;
    themeName.textContent = next === 'light' ? 'Светлая' : 'Тёмная';
    [...seg.children].forEach(b => b.classList.toggle('on', b.dataset.t === next));
    document
      .querySelector('meta[name="theme-color"]')
      .setAttribute('content', next === 'light' ? '#f6f7fb' : '#0f1115');
    try {
      localStorage.setItem('alphavpn_theme2', next);
    } catch (e) {}
  }

  const requested = new URLSearchParams(location.search).get('theme');
  let saved = 'dark';
  try {
    saved = requested || localStorage.getItem('alphavpn_theme2') || 'dark';
  } catch (e) {
    saved = requested || 'dark';
  }
  applyTheme(saved);

  document.getElementById('themeToggle').addEventListener('click', () =>
    applyTheme(app.dataset.theme === 'dark' ? 'light' : 'dark'),
  );
  seg.addEventListener('click', e => {
    const b = e.target.closest('[data-t]');
    if (b) applyTheme(b.dataset.t);
  });

  // серверы
  const servers = [
    { code: 'NL', name: 'Амстердам', sub: 'Нидерланды', ping: '42 мс', fav: true },
    { code: 'DE', name: 'Франкфурт', sub: 'Германия', ping: '58 мс', fav: false },
    { code: 'FI', name: 'Хельсинки', sub: 'Финляндия', ping: '71 мс', fav: false },
    { code: 'TR', name: 'Стамбул', sub: 'Турция', ping: '96 мс', fav: false },
    { code: 'SG', name: 'Сингапур', sub: 'Сингапур', ping: '184 мс', fav: false },
  ];

  const list = document.getElementById('srvList');
  list.innerHTML = servers
    .map(
      (s, i) => `
    <div class="srv${i === 0 ? ' picked' : ''}" data-i="${i}">
      <span class="flag">${s.code}</span>
      <span class="grow">
        <span class="s-name">${s.name}</span>
        <span class="s-sub">${s.sub} · ${s.ping}</span>
      </span>
      <svg class="star${s.fav ? ' on' : ''}" data-star="${i}" viewBox="0 0 24 24"><path d="M12 4l2.4 5 5.6.8-4 3.9.9 5.5-4.9-2.6-4.9 2.6.9-5.5-4-3.9 5.6-.8z"/></svg>
    </div>`,
    )
    .join('');

  list.addEventListener('click', e => {
    const star = e.target.closest('[data-star]');
    if (star) {
      star.classList.toggle('on');
      return;
    }
    const card = e.target.closest('[data-i]');
    if (!card) return;
    const s = servers[+card.dataset.i];
    document.querySelectorAll('.srv').forEach(el => el.classList.toggle('picked', el === card));
    document.getElementById('flag').textContent = s.code;
    document.getElementById('sName').textContent = s.name;
    document.getElementById('sSub').textContent = s.sub + ' · ' + s.ping;
    say('Выбран ' + s.name);
  });

  document.querySelector('.srv.auto').addEventListener('click', () => {
    document.querySelectorAll('.srv').forEach(el => el.classList.toggle('picked', el.classList.contains('auto')));
    document.getElementById('flag').textContent = '★';
    document.getElementById('sName').textContent = 'Автоматически';
    document.getElementById('sSub').textContent = 'ближайший узел · 42 мс';
    say('Включён автовыбор узла');
  });

  document.getElementById('promoWatch').addEventListener('click', () => {
    say('Запрос ролика Start.io…');
    setTimeout(() => say('Награда начислена: +1 день'), 2200);
  });

  document.getElementById('pingAll').addEventListener('click', () => {
    say('Проверяем узлы…');
    setTimeout(() => say('Лучший узел: Амстердам · 42 мс'), 1500);
  });

  document.getElementById('serverCard').addEventListener('click', () => {
    document.querySelector('nav button[data-go="v-servers"]').click();
  });

  connectBtn.addEventListener('click', toggleConnection);
  document.getElementById('watch').addEventListener('click', () => {
    say('Запрос ролика Start.io…');
    setTimeout(() => say('Награда начислена: +1 день'), 2200);
  });
  document.getElementById('invite').addEventListener('click', () =>
    say('Ссылка скопирована: alphavpn://ref?code=ALPHA7'),
  );
  document.getElementById('q-split').addEventListener('click', () => say('3 приложения в обход VPN'));
  document.getElementById('q-support').addEventListener('click', () => say('Чат поддержки откроется в приложении'));

  function openScreen(id) {
    document.querySelectorAll('nav button').forEach(x => x.classList.toggle('on', x.dataset.go === id));
    document.querySelectorAll('.screen').forEach(s => s.classList.toggle('active', s.id === id));
  }

  document.querySelectorAll('nav button').forEach(b =>
    b.addEventListener('click', () => {
      openScreen(b.dataset.go);
      history.replaceState(null, '', '#' + b.dataset.go);
    }),
  );

  if (location.hash.length > 1) {
    openScreen(location.hash.slice(1));
  }

  const swAuto = document.getElementById('swAuto');
  swAuto.addEventListener('click', () => {
    const on = swAuto.classList.toggle('on');
    swAuto.setAttribute('aria-checked', String(on));
    say(on ? 'Автоподключение включено' : 'Автоподключение выключено');
  });

  paint();
})();
