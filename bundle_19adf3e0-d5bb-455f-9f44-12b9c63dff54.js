// Agent Pulse — shared primitives.
// Building blocks every frame composes. Keep this file lean; everything
// here should be reusable across the widget, approval card and main window.

const { useState, useEffect, useRef, useMemo } = React;

// ---------------------------------------------------------------------------
// Desktop — a faux macOS wallpaper.  We always render frames on top of this
// so the glass actually has something to blur, and so the visual reads as
// "this thing is floating on your screen", not "this thing is a card on a
// canvas".  Uses CSS gradients only — no external images.
// ---------------------------------------------------------------------------
const apDesktopStyle = {
  position: 'absolute', inset: 0,
  background: 'var(--ap-desktop)',
  overflow: 'hidden',
  isolation: 'isolate',
};

function Desktop({ children, hint, mockMenuBar = false, style }) {
  // A handful of soft blurred shapes give the blur something to refract.
  // Without these the glass looks flat.
  return (
    <div style={{ ...apDesktopStyle, ...style }}>
      <div style={{ position: 'absolute', top: '-10%', left: '12%', width: 360, height: 360, borderRadius: '50%',
                    background: 'radial-gradient(circle, oklch(0.78 0.18 30 / 0.55), transparent 65%)',
                    filter: 'blur(8px)' }} />
      <div style={{ position: 'absolute', bottom: '-8%', right: '5%', width: 480, height: 420, borderRadius: '50%',
                    background: 'radial-gradient(circle, oklch(0.74 0.18 220 / 0.55), transparent 65%)',
                    filter: 'blur(6px)' }} />
      <div style={{ position: 'absolute', top: '30%', left: '55%', width: 280, height: 280, borderRadius: '50%',
                    background: 'radial-gradient(circle, oklch(0.80 0.18 320 / 0.35), transparent 70%)',
                    filter: 'blur(10px)' }} />
      {/* very faint grain so the gradient doesn't read as flat plastic */}
      <div style={{ position: 'absolute', inset: 0, opacity: 0.07, mixBlendMode: 'overlay',
                    backgroundImage: 'radial-gradient(oklch(1 0 0 / 0.5) 1px, transparent 1px)',
                    backgroundSize: '3px 3px' }} />
      {mockMenuBar && <MenuBar />}
      {children}
      {hint && (
        <div style={{ position: 'absolute', left: 14, bottom: 10, font: 'var(--ap-text-meta)',
                      color: 'oklch(1 0 0 / 0.35)', letterSpacing: '0.04em', textTransform: 'uppercase' }}>
          {hint}
        </div>
      )}
    </div>
  );
}

// macOS-style menu bar with a hint of our own brand at the right.
function MenuBar() {
  return (
    <div style={{
      position: 'absolute', top: 0, left: 0, right: 0, height: 28,
      display: 'flex', alignItems: 'center', gap: 16, paddingInline: 14,
      background: 'oklch(0.18 0.01 260 / 0.55)',
      backdropFilter: 'blur(20px) saturate(160%)',
      borderBottom: '0.5px solid oklch(1 0 0 / 0.08)',
      font: 'var(--ap-text-small)', color: 'var(--ap-text-2)', fontWeight: 590,
      zIndex: 5,
    }}>
      <PulseGlyph size={14} color="var(--ap-text)" />
      <span style={{ fontWeight: 700, color: 'var(--ap-text)' }}>Agent Pulse</span>
      <span>File</span><span>Edit</span><span>Session</span><span>View</span><span>Window</span><span>Help</span>
      <span style={{ marginLeft: 'auto', display: 'flex', gap: 14, alignItems: 'center', color: 'var(--ap-text-2)' }}>
        <SignalIcon /><BatteryIcon /><span style={{ font: 'var(--ap-text-small)' }}>Fri 10:42</span>
      </span>
    </div>
  );
}

