import React, { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { store, useStore, live, nameOf, uid, accountBalances, shownCards, LIABILITY, CURRENCIES } from './store.js';
import { useT, useMoney, useBalance, CatIcon, Icon, Sheet, IconPicker, Empty, confirmAsk, notify, reduceMotion, DEFAULT_ICONS } from './ui.jsx';
import { rateOf, missingRates } from './logic.js';
import { num } from './Money.jsx';
import { BillRow } from './Ledger.jsx';
import BounceCards from './BounceCards.jsx';

const TYPES = ['cash', 'debit', 'credit', 'ewallet', 'invest', 'receivable', 'payable', 'other'];
const TYPE_ICON = DEFAULT_ICONS.walletTypes;

function AccountEditor({ acc, onClose }) {
  const t = useT(); const { records, settings } = useStore();
  const [type, setType] = useState(acc?.type || 'cash');
  const [name, setName] = useState(acc ? nameOf(acc, settings.lang) : '');
  const [bal, setBal] = useState(acc ? String(acc.initBalance ?? 0) : '');
  const [currency, setCurrency] = useState(acc?.currency || settings.currency);
  const [icon, setIcon] = useState(acc?.icon || TYPE_ICON.cash);
  const [color, setColor] = useState(acc?.color || '#29bc9b');
  const [note, setNote] = useState(acc?.note || '');
  const [err, setErr] = useState('');
  function save() {
    if (!name.trim()) return setErr(t.accountName + '?');
    store.put({ id: acc?.id || uid(), kind: 'account', type, name: name.trim(), initBalance: num(bal), currency, icon, color, note, order: acc?.order ?? Date.now() });
    onClose();
  }
  async function del() {
    const n = live(records, 'account').length;
    if (n <= 1) return notify(t.keepOneAccount);
    // Income and expenses belong to this account alone and go with it. Transfers also move money in or
    // out of another account, so they stay and that account's balance is unchanged. Schedules that
    // would keep booking to this account are paused.
    const own = live(records, 'bill').filter((b) => b.accountId === acc.id && b.type !== 'transfer');
    const recs = live(records, 'recurring').filter((r) => r.active && (r.accountId === acc.id || r.toAccountId === acc.id));
    const q = t.deleteAccountQ2.replace('{n}', own.length).replace('{r}', recs.length);
    if (!(await confirmAsk(q, { danger: true, okLabel: t.delete }))) return;
    if (store.putMany([...own.map((b) => ({ id: b.id, deleted: true })), ...recs.map((r) => ({ id: r.id, active: false })), { id: acc.id, deleted: true }])) onClose();
  }
  return (
    <Sheet open onClose={onClose} title={acc ? t.editAccount : t.newAccount} full
      actions={<>{acc && <button className="text-btn danger" onClick={del}>{t.delete}</button>}<button className="text-btn strong" onClick={save}>{t.save}</button></>}>
      <div className="form">
        <label className="field"><span>{t.accountType}</span>
          <div className="type-grid">
            {TYPES.map((ty) => (
              <button key={ty} type="button" className={`type-cell ${type === ty ? 'on' : ''}`} onClick={() => { setType(ty); if (!acc) setIcon(TYPE_ICON[ty]); }}>
                <Icon name={TYPE_ICON[ty]} size={22} />{t.types[ty]}
              </button>
            ))}
          </div>
          {t.typeDesc[type] && <small className="hint">{t.typeDesc[type]}</small>}
        </label>
        <label className="field"><span>{t.accountName}</span><input value={name} onChange={(e) => setName(e.target.value)} maxLength={40} /></label>
        <label className="field"><span>{LIABILITY.has(type) ? `${t.initBalance} (${t.debt}: -)` : t.initBalance}</span>
          <input inputMode="decimal" value={bal} onChange={(e) => setBal(e.target.value.replace(/[^0-9.,-]/g, ''))} placeholder="0" /></label>
        <label className="field"><span>{t.currency}</span>
          <select value={currency} onChange={(e) => setCurrency(e.target.value)}>{CURRENCIES.map((c) => <option key={c}>{c}</option>)}</select></label>
        <label className="field"><span>{t.note}</span><input value={note} onChange={(e) => setNote(e.target.value)} maxLength={80} /></label>
        <div className="field"><span>{t.icon}</span><IconPicker icon={icon} color={color} onIcon={setIcon} onColor={setColor} brands /></div>
        {err && <div className="err">{err}</div>}
      </div>
    </Sheet>
  );
}

function AccountDetail({ acc, balance, onClose, onEdit, onOpenBill }) {
  const t = useT(); const shown = useBalance(); const { records, settings } = useStore();
  const bills = live(records, 'bill').filter((b) => b.accountId === acc.id || b.toAccountId === acc.id).sort((a, b) => b.time - a.time).slice(0, 100);
  return (
    <Sheet open onClose={onClose} title={nameOf(acc, settings.lang)} full actions={<button className="text-btn strong" onClick={onEdit}>{t.edit}</button>}>
      <div className="acc-hero">
        <span>{acc.color && <i style={{ background: acc.color }} />}{t.balance}</span><b>{shown(balance, acc.currency)}</b><small>{t.types[acc.type]} · {acc.currency}</small>
      </div>
      {bills.length ? <div className="card">{bills.map((b) => <BillRow key={b.id} b={b} onOpen={onOpenBill} />)}</div> : <Empty small title={t.noBillAcc} />}
    </Sheet>
  );
}

// Card ink: dark text on light account colours, white on the rest.
function inkOn(hex) {
  const m = /^#([0-9a-f]{6})$/i.exec(hex || '');
  if (!m) return '#fff';
  const n = parseInt(m[1], 16);
  const lin = (c) => { c /= 255; return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; };
  const l = 0.2126 * lin(n >> 16) + 0.7152 * lin((n >> 8) & 255) + 0.0722 * lin(n & 255);
  return l > 0.55 ? '#171717' : '#fff';
}

const CARD_H = 148; const GAP = 12; const PEEK = 60;

const cardColor = (a) => (/^#[0-9a-f]{6}$/i.test(a.color || '') ? a.color : 'var(--primary)');

// The face of one account card: name and balance on top, logo, type and currency below.
function CardFace({ a, balance }) {
  const t = useT(); const { settings } = useStore();
  const name = nameOf(a, settings.lang); const type = t.types[a.type] || '';
  return (
    <>
      <span className="wcard-top"><span className="wcard-name">{name}</span><b className="wcard-bal">{balance}</b></span>
      <span className="wcard-foot"><CatIcon icon={a.icon || TYPE_ICON[a.type]} color="#ffffff" size={32} />
        <span className="wcard-type">{type === name ? '' : type}</span><span className="wcard-cur">{a.currency}</span></span>
    </>
  );
}

// Width of the element, kept current as the layout changes.
function useWidth() {
  const ref = useRef(null); const [w, setW] = useState(0);
  useLayoutEffect(() => {
    const el = ref.current; if (!el) return undefined;
    setW(el.clientWidth);
    if (typeof ResizeObserver === 'undefined') return undefined;
    const ro = new ResizeObserver(() => setW(el.clientWidth)); ro.observe(el);
    return () => ro.disconnect();
  }, []);
  return [ref, w];
}

// The accounts as a wallet stack of cards (BounceCards, vertical): they pop in with a bounce, a tap
// or click straightens a card and pushes the cards under it down so it shows whole, and a tap or
// click on that card opens the account. "Show all cards" lays them out one under another instead.
// Either way the stack folds back on a click outside it, a sideways swipe over the cards, or Escape.
function CardStack({ accounts, bal, onOpen }) {
  const t = useT(); const shown = useBalance(); const { settings } = useStore();
  const [open, setOpen] = useState(false);
  const [ref, width] = useWidth();
  const release = useRef(null); const from = useRef(null);
  const fold = () => { setOpen(false); release.current?.(); };
  // Folding a tall stack from its middle would leave the page somewhere below it.
  const foldHere = () => {
    fold();
    const el = ref.current;
    if (el.getBoundingClientRect().top < 0) el.scrollIntoView({ block: 'start', behavior: reduceMotion() ? 'auto' : 'smooth' });
  };
  useEffect(() => {
    const away = (e) => {
      const home = ref.current?.closest('.wallet-cards');
      if (!e.composedPath().some((x) => x === home || x.classList?.contains('sheet-wrap'))) fold();
    };
    const esc = (e) => { if (e.key === 'Escape') fold(); };
    document.addEventListener('click', away); document.addEventListener('keydown', esc);
    return () => { document.removeEventListener('click', away); document.removeEventListener('keydown', esc); };
  }, []);
  const down = (e) => { from.current = e.pointerType === 'mouse' ? null : { x: e.clientX, y: e.clientY }; };
  const up = (e) => {
    const s = from.current; from.current = null;
    const dx = s ? Math.abs(e.clientX - s.x) : 0;
    if (dx > 48 && dx > 2 * Math.abs(e.clientY - s.y)) foldHere();
  };
  if (!accounts.length) return null;
  const n = accounts.length;
  return (
    <div className="wfan-wrap" ref={ref} onPointerDown={down} onPointerUp={up}>
      {open ? (
        <div className="wstack open" style={{ height: (CARD_H + GAP) * (n - 1) + CARD_H }} onClick={(e) => e.target === e.currentTarget && foldHere()}>
          {accounts.map((a, i) => (
            <button key={a.id} type="button" className="wcard" style={{ top: (CARD_H + GAP) * i, '--c': cardColor(a), color: inkOn(a.color) }}
              onClick={() => onOpen(a)} aria-label={`${nameOf(a, settings.lang)}, ${shown(bal[a.id] || 0, a.currency)}`}>
              <CardFace a={a} balance={shown(bal[a.id] || 0, a.currency)} />
            </button>
          ))}
        </div>
      ) : width > 0 && (
        <BounceCards
          key={accounts.map((a) => a.id).join()}
          releaseRef={release}
          className="wfan"
          direction="vertical"
          count={n}
          labels={accounts.map((a) => `${nameOf(a, settings.lang)}, ${shown(bal[a.id] || 0, a.currency)}`)}
          renderCard={(i) => {
            const a = accounts[i];
            return <div className="wcard fill" style={{ '--c': cardColor(a), color: inkOn(a.color) }}><CardFace a={a} balance={shown(bal[a.id] || 0, a.currency)} /></div>;
          }}
          containerWidth={width}
          cardWidth={width - 8}
          cardHeight={CARD_H}
          spread={PEEK}
          rotation={n > 1 ? 1.5 : 0}
          pushDistance={CARD_H - PEEK + GAP}
          hoverScale={1.02}
          bounciness={0.55}
          animationDelay={0.15}
          animationStagger={0.06}
          borderWidth={0}
          borderColor="transparent"
          radius={20}
          onCardClick={(i) => onOpen(accounts[i])}
        />
      )}
      {n > 1 && (
        <button type="button" className="text-btn wstack-toggle" onClick={() => (open ? foldHere() : setOpen(true))} aria-expanded={open}>
          <Icon name="chevD" size={16} />{open ? t.stackClose : t.stackOpen}
        </button>
      )}
    </div>
  );
}

function netOf(records, bal, base) {
  let asset = 0; let debt = 0;
  // Each account keeps its own currency; the totals convert to the main currency at the saved rates.
  for (const a of live(records, 'account')) {
    const v = (bal[a.id] || 0) * rateOf(records, a.currency, base);
    if (v >= 0) asset += v; else debt += -v;
  }
  return { asset, debt };
}

export function EyeButton() {
  const t = useT(); const { settings } = useStore(); const hidden = !!settings.hideBalance;
  const label = hidden ? t.showBalance : t.hideBalance;
  return (
    <button type="button" className="icon-btn" onClick={() => store.setSettings({ hideBalance: !hidden })} aria-pressed={hidden} aria-label={label} title={label}>
      <Icon name={hidden ? 'eyeOff' : 'eye'} size={22} />
    </button>
  );
}

// Which account cards the ledger shows. The wallet page always has them all.
function CardPicker({ accounts, onClose }) {
  const t = useT(); const { settings } = useStore();
  const hidden = settings.hiddenCards || [];
  const set = (id, on) => store.setSettings({ hiddenCards: on ? hidden.filter((x) => x !== id) : [...hidden, id] });
  return (
    <Sheet open onClose={onClose} title={t.pickCards}>
      <div className="form">
        <p className="hint">{t.pickCardsHint}</p>
        <div className="card">
          {accounts.map((a) => (
            <label key={a.id} className="row"><CatIcon icon={a.icon || TYPE_ICON[a.type]} color={a.color} size={32} /><span className="grow">{nameOf(a, settings.lang)}</span>
              <input type="checkbox" className="switch" checked={!hidden.includes(a.id)} onChange={(e) => set(a.id, e.target.checked)} /></label>
          ))}
        </div>
      </div>
    </Sheet>
  );
}

// The account cards with their detail sheet. On the home page ([summary]) a net-assets line with the
// card picker and the eye sits above them; the wallet page has its own hero for that.
export function AccountCards({ onOpenBill, summary = false }) {
  const t = useT(); const shown = useBalance(); const { records, settings } = useStore();
  const [edit, setEdit] = useState(null); const [detail, setDetail] = useState(null); const [picking, setPicking] = useState(false);
  const accounts = live(records, 'account');
  const cards = summary ? shownCards(accounts, settings) : accounts;
  const bal = accountBalances(records);
  const { asset, debt } = netOf(records, bal, settings.currency);
  return (
    <section className="wallet-cards" aria-label={t.wallet}>
      {summary && (
        <div className="wallet-sum gut">
          <a href="#/pengaturan?tab=dompet"><span>{t.netAsset}</span><b>{shown(asset - debt)}</b></a>
          <div className="wallet-acts">
            <button type="button" className="icon-btn" onClick={() => setPicking(true)} aria-label={t.pickCards} title={t.pickCards}><Icon name="filter" size={20} /></button>
            <EyeButton />
          </div>
        </div>
      )}
      <CardStack accounts={cards} bal={bal} onOpen={setDetail} />
      {!cards.length && accounts.length > 0 && <button type="button" className="text-btn wallet-none" onClick={() => setPicking(true)}>{t.noCards}</button>}
      {picking && <CardPicker accounts={accounts} onClose={() => setPicking(false)} />}
      {edit && <AccountEditor acc={edit} onClose={() => setEdit(null)} />}
      {detail && records[detail.id] && !records[detail.id].deleted && (
        <AccountDetail acc={records[detail.id]} balance={bal[detail.id] || 0} onClose={() => setDetail(null)}
          onEdit={() => { setEdit(records[detail.id]); setDetail(null); }} onOpenBill={onOpenBill} />
      )}
    </section>
  );
}

export default function Wallet({ onOpenBill }) {
  const t = useT(); const shown = useBalance(); const { records, settings } = useStore();
  const [adding, setAdding] = useState(false);
  const { asset, debt } = netOf(records, accountBalances(records), settings.currency);
  const missing = missingRates(records, settings.currency);
  return (
    <>
      <div className="hero inset">
        <div className="hero-top"><div className="hero-label flat">{t.netAsset}</div>
          <button className="btn primary sm" onClick={() => setAdding(true)}><Icon name="plus" size={16} />{t.newAccount}</button></div>
        <div className="hero-big wallet-big"><span>{shown(asset - debt)}</span><EyeButton /></div>
        <div className="hero-row"><span>{t.asset} <b>{shown(asset)}</b></span><span>{t.debt} <b>{shown(debt)}</b></span></div>
      </div>
      {missing.length > 0 && <p className="err gut" role="status"><a href="#/pengaturan?tab=mata-uang">{t.ratesMissingWarn.replace('{codes}', missing.join(', '))}</a></p>}
      <AccountCards onOpenBill={onOpenBill} />
      {adding && <AccountEditor acc={null} onClose={() => setAdding(false)} />}
    </>
  );
}
