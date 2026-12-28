import React, { useRef, useState } from 'react';
import { store, useStore, live, nameOf, uid } from './store.js';
import { useT, CatIcon, Icon, Sheet, Segmented, IconPicker, confirmAsk, reduceMotion, useSlideDir } from './ui.jsx';
import { useSync, signIn, signUp, verifySignup, resendSignup, resetPassword, setNewPassword, openVerified, setLink, signOut, syncNow, configured } from './sync.js';
import { Logo } from './ui.jsx';

// Saves a file through the browser's download.
export function download(blob, name) {
  const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name;
  document.body.appendChild(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(a.href), 2000);
}

export function SyncBadge() {
  const t = useT(); const { cfg, status } = useSync();
  const map = { off: t.notConnected, idle: status.pending ? t.unsent.replace('{n}', status.pending) : t.synced, syncing: t.syncing, offline: status.pending ? `${t.offline} · ${t.unsent.replace('{n}', status.pending)}` : t.offline, error: t.syncFailed };
  // keyed by phase so each new state fades in; "syncing" breathes while it lasts (M38)
  return <span key={status.phase} className={`sync-badge ${status.phase}`} title={status.phase === 'error' ? status.error : cfg.session?.user?.email || ''}>{map[status.phase] || ''}</span>;
}

// Account and sync state for the signed-in user.
export function SyncSheet({ onClose }) {
  const t = useT(); const { cfg, status } = useSync();
  async function out() {
    const n = status.pending;
    if (n && !(await confirmAsk(t.signOutUnsent.replace('{n}', n), { danger: true, okLabel: t.signOut }))) return;
    await signOut(); onClose();
  }
  return (
    <Sheet open onClose={onClose} title={t.account} full>
      <div className="form">
        <div className="card pad-card">
          <div className="kv"><span>{t.email}</span><b>{cfg.session?.user?.email}</b></div>
          <div className="kv"><span>{t.sync}</span><SyncBadge /></div>
          <div className="kv"><span>{t.lastSync}</span><b>{cfg.lastSync ? new Date(cfg.lastSync).toLocaleString() : t.never}</b></div>
          {status.phase === 'error' && <p className="err" role="alert">{status.error}</p>}
          <div className="btn-row">
            <button className="btn primary" onClick={() => syncNow()} disabled={status.phase === 'syncing'}>{t.syncNow}</button>
            <button className="btn" onClick={out}>{t.signOut}</button>
          </div>
        </div>
        <p className="hint">{t.syncIntro}</p>
      </div>
    </Sheet>
  );
}

// A failed attempt shakes the card once (M37). It runs on the element, so the fields keep focus.
function shake(el) {
  if (!reduceMotion()) el?.animate([{ transform: 'none' }, { transform: 'translateX(-6px)' }, { transform: 'translateX(6px)' }, { transform: 'translateX(-4px)' }, { transform: 'translateX(4px)' }, { transform: 'none' }], { duration: 360, easing: 'ease-in-out' });
}

// Where the link in the reset e-mail lands, also for someone who asked for it in the mobile app.
export function NewPasswordScreen({ link }) {
  const t = useT();
  const [pw, setPw] = useState(''); const [busy, setBusy] = useState(false); const [err, setErr] = useState(''); const [done, setDone] = useState(false);
  const card = useRef(null);
  const fail = (m) => { setErr(m); shake(card.current); };
  async function submit(e) {
    e.preventDefault(); setErr('');
    if (done) return setLink(null);
    if (pw.length < 8) return fail(t.authShort);
    setBusy(true);
    try { if ((await setNewPassword(pw)) === 'other') setDone(true); } catch (x) {
      fail(x.code === 'same_password' ? t.newPwSame : x.status === 429 ? t.authTooMany : x.status ? x.message : t.newPwOffline);
    }
    setBusy(false);
  }
  return (
    <div className="auth">
      <form ref={card} className="auth-card" onSubmit={submit}>
        <Logo />
        <h1>{t.newPwTitle}</h1>
        {done ? <p className="ok-msg" role="status">{t.newPwDone.replace('{email}', link.email)}</p> : (
          <>
            <p className="hint">{t.newPwIntro.replace('{email}', link.email)}</p>
            {/* tells a password manager which account the new password belongs to */}
            <input type="email" value={link.email} readOnly hidden autoComplete="username" />
            <label className="field"><span>{t.newPw}</span><input type="password" required minLength={8} value={pw} onChange={(e) => setPw(e.target.value)} autoComplete="new-password" autoFocus /></label>
          </>
        )}
        {err && <p className="err" role="alert">{err}</p>}
        <button className="btn primary" type="submit" disabled={busy}>{busy && <span className="spin" aria-hidden="true" />}{busy ? t.syncing : done ? t.newPwOpen : t.newPwSave}</button>
        {!done && <div className="auth-links"><button type="button" className="text-btn" onClick={() => setLink(null)}>{t.cancel}</button></div>}
      </form>
    </div>
  );
}

