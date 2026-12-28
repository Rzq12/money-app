// Regression tests for the QA fixes that the first two files do not already cover.
import { describe, it, expect, vi, afterEach } from 'vitest';
import { fresh } from './setup.js';

const T = (y, m, d, h = 12, mi = 0) => new Date(y, m - 1, d, h, mi).getTime();

describe('recurring schedules', () => {
  it('BUG-015: resuming a paused schedule waits for its next date', async () => {
    const { nextAfter } = await fresh();
    // Monthly on the 5th, paused since September; resumed on Nov 18 -> Dec 5, not today.
    expect(nextAfter(T(2026, 9, 5, 9), 'monthly', 5, T(2026, 11, 18))).toBe(T(2026, 12, 5, 9));
  });
  it('BUG-002: a pause made on another device wins over the schedule moving on here', async () => {
    const { store, runRecurring } = await fresh();
    store.put({ id: 'r1', kind: 'recurring', type: 'expense', amount: 1, categoryId: 'cat-food', accountId: 'acc-cash', bookId: 'book-default', freq: 'monthly', day: 1, next: T(2026, 11, 1, 9), active: true }, { at: 1000 });
    runRecurring(T(2026, 11, 18));
    store.merge([{ ...store.get().records.r1, next: T(2026, 11, 1, 9), active: false, updatedAt: 5000 }]);
    expect(store.get().records.r1.active).toBe(false);
  });
});

describe('store', () => {
  it('BUG-027: keepTime writes do not move updatedAt', async () => {
    const { store } = await fresh();
    store.put({ id: 'h1', kind: 'holding', price: 1 }, { at: 1234 });
    store.putMany([{ id: 'h1', price: 2 }], { keepTime: true });
    expect(store.get().records.h1).toMatchObject({ price: 2, updatedAt: 1234 });
  });
  it('BUG-018: erasing local data forgets the chat history', async () => {
    const { store, CHAT_KEY } = await fresh();
    localStorage.setItem(CHAT_KEY, '[{"role":"user","text":"hi"}]');
    store.resetAll();
    expect(localStorage.getItem(CHAT_KEY)).toBe(null);
  });
  it('BUG-008: storage full reports the error and keeps the old copy', async () => {
    const { store } = await fresh();
    const errors = []; store.onError((e) => errors.push(e.name));
    localStorage.full = true;
    expect(store.put({ id: 'z', kind: 'bill', amount: 1 })).toBe(null);
    expect(store.setSettings({ dark: true })).toBe(false);
    expect([errors.length, store.get().settings.dark, store.get().records.z]).toEqual([2, false, undefined]);
  });
});

describe('rates and transfers', () => {
  it('BUG-007: missingRates lists currencies without a rate', async () => {
    const { store, missingRates } = await fresh();
    store.put({ id: 'acc-usd', kind: 'account', type: 'debit', name: 'USD', currency: 'USD' });
    store.put({ id: 'acc-eur', kind: 'account', type: 'debit', name: 'EUR', currency: 'EUR' });
    store.put({ id: 'rate-EUR', kind: 'rate', code: 'EUR', rate: 17000 });
    expect(missingRates(store.get().records, 'IDR')).toEqual(['USD']);
  });
  it('same-currency transfers still move the full amount', async () => {
    const { store, accountBalances } = await fresh();
    store.put({ id: 't', kind: 'bill', type: 'transfer', amount: 5000, accountId: 'acc-cash', toAccountId: 'acc-bank', time: T(2026, 11, 18) });
    expect(accountBalances(store.get().records)['acc-bank']).toBe(5000);
  });
});

describe('quick entry', () => {
  it('BUG-016: a unit or Rp beats a bare number; otherwise the largest number wins', async () => {
    const { parseAmount } = await fresh();
    expect(parseAmount('gaji 5 juta tanggal 25')?.value).toBe(5e6);
    expect(parseAmount('beli 3 kopi 45000')?.value).toBe(45000);
    expect(parseAmount('Rp 12.500 parkir 2 jam')?.value).toBe(12500);
  });
  it('BUG-005: the new local export format reads back exactly', async () => {
    const { parseDate } = await fresh();
    expect(parseDate('2026-11-18 00:30')).toBe(T(2026, 11, 18, 0, 30));
  });
});

