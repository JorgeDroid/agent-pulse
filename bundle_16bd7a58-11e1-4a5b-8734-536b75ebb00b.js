// Floating widget — the distinctive piece.  Three variations, each shown
// at 1, 3 and 8+ agents.  All sit on a faux desktop so the glass refracts
// real colors.
//
// A · Pebble        — a single ambient dot that swells into a constellation
//                     when agents are active.  Calm-default.
// B · Pulse Bar     — a horizontal pill, status-bar-like.  Bias: glanceable.
// C · Stack         — a vertical card with one row per agent.  Bias: info.

// --- Shared bits used by all three variations -----------------------------

function MockSession(overrides = {}) {
  return { id: '1', name: 'agent-monitor', dir: '~/code/agent-monitor', state: 'streaming',
           tokens: 12400, lastEvent: 'Edited PulseDot.swift', owned: true, ...overrides };
}

const SAMPLE_3 = [
  MockSession({ id: '1', name: 'agent-monitor', dir: '~/code/agent-monitor', state: 'streaming', lastEvent: 'Edit  ·  PulseDot.swift' }),
  MockSession({ id: '2', name: 'docs-site',     dir: '~/code/docs',          state: 'approval',  lastEvent: 'Wants to run npm publish', owned: true }),
  MockSession({ id: '3', name: 'pricing-api',   dir: '~/work/pricing',       state: 'idle',      lastEvent: 'Idle  ·  2m', owned: false }),
];

const SAMPLE_8 = [
  MockSession({ id: '1', name: 'agent-monitor', dir: '~/code/agent-monitor', state: 'streaming' }),
  MockSession({ id: '2', name: 'docs-site',     dir: '~/code/docs',          state: 'approval'  }),
  MockSession({ id: '3', name: 'pricing-api',   dir: '~/work/pricing',       state: 'idle'      }),
  MockSession({ id: '4', name: 'web-frontend',  dir: '~/work/web',           state: 'streaming' }),
  MockSession({ id: '5', name: 'rag-eval',      dir: '~/research/rag',       state: 'quiet'     }),
  MockSession({ id: '6', name: 'mobile-ios',    dir: '~/code/ios',           state: 'streaming' }),
  MockSession({ id: '7', name: 'infra-cdk',     dir: '~/work/infra',         state: 'idle'      }),
  MockSession({ id: '8', name: 'ml-train',      dir: '~/research/train',     state: 'streaming', owned: false }),
];

// =========================================================================
// VARIATION A — Pebble.  Adaptive.
// =========================================================================
// At 1 agent: a small pebble with one breathing dot.
// At 3:      pebble + small constellation appears.
// At 8+:     constellation becomes a 3-column grid; one card per agent.

function WidgetA1() {
  return (
    <Desktop>
      <FloatCenter>
        <Glass style={{ padding: 10, paddingInline: 14, display: 'flex',
                        alignItems: 'center', gap: 12, minWidth: 200 }} radius="var(--ap-r-pill)">
          <PulseDot state="streaming" size={11} />
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ font: 'var(--ap-text-h2)' }}>agent-monitor</div>
            <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)',
                          overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
              streaming  ·  12.4k tok
            </div>
          </div>
          <Sparkline width={28} height={14} />
        </Glass>
      </FloatCenter>
    </Desktop>
  );
}

function WidgetA3({ alert = false }) {
  return (
    <Desktop>
      <FloatCenter>
        <Glass style={{ padding: 12, display: 'flex', flexDirection: 'column', gap: 8, minWidth: 260 }}>
          <PebbleHeader count={3} approval={alert} />
          <div style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
            {SAMPLE_3.map((s) => (
              <PebbleRow key={s.id} session={s} alert={alert && s.state === 'approval'} />
            ))}
          </div>
        </Glass>
      </FloatCenter>
    </Desktop>
  );
}