// Says that a new account's e-mail address is verified, whether by the link in the sign-up e-mail or by
// its code. The link also lands here for someone who signed up in the mobile app.
export function VerifiedScreen({ link }) {
  const t = useT(); const { cfg } = useSync();
  const [busy, setBusy] = useState(false); const [err, setErr] = useState('');
  const card = useRef(null);
  const before = link.verified === 'before';
  const other = link.userId && cfg.session && cfg.session.user.id !== link.userId;
  async function submit(e) {
    e.preventDefault(); setErr(''); setBusy(true);
    try { await openVerified(); } catch (x) {
      setErr(x.status === 429 ? t.authTooMany : x.status ? x.message : t.newPwOffline); shake(card.current);
    }
    setBusy(false);
  }
  return (
    <div className="auth">
      <form ref={card} className="auth-card" onSubmit={submit}>
        <Logo />
        <div role="status">
          <h1>{before ? t.verifiedBefore : t.verifiedNow}</h1>
          <p className="ok-msg">{(before ? t.verifiedBeforeBody : t.verifiedNowBody).replace('{email}', link.email)}</p>
        </div>
        {link.access_token && <p className="hint">{other ? t.verifiedOther : t.verifiedApp}</p>}
        {err && <p className="err" role="alert">{err}</p>}
        <button className="btn primary" type="submit" disabled={busy} autoFocus>{busy && <span className="spin" aria-hidden="true" />}{busy ? t.syncing : t.newPwOpen}</button>
      </form>
    </div>
  );
}

// Shown instead of the app until someone signs in. A new account is confirmed here with the
// code from the sign-up e-mail ('verify'), so nobody has to leave the app to open the link.
// [expired]: a password reset link was opened that no longer works, so it offers to send a new one.
export function AuthScreen({ expired = false }) {
  const t = useT();
  const [mode, setMode] = useState(expired ? 'reset' : 'in');
  const [email, setEmail] = useState(''); const [pw, setPw] = useState(''); const [code, setCode] = useState('');
  const [busy, setBusy] = useState(false); const [msg, setMsg] = useState(expired ? { err: t.linkExpired } : null);
  const card = useRef(null);
  const fail = (err) => { setMsg({ err }); shake(card.current); };
  const go = (m, next = null) => { setMode(m); setMsg(next); setCode(''); };
  const offline = typeof navigator !== 'undefined' && navigator.onLine === false;
  const explain = (e) => (/invalid login|invalid_credentials/i.test(e.message) ? t.authBad
    : /otp_expired|token has expired|invalid/i.test(`${e.code} ${e.message}`) && mode === 'verify' ? t.authCodeBad
      : /already registered|already exists/i.test(e.message) ? t.authExists
        : e.status === 429 ? t.authTooMany : e.message);
  async function submit(e) {
    e.preventDefault(); setMsg(null);
    if (offline) return fail(t.authOffline);
    if ((mode === 'in' || mode === 'up') && pw.length < 8) return fail(t.authShort);
    if (mode === 'verify' && code.length < 6) return fail(t.authCodeShort);
    setBusy(true);
    try {
      if (mode === 'in') await signIn(email.trim(), pw);
      else if (mode === 'up') { if ((await signUp(email.trim(), pw)) === 'confirm') go('verify'); }
      else if (mode === 'verify') await verifySignup(email.trim(), code, pw);
      else { await resetPassword(email.trim()); setMsg({ ok: t.authResetSent }); }
    } catch (err) {
      // Signing in to an account that was never confirmed: send a fresh code and ask for it.
      if (mode === 'in' && /not confirmed/i.test(`${err.code} ${err.message}`)) {
        await resendSignup(email.trim()).catch(() => {});
        go('verify', { ok: t.authUnconfirmed });
      } else fail(explain(err));
    }
    setBusy(false);
  }
  async function resend() {
    setMsg(null); setBusy(true);
    // The old code no longer works once a new one is sent, so the field starts empty again.
    try { await resendSignup(email.trim()); setCode(''); setMsg({ ok: t.codeResent }); } catch (err) { fail(explain(err)); }
    setBusy(false);
  }
  if (!configured) {
    return <div className="auth"><div className="auth-card"><Logo /><h1>{t.appName}</h1><p className="err" role="alert">{t.notConfigured}</p></div></div>;
  }
  const title = { up: t.signUpTitle, reset: t.resetTitle, verify: t.verifyTitle, in: t.signInTitle }[mode];
  const intro = mode === 'reset' ? t.resetIntro : mode === 'verify' ? t.verifyIntro.replace('{email}', email.trim()) : t.authIntro;
  const action = { up: t.signUp, reset: t.resetSend, verify: t.verifySend, in: t.signIn }[mode];
  return (
    <div className="auth">
      <form ref={card} className="auth-card" onSubmit={submit}>
        <Logo />
        <h1>{title}</h1>
        <p className="hint">{intro}</p>
        {mode === 'verify'
          ? <label className="field"><span>{t.code}</span><input className="otp" type="text" inputMode="numeric" pattern="[0-9]*" maxLength={10} required value={code} onChange={(e) => setCode(e.target.value.replace(/\D/g, ''))} autoComplete="one-time-code" autoFocus /></label>
          : <label className="field"><span>{t.email}</span><input type="email" required value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="email" autoFocus /></label>}
        {(mode === 'in' || mode === 'up') && <label className="field"><span>{t.password}</span><input type="password" required minLength={8} value={pw} onChange={(e) => setPw(e.target.value)} autoComplete={mode === 'up' ? 'new-password' : 'current-password'} /></label>}
        {msg && <p className={msg.err ? 'err' : 'ok-msg'} role={msg.err ? 'alert' : 'status'}>{msg.err || msg.ok}</p>}
        <button className="btn primary" type="submit" disabled={busy}>{busy && <span className="spin" aria-hidden="true" />}{busy ? t.syncing : action}</button>
        <div className="auth-links">
          {mode === 'verify' && <button type="button" className="text-btn" disabled={busy} onClick={resend}>{t.resendCode}</button>}
          {mode === 'verify' && <button type="button" className="text-btn" onClick={() => go('up')}>{t.changeEmail}</button>}
          {mode !== 'in' && <button type="button" className="text-btn" onClick={() => go('in')}>{t.haveAccount}</button>}
          {(mode === 'in' || mode === 'reset') && <button type="button" className="text-btn" onClick={() => go('up')}>{t.noAccount}</button>}
          {mode === 'in' && <button type="button" className="text-btn" onClick={() => go('reset')}>{t.forgot}</button>}
        </div>
      </form>
    </div>
  );
}