describe('sync helpers', () => {
  it('sameContent ignores updatedAt and empty values', async () => {
    const { _test } = await import('../src/sync.js');
    const a = { id: 'b', kind: 'bill', amount: 1, note: '', tags: [], updatedAt: 1 };
    expect(_test.sameContent(a, { id: 'b', kind: 'bill', amount: 1, deleted: false, updatedAt: 9 })).toBe(true);
    expect(_test.sameContent(a, { id: 'b', kind: 'bill', amount: 2, updatedAt: 1 })).toBe(false);
  });
});

describe('sign-up code', () => {
  const token = { access_token: 'a', refresh_token: 'r', expires_in: 3600, user: { id: 'u1', email: 'e@x.id' } };
  const mockFetch = (handler) => {
    const sent = [];
    globalThis.fetch = async (url, init) => {
      sent.push({ url, body: init?.body ? JSON.parse(init.body) : undefined });
      const [status, body] = handler(url);
      return { ok: status < 300, status, text: async () => JSON.stringify(body) };
    };
    return sent;
  };
  const rejected = [403, { code: 403, error_code: 'otp_expired', msg: 'Token has expired or is invalid' }];
  // The code is rejected; the password sign-in that follows gets [answer].
  const afterReject = (answer) => (url) => (url.includes('/auth/v1/verify') ? rejected : url.includes('grant_type=password') ? answer : [200, []]);
  it('verifySignup sends the e-mail code, signs in and says the e-mail is verified', async () => {
    const sent = mockFetch((url) => (url.includes('/auth/v1/verify') ? [200, token] : [200, []]));
    const { verifySignup, authLink } = await import('../src/sync.js');
    await verifySignup('e@x.id', '172874', 'password1');
    const v = sent.find((r) => r.url.includes('/auth/v1/verify'));
    expect(v.body).toEqual({ type: 'signup', email: 'e@x.id', token: '172874' });
    expect(sent.some((r) => r.url.includes('grant_type=password'))).toBe(false);
    expect(JSON.parse(localStorage.getItem('kasku.v2.sync')).session.user.id).toBe('u1');
    expect(authLink()).toEqual({ verified: 'now', email: 'e@x.id' });
  });
  it('a code used up by the link signs in with the password and says it was verified before', async () => {
    const sent = mockFetch(afterReject([200, token]));
    const { verifySignup, authLink } = await import('../src/sync.js');
    await verifySignup('e@x.id', '172874', 'password1');
    expect(sent.find((r) => r.url.includes('grant_type=password')).body).toEqual({ email: 'e@x.id', password: 'password1' });
    expect(JSON.parse(localStorage.getItem('kasku.v2.sync')).session.user.id).toBe('u1');
    expect(authLink()).toEqual({ verified: 'before', email: 'e@x.id' });
  });
  // The same answer whether the address is unconfirmed, unknown or someone else's.
  it.each(['email_not_confirmed', 'invalid_credentials'])('a wrong code stays a wrong code when the password sign-in says %s', async (code) => {
    mockFetch(afterReject([400, { code: 400, error_code: code, msg: code }]));
    const { verifySignup, authLink } = await import('../src/sync.js');
    await expect(verifySignup('e@x.id', '000000', 'password1')).rejects.toMatchObject({ status: 403, code: 'otp_expired' });
    expect(localStorage.getItem('kasku.v2.sync')).toBe(null);
    expect(authLink()).toBe(null);
  });
  it('does not call the code wrong when the password sign-in could not answer', async () => {
    mockFetch(afterReject([429, { code: 429, error_code: 'over_request_rate_limit', msg: 'Request rate limit reached' }]));
    const { verifySignup } = await import('../src/sync.js');
    await expect(verifySignup('e@x.id', '172874', 'password1')).rejects.toMatchObject({ status: 429 });
  });
  it('resendSignup asks for a new sign-up e-mail', async () => {
    const sent = mockFetch(() => [200, {}]);
    const { resendSignup } = await import('../src/sync.js');
    await resendSignup('e@x.id');
    expect(sent[0].url).toMatch(/\/auth\/v1\/resend$/);
    expect(sent[0].body).toEqual({ type: 'signup', email: 'e@x.id' });
  });
});

