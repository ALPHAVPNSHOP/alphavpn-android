(() => {
  const phone = document.getElementById('phone');
  const stateText = document.getElementById('stateText');
  const timerEl = document.getElementById('timer');
  const led = document.getElementById('led');
  const ledText = document.getElementById('ledText');
  const nodeName = document.getElementById('nodeName');
  const toast = document.getElementById('toast');
  const speedEl = document.getElementById('speed');

  let status = 'off';
  let seconds = 0;
  let downMb = 0;
  let upMb = 0;
  let tick = null;
  let connTimer = null;

  const ticks = document.getElementById('ticks');
  for (let i = 0; i < 60; i++) {
    const a = (i / 60) * Math.PI * 2;
    const r1 = 132;
    const r2 = i % 5 === 0 ? 126 : 129;
    const l = document.createElementNS('http://www.w3.org/2000/svg', 'line');
    l.setAttribute('x1', 143 + Math.cos(a) * r1);
    l.setAttribute('y1', 143 + Math.sin(a) * r1);
    l.setAttribute('x2', 143 + Math.cos(a) * r2);
    l.setAttribute('y2', 143 + Math.sin(a) * r2);
    l.style.stroke = i % 5 === 0 ? 'var(--tick-strong)' : 'var(--tick)';
    l.setAttribute('stroke-width', '1.4');
    ticks.appendChild(l);
  }

  const say = text => {
    toast.textContent = text;
    toast.classList.add('show');
    clearTimeout(say.t);
    say.t = setTimeout(() => toast.classList.remove('show'), 2600);
  };

  const fmt = s =>
    [Math.floor(s / 3600), Math.floor(s / 60) % 60, s % 60]
      .map(v => String(v).padStart(2, '0'))
      .join(':');

  function paint() {
    phone.classList.toggle('on', status === 'on');
    phone.classList.toggle('busy', status === 'connecting');
    stateText.textContent =
      status === 'on' ? 'ЗАЩИЩЕНО' : status === 'connecting' ? 'ПОДКЛЮЧЕНИЕ' : 'НЕ ПОДКЛЮЧЕНО';
    led.className = 'led' + (status === 'on' ? ' on' : status === 'connecting' ? ' warn' : '');
    ledText.textContent = status === 'on' ? 'ONLINE' : status === 'connecting' ? 'SYNC' : 'OFFLINE';
    timerEl.textContent = fmt(seconds);
    document.getElementById('down').innerHTML = downMb.toFixed(1) + '<small>МБ</small>';
    document.getElementById('up').innerHTML = upMb.toFixed(1) + '<small>МБ</small>';
    const exit = document.getElementById('exitChip');
    exit.textContent = status === 'on' ? 'IP скрыт' : 'IP виден';
    exit.classList.toggle('ok', status === 'on');
  }

  function connect() {
    if (status === 'on') {
      clearInterval(tick);
      status = 'off';
      seconds = 0;
      downMb = 0;
      upMb = 0;
      speedEl.textContent = '0.0 КБ/с';
      say('VPN отключён');
      paint();
      return;
    }
    if (status === 'connecting') return;
    status = 'connecting';
    paint();
    say('Рукопожатие с узлом ' + nodeName.textContent + '…');
    clearTimeout(connTimer);
    connTimer = setTimeout(() => {
      status = 'on';
      paint();
      say('Туннель поднят · 42 мс');
      tick = setInterval(() => {
        seconds++;
        downMb += 0.11 + Math.random() * 0.25;
        upMb += 0.03 + Math.random() * 0.07;
        paint();
      }, 1000);
    }, 2200);
  }

  const line = document.getElementById('line');
  const area = document.getElementById('area');
  const series = Array.from({ length: 48 }, (_, i) => 8 + Math.sin(i / 3.2) * 6 + Math.random() * 4);

  function draw(level) {
    if (level !== undefined) {
      series.push(level);
      series.shift();
    }
    const W = 400;
    const H = 104;
    const step = W / (series.length - 1);
    const pts = series.map((v, i) => [i * step, H - 14 - Math.min(v, 72) * 1.15]);
    const d = pts
      .map((p, i) => (i ? 'L' : 'M') + p[0].toFixed(1) + ' ' + p[1].toFixed(1))
      .join(' ');
    line.setAttribute('d', d);
    area.setAttribute('d', d + ` L${W} ${H} L0 ${H} Z`);
  }
  draw(8);

  setInterval(() => {
    const base = status === 'on' ? 18 + Math.random() * 40 : 3 + Math.random() * 5;
    draw(base);
    if (status === 'on') speedEl.textContent = (base * 4.2).toFixed(1) + ' КБ/с';
  }, 900);

  const servers = [
    { n: 'Амстердам-1', c: 'NL · 42 мс', l: 4, best: true },
    { n: 'Франкфурт-2', c: 'DE · 58 мс', l: 3 },
    { n: 'Хельсинки-1', c: 'FI · 71 мс', l: 3 },
    { n: 'Стамбул-3', c: 'TR · 96 мс', l: 2 },
    { n: 'Сингапур-1', c: 'SG · 184 мс', l: 1 },
  ];

  document.getElementById('srvList').innerHTML = servers
    .map(
      (s, i) => `
    <div class="card" data-srv="${i}" style="cursor:pointer">
      <div class="row">
        <div class="grow">
          <div class="name">${s.n} ${s.best ? '<span class="tag best">быстрый</span>' : ''}</div>
          <div class="sub">${s.c}</div>
        </div>
        <div class="bars" data-l="${s.l}"><i></i><i></i><i></i><i></i></div>
        <div class="ping">${s.c.split('· ')[1]}</div>
      </div>
    </div>`,
    )
    .join('');

  document.getElementById('srvList').addEventListener('click', e => {
    const card = e.target.closest('[data-srv]');
    if (!card) return;
    const s = servers[+card.dataset.srv];
    nodeName.textContent = s.n;
    document.getElementById('pingChip').textContent = s.c.split('· ')[1];
    say('Выбран ' + s.n);
  });

  document.getElementById('connect').addEventListener('click', connect);

  document.getElementById('watch').addEventListener('click', () => {
    say('Запрос ролика Start.io…');
    setTimeout(() => say('Награда начислена: +1 день'), 2400);
  });

  document.getElementById('q-ping').addEventListener('click', () => {
    say('Проба узлов…');
    setTimeout(() => say('Все 5 узлов отвечают · лучший 42 мс'), 1500);
  });
  document.getElementById('q-split').addEventListener('click', () => {
    document.querySelector('nav button[data-go="s-account"]').click();
    say('Раздельное туннелирование: 3 приложения');
  });
  document.getElementById('q-support').addEventListener('click', () => say('Чат поддержки откроется внутри приложения'));

  document.getElementById('invite').addEventListener('click', () =>
    say('Ссылка скопирована: alphavpn://ref?code=ALPHA7'),
  );

  document.querySelectorAll('nav button').forEach(b =>
    b.addEventListener('click', () => {
      document.querySelectorAll('nav button').forEach(x => x.classList.toggle('on', x === b));
      document
        .querySelectorAll('.screen')
        .forEach(s => s.classList.toggle('active', s.id === b.dataset.go));
    }),
  );


  const THEMES = [
    { id: 'cyan', name: 'Циан', a: '#00e5ff', b: '#a8ff3e' },
    { id: 'magenta', name: 'Магента', a: '#ff2e88', b: '#00e5ff' },
    { id: 'lime', name: 'Кислота', a: '#b6ff2e', b: '#00e5ff' },
    { id: 'amethyst', name: 'Аметист', a: '#9d7bff', b: '#4ff0c0' },
    { id: 'orange', name: 'Закат', a: '#ff8a2b', b: '#6ee7ff' },
    { id: 'emerald', name: 'Изумруд', a: '#2effb0', b: '#9d7bff' },
    { id: 'steel', name: 'Сталь', a: '#c3d3e3', b: '#4ff0c0' },
    { id: 'light', name: 'Светлая', a: '#eef2f7', b: '#0091c2' },
  ];

  const swatches = document.getElementById('swatches');
  const themeName = document.getElementById('themeName');

  function applyTheme(id) {
    const theme = THEMES.find(t => t.id === id) || THEMES[0];
    phone.dataset.theme = theme.id;
    themeName.textContent = theme.name;
    [...swatches.children].forEach(el => el.classList.toggle('on', el.dataset.t === theme.id));
    try {
      localStorage.setItem('alphavpn_theme', theme.id);
    } catch (e) {}
  }

  swatches.innerHTML = THEMES.map(
    t => `<button class="sw" data-t="${t.id}" style="--sw-a:${t.a};--sw-b:${t.b}" aria-label="${t.name}"></button>`,
  ).join('');
  swatches.addEventListener('click', e => {
    const dot = e.target.closest('[data-t]');
    if (dot) applyTheme(dot.dataset.t);
  });

  // ?theme=light — быстрый просмотр палитры без переключения руками
  const requested = new URLSearchParams(location.search).get('theme');
  let savedTheme = 'cyan';
  try {
    savedTheme = requested || localStorage.getItem('alphavpn_theme') || 'cyan';
  } catch (e) {
    savedTheme = requested || 'cyan';
  }
  applyTheme(savedTheme);

  nodeName.textContent = 'Амстердам-1';
  document.getElementById('pingChip').textContent = '42 мс';
  paint();
})();