export function NamedListSheet({ kind, title, onClose }) {
  const t = useT(); const { records, settings } = useStore(); const lang = settings.lang;
  const [ctype, setCtype] = useState('expense');
  const dir = useSlideDir(ctype === 'expense' ? 0 : 1); // expense ↔ income list slides toward the tab picked
  const [edit, setEdit] = useState(null);
  let items = live(records, kind);
  if (kind === 'category') items = items.filter((c) => c.type === ctype);
  return (
    <Sheet open onClose={onClose} title={title} full actions={<button className="text-btn strong icon" aria-label={t.add} onClick={() => setEdit({})}><Icon name="plus" size={16} /></button>}>
      {kind === 'category' && <div className="toolbar"><Segmented value={ctype} onChange={setCtype} options={[{ value: 'expense', label: t.expense }, { value: 'income', label: t.income }]} /></div>}
      <div key={ctype} className={`card ${dir}`}>
        {items.map((x) => (
          <button key={x.id} className="row" onClick={() => setEdit(x)}>
            <CatIcon icon={x.icon} color={x.color || '#ff0080'} size={36} />
            <span className="grow">{nameOf(x, lang)}</span>
            {kind === 'book' && settings.bookId === x.id && <span className="check"><Icon name="check" size={18} /></span>}
            <span className="chev"><Icon name="chevR" size={16} /></span>
          </button>
        ))}
      </div>
      {edit && <NamedEditor kind={kind} item={edit.id ? edit : null} ctype={ctype} count={items.length} onClose={() => setEdit(null)} />}
    </Sheet>
  );
}

function NamedEditor({ kind, item, ctype, count, onClose }) {
  const t = useT(); const { settings, records } = useStore();
  const [name, setName] = useState(item ? nameOf(item, settings.lang) : '');
  const [icon, setIcon] = useState(item?.icon || (kind === 'book' ? 'notebook' : kind === 'member' ? 'person' : 'cart'));
  const [color, setColor] = useState(item?.color || '#ff0080');
  const title = item ? t.edit : kind === 'book' ? t.newLedger : kind === 'member' ? t.newMember : t.newCategory;
  function save() {
    if (!name.trim()) return;
    const rec = store.put({ id: item?.id || uid(), kind, name: name.trim(), icon, color, order: item?.order ?? Date.now(), ...(kind === 'category' ? { type: item?.type || ctype } : {}) });
    if (kind === 'book' && !item) store.setSettings({ bookId: rec.id });
    onClose();
  }
  async function del() {
    if (count <= 1) return;
    if (!(await confirmAsk(`${t.delete}?`, { danger: true, okLabel: t.delete }))) return;
    store.remove(item.id);
    if (kind === 'book' && settings.bookId === item.id) store.setSettings({ bookId: live(records, 'book').find((b) => b.id !== item.id)?.id });
    onClose();
  }
  return (
    <Sheet open onClose={onClose} title={title}
      actions={<>{item && count > 1 && <button className="text-btn danger" onClick={del}>{t.delete}</button>}<button className="text-btn strong" onClick={save}>{t.save}</button></>}>
      <div className="form">
        <label className="field"><span>{kind === 'book' ? t.ledgerName : kind === 'category' ? t.categoryName : t.member}</span>
          <input value={name} onChange={(e) => setName(e.target.value)} maxLength={30} autoFocus /></label>
        <div className="field"><span>{t.icon}</span><IconPicker icon={icon} color={color} onIcon={setIcon} onColor={setColor} /></div>
        {kind === 'book' && item && settings.bookId !== item.id && (
          <button className="btn primary" onClick={() => { store.setSettings({ bookId: item.id }); onClose(); }}><Icon name="check" size={16} />{nameOf(item, settings.lang)}</button>
        )}
      </div>
    </Sheet>
  );
}

