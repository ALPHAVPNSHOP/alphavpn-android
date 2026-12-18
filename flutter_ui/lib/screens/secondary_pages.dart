part of '../main.dart';

/// Secondary screens: statistics, diagnostics, kill switch, FAQ and the about page.
/// They live in a part file so the private helpers of the home state stay reachable.
extension _SecondaryPages on _HomeState {
  Widget _detailLine(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          Expanded(child: Text(label, style: mText(size: 13, color: M.muted))),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: mText(size: 13, weight: FontWeight.w500),
            ),
          ),
        ]),
      );

  Widget _hairline() => Container(height: 1, color: M.line, margin: const EdgeInsets.only(left: 16));

  Widget statisticsPage() => ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 26),
        children: [
          _moreHeader('Статистика'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
            child: Text('Текущее состояние клиента: сессия, трафик и доступ.',
                style: mText(size: 12.5, color: M.muted, height: 1.4)),
          ),
          MCard(
            margin: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                MPill(active: connected, text: connected ? 'Туннель активен' : connecting ? 'Подключение' : 'Не активен'),
                const Spacer(),
                Icon(connected ? Icons.shield_rounded : Icons.shield_outlined, size: 18, color: connected ? M.accent : M.muted),
              ]),
              const SizedBox(height: 16),
              Text(connected ? sessionLabel : '00:00:00',
                  style: mText(size: 34, weight: FontWeight.w500, spacing: -1.2, height: 1.1)),
              const SizedBox(height: 4),
              Text('длительность текущей сессии', style: mText(size: 12, color: M.muted)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Row(children: [
              Expanded(
                child: MCard(
                  margin: EdgeInsets.zero,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: MKeyValue(label: 'использовано', value: traffic),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: MCard(
                  margin: EdgeInsets.zero,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: MKeyValue(label: 'остаток', value: usage),
                ),
              ),
            ]),
          ),
          MRows(children: [
            _detailLine('Тариф', access),
            _hairline(),
            _detailLine('Действует до', expiry),
            _hairline(),
            _detailLine('Локация', servers.isEmpty ? 'Не выбрана' : servers[selected]['name']?.toString() ?? 'Сервер'),
            _hairline(),
            _detailLine('Пинг', latency == null ? 'Не измерен' : '$latency мс'),
            _hairline(),
            _detailLine('Тип доступа', guest ? 'Гостевой' : accountEmail.isNotEmpty ? 'Аккаунт' : 'Не авторизован'),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: Column(children: [
              SizedBox(width: double.infinity, height: 50, child: FilledButton(onPressed: refresh, child: const Text('Обновить статистику'))),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton(onPressed: busy ? null : ping, child: const Text('Измерить пинг')),
              ),
            ]),
          ),
        ],
      );

  Widget diagnosticsPage() => ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 26),
        children: [
          _moreHeader('Диагностика'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
            child: Text('Проверка клиента. Настройки VPN не меняются, журнал никуда не отправляется.',
                style: mText(size: 12.5, color: M.muted, height: 1.4)),
          ),
          MRows(children: [
            _detailLine('VPN-служба', connected ? 'Подключена' : connecting ? 'Запускается' : 'Отключена'),
            _hairline(),
            _detailLine('Серверов доступно', servers.length.toString()),
            _hairline(),
            _detailLine('Пинг', latency == null ? 'Не измерялся' : '$latency мс'),
            _hairline(),
            _detailLine('Kill Switch', killAlwaysOn && killLockdown ? 'Активен' : 'Настроен не полностью'),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Row(children: [
              Expanded(
                child: SizedBox(height: 46, child: OutlinedButton(onPressed: refresh, child: const Text('Обновить'))),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(height: 46, child: FilledButton(onPressed: busy ? null : ping, child: const Text('Проверить сеть'))),
              ),
            ]),
          ),
          MSection('Журнал событий',
              trailing: IconButton(
                onPressed: refreshLogs,
                icon: Icon(Icons.refresh_rounded, size: 18, color: M.muted),
                tooltip: 'Обновить журнал',
              )),
          Container(
            constraints: const BoxConstraints(minHeight: 140, maxHeight: 320),
            margin: const EdgeInsets.symmetric(horizontal: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(M.radius), border: Border.all(color: M.line)),
            child: SingleChildScrollView(
              child: SelectableText(logs, style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, height: 1.5, color: M.muted)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: logs));
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Журнал скопирован')));
                },
                icon: const Icon(Icons.copy_rounded, size: 17),
                label: const Text('Скопировать журнал'),
              ),
            ),
          ),
          Center(
            child: TextButton(onPressed: refreshLogs, child: const Text('Перечитать журнал')),
          ),
        ],
      );

  Widget securityPage() => ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 26),
        children: [
          _moreHeader('Kill Switch'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
            child: Text('Блокирует интернет, если VPN отключится. Управляется системными настройками Android.',
                style: mText(size: 12.5, color: M.muted, height: 1.4)),
          ),
          MCard(
            margin: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              MPill(
                active: killAlwaysOn && killLockdown,
                text: killAlwaysOn && killLockdown ? 'Kill Switch включён' : 'Kill Switch выключен',
              ),
              const SizedBox(height: 14),
              _securityLine('Постоянный VPN', killAlwaysOn),
              const SizedBox(height: 10),
              _securityLine('Блокировка интернета без VPN', killLockdown),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(onPressed: openKillSwitchSettings, child: const Text('Открыть настройки Android')),
              ),
            ]),
          ),
          Center(
            child: TextButton(onPressed: refreshSecurityStatus, child: const Text('Обновить состояние')),
          ),
          MNote(
            'Android использует два параметра: постоянный VPN и блокировку интернета без VPN. Включите оба. Названия могут отличаться в зависимости от версии Android.',
            icon: Icons.info_outline_rounded,
            margin: const EdgeInsets.fromLTRB(14, 4, 14, 0),
          ),
        ],
      );

  Widget helpPage() => ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 26),
        children: [
          _moreHeader('Помощь'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
            child: Text('Короткие ответы по основным функциям AlphaVPN.', style: mText(size: 12.5, color: M.muted, height: 1.4)),
          ),
          const MSection('Частые вопросы'),
          _faq('Не удаётся подключиться',
              'Проверьте доступ в разделе «Подписка», выберите сервер, отключите другие VPN-приложения и повторите попытку. Если ошибка повторяется, откройте «Диагностика» и скопируйте журнал событий.'),
          _faq('Кнопка долго показывает подключение',
              'Откройте журнал событий. Убедитесь, что Android не ограничивает работу AlphaVPN в фоне. Не запускайте одновременно несколько VPN-клиентов.'),
          _faq('Как включить Kill Switch?', 'Откройте «Настройки» → «Kill Switch» и включите оба системных параметра Android.'),
          _faq('Как сменить сервер?',
              'Нажмите на строку локации на главном экране, выберите страну и подключитесь. Частые локации можно добавить в избранное.'),
          _faq('Где посмотреть трафик и срок доступа?',
              'На главном экране под статусом и в разделе «Статистика». Данные обновляются кнопкой в шапке.'),
          _faq('Как отправить журнал для поддержки?',
              'Перейдите в «Настройки» → «Диагностика» и нажмите «Скопировать журнал». Перед отправкой проверьте содержимое и удалите личные данные, если они присутствуют.'),
        ],
      );

  Widget _faq(String question, String answer) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Material(
          color: M.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(M.radius),
            side: BorderSide(color: M.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 14),
              childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              iconColor: M.muted,
              collapsedIconColor: M.muted,
              title: Text(question, style: mText(size: 13.5, weight: FontWeight.w500)),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(answer, style: mText(size: 12.5, color: M.muted, height: 1.5)),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _docLink(String title, String url) => InkWell(
        onTap: () => native.invokeMethod('open_url', {'url': url}),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          child: Row(children: [
            Icon(Icons.description_outlined, color: M.muted, size: 17),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: mText(size: 13.5, weight: FontWeight.w500))),
            Icon(Icons.open_in_new_rounded, color: M.muted.withValues(alpha: .6), size: 16),
          ]),
        ),
      );

  Widget aboutPage() => ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 26),
        children: [
          _moreHeader('О приложении'),
          MCard(
            margin: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
            child: Column(children: [
              const AlphaBrandMark(size: 62),
              const SizedBox(height: 14),
              Text('AlphaVPN', style: mText(size: 20, weight: FontWeight.w600, spacing: -.4)),
              const SizedBox(height: 4),
              Text('приватный клиент', style: mText(size: 12, color: M.muted)),
            ]),
          ),
          MRows(children: [
            _detailLine('Версия', appVersionLabel.isEmpty ? '—' : appVersionLabel),
            _hairline(),
            _detailLine('Сборка', appVersionCode == 0 ? '—' : appVersionCode.toString()),
            _hairline(),
            _detailLine('Платформа', 'Android'),
            _hairline(),
            _detailLine('Состояние VPN', connected ? 'Подключён' : 'Отключён'),
          ]),
          const MSection('Документы'),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(M.radius), border: Border.all(color: M.line)),
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              _docLink('Оферта', 'https://alphavpnshop.ru/offer.html'),
              _hairline(),
              _docLink('Политика конфиденциальности', 'https://alphavpnshop.ru/privacy.html'),
            ]),
          ),
          MNote(
            'Журнал событий хранится локально на устройстве и не отправляется автоматически. Перед отправкой проверьте, нет ли в нём личной информации.',
            icon: Icons.lock_outline_rounded,
            margin: const EdgeInsets.fromLTRB(14, 16, 14, 0),
          ),
        ],
      );
}