function WidgetA8() {
  return (
    <Desktop>
      <FloatCenter>
        <Glass style={{ padding: 12, display: 'flex', flexDirection: 'column', gap: 10, width: 280 }}>
          <PebbleHeader count={8} approval />
          <div style={{
            display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)',
            gap: 6,
          }}>
            {SAMPLE_8.map((s) => (
              <PebbleTile key={s.id} session={s} />
            ))}
          </div>
          <div style={{ height: 0.5, background: 'var(--ap-divider)', margin: '2px -12px 0' }} />
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, paddingTop: 2 }}>
            <PulseDot state="approval" size={9} />
            <div style={{ font: 'var(--ap-text-small)', color: 'var(--ap-text)', flex: 1 }}>
              <b style={{ fontWeight: 600 }}>docs-site</b> needs approval
            </div>
            <button style={chipBtn}>Open</button>
          </div>
        </Glass>
      </FloatCenter>
    </Desktop>
  );
}

function PebbleHeader({ count, approval }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 8, paddingInline: 2 }}>
      <PulseGlyph size={14} color={approval ? 'var(--ap-approval)' : 'var(--ap-streaming)'} />
      <span style={{ font: 'var(--ap-text-h2)' }}>Agent Pulse</span>
      <span style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)', marginLeft: 2 }}>
        {count} agent{count === 1 ? '' : 's'}
      </span>
      <span style={{ marginLeft: 'auto', display: 'flex', gap: 4 }}>
        <IconBtn><IconPin /></IconBtn>
        <IconBtn><IconMore /></IconBtn>
      </span>
    </div>
  );
}

function PebbleRow({ session, alert }) {
  return (
    <div style={{
      display: 'flex', alignItems: 'center', gap: 10, padding: '6px 8px', borderRadius: 'var(--ap-r-sm)',
      background: alert ? 'var(--ap-approval-soft)' : 'transparent',
    }}>
      <PulseDot state={session.state} size={10} />
      <div style={{ minWidth: 0, flex: 1 }}>
        <div style={{ font: 'var(--ap-text-h2)', display: 'flex', alignItems: 'center', gap: 6 }}>
          <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{session.name}</span>
          {!session.owned && <IconEye size={11} color="var(--ap-text-3)" />}
        </div>
        <div style={{ font: 'var(--ap-text-meta)', color: alert ? 'var(--ap-approval)' : 'var(--ap-text-3)',
                      overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
          {session.lastEvent}
        </div>
      </div>
      {session.state === 'streaming' && <Sparkline width={22} height={10} />}
      {alert && <span style={chipBtn}>Answer</span>}
    </div>
  );
}

function PebbleTile({ session }) {
  const alert = session.state === 'approval';
  return (
    <div title={session.name} style={{
      aspectRatio: '1', borderRadius: 'var(--ap-r-md)',
      background: alert ? 'var(--ap-approval-soft)' : 'var(--ap-glass-2)',
      border: `0.5px solid ${alert ? 'oklch(0.82 0.16 75 / 0.55)' : 'var(--ap-hairline)'}`,
      display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 4,
      position: 'relative',
    }}>
      <PulseDot state={session.state} size={9} />
      <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-2)', fontSize: 9,
                    maxWidth: '100%', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', padding: '0 4px' }}>
        {session.name.replace(/^([^-]+).*/, '$1')}
      </div>
    </div>
  );
}

// =========================================================================
// VARIATION B — Pulse Bar.  Status-bar / Dynamic-Island shape.
// =========================================================================

function WidgetB1() {
  return (
    <Desktop>
      <FloatCenter>
        <Glass radius="var(--ap-r-pill)" style={{ padding: '8px 16px', display: 'flex',
                  alignItems: 'center', gap: 12, minWidth: 240 }}>
          <PulseGlyph size={14} />
          <PulseDot state="streaming" size={9} />
          <span style={{ font: 'var(--ap-text-h2)' }}>agent-monitor</span>
          <span style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>· streaming</span>
          <Sparkline width={28} height={12} />
        </Glass>
      </FloatCenter>
    </Desktop>
  );
}

function WidgetB3({ alert = false }) {
  return (
    <Desktop>
      <FloatCenter>
        <Glass radius="var(--ap-r-pill)" style={{ padding: '8px 14px', display: 'flex',
                  alignItems: 'center', gap: 14, minWidth: 320 }}>
          <PulseGlyph size={14} color={alert ? 'var(--ap-approval)' : 'var(--ap-streaming)'} />
          <span style={{ font: 'var(--ap-text-h2)' }}>3 agents</span>
          <span style={{ width: 1, height: 14, background: 'var(--ap-divider)' }} />
          <div style={{ display: 'flex', alignItems: 'center', gap: 10, flex: 1 }}>
            {SAMPLE_3.map((s) => (
              <span key={s.id} title={s.name}
                    style={{ display: 'flex', alignItems: 'center', gap: 5,
                             padding: '3px 6px', borderRadius: 'var(--ap-r-pill)',
                             background: alert && s.state === 'approval' ? 'var(--ap-approval-soft)' : 'transparent' }}>
                <PulseDot state={s.state} size={8} />
                <span style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-2)' }}>{s.name.split('-')[0]}</span>
              </span>
            ))}
          </div>
          {alert && <button style={{ ...chipBtn, background: 'var(--ap-approval-soft)',
                                     color: 'var(--ap-approval)', borderColor: 'transparent' }}>
            Answer
          </button>}
        </Glass>
      </FloatCenter>
    </Desktop>
  );
}