// ---------------------------------------------------------------------------
// PulseDot — the literal "pulse".  Three states: idle / streaming / approval.
// Streaming uses our breathing animation + an emitted ring.  Approval pulses
// faster and brighter.  Idle is just a flat tinted disc.
// ---------------------------------------------------------------------------
function PulseDot({ state = 'idle', size = 10, label, withRing = true, urgent = false }) {
  const color =
    state === 'streaming' ? 'var(--ap-streaming)' :
    state === 'approval'  ? 'var(--ap-approval)'  :
    state === 'quiet'     ? 'var(--ap-quiet)'     :
                            'var(--ap-idle)';
  const animated = state === 'streaming' || state === 'approval';
  const ringColor =
    state === 'streaming' ? 'oklch(0.80 0.16 165 / 0.45)' :
    state === 'approval'  ? 'oklch(0.82 0.16 75  / 0.55)' : 'transparent';

  return (
    <span style={{ position: 'relative', display: 'inline-flex', width: size, height: size,
                   alignItems: 'center', justifyContent: 'center', flex: '0 0 auto' }}
          aria-label={label || state}>
      {animated && withRing && (
        <span style={{
          position: 'absolute', inset: 0, borderRadius: '50%',
          boxShadow: `0 0 0 1.5px ${ringColor}`,
          animation: `ap-pulse-ring ${state === 'approval' ? '1400ms' : '2400ms'} ease-out infinite`,
        }} />
      )}
      <span style={{
        width: size, height: size, borderRadius: '50%',
        background: color,
        boxShadow: animated
          ? `0 0 ${size * 1.4}px ${color}, var(--ap-shadow-dot)`
          : 'var(--ap-shadow-dot)',
        animation: animated
          ? `ap-breathe ${state === 'approval' ? '1400ms' : 'var(--ap-pulse-dur)'} var(--ap-ease) infinite`
          : 'none',
      }} />
    </span>
  );
}

// ---------------------------------------------------------------------------
// PulseGlyph — the app's mark. A small breathing concentric ring set, used
// in menu bar, dock icon, splash screens.
// ---------------------------------------------------------------------------
function PulseGlyph({ size = 24, color = 'var(--ap-streaming)', animated = false }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none"
         style={{ flex: '0 0 auto' }}>
      <circle cx="12" cy="12" r="3" fill={color}
              style={animated ? { transformOrigin: 'center', animation: 'ap-breathe 2400ms var(--ap-ease) infinite' } : {}} />
      <circle cx="12" cy="12" r="6.5" stroke={color} strokeOpacity="0.55" strokeWidth="1" />
      <circle cx="12" cy="12" r="10"  stroke={color} strokeOpacity="0.25" strokeWidth="1" />
    </svg>
  );
}

// ---------------------------------------------------------------------------
// Glass — generic glass panel.  All our floating UI uses this.
// ---------------------------------------------------------------------------
function Glass({ children, style, radius = 'var(--ap-r-lg)', as: As = 'div', ...rest }) {
  return (
    <As className="ap-glass ap-noscroll"
       style={{ borderRadius: radius, color: 'var(--ap-text)', ...style }} {...rest}>
      {children}
    </As>
  );
}

// macOS window chrome — traffic lights + a slim title strip.  Optional
// toolbar slot.  The actual window body is whatever children you pass.
function WindowChrome({ title, subtitle, toolbar, children, height = '100%', width = '100%' }) {
  return (
    <div className="ap-glass" style={{
      width, height, borderRadius: 'var(--ap-r-window)', overflow: 'hidden',
      display: 'flex', flexDirection: 'column', color: 'var(--ap-text)',
    }}>
      <div style={{
        height: 38, flex: '0 0 auto',
        display: 'grid', gridTemplateColumns: '1fr auto 1fr', alignItems: 'center',
        paddingInline: 12, borderBottom: '0.5px solid var(--ap-divider)',
      }}>
        <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
          <TrafficLight color="oklch(0.70 0.18 25)"  />
          <TrafficLight color="oklch(0.80 0.16 75)"  />
          <TrafficLight color="oklch(0.78 0.16 145)" />
        </div>
        <div style={{ textAlign: 'center', font: 'var(--ap-text-small)', color: 'var(--ap-text-2)', display: 'flex', flexDirection: 'column', lineHeight: 1.1 }}>
          <span style={{ color: 'var(--ap-text)', fontWeight: 600 }}>{title}</span>
          {subtitle && <span style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)', marginTop: 1 }}>{subtitle}</span>}
        </div>
        <div style={{ justifySelf: 'end', display: 'flex', gap: 6, color: 'var(--ap-text-3)' }}>{toolbar}</div>
      </div>
      <div style={{ flex: '1 1 auto', minHeight: 0, display: 'flex', flexDirection: 'column' }}>
        {children}
      </div>
    </div>
  );
}