describe('links from e-mails', () => {
  // The auth server sends the browser back to the site with the outcome in the hash.
  const claims = Buffer.from(JSON.stringify({ email: 'e@x.id' })).toString('base64url');
  const good = `#access_token=h.${claims}.s&expires_at=4102444800&expires_in=3600&refresh_token=r&token_type=bearer&type=recovery`;
  const bad = '#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired&sb=';
  const visit = async (hash, handler = () => [200, []]) => {
    const seen = { urls: [], sent: [] };
    vi.stubGlobal('location', { hash, pathname: '/', search: '' });
    vi.stubGlobal('history', { replaceState: (a, b, url) => { seen.urls.push(url); location.hash = ''; } });
    vi.stubGlobal('fetch', async (url, init) => {
      seen.sent.push({ url, method: init?.method, auth: init?.headers?.Authorization, body: init?.body ? JSON.parse(init.body) : undefined });
      const [status, body] = handler(url);
      return { ok: status < 300, status, text: async () => JSON.stringify(body) };
    });
    return { ...seen, sync: await import('../src/sync.js') };
  };
  const saved = () => JSON.parse(localStorage.getItem('kasku.v2.sync'));
  afterEach(() => vi.unstubAllGlobals());

  it('is taken out of the address bar and asks for a new password', async () => {
    const { sync, urls } = await visit(good);
    expect(sync.authLink()).toMatchObject({ email: 'e@x.id', refresh_token: 'r' });
    expect(urls).toEqual(['/']);
  });
  it('saves the new password with the link\'s own token, then signs in', async () => {
    const { sync, sent } = await visit(good, (url) => (url.endsWith('/auth/v1/user') ? [200, { id: 'u1', email: 'e@x.id' }] : [200, []]));
    await sync.setNewPassword('password-baru');
    const put = sent.find((r) => r.url.endsWith('/auth/v1/user'));
    expect(put).toMatchObject({ method: 'PUT', auth: `Bearer h.${claims}.s`, body: { password: 'password-baru' } });
    expect(saved().session.user).toEqual({ id: 'u1', email: 'e@x.id' });
    expect(sync.authLink()).toBe(null);
  });
  it('keeps another signed-in account, whose unsent changes a switch would erase', async () => {
    localStorage.setItem('kasku.v2.sync', JSON.stringify({ owner: 'u2', session: { access_token: 'a2', refresh_token: 'r2', expires_at: 4e12, user: { id: 'u2', email: 'two@x.id' } } }));
    const { sync } = await visit(good, (url) => (url.endsWith('/auth/v1/user') ? [200, { id: 'u1', email: 'e@x.id' }] : [200, []]));
    expect(await sync.setNewPassword('password-baru')).toBe('other');
    expect(saved().session.user.id).toBe('u2');
  });
  it('an expired link, on arrival or on saving, says so', async () => {
    expect((await visit(bad)).sync.authLink()).toEqual({ expired: true });
    vi.resetModules();
    const { sync } = await visit(good, () => [403, { error_code: 'bad_jwt', msg: 'invalid JWT' }]);
    await expect(sync.setNewPassword('password-baru')).rejects.toMatchObject({ status: 403 });
    expect(sync.authLink()).toEqual({ expired: true });
  });

  describe('for a new account', () => {
    const jwt = `h.${Buffer.from(JSON.stringify({ sub: 'u1', email: 'e@x.id' })).toString('base64url')}.s`;
    const confirmed = `#access_token=${jwt}&expires_at=4102444800&expires_in=3600&refresh_token=r&token_type=bearer&type=signup`;
    const other = { owner: 'u2', session: { access_token: 'a2', refresh_token: 'r2', expires_at: 4e12, user: { id: 'u2', email: 'two@x.id' } } };
    const user = (url) => (url.endsWith('/auth/v1/user') ? [200, { id: 'u1', email: 'e@x.id' }] : [200, []]);

    it('says the e-mail is verified, and signs in only when asked to go on', async () => {
      const { sync, urls, sent } = await visit(confirmed, user);
      expect(sync.authLink()).toMatchObject({ verified: 'now', email: 'e@x.id', userId: 'u1' });
      expect(urls).toEqual(['/']);
      expect(saved()).toBe(null);
      await sync.openVerified();
      expect(sent.find((r) => r.url.endsWith('/auth/v1/user'))).toMatchObject({ auth: `Bearer ${jwt}` });
      expect(saved().session).toMatchObject({ access_token: jwt, refresh_token: 'r', user: { id: 'u1', email: 'e@x.id' } });
      expect(sync.authLink()).toBe(null);
    });
    it('keeps another signed-in account', async () => {
      localStorage.setItem('kasku.v2.sync', JSON.stringify(other));
      const { sync, sent } = await visit(confirmed, user);
      await sync.openVerified();
      expect(sent.some((r) => r.url.endsWith('/auth/v1/user'))).toBe(false);
      expect(saved().session.user.id).toBe('u2');
      expect(sync.authLink()).toBe(null);
    });
    it('goes to the sign-in screen, with local data untouched, when the server refuses its token', async () => {
      localStorage.setItem('kasku.v2.sync', JSON.stringify({ ...other, session: null }));
      const { sync } = await visit(confirmed, () => [403, { error_code: 'bad_jwt', msg: 'invalid JWT' }]);
      await sync.openVerified();
      expect(sync.authLink()).toBe(null);
      expect(saved()).toMatchObject({ owner: 'u2', session: null });
    });
    it('stays on the message when the server cannot be reached', async () => {
      const { sync } = await visit(confirmed, () => { throw new TypeError('Failed to fetch'); });
      await expect(sync.openVerified()).rejects.toThrow('Failed to fetch');
      expect(sync.authLink()).toMatchObject({ verified: 'now' });
    });
  });
  it('leaves the app\'s own addresses alone', async () => {
    const { sync, urls } = await visit('#/pengaturan?tab=dompet');
    expect(sync.authLink()).toBe(null);
    expect(urls).toEqual([]);
  });
});

