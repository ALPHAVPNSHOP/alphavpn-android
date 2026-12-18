import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'alpha_theme.dart';
import 'modern.dart';

const _accountChannel = MethodChannel('alphavpn/native');
const _accountEvents = EventChannel('alphavpn/events');
const _offerUrl = 'https://alphavpnshop.ru/offer.html';
const _privacyUrl = 'https://alphavpnshop.ru/privacy.html';
Color get _accountText => alphaPalette.muted;
Color get _accountAccent => alphaPalette.accent;

class AccountCenter extends StatefulWidget {
  const AccountCenter({
    super.key,
    required this.email,
    required this.guest,
    required this.onAccountChanged,
    required this.connected,
    required this.hasSubscription,
    this.access = '',
    this.expiry = '—',
    this.traffic = '—',
    this.usage = '—',
    this.limit = '—',
    this.devicesText = '',
  });
  final String email;
  final bool guest;
  final VoidCallback onAccountChanged;
  final bool connected;
  final bool hasSubscription;
  final String access;
  final String expiry;
  final String traffic;
  final String usage;
  final String limit;
  final String devicesText;

  @override
  State<AccountCenter> createState() => _AccountCenterState();
}

class _AccountCenterState extends State<AccountCenter> with WidgetsBindingObserver {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _promo = TextEditingController();
  bool _registerMode = false, _busy = false, _showPassword = false, _loadingOrders = false;
  bool _acceptedTerms = false;
  bool _loadingPlans = true, _promoBusy = false;
  int _promoPercent = 0;
  String _promoApplied = '';
  String _signedInEmail = '';
  String? _error, _notice;
  List<Map<String, dynamic>> _orders = [];
  Map<String, dynamic>? _devices;
  bool _loadingDevices = false;
  List<Map<String, dynamic>> _plans = _fallbackPlans;
  StreamSubscription<dynamic>? _verificationSubscription;

  /// Used until /api/plans answers: the panel stays the source of truth for prices.
  static const List<Map<String, dynamic>> _fallbackPlans = [
    {'id': '1m', 'name': '1 месяц', 'days': 30, 'price': 199, 'description': 'Идеально, чтобы попробовать', 'popular': false},
    {'id': '3m', 'name': '3 месяца', 'days': 90, 'price': 499, 'description': 'Самый популярный выбор', 'popular': true},
    {'id': '6m', 'name': '6 месяцев', 'days': 180, 'price': 899, 'description': 'Выгоднее на 25%', 'popular': false},
    {'id': '1y', 'name': '1 год', 'days': 365, 'price': 1499, 'description': 'Максимальная выгода', 'popular': false},
  ];

  bool get _authorized => _signedInEmail.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _email.text = widget.email;
    _signedInEmail = widget.email;
    WidgetsBinding.instance.addObserver(this);
    _restoreIdentity();
    _loadPlans();
    _loadDevices();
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
        _loadDevices();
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
    _promo.dispose();
    WidgetsBinding.instance.removeObserver(this);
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

