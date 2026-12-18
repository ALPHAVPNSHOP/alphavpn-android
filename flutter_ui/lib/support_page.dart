import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'alpha_theme.dart';

const _channel = MethodChannel('alphavpn/native');

Color get _line => alphaPalette.line;
Color get _text => alphaPalette.muted;
Color get _accent => alphaPalette.accent;
Color get _panel => alphaPalette.panel;

/// Support tickets: the same ones the operator answers in the admin panel.
class SupportPage extends StatefulWidget {
  const SupportPage({
    super.key,
    required this.header,
    required this.signedIn,
    required this.accountEmail,
    this.onOpenLog,
  });

  final Widget header;
  final bool signedIn;
  final String accountEmail;
  final VoidCallback? onOpenLog;

  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  final TextEditingController _subject = TextEditingController();
  final TextEditingController _message = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _reply = TextEditingController();

  List<Map<String, dynamic>> _tickets = const [];
  List<Map<String, dynamic>> _messages = const [];
  Map<String, dynamic>? _open;
  bool _loading = true;
  bool _sending = false;
  bool _composing = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    _email.dispose();
    _reply.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final data = await _channel.invokeMapMethod<String, dynamic>('support_list') ?? const {};
      final raw = (data['tickets'] as List?) ?? const [];
      if (!mounted) return;
      setState(() {
        _tickets = raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _humanize(e);
      });
    }
  }

  Future<void> _create() async {
    final subject = _subject.text.trim();
    final message = _message.text.trim();
    if (subject.isEmpty || message.isEmpty) {
      setState(() => _error = 'Заполните тему и описание');
      return;
    }
    setState(() {
      _sending = true;
      _error = '';
    });
    try {
      final response = await _channel.invokeMapMethod<String, dynamic>('support_create', {
        'subject': subject,
        'message': message,
        'email': _email.text.trim(),
      }) ?? const {};
      if (!mounted) return;
      _subject.clear();
      _message.clear();
      setState(() {
        _sending = false;
        _composing = false;
      });
      final id = response['id']?.toString() ?? '';
      await _load();
      if (id.isNotEmpty) {
        await _openTicket({'id': id, 'subject': subject, 'status': 'open'});
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = _humanize(e);
      });
    }
  }

  Future<void> _openTicket(Map<String, dynamic> ticket) async {
    setState(() {
      _open = ticket;
      _messages = const [];
      _loading = true;
      _error = '';
    });
    try {
      final data = await _channel.invokeMapMethod<String, dynamic>('support_ticket', {'id': ticket['id']}) ?? const {};
      final raw = (data['messages'] as List?) ?? const [];
      if (!mounted) return;
      setState(() {
        _messages = raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _open = Map<String, dynamic>.from((data['ticket'] as Map?) ?? ticket);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _humanize(e);
      });
    }
  }

  Future<void> _send() async {
    final id = _open?['id']?.toString() ?? '';
    final message = _reply.text.trim();
    if (id.isEmpty || message.isEmpty) return;
    setState(() {
      _sending = true;
      _error = '';
    });
    try {
      await _channel.invokeMethod('support_reply', {'id': id, 'message': message});
      _reply.clear();
      if (!mounted) return;
      setState(() => _sending = false);
      await _openTicket({'id': id, 'subject': _open?['subject'] ?? '', 'status': 'open'});
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = _humanize(e);
      });
    }
  }

  static String _humanize(Object error) {
    if (error is PlatformException) return error.message ?? 'Не удалось выполнить запрос';
    return error.toString().replaceFirst('Exception: ', '');
  }

  static String _when(Object? value) {
    final raw = value?.toString() ?? '';
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    final local = parsed.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}.${two(local.month)} ${two(local.hour)}:${two(local.minute)}';
  }

  static String _statusLabel(String status) => switch (status) {
        'answered' => 'Ответили',
        'closed' => 'Закрыт',
        _ => 'Открыт',
      };

  static Color _statusColor(String status) => switch (status) {
        'answered' => const Color(0xFF6FBF9B),
        'closed' => const Color(0xFF8A8A9A),
        _ => const Color(0xFFE0A15A),
      };

  @override
  Widget build(BuildContext context) {
    if (_open != null) return _threadView();
    if (_composing) return _composeView();
    return _listView();
  }

  Widget _listView() {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
      children: [
        widget.header,
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _line),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.support_agent_rounded, color: _accent, size: 20),
              const SizedBox(width: 9),
              const Expanded(
                child: Text('Поддержка AlphaVPN', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
              ),
            ]),
            const SizedBox(height: 8),
            Text(
              'Напишите здесь — обращение попадёт в ту же очередь, что и с сайта. '
              'Ответ приходит в этот экран, дублировать на почту не нужно.',
              style: TextStyle(color: _text, fontSize: 12, height: 1.45),
            ),
          ]),
        ),
        if (widget.onOpenLog != null) ...[
          const SizedBox(height: 10),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onOpenLog,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
              decoration: BoxDecoration(
                color: _panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _line),
              ),
              child: Row(children: [
                Icon(Icons.receipt_long_rounded, size: 18, color: _text),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Журнал событий', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text('Приложите к обращению, если поддержка попросит',
                        style: TextStyle(fontSize: 11.5, color: _text, height: 1.3)),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, size: 18, color: _text),
              ]),
            ),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => setState(() {
            _composing = true;
            _error = '';
          }),
          icon: const Icon(Icons.edit_rounded, size: 18),
          label: const Text('НОВОЕ ОБРАЩЕНИЕ'),
        ),
        if (_error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(_error, style: const TextStyle(color: Color(0xFFE08A6A), fontSize: 12.5, height: 1.4)),
        ],
        const SizedBox(height: 16),
        if (_loading)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 30),
            child: Center(child: CircularProgressIndicator(color: _accent)),
          )
        else if (_tickets.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              widget.signedIn
                  ? 'Обращений пока нет. Опишите проблему — ответим здесь.'
                  : 'В гостевом режиме здесь видны только обращения, созданные с этого телефона.',
              style: TextStyle(color: _text, fontSize: 12.5, height: 1.45),
            ),
          )
        else
          ..._tickets.map(_ticketRow),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () async {
            await _channel.invokeMethod('open_support_email').catchError((_) => null);
          },
          child: Text('Написать на alphavpn@bk.ru', style: TextStyle(color: _text, fontSize: 12.5)),
        ),
      ],
    );
  }

  Widget _ticketRow(Map<String, dynamic> ticket) {
    final status = ticket['status']?.toString() ?? 'open';
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: _panel,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openTicket(ticket),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _line),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    ticket['subject']?.toString() ?? 'Без темы',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${ticket['id']} · ${_when(ticket['updated_at'] ?? ticket['created_at'])}',
                    style: TextStyle(color: _text, fontSize: 11.5),
                  ),
                ]),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: _statusColor(status).withOpacity(.14),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  _statusLabel(status),
                  style: TextStyle(color: _statusColor(status), fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _composeView() {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
      children: [
        Row(children: [
          IconButton(
            onPressed: () => setState(() => _composing = false),
            icon: Icon(Icons.arrow_back_rounded, color: _text),
          ),
          const SizedBox(width: 4),
          const Expanded(
            child: Text('Новое обращение', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -.4)),
          ),
        ]),
        const SizedBox(height: 12),
        _field(_subject, 'Тема', 'Например: не подключается на Wi-Fi'),
        const SizedBox(height: 10),
        if (!widget.signedIn) ...[
          _field(
            _email,
            'Email для ответа',
            widget.accountEmail.isNotEmpty ? widget.accountEmail : 'you@example.com',
            keyboard: TextInputType.emailAddress,
          ),
          const SizedBox(height: 10),
        ],
        _field(_message, 'Опишите проблему', 'Что происходит, на каком устройстве, что уже пробовали', lines: 6),
        if (_error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(_error, style: const TextStyle(color: Color(0xFFE08A6A), fontSize: 12.5, height: 1.4)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _sending ? null : _create,
          child: _sending
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('ОТПРАВИТЬ'),
        ),
      ],
    );
  }

  Widget _threadView() {
    final ticket = _open ?? const <String, dynamic>{};
    final status = ticket['status']?.toString() ?? 'open';
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
      children: [
        Row(children: [
          IconButton(
            onPressed: () async {
              setState(() => _open = null);
              await _load();
            },
            icon: Icon(Icons.arrow_back_rounded, color: _text),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                ticket['subject']?.toString() ?? 'Обращение',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -.3),
              ),
              const SizedBox(height: 3),
              Text(
                '${ticket['id'] ?? ''} · ${_statusLabel(status)}',
                style: TextStyle(color: _statusColor(status), fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        if (_loading)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 30),
            child: Center(child: CircularProgressIndicator(color: _accent)),
          )
        else
          ..._messages.map(_messageBubble),
        if (_error.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(_error, style: const TextStyle(color: Color(0xFFE08A6A), fontSize: 12.5, height: 1.4)),
        ],
        const SizedBox(height: 14),
        if (status == 'closed')
          Text(
            'Обращение закрыто. Если проблема вернулась — создайте новое.',
            style: TextStyle(color: _text, fontSize: 12.5, height: 1.4),
          )
        else ...[
          _field(_reply, 'Сообщение', 'Допишите, если появились детали', lines: 3),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _sending ? null : _send,
            child: _sending
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('ОТПРАВИТЬ'),
          ),
        ],
      ],
    );
  }

  Widget _messageBubble(Map<String, dynamic> message) {
    final admin = (message['author']?.toString() ?? '') == 'admin';
    return Align(
      alignment: admin ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(
          color: admin ? _panel : _accent.withOpacity(.16),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: admin ? _line : _accent.withOpacity(.35)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            admin ? 'Поддержка · ${_when(message['created_at'])}' : 'Вы · ${_when(message['created_at'])}',
            style: TextStyle(color: _text, fontSize: 10.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          Text(message['body']?.toString() ?? '', style: const TextStyle(fontSize: 13.5, height: 1.45)),
        ]),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    String hint, {
    int lines = 1,
    TextInputType? keyboard,
  }) {
    return TextField(
      controller: controller,
      minLines: lines,
      maxLines: lines,
      keyboardType: keyboard ?? TextInputType.text,
      style: const TextStyle(fontSize: 13.5),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: _panel,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: _line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: _line)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: _accent)),
        isDense: true,
      ),
    );
  }
}
