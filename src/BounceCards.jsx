// BounceCards from React Bits (reactbits.dev, JavaScript + CSS variant), adapted for Kasku+:
// - cards may be any content (renderCard) and need not be square (cardWidth / cardHeight);
// - a tap or click picks a card first and only a second tap or click on the picked card calls
//   onCardClick, so on a phone the first tap brings a card forward instead of opening it;
// - on touch the picked card stays forward after the finger lifts, until another tap;
// - direction="vertical" stacks the cards top to bottom like a wallet: picking a card (tap, click
//   or focus, not hover) straightens it and pushes the cards under it down with the same spring,
//   and the container grows with them;
// - releaseRef receives a function that puts the picked card back.
import { useEffect, useRef } from 'react';

import './BounceCards.css';

const PATTERN = [1, 0.5, -0.3, -1, 0.2, 0.75, -0.6, 0.35, -0.85, 0.1];

const clamp = (value, min, max) => Math.min(max, Math.max(min, value));

const parseTransform = (value) => {
  if (typeof value !== 'string') return null;
  const rotate = value.match(/rotate\(\s*(-?[\d.]+)deg\s*\)/);
  const translate = value.match(/translate\(\s*(-?[\d.]+)px(?:\s*,\s*(-?[\d.]+)px)?\s*\)/);
  return {
    x: translate ? Number(translate[1]) : 0,
    y: translate && translate[2] ? Number(translate[2]) : 0,
    rotate: rotate ? Number(rotate[1]) : 0,
  };
};

const toCard = (item) => (typeof item === 'string' ? { src: item, alt: '' } : { src: item?.src, alt: item?.alt ?? '' });

