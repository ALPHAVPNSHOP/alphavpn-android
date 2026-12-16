part of '../main.dart';

/// Secondary screens: statistics, diagnostics, kill switch, FAQ and the about page.
/// They live in a part file so the private helpers of the home state stay reachable.
extension _SecondaryPages on _HomeState {
  Widget _detailLine(String label, String value) => Row(children: [
    Expanded(child: Text(label, style: TextStyle(color: muted, fontSize: 11))),
    const SizedBox(width: 12),
    Flexible(child: Text(value, textAlign: TextAlign.end, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800))),
  ]);

  Widget statisticsPage() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
    children: [
      _moreHeader('Статистика'),
      _eyebrow('LIVE SESSION'),
      const SizedBox(height: 7),
      const Text('Ваше соединение.', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -.8)),
      const SizedBox(height: 8),
      Text('Данные отображаются из текущего состояния клиента.', style: TextStyle(color: muted, fontSize: 11)),
      const SizedBox(height: 16),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(connected ? Icons.shield_rounded : Icons.shield_outlined, color: connected ? const Color(0xFF8EB9A5) : muted, size: 20),
          const SizedBox(width: 9),
          Expanded(child: Text('СОСТОЯНИЕ ТУННЕЛЯ', style: TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.w900, letterSpacing: 1))),
          Text(connected ? 'АКТИВЕН' : connecting ? 'ПОДКЛЮЧЕНИЕ' : 'НЕАКТИВЕН', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: connected ? const Color(0xFF8EB9A5) : muted)),
        ]),
        const SizedBox(height: 17),
        Text(connected ? sessionLabel : '00:00:00', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1.2)),
        const SizedBox(height: 4),
        Text('ДЛИТЕЛЬНОСТЬ ТЕКУЩЕЙ СЕССИИ', style: TextStyle(fontSize: 13, color: muted, letterSpacing: 1)),
      ])),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _surface(_miniStat('ИСПОЛЬЗОВАНО', traffic))),
        const SizedBox(width: 9),
        Expanded(child: _surface(_miniStat('ОСТАТОК', usage))),
      ]),
      const SizedBox(height: 10),
      _surface(Column(children: [
        _detailLine('Текущий тариф', access),
        Divider(color: line, height: 20),
        _detailLine('Действует до', expiry),
        Divider(color: line, height: 20),
        _detailLine('Выбранная локация', servers.isEmpty ? 'Не выбрана' : servers[selected]['name']?.toString() ?? 'Сервер'),
        Divider(color: line, height: 20),
        _detailLine('Пинг VPN-сервера', latency == null ? 'Не измерен' : '$latency мс'),
        Divider(color: line, height: 20),
        _detailLine('Тип доступа', guest ? 'Гостевой' : accountEmail.isNotEmpty ? 'Аккаунт' : 'Не авторизован'),
      ])),
      const SizedBox(height: 13),
      SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: refresh, icon: const Icon(Icons.refresh_rounded), label: const Text('ОБНОВИТЬ СТАТИСТИКУ'))),
      SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: busy ? null : ping, icon: const Icon(Icons.network_check_rounded), label: const Text('ИЗМЕРИТЬ ПИНГ'))),
    ],
  );

  Widget diagnosticsPage() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
    children: [
      _moreHeader('Диагностика'),
      _eyebrow('SYSTEM CHECK'),
      const SizedBox(height: 7),
      const Text('Проверка клиента.', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -.8)),
      const SizedBox(height: 8),
      Text('Диагностика не меняет настройки VPN и не отправляет журнал автоматически.', style: TextStyle(color: muted, fontSize: 13, height: 1.4)),
      const SizedBox(height: 15),
      _surface(Column(children: [
        _detailLine('VPN-служба', connected ? 'Подключена' : connecting ? 'Запускается' : 'Отключена'),
        Divider(color: line, height: 20),
        _detailLine('Доступные серверы', servers.length.toString()),
        Divider(color: line, height: 20),
        _detailLine('Проверка пинга', latency == null ? 'Не запускалась' : '$latency мс'),
        Divider(color: line, height: 20),
        _detailLine('Kill Switch', killAlwaysOn && killLockdown ? 'Активен' : 'Не настроен полностью'),
      ])),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: refresh, icon: const Icon(Icons.sync_rounded, size: 17), label: const Text('Обновить'))),
        const SizedBox(width: 8),
        Expanded(child: FilledButton.icon(onPressed: busy ? null : ping, icon: const Icon(Icons.speed_rounded, size: 17), label: const Text('Проверить сеть'))),
      ]),
      const SizedBox(height: 15),
      Row(children: [
        Expanded(child: Text('ЖУРНАЛ СОБЫТИЙ', style: TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.w900, letterSpacing: 1))),
        IconButton(onPressed: refreshLogs, icon: Icon(Icons.refresh_rounded, color: muted), tooltip: 'Обновить журнал'),
      ]),
      Container(
        constraints: const BoxConstraints(minHeight: 140, maxHeight: 320),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: line)),
        child: SingleChildScrollView(child: SelectableText(logs, style: TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.5, color: muted))),
      ),
      const SizedBox(height: 9),
      SizedBox(width: double.infinity, child: OutlinedButton.icon(
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: logs));
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Журнал скопирован')));
        },
        icon: const Icon(Icons.copy_rounded, size: 17), label: const Text('СКОПИРОВАТЬ ЖУРНАЛ'),
      )),
      SizedBox(width: double.infinity, child: TextButton.icon(onPressed: refreshLogs, icon: const Icon(Icons.refresh_rounded, size: 16), label: const Text('Перечитать журнал'))),
    ],
  );

  Widget securityPage() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
    children: [
      _moreHeader('Kill Switch'),
      _eyebrow('KILL SWITCH'),
      const SizedBox(height: 7),
      const Text('Kill Switch.', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -.8)),
      const SizedBox(height: 8),
      Text('Kill Switch блокирует доступ к интернету, если VPN отключится. Функция управляется системными настройками Android.', style: TextStyle(color: muted, fontSize: 13, height: 1.4)),
      const SizedBox(height: 15),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(killAlwaysOn && killLockdown ? Icons.verified_user_rounded : Icons.shield_outlined, color: killAlwaysOn && killLockdown ? const Color(0xFF8EB9A5) : cyan, size: 22),
          const SizedBox(width: 10),
          Expanded(child: Text(killAlwaysOn && killLockdown ? 'Kill Switch включён' : 'Kill Switch выключен', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 16),
        _securityLine('Постоянный VPN', killAlwaysOn),
        const SizedBox(height: 12),
        _securityLine('Блокировка интернета без VPN', killLockdown),
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: openKillSwitchSettings, icon: const Icon(Icons.open_in_new_rounded, size: 18), label: const Text('НАСТРОИТЬ KILL SWITCH'))),
        Center(child: TextButton.icon(onPressed: refreshSecurityStatus, icon: const Icon(Icons.refresh_rounded, size: 16), label: const Text('Обновить состояние'))),
      ])),
      const SizedBox(height: 12),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Kill Switch', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
        const SizedBox(height: 7),
        Text('Для работы Kill Switch Android использует два системных параметра: постоянный VPN и блокировку интернета без VPN. Включите оба параметра в открывшихся настройках. Их названия могут немного отличаться в зависимости от версии Android.', style: TextStyle(color: muted, fontSize: 13, height: 1.5)),
      ])),
    ],
  );

  Widget helpPage() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
    children: [
      _moreHeader('Помощь и FAQ'),
      _eyebrow('KNOWLEDGE BASE'),
      const SizedBox(height: 7),
      const Text('Частые вопросы.', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -.8)),
      const SizedBox(height: 8),
      Text('Короткие подсказки по основным функциям AlphaVPN.', style: TextStyle(color: muted, fontSize: 11)),
      const SizedBox(height: 14),
      _faq('Не удаётся подключиться', 'Проверьте доступ в разделе «Доступ», выберите сервер, отключите другие VPN-приложения и повторите попытку. Если ошибка повторяется, откройте «Диагностика» и скопируйте журнал событий.'),
      _faq('Кнопка долго показывает подключение', 'Откройте журнал событий. Убедитесь, что Android не ограничивает работу AlphaVPN в фоне. Не запускайте одновременно несколько VPN-клиентов.'),
      _faq('Как включить Kill Switch?', 'Откройте «Настройки» → «Kill Switch» и включите оба системных параметра Android.'),
      _faq('Как сменить сервер?', 'Откройте раздел «Серверы», отключите VPN, выберите локацию и снова подключитесь. Избранные локации можно отметить звёздочкой.'),
      _faq('Где посмотреть трафик и срок доступа?', 'Откройте «Доступ» на нижней панели или «Ещё» → «Статистика». Для обновления данных используйте кнопку обновления.'),
      _faq('Как отправить журнал для поддержки?', 'Перейдите в «Ещё» → «Диагностика» и нажмите «Скопировать журнал». Перед отправкой проверьте содержимое и удалите личные данные, если они присутствуют.'),
    ],
  );

  Widget _faq(String question, String answer) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: _surface(Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        iconColor: cyan,
        collapsedIconColor: muted,
        title: Text(question, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
        children: [Align(alignment: Alignment.centerLeft, child: Text(answer, style: TextStyle(fontSize: 13, color: muted, height: 1.5)))],
      ),
    )),
  );

  Widget _docLink(String title, String url) => InkWell(
    onTap: () => native.invokeMethod('open_url', {'url': url}),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Icon(Icons.description_outlined, color: cyan, size: 18),
        const SizedBox(width: 10),
        Expanded(child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
        Icon(Icons.open_in_new_rounded, color: muted, size: 17),
      ]),
    ),
  );

  Widget aboutPage() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
    children: [
      _moreHeader('О приложении'),
      const SizedBox(height: 8),
      _surface(Column(children: [
        const AlphaBrandMark(size: 66),
        const SizedBox(height: 13),
        const Text('AlphaVPN', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -.6)),
        const SizedBox(height: 5),
        Text('PRIVATE NETWORK CLIENT', style: TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1.6)),
        const SizedBox(height: 16),
        _detailLine('Версия приложения', appVersionLabel.isEmpty ? '—' : appVersionLabel),
        Divider(color: line, height: 20),
        _detailLine('Платформа', 'Android'),
        Divider(color: line, height: 20),
        _detailLine('Состояние VPN', connected ? 'Подключён' : 'Отключён'),
      ])),
      const SizedBox(height: 12),
      _surface(Column(children: [
        _docLink('Оферта', 'https://alphavpnshop.ru/offer.html'),
        Divider(color: line, height: 20),
        _docLink('Политика конфиденциальности', 'https://alphavpnshop.ru/privacy.html'),
      ])),
      const SizedBox(height: 12),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Конфиденциальность', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
        const SizedBox(height: 7),
        Text('Журнал событий хранится локально на устройстве. Он не отправляется автоматически. Перед копированием и передачей журнала проверьте, нет ли в нём личной информации.', style: TextStyle(color: muted, fontSize: 13, height: 1.5)),
      ])),
      const SizedBox(height: 12),
      _surface(Row(children: [
        Icon(Icons.verified_user_outlined, color: cyan, size: 19),
        const SizedBox(width: 9),
        Expanded(child: Text('Стабильная версия 3.5.0 остаётся отдельной контрольной точкой. Этот интерфейс развивается в отдельной ветке.', style: TextStyle(color: muted, fontSize: 12, height: 1.4))),
      ])),
    ],
  );
}