function TrafficLight({ color }) {
  return <span style={{ width: 12, height: 12, borderRadius: '50%', background: color,
                        boxShadow: 'inset 0 0 0 0.5px oklch(0 0 0 / 0.3)' }} />;
}

// Tiny iconography.  We avoid heavy SVG art — all icons are 1.25-stroke
// geometric primitives at 16x16.
const ic = (path, opts = {}) => ({ size = 16, color = 'currentColor', strokeWidth = 1.25, ...rest } = {}) => (
  <svg width={size} height={size} viewBox="0 0 16 16" fill={opts.fill || 'none'}
       stroke={opts.stroke === false ? 'none' : color} strokeWidth={strokeWidth}
       strokeLinecap="round" strokeLinejoin="round" {...rest}>
    {path}
  </svg>
);

const IconFolder    = ic(<><path d="M2 4.5a1 1 0 0 1 1-1h3.2a1 1 0 0 1 .8.4l.8 1.1a1 1 0 0 0 .8.4H13a1 1 0 0 1 1 1V12a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1V4.5Z"/></>);
const IconTerminal  = ic(<><path d="M2 3.5a1 1 0 0 1 1-1h10a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1v-9Z"/><path d="m4.5 6.5 2 1.5-2 1.5M8 10h3.5"/></>);
const IconQuestion  = ic(<><circle cx="8" cy="8" r="6"/><path d="M6.5 6.2c.1-1 .9-1.7 1.8-1.6.8.1 1.5.8 1.4 1.7-.1.8-.9 1.1-1.4 1.6-.3.3-.3.7-.3 1.1"/><circle cx="8" cy="11" r=".5" fill="currentColor" stroke="none"/></>);
const IconChevron   = ic(<><path d="m6 4 4 4-4 4"/></>);
const IconChevronD  = ic(<><path d="m4 6 4 4 4-4"/></>);
const IconCheck     = ic(<><path d="m3.5 8.5 3 3 6-7"/></>);
const IconX         = ic(<><path d="m4 4 8 8M12 4l-8 8"/></>);
const IconPlus      = ic(<><path d="M8 3v10M3 8h10"/></>);
const IconPause     = ic(<><path d="M6 4v8M10 4v8"/></>);
const IconPlay      = ic(<><path d="M5 3.5v9l8-4.5-8-4.5Z"/></>);
const IconSearch    = ic(<><circle cx="7" cy="7" r="4"/><path d="m10.5 10.5 3 3"/></>);
const IconSidebar   = ic(<><rect x="2" y="3" width="12" height="10" rx="1.5"/><path d="M6 3v10"/></>);
const IconActivity  = ic(<><path d="M2 8h2.5l1.5-4 3 8 1.5-4H14"/></>);
const IconBolt      = ic(<><path d="m9 2-5 7h3.5l-1 5 5-7H8L9 2Z"/></>);
const IconEye       = ic(<><path d="M1.5 8s2.5-4.5 6.5-4.5S14.5 8 14.5 8 12 12.5 8 12.5 1.5 8 1.5 8Z"/><circle cx="8" cy="8" r="2"/></>);
const IconPin       = ic(<><path d="M9.5 2 14 6.5l-3 1L8 11l-1-1-3 3 .5-3.5-1-1 3.5-3 1-3Z"/></>);
const IconMore      = ic(<><circle cx="4" cy="8" r="1" fill="currentColor" stroke="none"/><circle cx="8" cy="8" r="1" fill="currentColor" stroke="none"/><circle cx="12" cy="8" r="1" fill="currentColor" stroke="none"/></>);
const IconShield    = ic(<><path d="M8 2 3 4v4c0 3 2.5 5.5 5 6 2.5-.5 5-3 5-6V4L8 2Z"/></>);
const IconKey       = ic(<><circle cx="6" cy="8" r="3"/><path d="m9 8 4 0M11 8v2M13 8v1.5"/></>);
const IconAlert     = ic(<><path d="M8 2 1.5 13.5h13L8 2Z"/><path d="M8 7v3"/><circle cx="8" cy="11.5" r=".6" fill="currentColor" stroke="none"/></>);