function WidgetB8() {
  return (
    <Desktop>
      <FloatCenter>
        <Glass radius="var(--ap-r-lg)" style={{ padding: 10, display: 'flex',
                  flexDirection: 'column', gap: 8, minWidth: 360 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '2px 6px' }}>
            <PulseGlyph size={14} color="var(--ap-approval)" />
            <span style={{ font: 'var(--ap-text-h2)' }}>8 agents</span>
            <span style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>· 4 streaming · 1 needs you</span>
            <span style={{ marginLeft: 'auto', display: 'flex', gap: 4 }}>
              <IconBtn><IconChevronD /></IconBtn>
            </span>
          </div>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, padding: '0 6px 4px' }}>
            {SAMPLE_8.map((s) => (
              <span key={s.id} title={s.name}
                    style={{ display: 'flex', alignItems: 'center', gap: 5,
                             padding: '4px 8px', borderRadius: 'var(--ap-r-pill)',
                             background: s.state === 'approval' ? 'var(--ap-approval-soft)' : 'var(--ap-glass-2)',
                             border: `0.5px solid ${s.state === 'approval' ? 'oklch(0.82 0.16 75 / 0.5)' : 'var(--ap-hairline)'}` }}>
                <PulseDot state={s.state} size={8} />
                <span style={{ font: 'var(--ap-text-meta)', color: s.state === 'approval' ? 'var(--ap-approval)' : 'var(--ap-text-2)' }}>
                  {s.name}
                </span>
              </span>
            ))}
          </div>
        </Glass>
      </FloatCenter>
    </Desktop>
  );
}

// =========================================================================
// VARIATION C — Stack.  Vertical card, max info per row.
// =========================================================================

function WidgetC1() {
  return (
    <Desktop>
      <FloatCenter>
        <Glass style={{ padding: 14, width: 240 }}>
          <StackHeader count={1} />
          <StackRow session={SAMPLE_3[0]} expanded />
        </Glass>
      </FloatCenter>
    </Desktop>
  );
}

function WidgetC3({ alert = false }) {
  return (
    <Desktop>
      <FloatCenter>
        <Glass style={{ padding: 12, width: 260 }}>
          <StackHeader count={3} alert={alert} />
          <div style={{ display: 'flex', flexDirection: 'column', gap: 2, marginTop: 6 }}>
            {SAMPLE_3.map((s) => (
              <StackRow key={s.id} session={s} alert={alert && s.state === 'approval'} />
            ))}
          </div>
        </Glass>
      </FloatCenter>
    </Desktop>
  );
}