  /// A payment happens in the browser, so the app only learns about it when it comes back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _authorized && !_busy) _recheckPending();
  }

  Future<void> _recheckPending() async {
    final pending = _orders.where((order) {
      final status = (order['status'] ?? order['payment_status'] ?? '').toString().toLowerCase();
      return status != 'paid' && _orderId(order).isNotEmpty;
    }).toList();
    if (pending.isEmpty) return;
    await _checkOrder(_orderId(pending.first));
  }

  String _orderId(Map<String, dynamic> order) =>
      (order['id'] ?? order['order_id'] ?? '').toString();

  Future<void> _loadPlans() async {
    try {
      final values = await _accountChannel.invokeListMethod<dynamic>('plans') ?? [];
      final loaded = values.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      if (!mounted) return;
      setState(() {
        if (loaded.isNotEmpty) _plans = loaded;
        _loadingPlans = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingPlans = false);
    }
  }

  Future<void> _applyPromo() async {
    final code = _promo.text.trim().toUpperCase();
    if (code.isEmpty) {
      setState(() { _promoApplied = ''; _promoPercent = 0; });
      return;
    }
    setState(() => _promoBusy = true);
    try {
      final result = await _accountChannel.invokeMapMethod<String, dynamic>('promo_check', {'code': code}) ?? {};
      if (!mounted) return;
      if (result['valid'] == true) {
        setState(() {
          _promoApplied = code;
          _promoPercent = (result['percent'] as num?)?.toInt() ?? 0;
          _error = null;
          _notice = 'Промокод $code применён: скидка $_promoPercent%.';
        });
      } else {
        final reason = result['reason']?.toString() ?? '';
        setState(() {
          _promoApplied = '';
          _promoPercent = 0;
          _notice = null;
          _error = reason.isEmpty ? 'Промокод не подошёл' : reason;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _promoApplied = '';
          _promoPercent = 0;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _promoBusy = false);
    }
  }

  int _priceOf(Map<String, dynamic> plan) {
    final base = (plan['price'] as num?)?.toInt() ?? 0;
    if (_promoPercent <= 0) return base;
    return (base * (100 - _promoPercent) / 100).round();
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
      if (!_acceptedTerms) throw Exception('Подтвердите согласие с офертой и политикой конфиденциальности');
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

  Future<void> _openDoc(String url) async {
    try {
      await _accountChannel.invokeMethod('open_url', {'url': url});
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Не удалось открыть ссылку');
    }
  }

  Future<void> _loadDevices() async {
    if (_loadingDevices || !_authorized) return;
    setState(() => _loadingDevices = true);
    try {
      final value = await _accountChannel.invokeMapMethod<String, dynamic>('devices');
      if (mounted) setState(() => _devices = value);
    } on PlatformException {
      // A subscription without Remnawave access has no device list; keep the section hidden.
      if (mounted) setState(() => _devices = null);
    } catch (e) {
      if (mounted) setState(() => _devices = null);
    } finally {
      if (mounted) setState(() => _loadingDevices = false);
    }
  }

  Future<void> _unbindDevice(String hwid) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Отвязать устройство?'),
        content: const Text('Устройство потеряет доступ, пока не подключится снова. Освободится один слот из лимита.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ОТМЕНА')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ОТВЯЗАТЬ')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _perform(() async {
      await _accountChannel.invokeMethod('device_delete', {'hwid': hwid});
      setState(() => _notice = 'Устройство отвязано');
      await _loadDevices();
    });
  }

  Future<void> _payAgain(String orderId) => _perform(() async {
    final result = await _accountChannel.invokeMapMethod<String, dynamic>('pay_order', {'order_id': orderId}) ?? {};
    final url = result['payment_url']?.toString() ?? '';
    if (url.isEmpty) throw Exception('Сервер не вернул ссылку на оплату');
    await _accountChannel.invokeMethod('open_payment', {'url': url});
    if (mounted) setState(() => _notice = 'Открыли оплату заказа #$orderId. После платежа нажмите «Проверить оплату».');
  });

  Future<void> _copyPaymentLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) setState(() => _notice = 'Ссылка на оплату скопирована');
  }

  Future<void> _forgotPassword() async {
    final controller = TextEditingController(text: _email.text.trim());
    final address = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Восстановление пароля'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Пришлём ссылку для смены пароля на email аккаунта.', style: TextStyle(fontSize: 13)),
          const SizedBox(height: 12),
          TextField(controller: controller, keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.alternate_email_rounded))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('ОТМЕНА')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('ОТПРАВИТЬ')),
        ],
      ),
    );
    if (address == null || address.isEmpty) return;
    await _perform(() async {
      await _accountChannel.invokeMethod('forgot_password', {'email': address});
      setState(() => _notice = 'Если аккаунт существует, письмо со ссылкой уже отправлено на $address');
    });
  }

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

  Future<void> _buy(Map<String, dynamic> plan) async {
    if (!_authorized) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Войдите в аккаунт или создайте его — подписка привязана к аккаунту'),
      ));
      return;
    }
    await _perform(() async {
      final result = await _accountChannel.invokeMapMethod<String, dynamic>(
          'create_order', {'plan_id': plan['id'], 'promo': _promoApplied}) ?? {};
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
  }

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
        MPageHeader(
          title: 'Подписка',
          subtitle: 'Тарифы, аккаунт и платежи',
          trailing: IconButton(
            onPressed: _authorized ? _loadOrders : null,
            tooltip: 'Обновить',
            icon: Icon(Icons.refresh_rounded, size: 20, color: M.muted),
          ),
        ),
        const SizedBox(height: 8),
        if (_hasSummary) ...[
          _subscriptionCard(),
          const SizedBox(height: 12),
        ],
        if (!_authorized) ...[
          _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.phone_iphone_rounded, color: _accountAccent, size: 18),
              const SizedBox(width: 8),
              const Expanded(child: Text('Уже есть подписка?', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13))),
            ]),
            const SizedBox(height: 6),
            Text('Откройте кабинет на сайте, выберите AlphaVPN и нажмите «Добавить в AlphaVPN» — приложение войдёт в аккаунт само, пароль вводить не нужно. Эту форму используйте, только если входите вручную.',
                style: TextStyle(color: _accountText, fontSize: 11, height: 1.35)),
          ])),
          const SizedBox(height: 12),
          _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_registerMode ? 'Регистрация' : 'Вход в аккаунт', style: mText(size: 17, weight: FontWeight.w600)),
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
              Text('Минимум 10 символов.', style: TextStyle(color: _accountText, fontSize: 10)),
              const SizedBox(height: 4),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 34,
                  height: 34,
                  child: Checkbox(
                    value: _acceptedTerms,
                    onChanged: (value) => setState(() => _acceptedTerms = value ?? false),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                Expanded(child: Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Wrap(children: [
                    Text('Принимаю ', style: TextStyle(fontSize: 12, color: _accountText)),
                    InkWell(onTap: () => _openDoc(_offerUrl), child: Text('оферту', style: TextStyle(fontSize: 12, color: _accountAccent, decoration: TextDecoration.underline))),
                    Text(' и ', style: TextStyle(fontSize: 12, color: _accountText)),
                    InkWell(onTap: () => _openDoc(_privacyUrl), child: Text('политику конфиденциальности', style: TextStyle(fontSize: 12, color: _accountAccent, decoration: TextDecoration.underline))),
                  ]),
                )),
              ]),
            ],
            const SizedBox(height: 14),
            SizedBox(width: double.infinity, height: 50, child: FilledButton(onPressed: _busy ? null : _authenticate, child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(_registerMode ? 'Создать аккаунт' : 'Войти'))),
            Center(child: TextButton(onPressed: _busy ? null : () => setState(() { _registerMode = !_registerMode; _error = null; _notice = null; }), child: Text(_registerMode ? 'Уже есть аккаунт? Войти' : 'Нет аккаунта? Зарегистрироваться', style: TextStyle(color: _accountAccent, fontSize: 12)))),
            if (!_registerMode) Center(child: TextButton(onPressed: _busy ? null : _forgotPassword,
              child: Text('Забыли пароль?', style: TextStyle(color: _accountText, fontSize: 12)))),
            const SizedBox(height: 4),
            Wrap(alignment: WrapAlignment.center, children: [
              TextButton(onPressed: () => _openDoc(_offerUrl), child: Text('Оферта', style: TextStyle(color: _accountText, fontSize: 11))),
              TextButton(onPressed: () => _openDoc(_privacyUrl), child: Text('Политика конфиденциальности', style: TextStyle(color: _accountText, fontSize: 11))),
            ]),
          ])),
        ] else ...[
          _card(Row(children: [
            CircleAvatar(backgroundColor: alphaPalette.background, child: Icon(Icons.verified_user_rounded, color: _accountAccent)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Вы вошли в AlphaVPN', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
              const SizedBox(height: 4),
              Text(_signedInEmail, style: TextStyle(color: _accountText, fontSize: 11)),
            ])),
            const Icon(Icons.check_circle_rounded, color: Color(0xFF7DB69B)),
          ])),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: TextButton.icon(onPressed: _busy ? null : _logout, icon: const Icon(Icons.logout_rounded, size: 17), label: const Text('Выйти из аккаунта'))),
        ],
        const SizedBox(height: 14),
        MSection('Тарифы',
            trailing: _loadingPlans
                ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: _accountAccent))
                : (!_authorized ? Text('нужен аккаунт', style: mText(size: 12, color: M.muted)) : null)),
        _promoCard(),
        const SizedBox(height: 9),
        for (final plan in _plans) _planCard(plan),
        const SizedBox(height: 8),
        _card(Row(children: [
          Icon(Icons.lock_outline_rounded, color: _accountAccent, size: 19),
          SizedBox(width: 9),
          Expanded(child: Text('Оплата проходит через Platega. Данные банковской карты не сохраняются в AlphaVPN.', style: TextStyle(color: _accountText, fontSize: 13))),
        ])),
        if (_authorized) ...[
          const SizedBox(height: 17),
          MSection('История заказов',
              trailing: IconButton(
                onPressed: _loadingOrders ? null : _loadOrders,
                icon: Icon(Icons.refresh_rounded, size: 18, color: M.muted),
                tooltip: 'Обновить',
              )),
          if (_loadingOrders && _orders.isEmpty) const Center(child: Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator(strokeWidth: 2))),
          if (!_loadingOrders && _orders.isEmpty) _card(Text('Заказов пока нет. Выберите тариф выше, чтобы оформить подписку.', style: TextStyle(color: _accountText, fontSize: 12))),
          for (final order in _orders.take(10)) _orderCard(order),
        ],
        if (_authorized && (_devices != null || _loadingDevices)) ...[
          const SizedBox(height: 17),
          MSection('Устройства',
              trailing: _loadingDevices
                  ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: _accountAccent))
                  : IconButton(
                      onPressed: _loadDevices,
                      icon: Icon(Icons.refresh_rounded, size: 18, color: M.muted),
                      tooltip: 'Обновить',
                    )),
          _devicesCard(),
        ],
        if (_authorized && _notice != null) _message(_notice!, false),
        if (_authorized && _error != null) _message(_error!, true),
        const SizedBox(height: 16),
      ],
      ),
    );
  }

  bool get _hasSummary => widget.access.isNotEmpty || widget.expiry != '—' || widget.traffic != '—';

  Widget _subscriptionCard() => _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [
      MPill(active: widget.connected, text: widget.guest ? 'Пробный доступ' : widget.connected ? 'VPN активен' : 'VPN выключен'),
      const Spacer(),
      Icon(widget.guest ? Icons.card_giftcard_rounded : Icons.workspace_premium_rounded, size: 18, color: M.muted),
    ]),
    const SizedBox(height: 14),
    Text(widget.access.isEmpty ? '—' : widget.access, style: mText(size: 17, weight: FontWeight.w600, height: 1.25)),
    const SizedBox(height: 14),
    Row(children: [
      Expanded(child: MKeyValue(label: 'действует до', value: widget.expiry)),
      Expanded(child: MKeyValue(label: 'трафик', value: widget.traffic)),
      Expanded(child: MKeyValue(label: 'лимит', value: widget.limit)),
    ]),
    if (_devices != null || widget.devicesText.isNotEmpty) ...[
      const SizedBox(height: 10),
      Row(children: [
        Icon(Icons.devices_rounded, color: _accountText, size: 15),
        const SizedBox(width: 6),
        Text('Устройства: ${widget.devicesText.isNotEmpty ? widget.devicesText : '${_devices!['total'] ?? 0} из ${_devices!['limit'] ?? 0}'}',
          style: TextStyle(fontSize: 12, color: _accountText, fontWeight: FontWeight.w700)),
      ]),
    ],
    if (_authorized && !widget.guest) ...[
      const SizedBox(height: 6),
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
        onPressed: _openWebCabinet,
        style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4)),
        icon: Icon(Icons.open_in_new_rounded, size: 15, color: _accountAccent),
        label: Text('Кабинет на сайте', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _accountAccent)),
      )),
    ],
  ]));

  Future<void> _openWebCabinet() async {
    try {
      await _accountChannel.invokeMethod('open_web_cabinet');
    } catch (e) {
      setState(() => _error = 'Не удалось открыть кабинет: $e');
    }
  }

  Widget _devicesCard() {
    final devices = (_devices?['devices'] as List?)?.cast<Map>() ?? const [];
    if (_loadingDevices && devices.isEmpty) {
      return _card(const Center(child: Padding(padding: EdgeInsets.all(10), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))));
    }
    if (devices.isEmpty) {
      return _card(Text('Активных устройств нет. Устройство появится здесь после первого подключения.',
        style: TextStyle(fontSize: 12, color: _accountText)));
    }
    return _card(Column(children: [
      for (final device in devices) Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Icon(Icons.smartphone_rounded, color: _accountAccent, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((device['model']?.toString().isNotEmpty ?? false) ? device['model'].toString() : 'Устройство',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text([device['platform']?.toString() ?? '', device['os_version']?.toString() ?? '']
                .where((part) => part.isNotEmpty).join(' · '),
              style: TextStyle(fontSize: 11, color: _accountText)),
          ])),
          IconButton(
            onPressed: _busy ? null : () => _unbindDevice(device['hwid']?.toString() ?? ''),
            icon: const Icon(Icons.link_off_rounded, size: 19),
            tooltip: 'Отвязать',
          ),
        ]),
      ),
    ]));
  }

  Widget _promoCard() {
    final applied = _promoApplied.isNotEmpty;
    return _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.local_offer_outlined, color: _accountAccent, size: 17),
        const SizedBox(width: 7),
        Text('Промокод', style: mText(size: 13.5, weight: FontWeight.w500)),
        const Spacer(),
        if (applied)
          Text('−$_promoPercent%', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF8EB9A5))),
      ]),
      const SizedBox(height: 9),
      Row(children: [
        Expanded(child: TextField(
          key: const ValueKey('promo-field'),
          controller: _promo,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _applyPromo(),
          decoration: const InputDecoration(
            isDense: true,
            hintText: 'ALPHA10',
            prefixIcon: Icon(Icons.confirmation_number_outlined),
          ),
        )),
        const SizedBox(width: 8),
        SizedBox(height: 44, child: FilledButton(
          onPressed: _promoBusy ? null : _applyPromo,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16)),
          child: _promoBusy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(applied ? 'Сбросить' : 'Применить'),
        )),
      ]),
    ]));
  }

  Widget _planCard(Map<String, dynamic> plan) {
    final price = _priceOf(plan);
    final basePrice = (plan['price'] as num?)?.toInt() ?? 0;
    final days = (plan['days'] as num?)?.toInt() ?? 0;
    final months = days >= 365 ? 12 : (days / 30).round().clamp(1, 12);
    final perMonth = (price / months).round();
    final popular = plan['popular'] == true;
    final description = plan['description']?.toString() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(23),
          border: Border.all(color: popular ? _accountAccent.withOpacity(.55) : Colors.transparent, width: 1.4),
        ),
        child: _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: alphaPalette.background, borderRadius: BorderRadius.circular(13)), child: Icon(Icons.shield_outlined, color: _accountAccent, size: 21)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(plan['name']?.toString() ?? 'Тариф', style: mText(size: 15, weight: FontWeight.w600))),
                if (popular) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: _accountAccent.withOpacity(.16), borderRadius: BorderRadius.circular(7)),
                    child: Text('Популярный', style: mText(size: 10.5, weight: FontWeight.w600, color: _accountAccent)),
                  ),
                ],
              ]),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(description, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: _accountText)),
              ],
            ])),
          ]),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('$price ₽', style: mText(size: 22, weight: FontWeight.w600, spacing: -.6)),
            if (price != basePrice) ...[
              const SizedBox(width: 7),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text('$basePrice ₽', style: TextStyle(fontSize: 12, color: _accountText, decoration: TextDecoration.lineThrough)),
              ),
            ],
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text('≈ $perMonth ₽/мес', textAlign: TextAlign.end, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: _accountText, fontWeight: FontWeight.w700)),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton(
              onPressed: _busy ? null : () => _buy(plan),
              child: Text('Купить за $price ₽'),
            ),
          ),
        ])),
      ),
    );
  }

  Widget _orderCard(Map<String, dynamic> order) {
    final id = (order['id'] ?? order['order_id'] ?? '').toString();
    final status = (order['status'] ?? order['payment_status'] ?? 'unknown').toString();
    final paid = status.toLowerCase() == 'paid';
    final title = (order['plan_name'] ?? order['plan_id'] ?? 'Подписка').toString();
    final amount = order['amount']?.toString() ?? '—';
    final created = _date(order['created_at']);
    final paymentUrl = order['payment_url']?.toString() ?? '';
    final promoCode = order['promo_code']?.toString() ?? '';
    final promoPercent = int.tryParse(order['promo_percent']?.toString() ?? '') ?? 0;
    final hasSubscription = (order['subscription_url']?.toString() ?? '').isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900))),
          Text(_status(status), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: paid ? const Color(0xFF8EB9A5) : _accountAccent)),
        ]),
        const SizedBox(height: 5),
        Text('$amount ₽ • $created • Заказ $id', style: TextStyle(fontSize: 13, color: _accountText)),
        if (promoCode.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 5), child: Row(children: [
            Icon(Icons.local_offer_rounded, size: 14, color: _accountAccent),
            const SizedBox(width: 5),
            Text('Промокод $promoCode${promoPercent > 0 ? ' · −$promoPercent%' : ''}', style: TextStyle(fontSize: 12, color: _accountAccent, fontWeight: FontWeight.w700)),
          ])),
        if (hasSubscription) const Padding(padding: EdgeInsets.only(top: 7), child: Row(children: [Icon(Icons.check_circle_outline_rounded, size: 15, color: Color(0xFF8EB9A5)), SizedBox(width: 6), Text('Подписка активирована', style: TextStyle(fontSize: 12, color: Color(0xFF8EB9A5), fontWeight: FontWeight.w700))])),
        if (!paid && id.isNotEmpty) Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            if (paymentUrl.isNotEmpty) ...[
              TextButton.icon(onPressed: _busy ? null : () => _copyPaymentLink(paymentUrl),
                icon: const Icon(Icons.link_rounded, size: 16), label: const Text('Ссылка', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500))),
              const SizedBox(width: 4),
            ],
            if (paymentUrl.isNotEmpty)
              FilledButton.icon(onPressed: _busy ? null : () => _payAgain(id),
                icon: const Icon(Icons.credit_card_rounded, size: 16), label: const Text('Оплатить', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
            TextButton.icon(onPressed: _busy ? null : () => _checkOrder(id),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Проверить', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500))),
          ]),
        ),
      ])),
    );
  }

  Widget _card(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: M.card,
      borderRadius: BorderRadius.circular(M.radius),
      border: Border.all(color: M.line),
      boxShadow: M.shadow,
    ),
    child: child,
  );

  Widget _message(String value, bool error) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: (error ? M.red : M.accent).withValues(alpha: .08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: (error ? M.red : M.accent).withValues(alpha: .3)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(error ? Icons.warning_amber_rounded : Icons.check_circle_outline_rounded, color: error ? M.red : M.accent, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(value, style: mText(size: 12, color: error ? M.red : M.accent, height: 1.4))),
      ]),
    ),
  );
}