// macOS status icons for the menu bar
function SignalIcon() {
  return (
    <svg width="14" height="10" viewBox="0 0 14 10" fill="none">
      <rect x="0"  y="7" width="2" height="3" rx="0.5" fill="currentColor"/>
      <rect x="3"  y="5" width="2" height="5" rx="0.5" fill="currentColor"/>
      <rect x="6"  y="3" width="2" height="7" rx="0.5" fill="currentColor"/>
      <rect x="9"  y="1" width="2" height="9" rx="0.5" fill="currentColor" opacity="0.4"/>
      <rect x="12" y="0" width="2" height="10" rx="0.5" fill="currentColor" opacity="0.3"/>
    </svg>
  );
}
function BatteryIcon() {
  return (
    <svg width="22" height="11" viewBox="0 0 22 11" fill="none">
      <rect x="0.5" y="0.5" width="18" height="10" rx="2.5" stroke="currentColor" strokeOpacity="0.5"/>
      <rect x="2" y="2" width="11" height="7" rx="1.2" fill="currentColor"/>
      <rect x="19.5" y="3.5" width="2" height="4" rx="1" fill="currentColor" opacity="0.5"/>
    </svg>
  );
}

// Kbd — small inline keycap.
function Kbd({ children }) {
  return (
    <kbd style={{
      display: 'inline-flex', alignItems: 'center', justifyContent: 'center',
      minWidth: 18, height: 18, paddingInline: 5, borderRadius: 4,
      background: 'oklch(1 0 0 / 0.08)',
      border: '0.5px solid oklch(1 0 0 / 0.12)',
      boxShadow: 'inset 0 -1px 0 oklch(0 0 0 / 0.3)',
      font: 'var(--ap-text-meta)', color: 'var(--ap-text-2)',
    }}>{children}</kbd>
  );
}

// A horizontal "EQ" bar group — the streaming visualisation that shows up
// as a sparkline next to a streaming dot.
function Sparkline({ active = true, color = 'var(--ap-streaming)', bars = 5, width = 32, height = 12 }) {
  const heights = [0.4, 0.7, 0.95, 0.6, 0.85, 0.5, 0.75];
  return (
    <span style={{ display: 'inline-flex', alignItems: 'flex-end', gap: 1.5, width, height }}>
      {Array.from({ length: bars }).map((_, i) => (
        <span key={i} style={{
          flex: 1, background: color, borderRadius: 1, opacity: active ? 0.9 : 0.4,
          height: `${heights[i % heights.length] * 100}%`,
          animation: active ? `ap-breathe-soft ${800 + i * 110}ms ease-in-out ${i * 60}ms infinite` : 'none',
        }} />
      ))}
    </span>
  );
}

// Export to window for cross-file access.  Babel scopes each <script> tag,
// so siblings can only see what we hang here.
Object.assign(window, {
  Desktop, MenuBar, PulseDot, PulseGlyph, Glass, WindowChrome,
  IconFolder, IconTerminal, IconQuestion, IconChevron, IconChevronD,
  IconCheck, IconX, IconPlus, IconPause, IconPlay, IconSearch,
  IconSidebar, IconActivity, IconBolt, IconEye, IconPin, IconMore,
  IconShield, IconKey, IconAlert,
  Kbd, Sparkline,
});