function WidgetC8() {
  return (
    <Desktop>
      <FloatCenter>
        <Glass style={{ padding: 12, width: 280 }}>
          <StackHeader count={8} alert />
          <div style={{ marginTop: 6, paddingBottom: 4, display: 'flex', flexDirection: 'column', gap: 2 }}>
            {SAMPLE_8.map((s) => (
              <StackRow key={s.id} session={s} alert={s.state === 'approval'} compact />
            ))}
          </div>
          <div style={{ height: 0.5, background: 'var(--ap-divider)', margin: '6px -12px' }} />
          <button style={{ ...chipBtn, width: '100%', justifyContent: 'center', display: 'flex' }}>
            <IconPlus size={12} /> New session
          </button>
        </Glass>
      </FloatCenter>
    </Desktop>
  );
}

function StackHeader({ count, alert }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 8, paddingInline: 2 }}>
      <PulseGlyph size={14} color={alert ? 'var(--ap-approval)' : 'var(--ap-streaming)'} />
      <span style={{ font: 'var(--ap-text-h2)' }}>Agent Pulse</span>
      <span style={{ marginLeft: 'auto', font: 'var(--ap-text-meta)',
                     color: alert ? 'var(--ap-approval)' : 'var(--ap-text-3)' }}>
        {alert ? '1 needs you' : `${count} active`}
      </span>
    </div>
  );
}

function StackRow({ session, alert, compact, expanded }) {
  return (
    <div style={{
      display: 'flex', alignItems: 'center', gap: 10,
      padding: compact ? '4px 6px' : '6px 6px',
      borderRadius: 'var(--ap-r-sm)',
      background: alert ? 'var(--ap-approval-soft)' : 'transparent',
    }}>
      <PulseDot state={session.state} size={9} />
      <div style={{ minWidth: 0, flex: 1 }}>
        <div style={{ font: 'var(--ap-text-h2)', display: 'flex', alignItems: 'center', gap: 6 }}>
          <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{session.name}</span>
          {!session.owned && <IconEye size={10} color="var(--ap-text-3)" />}
        </div>
        {!compact && (
          <div style={{ font: 'var(--ap-text-meta)', color: alert ? 'var(--ap-approval)' : 'var(--ap-text-3)',
                        overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
            {session.lastEvent}
          </div>
        )}
        {expanded && (
          <div style={{ marginTop: 6, padding: 8, borderRadius: 'var(--ap-r-sm)',
                        background: 'var(--ap-glass-2)', border: '0.5px solid var(--ap-hairline)',
                        font: 'var(--ap-text-meta)', color: 'var(--ap-text-2)' }}>
            <div style={{ color: 'var(--ap-text-3)', marginBottom: 2 }}>WORKING DIR</div>
            <div style={{ font: 'var(--ap-text-code)', color: 'var(--ap-text)' }}>{session.dir}</div>
          </div>
        )}
      </div>
      {session.state === 'streaming' && !compact && <Sparkline width={20} height={10} />}
    </div>
  );
}

// ---------- shared chrome ------------------------------------------------

function FloatCenter({ children }) {
  return (
    <div style={{ position: 'absolute', inset: 0, display: 'flex',
                  alignItems: 'center', justifyContent: 'center' }}>
      {children}
    </div>
  );
}

const chipBtn = {
  display: 'inline-flex', alignItems: 'center', gap: 4,
  padding: '4px 10px', borderRadius: 'var(--ap-r-pill)',
  background: 'oklch(1 0 0 / 0.10)',
  border: '0.5px solid var(--ap-hairline-hi)',
  font: 'var(--ap-text-small)', color: 'var(--ap-text)',
  cursor: 'pointer',
};

function IconBtn({ children, onClick }) {
  return (
    <button onClick={onClick} style={{
      width: 22, height: 22, borderRadius: 5, border: 0, background: 'transparent',
      color: 'var(--ap-text-3)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer',
    }}>{children}</button>
  );
}

Object.assign(window, {
  WidgetA1, WidgetA3, WidgetA8,
  WidgetB1, WidgetB3, WidgetB8,
  WidgetC1, WidgetC3, WidgetC8,
  FloatCenter, chipBtn, IconBtn,
});
