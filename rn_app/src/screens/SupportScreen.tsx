import React, { useCallback, useEffect, useState } from 'react';
import { Text, View } from 'react-native';
import { useAccount } from '../data/account';
import { useTheme } from '../theme/ThemeProvider';
import { Field, Hint, Notice } from '../ui/field';
import { call } from '../native';
import { Card, PrimaryButton, Row, Screen, SectionTitle, Tag, Title } from '../ui/kit';

type Ticket = { id: string; subject: string; status: string; created_at?: string };
type Message = { author?: string; body?: string; created_at?: string };
type TicketDetail = Ticket & { messages?: Message[] };

const STATUS_LABEL: Record<string, string> = {
  answered: 'ответили',
  closed: 'закрыт',
  open: 'открыт',
};

function statusLabel(status: string): string {
  return STATUS_LABEL[(status ?? '').toLowerCase()] ?? 'открыт';
}

export function SupportScreen(): React.JSX.Element {
  const { theme } = useTheme();
  const { authenticated } = useAccount();
  const [view, setView] = useState<'list' | 'new' | 'thread'>('list');
  const [tickets, setTickets] = useState<Ticket[]>([]);
  const [guest, setGuest] = useState(false);
  const [openTicket, setOpenTicket] = useState<TicketDetail | null>(null);
  const [subject, setSubject] = useState('');
  const [message, setMessage] = useState('');
  const [email, setEmail] = useState('');
  const [reply, setReply] = useState('');
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const loadList = useCallback(async () => {
    try {
      const data = await call<{ guest: boolean; tickets: Ticket[] }>('support_list');
      setGuest(data?.guest === true);
      setTickets(Array.isArray(data?.tickets) ? data.tickets : []);
      setError(null);
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    }
  }, []);

  const loadTicket = useCallback(async (id: string) => {
    try {
      const detail = await call<TicketDetail>('support_ticket', { id });
      setOpenTicket(detail);
      setView('thread');
      setError(null);
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    }
  }, []);

  useEffect(() => {
    loadList();
  }, [loadList]);

  const run = useCallback(async (action: () => Promise<void>) => {
    setBusy(true);
    setError(null);
    setNotice(null);
    try {
      await action();
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }, []);

  const sendNew = () =>
    run(async () => {
      const created = await call<{ id?: string; token?: string }>('support_create', {
        subject: subject.trim(),
        message: message.trim(),
        email: email.trim(),
      });
      setSubject('');
      setMessage('');
      setNotice('Обращение отправлено');
      await loadList();
      if (created?.id) {
        await loadTicket(created.id);
      } else {
        setView('list');
      }
    });

  const sendReply = () =>
    run(async () => {
      if (!openTicket) {
        return;
      }
      await call('support_reply', { id: openTicket.id, message: reply.trim() });
      setReply('');
      await loadTicket(openTicket.id);
    });

  if (view === 'new') {
    return (
      <Screen>
        <View style={{ paddingTop: 10 }}>
          <Title>Новое обращение</Title>
        </View>
        <Field label="Тема" value={subject} onChangeText={setSubject} placeholder="Например: не подключается на Wi-Fi" autoCapitalize="sentences" />
        <Field label="Сообщение" value={message} onChangeText={setMessage} placeholder="Что случилось и что уже пробовали" autoCapitalize="sentences" />
        {guest || !authenticated ? (
          <Field
            label="Email для ответа"
            value={email}
            onChangeText={setEmail}
            placeholder="you@example.com"
            keyboard="email-address"
          />
        ) : null}
        <Notice text={notice} tone="ok" />
        <Notice text={error} tone="error" />
        <PrimaryButton
          label={busy ? 'Отправляем…' : 'Отправить'}
          onPress={busy ? undefined : sendNew}
          style={{ marginTop: 18 }}
        />
        <PrimaryButton label="К списку" tone="ghost" onPress={() => setView('list')} style={{ marginTop: 10 }} />
      </Screen>
    );
  }

  if (view === 'thread' && openTicket) {
    const messages = Array.isArray(openTicket.messages) ? openTicket.messages : [];
    return (
      <Screen>
        <View style={{ paddingTop: 10 }}>
          <Title>{openTicket.subject || 'Обращение'}</Title>
        </View>
        <Tag label={statusLabel(openTicket.status)} />
        <Notice text={error} tone="error" />
        <Notice text={notice} tone="ok" />

        <View style={{ marginTop: 14, gap: 10 }}>
          {messages.length === 0 ? (
            <Card>
              <Row last title="Пока без сообщений" subtitle="ответ придёт сюда" />
            </Card>
          ) : (
            messages.map((item, index) => {
              const admin = (item.author ?? '') === 'admin';
              return (
                <View
                  key={`${index}-${item.created_at ?? ''}`}
                  style={{
                    alignSelf: admin ? 'flex-start' : 'flex-end',
                    maxWidth: '92%',
                    backgroundColor: admin ? theme.card : theme.card2,
                    borderRadius: 14,
                    borderWidth: 1,
                    borderColor: theme.line,
                    paddingVertical: 11,
                    paddingHorizontal: 13,
                  }}>
                  <Text style={{ color: theme.muted, fontSize: 10.5, fontWeight: '700', marginBottom: 4, textTransform: 'uppercase' }}>
                    {admin ? 'поддержка' : 'вы'}
                    {item.created_at ? ` · ${item.created_at}` : ''}
                  </Text>
                  <Text style={{ color: theme.text, fontSize: 13, lineHeight: 19 }}>{item.body ?? ''}</Text>
                </View>
              );
            })
          )}
        </View>

        {(openTicket.status ?? '').toLowerCase() === 'closed' ? (
          <Hint>Обращение закрыто. Если проблема осталась — создайте новое.</Hint>
        ) : (
          <>
            <Field label="Ответ" value={reply} onChangeText={setReply} placeholder="Напишите сообщение" autoCapitalize="sentences" />
            <PrimaryButton
              label={busy ? 'Отправляем…' : 'Отправить'}
              onPress={busy ? undefined : sendReply}
              style={{ marginTop: 14 }}
            />
          </>
        )}
        <PrimaryButton
          label="К списку"
          tone="ghost"
          onPress={() => {
            setOpenTicket(null);
            setView('list');
            loadList();
          }}
          style={{ marginTop: 10 }}
        />
      </Screen>
    );
  }

  return (
    <Screen>
      <View style={{ paddingTop: 10 }}>
        <Title>Поддержка</Title>
      </View>
      <Hint>
        Отвечаем на русском, обычно в течение дня. Чем подробнее опишете проблему и модель
        телефона, тем быстрее разберёмся.
      </Hint>

      <Notice text={notice} tone="ok" />
      <Notice text={error} tone="error" />

      <PrimaryButton label="Новое обращение" onPress={() => setView('new')} style={{ marginTop: 16 }} />

      <SectionTitle>Мои обращения</SectionTitle>
      <Card>
        {tickets.length === 0 ? (
          <Row last title="Обращений нет" subtitle="создайте первое, если что-то не работает" />
        ) : (
          tickets.map((ticket, index) => (
            <Row
              key={ticket.id || String(index)}
              last={index === tickets.length - 1}
              onPress={() => loadTicket(ticket.id)}
              title={ticket.subject || 'Обращение'}
              subtitle={ticket.created_at || `#${ticket.id}`}
              trailing={<Tag label={statusLabel(ticket.status)} tone={statusLabel(ticket.status) === 'ответили' ? 'red' : 'grey'} />}
            />
          ))
        )}
      </Card>

      <SectionTitle>Другие способы</SectionTitle>
      <Card>
        <Row
          icon="doc"
          title="Написать на почту"
          subtitle="alphavpn@bk.ru"
          onPress={() => call('open_support_email').catch(() => undefined)}
          last
        />
      </Card>
    </Screen>
  );
}