export default function BounceCards({
  images = [],
  count: itemCount,
  renderCard,
  labels = [],
  className = '',
  style,
  containerWidth = 400,
  containerHeight = 400,
  cardSize = 200,
  cardWidth,
  cardHeight,
  spread = 85,
  rotation = 10,
  arc = 0,
  animationDelay = 0.5,
  animationStagger = 0.06,
  bounciness = 0.6,
  enableHover = true,
  pushDistance = 160,
  hoverScale = 1.06,
  borderWidth = 5,
  borderColor = '#ffffff',
  radius = 25,
  shadow = true,
  transformStyles,
  onCardClick,
  direction = 'horizontal',
  releaseRef,
}) {
  const rootRef = useRef(null);
  const cardRefs = useRef([]);
  const wakeRef = useRef(null);
  const cards = renderCard ? Array.from({ length: itemCount ?? 0 }, (_, i) => ({ alt: labels[i] ?? '' })) : images.map(toCard);
  const count = cards.length;
  const middle = (count - 1) / 2;
  const reach = Math.max(1, middle);
  const width = Math.max(10, cardWidth ?? cardSize);
  const height = Math.max(10, cardHeight ?? cardSize);
  const vertical = direction === 'vertical';
  const slots = cards.map((_, i) => {
    const custom = transformStyles ? parseTransform(transformStyles[i]) : null;
    if (custom) return custom;
    // Vertical: card tops step down by `spread` from the top of the container.
    if (vertical) return { x: 0, y: i * spread, rotate: rotation * PATTERN[i % PATTERN.length] };
    const offset = i - middle;
    return {
      x: offset * spread,
      y: arc * (offset / reach) ** 2,
      rotate: rotation * PATTERN[i % PATTERN.length],
    };
  });
  const settings = {
    slots,
    width,
    height,
    delay: Math.max(0, animationDelay),
    stagger: Math.max(0, animationStagger),
    bounciness: clamp(bounciness, 0, 1),
    enableHover,
    pushDistance,
    hoverScale: clamp(hoverScale, 0.5, 2),
    clickable: typeof onCardClick === 'function',
    vertical,
  };
  const settingsRef = useRef(settings);
  settingsRef.current = settings;
  const clickRef = useRef(onCardClick);
  clickRef.current = onCardClick;
  const releaseOut = useRef(releaseRef);

  useEffect(() => {
    const root = rootRef.current;
    if (!root) return undefined;

    const reduce = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
    const bodies = [];
    const state = { hovered: -1, time: 0, layer: -1, armed: -1 };
    let raf = 0;
    let last = performance.now();
    let alive = true;

    const body = (i) => {
      if (!bodies[i]) {
        const slot = settingsRef.current.slots[i] ?? { x: 0, y: 0, rotate: 0 };
        bodies[i] = { x: slot.x, y: slot.y, rotate: slot.rotate, scale: reduce ? 1 : 0, vx: 0, vy: 0, vr: 0, vs: 0, born: state.time };
      }
      return bodies[i];
    };

    const step = (value, velocity, target, stiffness, damping, dt) => {
      const next = velocity + ((target - value) * stiffness - velocity * damping) * dt;
      return [value + next * dt, next];
    };

    const frame = (now) => {
      raf = 0;
      if (!alive) return;
      const s = settingsRef.current;
      const dt = Math.min(1 / 30, Math.max(1 / 240, (now - last) / 1000));
      last = now;
      state.time += dt;

      const hovered = s.enableHover ? state.hovered : -1;
      const popStiffness = 170;
      const popDamping = 2 * (1 - 0.85 * s.bounciness) * Math.sqrt(popStiffness);
      const moveStiffness = 210;
      const moveDamping = 2 * (reduce ? 1 : 0.72) * Math.sqrt(moveStiffness);
      const substeps = Math.ceil(dt / (1 / 240));
      const h = dt / substeps;
      let moving = 0;
      let bottom = 0;

      for (let i = 0; i < s.slots.length; i++) {
        const el = cardRefs.current[i];
        if (!el) continue;
        const card = body(i);
        const slot = s.slots[i];
        const appeared = reduce || state.time - card.born >= s.delay + i * s.stagger;
        let targetX = slot.x;
        let targetY = slot.y;
        let targetRotate = slot.rotate;
        let targetScale = appeared ? 1 : 0;
        if (hovered >= 0 && appeared) {
          if (i === hovered) {
            targetY = slot.y - s.height * (s.vertical ? 0.02 : 0.04);
            targetRotate = 0;
            targetScale = s.hoverScale;
          } else if (s.vertical) {
            if (i > hovered) targetY = slot.y + s.pushDistance;
          } else {
            targetX = slot.x + Math.sign(i - hovered) * s.pushDistance;
          }
        }
        for (let k = 0; k < substeps; k++) {
          [card.x, card.vx] = step(card.x, card.vx, targetX, moveStiffness, moveDamping, h);
          [card.y, card.vy] = step(card.y, card.vy, targetY, moveStiffness, moveDamping, h);
          [card.rotate, card.vr] = step(card.rotate, card.vr, targetRotate, moveStiffness, moveDamping, h);
          if (reduce) {
            card.scale = targetScale;
            card.vs = 0;
          } else {
            [card.scale, card.vs] = step(card.scale, card.vs, targetScale, popStiffness, popDamping, h);
          }
        }
        moving +=
          Math.abs(card.vx) + Math.abs(card.vy) + Math.abs(card.vr) + Math.abs(card.vs) * 100 +
          Math.abs(targetX - card.x) + Math.abs(targetY - card.y) + Math.abs(targetRotate - card.rotate) +
          Math.abs(targetScale - card.scale) * 100 + (appeared ? 0 : 1);
        if (s.vertical) bottom = Math.max(bottom, card.y + s.height);
        el.style.transform = `translate(-50%, ${s.vertical ? '0' : '-50%'}) translate3d(${card.x.toFixed(2)}px, ${card.y.toFixed(2)}px, 0) rotate(${card.rotate.toFixed(3)}deg) scale(${Math.max(0, card.scale).toFixed(4)})`;
      }

      // The container follows the lowest card, so the page below moves with the push.
      if (s.vertical) root.style.height = `${Math.max(0, bottom + 8).toFixed(1)}px`;

      if (state.layer !== hovered) {
        state.layer = hovered;
        cardRefs.current.forEach((el, i) => {
          if (!el) return;
          el.style.zIndex = i === hovered ? String(s.slots.length + 1) : String(i + 1);
          el.toggleAttribute('data-active', i === hovered);
        });
      }

      if (moving > 0.02) raf = requestAnimationFrame(frame);
    };

    const wake = () => {
      if (raf || !alive) return;
      last = performance.now();
      raf = requestAnimationFrame(frame);
    };
    wakeRef.current = wake;

    const pick = (event) => {
      const s = settingsRef.current;
      const rect = root.getBoundingClientRect();
      if (s.vertical) {
        // The top-most card under the point: later cards cover earlier ones, and cards under the
        // picked one are pushed below it.
        const px = event.clientX - rect.left - rect.width / 2;
        const py = event.clientY - rect.top;
        if (Math.abs(px) > s.width / 2) return -1;
        for (let i = s.slots.length - 1; i >= 0; i--) {
          const top = s.slots[i].y + (state.hovered >= 0 && i > state.hovered ? s.pushDistance : 0);
          if (py >= top && py <= top + s.height) return i;
        }
        return -1;
      }
      const px = event.clientX - rect.left - rect.width / 2;
      const py = event.clientY - rect.top - rect.height / 2;
      let best = -1;
      let distance = Infinity;
      s.slots.forEach((slot, i) => {
        const gap = Math.abs(px - slot.x);
        if (gap < distance) {
          distance = gap;
          best = i;
        }
      });
      if (best < 0) return -1;
      const slot = s.slots[best];
      if (Math.abs(py - slot.y) > s.height / 2 + 12 || distance > s.width / 2 + 12) return -1;
      if (state.hovered >= 0 && state.hovered !== best) {
        const current = s.slots[state.hovered];
        // The picked card sits on top, so its whole face keeps it picked.
        if (current && Math.abs(px - current.x) <= s.width / 2) return state.hovered;
      }
      return best;
    };

    const onMove = (event) => {
      // A vertical stack moves under the pointer when it picks, so hover never picks there.
      if (event.pointerType === 'touch' || settingsRef.current.vertical) return;
      const next = pick(event);
      if (next !== state.hovered) {
        state.hovered = next;
        wake();
      }
    };
    const onDown = (event) => {
      const next = pick(event);
      // A card already picked when the press starts may open; any other press only picks.
      state.armed = next >= 0 && next === state.hovered ? next : -1;
      if (next !== state.hovered) {
        state.hovered = next;
        wake();
      }
    };
    const onLeave = (event) => {
      if (event.pointerType === 'touch' || settingsRef.current.vertical) return;
      if (state.hovered !== -1) {
        state.hovered = -1;
        wake();
      }
    };
    const onBlur = (event) => {
      if (root.contains(event.relatedTarget)) return;
      onLeave({});
    };
    const onClick = (event) => {
      const index = pick(event);
      if (index < 0) return;
      const card = bodies[index];
      if (card && !reduce) card.vs -= 2.2;
      wake();
      if (state.armed === index) clickRef.current?.(index);
      state.armed = -1;
    };
    const onFocus = (event) => {
      const index = cardRefs.current.indexOf(event.target);
      if (index >= 0) {
        state.hovered = index;
        wake();
      }
    };
    const onKey = (event) => {
      if (event.key !== 'Enter' && event.key !== ' ') return;
      const index = cardRefs.current.indexOf(event.target);
      if (index < 0 || !settingsRef.current.clickable) return;
      event.preventDefault();
      if (bodies[index] && !reduce) bodies[index].vs -= 2.2;
      wake();
      clickRef.current?.(index);
    };

    const release = () => {
      state.armed = -1;
      if (state.hovered === -1) return;
      state.hovered = -1;
      wake();
    };
    const out = releaseOut.current;
    if (out) out.current = release;

    root.addEventListener('pointermove', onMove);
    root.addEventListener('pointerdown', onDown);
    root.addEventListener('pointerleave', onLeave);
    root.addEventListener('click', onClick);
    root.addEventListener('focusin', onFocus);
    root.addEventListener('focusout', onBlur);
    root.addEventListener('keydown', onKey);
    wake();

    return () => {
      alive = false;
      cancelAnimationFrame(raf);
      wakeRef.current = null;
      if (out?.current === release) out.current = null;
      root.removeEventListener('pointermove', onMove);
      root.removeEventListener('pointerdown', onDown);
      root.removeEventListener('pointerleave', onLeave);
      root.removeEventListener('click', onClick);
      root.removeEventListener('focusin', onFocus);
      root.removeEventListener('focusout', onBlur);
      root.removeEventListener('keydown', onKey);
    };
  }, []);

  useEffect(() => {
    wakeRef.current?.();
  });

  return (
    <div
      ref={rootRef}
      className={`bounce-cards${vertical ? ' bounce-cards--vertical' : ''}${className ? ` ${className}` : ''}`}
      style={{
        width: containerWidth,
        height: vertical ? (count ? (count - 1) * spread + height + 8 : 0) : containerHeight,
        '--bounce-cards-w': `${width}px`,
        '--bounce-cards-h': `${height}px`,
        '--bounce-cards-border': `${Math.max(0, borderWidth)}px`,
        '--bounce-cards-border-color': borderColor,
        '--bounce-cards-radius': `${Math.max(0, radius)}px`,
        '--bounce-cards-shadow': shadow ? '0 1px 2px rgba(0, 0, 0, 0.12), 0 10px 28px -6px rgba(0, 0, 0, 0.32)' : 'none',
        '--bounce-cards-shadow-active': shadow ? '0 2px 4px rgba(0, 0, 0, 0.14), 0 22px 44px -10px rgba(0, 0, 0, 0.42)' : 'none',
        ...style,
      }}
    >
      {cards.map((card, i) => (
        <div
          key={i}
          ref={(el) => { cardRefs.current[i] = el; }}
          className={`bounce-cards__card${settings.clickable ? ' bounce-cards__card--clickable' : ''}`}
          style={{ zIndex: i + 1 }}
          {...(settings.clickable ? { role: 'button', tabIndex: 0, 'aria-label': card.alt || `Card ${i + 1}` } : null)}
        >
          {renderCard ? renderCard(i) : card.src && <img src={card.src} alt={card.alt} draggable={false} />}
        </div>
      ))}
    </div>
  );
}
