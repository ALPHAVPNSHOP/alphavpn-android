import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'brand.dart';
import 'alpha_theme.dart';

const _accountChannel = MethodChannel('alphavpn/native');
const _accountEvents = EventChannel('alphavpn/events');
Color get _accountLine => alphaPalette.line;
Color get _accountText => alphaPalette.muted;
Color get _accountAccent => alphaPalette.accent;

class AccountCenter extends StatefulWidget {
  const AccountCenter({super.key, required this.email, required this.guest, required this.onAccountChanged, required this.connected, required this.hasSubscription});
  final String email;
  final bool guest;
  final VoidCallback onAccountChanged;
  final bool connected;
  final bool hasSubscription;

  @override
  State<AccountCenter> createState() => _AccountCenterState();
}

class _AccountCenterState extends State<AccountCenter> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _registerMode = false, _busy = false, _showPassword = false, _loadingOrders = false;
  String _signedInEmail = '';
  String? _error, _notice;
  List<Map<String, dynamic>> _orders = [];
  StreamSubscription<dynamic>? _verificationSubscription;

  static const List<Map<String, dynamic>> _plans = [
    {'id': '1m', 'name': '1 месяц', 'duration': '30 дней', 'price': 199, 'devices': '3 устройства', 'tag': ''},
    {'id': '3m', 'name': '3 месяца', 'duration': '90 дней', 'price': 499, 'devices': '3 устройства', 'tag': 'ПОПУЛЯРНЫЙ'},
    {'id': '6m', 'name': '6 месяцев', 'duration': '180 дней', 'price': 899, 'devices': '3 устройства', 'tag': 'ВЫГОДНО'},
    {'id': '1y', 'name': '12 месяцев', 'duration': '365 дней', 'price': 1490, 'devices': '3 устройства', 'tag': 'МАКСИМАЛЬНАЯ ВЫГОДА'},
  ];

  bool get _authorized => _signedInEmail.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _email.text = widget.email;
    _signedInEmail = widget.email;
    _restoreIdentity();
    _checkVerificationReturn();
    _verificationSubscription = _accountEvents.receiveBroadcastStream().listen((event) {
      if (event is Map && event['emailVerified'] == true) _checkVerificationReturn();
    });
  }

  @override
  void didUpdateWidget(covariant AccountCenter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.email != widget.email && widget.email.isNotEmpty) {
      _email.text = widget.email;
      _signedInEmail = widget.email;
      if (_authorized) {
        _loadOrders();
      } else {
        _orders = [];
      }
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _verificationSubscription?.cancel();
    super.dispose();
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; _notice = null; });
    try {
      await action();
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Не удалось выполнить запрос');
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkVerificationReturn() async {
    try {
      final verified = await _accountChannel.invokeMethod<bool>('verification_link') ?? false;
      if (verified && mounted) {
        setState(() {
          _registerMode = false;
          _signedInEmail = '';
          _notice = 'Похоже, вы вернулись после подтверждения email. Теперь войдите в аккаунт.';
        });
      }
    } catch (_) {}
  }

  Future<void> _restoreIdentity() async {
    try {
      final identity = await _accountChannel.invokeMapMethod<String, dynamic>('account_identity') ?? {};
      final address = identity['email']?.toString() ?? '';
      if (!mounted || address.isEmpty) return;
      setState(() { _signedInEmail = address; _email.text = address; });
      _loadOrders();
    } catch (_) {}
  }

  Future<void> _logout() => _perform(() async {
    await _accountChannel.invokeMethod('logout');
    if (!mounted) return;
    setState(() { _signedInEmail = ''; _orders = []; _notice = 'Вы вышли из аккаунта.'; });
    widget.onAccountChanged();
  });
  Future<void> _authenticate() => _perform(() async {
    final address = _email.text.trim();
    final password = _password.text;
    if (address.isEmpty || !address.contains('@')) throw Exception('Введите корректный email');
    if (password.isEmpty) throw Exception('Введите пароль');
    if (_registerMode) {
      if (password.length < 10) throw Exception('Пароль должен содержать не менее 10 символов');
      if (password != _confirm.text) throw Exception('Пароли не совпадают');
      await _accountChannel.invokeMethod('register', {'email': address, 'password': password});
      if (!mounted) return;
      setState(() {
        _notice = 'Аккаунт создан. Письмо для подтверждения отправлено на $address. Откройте письмо и нажмите ссылку. После подтверждения вернитесь сюда и выполните вход.';
        _registerMode = false;
        _signedInEmail = '';
        _orders = [];
      });
      _password.clear();
      _confirm.clear();
      return;
    } else {
      await _accountChannel.invokeMethod('login', {'email': address, 'password': password});
      if (mounted) setState(() => _notice = 'Вход выполнен.');
    }
    _password.clear();
    _confirm.clear();
    setState(() => _signedInEmail = address);
    widget.onAccountChanged();
    await _loadOrders();
  });

  Future<void> _loadOrders() async {
    if (!_authorized || _loadingOrders) return;
    setState(() => _loadingOrders = true);
    try {
      final values = await _accountChannel.invokeListMethod<dynamic>('account_orders') ?? [];
      if (!mounted) return;
      setState(() => _orders = values.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList());
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loadingOrders = false);
    }
  }

  Future<void> _buy(Map<String, dynamic> plan) => _perform(() async {
    if (!_authorized) throw Exception('Сначала войдите или создайте аккаунт');
    final result = await _accountChannel.invokeMapMethod<String, dynamic>('create_order', {'plan_id': plan['id']}) ?? {};
    final orderId = result['order_id']?.toString() ?? '';
    final paymentUrl = result['payment_url']?.toString() ?? '';
    if (orderId.isEmpty) throw Exception('Сервер не вернул номер заказа');
    if (paymentUrl.isEmpty) {
      setState(() => _notice = 'Заказ создан. Откройте историю заказов и проверьте его статус.');
    } else {
      await _accountChannel.invokeMethod('open_payment', {'url': paymentUrl});
      if (mounted) setState(() => _notice = 'Заказ #$orderId создан. После оплаты вернитесь сюда и нажмите «Проверить оплату».');
    }
    await _loadOrders();
  });

  Future<void> _checkOrder(String id) => _perform(() async {
    final result = await _accountChannel.invokeMapMethod<String, dynamic>('check_order', {'order_id': id}) ?? {};
    final status = result['status']?.toString() ?? 'unknown';
    final subscription = result['subscription_url']?.toString() ?? '';
    if (status == 'paid' && subscription.isNotEmpty) {
      setState(() => _notice = 'Оплата подтверждена! Подписка активирована. Обновите доступ на главном экране.');
      widget.onAccountChanged();
    } else if (status == 'paid') {
      setState(() => _notice = 'Платёж получен. Сервер активирует подписку, проверьте статус ещё раз немного позже.');
    } else {
      setState(() => _notice = 'Заказ пока не оплачен. Статус: ' + _status(status));
    }
    await _loadOrders();
  });

  String _status(String value) {
    switch (value.toLowerCase()) {
      case 'paid': return 'Оплачен';
      case 'pending': return 'Ожидает оплаты';
      case 'failed': return 'Ошибка оплаты';
      case 'canceled':
      case 'cancelled': return 'Отменён';
      case 'expired': return 'Истёк';
      default: return value;
    }
  }

  String _date(dynamic value) {
    if (value == null || value.toString().isEmpty) return '—';
    final parsed = DateTime.tryParse(value.toString());
    if (parsed == null) return value.toString();
    final local = parsed.toLocal();
    return '${local.day.toString().padLeft(2, '0')}.${local.month.toString().padLeft(2, '0')}.${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: appThemeNotifier,
      builder: (context, themeId, _) => ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
      children: [
        const SizedBox(height: 4),
        Row(children: [
          const AlphaBrandMark(size: 46),
          const SizedBox(width: 12),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ПОДПИСКА', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 2.0)),
            SizedBox(height: 3),
            Text('Тарифы и аккаунт', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: -.7)),
          ])),
          IconButton(onPressed: _authorized ? _loadOrders : null, icon: const Icon(Icons.refresh_rounded, color: _accountText)),
        ]),
        const SizedBox(height: 15),
        _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('ПУТЬ К ЗАЩИЩЁННОМУ СОЕДИНЕНИЮ', style: TextStyle(color: _accountText, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .7)),
          const SizedBox(height: 15),
          _step(Icons.download_done_rounded, 'Приложение установлено', 'Вы уже используете AlphaVPN.', true),
          _step(Icons.person_add_alt_1_rounded, 'Аккаунт', _authorized ? _signedInEmail : 'Войдите или зарегистрируйтесь.', _authorized),
          _step(Icons.shield_rounded, 'Подключение', widget.connected ? 'VPN подключён и защищает соединение.' : 'Получите доступ и подключитесь на главном экране.', widget.connected),
          _step(Icons.credit_card_rounded, 'Подписка', widget.hasSubscription ? 'Подписка активна. Ею можно управлять здесь.' : 'Выберите тариф и оплатите его прямо из приложения.', widget.hasSubscription),
        ])),
        const SizedBox(height: 13),
        if (!_authorized) ...[
          _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_registerMode ? 'Создать аккаунт' : 'Войти в аккаунт', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 5),
            Text(_registerMode ? 'Регистрация AlphaVPN — один раз, чтобы управлять подпиской и платежами.' : 'Войдите, чтобы покупать и управлять подпиской.', style: TextStyle(color: _accountText, fontSize: 11)),
            if (_notice != null) ...[
              const SizedBox(height: 10),
              _message(_notice!, false),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              _message(_error!, true),
            ],
            const SizedBox(height: 14),
            TextField(controller: _email, keyboardType: TextInputType.emailAddress, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.alternate_email_rounded))),
            const SizedBox(height: 10),
            TextField(controller: _password, obscureText: !_showPassword, textInputAction: _registerMode ? TextInputAction.next : TextInputAction.done, onSubmitted: (_) { if (!_registerMode) _authenticate(); }, decoration: InputDecoration(labelText: 'Пароль', prefixIcon: const Icon(Icons.lock_outline_rounded), suffixIcon: IconButton(onPressed: () => setState(() => _showPassword = !_showPassword), icon: Icon(_showPassword ? Icons.visibility_off_rounded : Icons.visibility_rounded)))),
            if (_registerMode) ...[
              const SizedBox(height: 10),
              TextField(controller: _confirm, obscureText: !_showPassword, textInputAction: TextInputAction.done, onSubmitted: (_) => _authenticate(), decoration: const InputDecoration(labelText: 'Повторите пароль', prefixIcon: Icon(Icons.lock_reset_rounded))),
              const SizedBox(height: 6),
              const Text('Минимум 10 символов.', style: TextStyle(color: _accountText, fontSize: 10)),
            ],
            const SizedBox(height: 14),
            SizedBox(width: double.infinity, height: 48, child: FilledButton(onPressed: _busy ? null : _authenticate, style: FilledButton.styleFrom(backgroundColor: _accountAccent, foregroundColor: alphaPalette.background), child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(_registerMode ? 'СОЗДАТЬ АККАУНТ' : 'ВОЙТИ', style: const TextStyle(fontWeight: FontWeight.w900)))),
            Center(child: TextButton(onPressed: _busy ? null : () => setState(() { _registerMode = !_registerMode; _error = null; _notice = null; }), child: Text(_registerMode ? 'Уже есть аккаунт? Войти' : 'Нет аккаунта? Зарегистрироваться', style: TextStyle(color: _accountAccent, fontSize: 12)))),
          ])),
        ] else ...[
          _card(Row(children: [
            const CircleAvatar(backgroundColor: alphaPalette.background, child: Icon(Icons.verified_user_rounded, color: _accountAccent)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Вы вошли в AlphaVPN', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
              const SizedBox(height: 4),
              Text(_signedInEmail, style: const TextStyle(color: _accountText, fontSize: 11)),
            ])),
            const Icon(Icons.check_circle_rounded, color: Color(0xFF7DB69B)),
          ])),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: TextButton.icon(onPressed: _busy ? null : _logout, icon: const Icon(Icons.logout_rounded, size: 17), label: const Text('ВЫЙТИ ИЗ АККАУНТА'))),
        ],
        const SizedBox(height: 14),
        Row(children: [
          const Expanded(child: Text('ТАРИФЫ И ПОДПИСКА', style: TextStyle(fontSize: 12, color: _accountText, fontWeight: FontWeight.w900, letterSpacing: 1))),
          if (!_authorized) const Text('НУЖЕН АККАУНТ', style: TextStyle(fontSize: 13, color: _accountText, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 9),
        for (final plan in _plans) _planCard(plan),
        const SizedBox(height: 8),
        _card(const Row(children: [
          Icon(Icons.lock_outline_rounded, color: _accountAccent, size: 19),
          SizedBox(width: 9),
          Expanded(child: Text('Оплата проходит через Platega. Данные банковской карты не сохраняются в AlphaVPN.', style: TextStyle(color: _accountText, fontSize: 11))),
        ])),
        if (_authorized) ...[
          const SizedBox(height: 17),
          Row(children: [
            const Expanded(child: Text('ИСТОРИЯ ЗАКАЗОВ', style: TextStyle(fontSize: 12, color: _accountText, fontWeight: FontWeight.w900, letterSpacing: 1))),
            IconButton(onPressed: _loadingOrders ? null : _loadOrders, icon: const Icon(Icons.refresh_rounded, size: 19, color: _accountText)),
          ]),
          if (_loadingOrders && _orders.isEmpty) const Center(child: Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator(strokeWidth: 2))),
          if (!_loadingOrders && _orders.isEmpty) _card(const Text('Заказов пока нет. Выберите тариф выше, чтобы оформить подписку.', style: TextStyle(color: _accountText, fontSize: 12))),
          for (final order in _orders.take(10)) _orderCard(order),
        ],
        if (_authorized && _notice != null) _message(_notice!, false),
        if (_authorized && _error != null) _message(_error!, true),
        const SizedBox(height: 16),
      ],
      ),
    );
  }

  Widget _step(IconData icon, String title, String subtitle, bool done) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 29, height: 29, decoration: BoxDecoration(color: done ? const Color(0xFF263B38) : const Color(0xFF29323D), shape: BoxShape.circle), child: Icon(done ? Icons.check_rounded : icon, size: 16, color: done ? const Color(0xFF8EB9A5) : _accountAccent)),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          const SizedBox(height: 3),
          Text(subtitle, style: const TextStyle(fontSize: 12, color: _accountText)),
        ])),
        if (done) const Icon(Icons.check_circle_rounded, color: Color(0xFF7DB69B), size: 16),
      ]),
    );
  }

  Widget _planCard(Map<String, dynamic> plan) {
    final highlighted = plan['id'] == '3m';
    final canBuy = _authorized && !_busy;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _card(Row(children: [
        Container(width: 38, height: 38, decoration: BoxDecoration(color: const alphaPalette.background, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.shield_outlined, color: _accountAccent, size: 21)),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(child: Text(plan['name'].toString(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900))),
            if ((plan['tag'] as String).isNotEmpty) ...[
              const SizedBox(width: 6),
              Flexible(child: Text(plan['tag'].toString(), overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: highlighted ? const Color(0xFF9BC1A9) : _accountAccent, fontWeight: FontWeight.w900))),
            ],
          ]),
          const SizedBox(height: 3),
          Text('${plan['duration']} • ${plan['devices']}', style: const TextStyle(fontSize: 12, color: _accountText)),
        ])),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${plan['price']} ₽', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          const SizedBox(height: 3),
          SizedBox(height: 31, child: FilledButton(
            onPressed: canBuy ? () => _buy(plan) : null,
            style: FilledButton.styleFrom(backgroundColor: _accountAccent, foregroundColor: const Color(0xFF07131C), padding: const EdgeInsets.symmetric(horizontal: 12)),
            child: const Text('КУПИТЬ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
          )),
        ]),
      ])),
    );
  }

  Widget _orderCard(Map<String, dynamic> order) {
    final id = (order['id'] ?? order['order_id'] ?? '').toString();
    final status = (order['status'] ?? order['payment_status'] ?? 'unknown').toString();
    final paid = status.toLowerCase() == 'paid';
    final title = (order['plan_name'] ?? order['plan_id'] ?? 'Подписка').toString();
    final amount = order['amount']?.toString() ?? '—';
    final created = _date(order['created_at']);
    final hasSubscription = (order['subscription_url']?.toString() ?? '').isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900))),
          Text(_status(status), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: paid ? const Color(0xFF8EB9A5) : _accountAccent)),
        ]),
        const SizedBox(height: 5),
        Text('$amount ₽ • $created • Заказ $id', style: const TextStyle(fontSize: 12, color: _accountText)),
        if (hasSubscription) const Padding(padding: EdgeInsets.only(top: 7), child: Row(children: [Icon(Icons.check_circle_outline_rounded, size: 15, color: Color(0xFF8EB9A5)), SizedBox(width: 6), Text('Подписка активирована', style: TextStyle(fontSize: 12, color: Color(0xFF8EB9A5), fontWeight: FontWeight.w700))])),
        if (!paid && id.isNotEmpty) Align(alignment: Alignment.centerRight, child: TextButton.icon(
          onPressed: _busy ? null : () => _checkOrder(id),
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: const Text('ПРОВЕРИТЬ ОПЛАТУ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
        )),
      ])),
    );
  }

  Widget _card(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color.lerp(alphaPalette.panel, alphaPalette.accent, .10)!, alphaPalette.panel, alphaPalette.background],
      ),
      borderRadius: BorderRadius.circular(23),
      border: Border.all(color: _accountLine.withOpacity(.72)),
      boxShadow: [
        BoxShadow(color: alphaPalette.background.withOpacity(.24), blurRadius: 18, offset: const Offset(0, 7)),
      ],
    ),
    child: child,
  );

  Widget _message(String value, bool error) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: error ? const Color(0xFF351D2A) : const Color(0xFF20352F), borderRadius: BorderRadius.circular(13), border: Border.all(color: error ? const Color(0xFF754054) : const Color(0xFF426A59))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(error ? Icons.warning_amber_rounded : Icons.check_circle_outline_rounded, color: error ? const Color(0xFFFFB8C0) : const Color(0xFF8EB9A5), size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(value, style: TextStyle(color: error ? const Color(0xFFFFC2CE) : const Color(0xFFC1D8CC), fontSize: 11))),
      ]),
    ),
  );
}