describe('cards shown on the ledger', () => {
  it('leaves out the hidden ones and shows accounts added later', async () => {
    const { shownCards } = await fresh();
    const accounts = [{ id: 'a' }, { id: 'b' }, { id: 'c' }];
    expect(shownCards(accounts, {})).toEqual(accounts);
    expect(shownCards(accounts, { hiddenCards: ['b'] }).map((a) => a.id)).toEqual(['a', 'c']);
  });
});

describe('sheets', () => {
  afterEach(() => { vi.doUnmock('react-dom'); vi.unstubAllGlobals(); });
  it('open at the end of the body, so no page column can draw over them', async () => {
    const body = {}; const targets = [];
    vi.stubGlobal('document', { body, activeElement: null });
    vi.doMock('react-dom', () => ({ createPortal: (node, target) => { targets.push(target); return node; } }));
    const { createElement } = await import('react');
    const { renderToStaticMarkup } = await import('react-dom/server');
    const { Sheet } = await import('../src/ui.jsx');
    const html = renderToStaticMarkup(createElement(Sheet, { open: true, title: 'Pilih kartu', onClose() {} }, 'isi'));
    expect(html).toContain('aria-label="Pilih kartu"');
    expect(targets).toHaveLength(1);
    expect(targets[0]).toBe(body);
  });
});
