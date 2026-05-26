// Main app window — three states.
// Spacious density (Things-style breathing room). Sidebar + terminal +
// optional right activity rail (collapsed by default per the spec).

// Mock terminal output for the "default" state.
const TERM_LINES = [
  ['user', '> add a breathing animation to the pulse dot, 2.6s cycle'],
  ['assistant', '', 'I\'ll update PulseDot to use a CADisplayLink-driven animation that oscillates opacity'],
  ['assistant', '', 'and scale together.  Let me check the current implementation first.'],
  ['tool', 'Read', 'Sources/AgentPulse/Components/PulseDot.swift'],
  ['tool', 'Read', 'Sources/AgentPulse/Theme/Motion.swift'],
  ['assistant', '', 'Motion.swift already has a `breathe` timing curve — I\'ll reuse it.  Patching now.'],
  ['tool', 'Edit', 'Sources/AgentPulse/Components/PulseDot.swift  +14 −3'],
  ['tool', 'Edit', 'Sources/AgentPulse/Components/PulseDot.swift  +6 −0'],
  ['assistant', '', 'Done.  The dot now breathes at the cadence we tuned for the widget — same curve, same'],
  ['assistant', '', 'duration, so they read as one system.  Want me to add a preview in the dev sandbox?'],
];

// ====== A · Default ======================================================

function MainDefault() {
  return (
    <Desktop mockMenuBar>
      <div style={{ position: 'absolute', inset: '52px 24px 24px' }}>
        <WindowChrome
          title="agent-monitor"
          subtitle="~/code/agent-monitor  ·  main"
          toolbar={<>
            <IconBtn><IconSidebar /></IconBtn>
            <IconBtn><IconSearch /></IconBtn>
            <IconBtn><IconActivity /></IconBtn>
            <IconBtn><IconPlus /></IconBtn>
          </>}
        >
          <div style={{ flex: 1, display: 'grid', gridTemplateColumns: '240px 1fr', minHeight: 0 }}>
            <MainSidebar selected="agent-monitor" />
            <MainEditor />
          </div>
        </WindowChrome>
      </div>
    </Desktop>
  );
}

function MainSidebar({ selected }) {
  const groups = [
    { name: 'Active', items: [
      { name: 'agent-monitor', state: 'streaming', meta: '12.4k' },
      { name: 'docs-site',     state: 'approval',  meta: 'needs you' },
      { name: 'pricing-api',   state: 'idle',      meta: '2m' },
    ]},
    { name: 'Watching', items: [
      { name: 'ml-train',      state: 'streaming', meta: 'read-only', watching: true },
    ]},
    { name: 'Recent', items: [
      { name: 'web-frontend',  state: 'idle', meta: '2h' },
      { name: 'rag-eval',      state: 'idle', meta: '9h' },
      { name: 'infra-cdk',     state: 'idle', meta: '1d' },
      { name: 'mobile-ios',    state: 'idle', meta: '4d' },
    ]},
  ];
  return (
    <aside style={{
      borderRight: '0.5px solid var(--ap-divider)',
      padding: '14px 8px', display: 'flex', flexDirection: 'column', gap: 18,
      overflow: 'hidden',
    }}>
      <div style={{ padding: '4px 10px 0', display: 'flex', alignItems: 'center', gap: 10 }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, flex: 1,
                      padding: '6px 10px', borderRadius: 'var(--ap-r-sm)',
                      background: 'var(--ap-glass-2)', border: '0.5px solid var(--ap-hairline)',
                      font: 'var(--ap-text-small)', color: 'var(--ap-text-3)' }}>
          <IconSearch size={12} /> Search sessions  <span style={{ marginLeft: 'auto' }}><Kbd>⌘K</Kbd></span>
        </div>
      </div>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 18, overflow: 'auto' }}
           className="ap-noscroll">
        {groups.map((g) => (
          <div key={g.name}>
            <div style={{ padding: '0 12px 6px', font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)',
                          letterSpacing: '0.12em', textTransform: 'uppercase' }}>
              {g.name}
            </div>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 1 }}>
              {g.items.map((it) => (
                <SidebarRow key={it.name} item={it} selected={selected === it.name} />
              ))}
            </div>
          </div>
        ))}
      </div>
    </aside>
  );
}

function SidebarRow({ item, selected }) {
  const isApproval = item.state === 'approval';
  return (
    <div style={{
      display: 'flex', alignItems: 'center', gap: 10,
      padding: '8px 10px', marginInline: 4, borderRadius: 'var(--ap-r-sm)',
      background: selected ? 'oklch(1 0 0 / 0.08)' : isApproval ? 'var(--ap-approval-soft)' : 'transparent',
      border: selected ? '0.5px solid var(--ap-hairline-hi)' : '0.5px solid transparent',
      cursor: 'pointer',
    }}>
      <PulseDot state={item.state} size={9} />
      <div style={{ minWidth: 0, flex: 1 }}>
        <div style={{ font: 'var(--ap-text-h2)', color: 'var(--ap-text)',
                      overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap',
                      display: 'flex', alignItems: 'center', gap: 5 }}>
          {item.name}
          {item.watching && <IconEye size={10} color="var(--ap-text-3)" />}
        </div>
      </div>
      <span style={{ font: 'var(--ap-text-meta)', color: isApproval ? 'var(--ap-approval)' : 'var(--ap-text-3)' }}>
        {item.meta}
      </span>
    </div>
  );
}

function MainEditor() {
  return (
    <main style={{ display: 'flex', flexDirection: 'column', minHeight: 0 }}>
      {/* tab bar */}
      <div style={{
        display: 'flex', alignItems: 'center', gap: 4, padding: '8px 14px 0',
        borderBottom: '0.5px solid var(--ap-divider)',
      }}>
        <Tab name="agent-monitor" state="streaming" active />
        <Tab name="docs-site" state="approval" />
        <Tab name="pricing-api" state="idle" />
        <IconBtn><IconPlus /></IconBtn>
        <span style={{ marginLeft: 'auto', display: 'flex', gap: 14, alignItems: 'center',
                       font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>
          <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
            <PulseDot state="streaming" size={8} /> streaming · 12,418 tokens
          </span>
          <span>opus 4.7</span>
          <Kbd>⌘.</Kbd>
        </span>
      </div>

      {/* terminal */}
      <div style={{
        flex: 1, minHeight: 0, padding: '20px 28px', overflow: 'auto',
        font: 'var(--ap-text-code)', color: 'var(--ap-text-2)',
        display: 'flex', flexDirection: 'column', gap: 10,
      }} className="ap-noscroll">
        {TERM_LINES.map(([kind, prefix, text], i) => (
          <TermLine key={i} kind={kind} prefix={prefix} text={text || prefix} />
        ))}
        {/* live indicator */}
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 4,
                      color: 'var(--ap-text-3)' }}>
          <span style={{ width: 6, height: 6, borderRadius: '50%', background: 'var(--ap-streaming)',
                         boxShadow: '0 0 12px var(--ap-streaming)',
                         animation: 'ap-breathe 2400ms var(--ap-ease) infinite' }} />
          <span style={{ font: 'var(--ap-text-meta)' }}>streaming…</span>
          <span style={{ display: 'inline-block', width: 7, height: 12, background: 'var(--ap-text)',
                         marginLeft: 4, animation: 'ap-breathe-soft 1100ms steps(1) infinite' }} />
        </div>
      </div>

      {/* composer */}
      <div style={{
        margin: '0 20px 16px', padding: 12, borderRadius: 'var(--ap-r-md)',
        background: 'var(--ap-glass-2)', border: '0.5px solid var(--ap-hairline)',
        display: 'flex', alignItems: 'center', gap: 10,
      }}>
        <IconTerminal size={14} color="var(--ap-text-3)" />
        <span style={{ flex: 1, font: 'var(--ap-text-code)', color: 'var(--ap-text-3)' }}>
          Send a message or paste a path…
        </span>
        <Kbd>⏎</Kbd>
      </div>
    </main>
  );
}

function Tab({ name, state, active }) {
  return (
    <div style={{
      display: 'inline-flex', alignItems: 'center', gap: 8,
      padding: '6px 12px', borderRadius: '8px 8px 0 0',
      background: active ? 'oklch(1 0 0 / 0.06)' : 'transparent',
      borderTop: active ? '0.5px solid var(--ap-hairline-hi)' : '0.5px solid transparent',
      borderInline: active ? '0.5px solid var(--ap-hairline-hi)' : '0.5px solid transparent',
      font: 'var(--ap-text-small)', color: active ? 'var(--ap-text)' : 'var(--ap-text-3)',
      cursor: 'pointer', position: 'relative', top: 0.5,
    }}>
      <PulseDot state={state} size={8} />
      {name}
      <IconX size={10} color="var(--ap-text-3)" />
    </div>
  );
}

function TermLine({ kind, prefix, text }) {
  if (kind === 'user') {
    return (
      <div style={{ display: 'flex', gap: 10, color: 'var(--ap-text)' }}>
        <span style={{ color: 'var(--ap-text-3)' }}>›</span><span>{text}</span>
      </div>
    );
  }
  if (kind === 'tool') {
    return (
      <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, paddingLeft: 12, color: 'var(--ap-text-3)' }}>
        <span style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-streaming)',
                       padding: '1px 6px', borderRadius: 3,
                       background: 'oklch(0.80 0.16 165 / 0.12)' }}>
          {prefix}
        </span>
        <span style={{ font: 'var(--ap-text-code)', color: 'var(--ap-text-2)' }}>{text}</span>
      </div>
    );
  }
  return (
    <div style={{ paddingLeft: 12, color: 'var(--ap-text)' }}>{text}</div>
  );
}

// ====== B · Empty ========================================================

function MainEmpty() {
  return (
    <Desktop mockMenuBar>
      <div style={{ position: 'absolute', inset: '52px 24px 24px' }}>
        <WindowChrome title="Agent Pulse" subtitle="No sessions detected">
          <div style={{ flex: 1, display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 40 }}>
            <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 18,
                          textAlign: 'center', maxWidth: 460 }}>
              <div style={{ position: 'relative', width: 120, height: 120,
                            display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                {[1, 2, 3].map((i) => (
                  <div key={i} style={{
                    position: 'absolute', width: 36 + i * 24, height: 36 + i * 24, borderRadius: '50%',
                    border: `0.5px solid oklch(0.62 0.018 260 / ${0.5 - i * 0.12})`,
                    animation: `ap-breathe ${3000 + i * 400}ms var(--ap-ease) ${i * 200}ms infinite`,
                  }} />
                ))}
                <div style={{ width: 18, height: 18, borderRadius: '50%', background: 'var(--ap-idle)',
                              animation: 'ap-breathe 3000ms var(--ap-ease) infinite' }} />
              </div>
              <h2 style={{ font: 'var(--ap-text-display)', margin: 0, letterSpacing: '-0.02em' }}>
                Quiet on every channel.
              </h2>
              <p style={{ font: 'var(--ap-text-body)', color: 'var(--ap-text-2)', margin: 0 }}>
                Pulse will wake up automatically when you start a Claude Code session here,
                or you can spawn one now.
              </p>
              <div style={{ display: 'flex', gap: 10, marginTop: 6 }}>
                <button style={{ ...primaryBtn, fontSize: 13 }}>
                  <span style={{ display: 'inline-flex', gap: 8, alignItems: 'center' }}>
                    <IconTerminal size={13} color="oklch(0.18 0 0)" /> Start new session
                  </span>
                </button>
                <button style={{
                  padding: '6px 14px', borderRadius: 'var(--ap-r-sm)',
                  background: 'oklch(1 0 0 / 0.06)', border: '0.5px solid var(--ap-hairline-hi)',
                  color: 'var(--ap-text)', font: 'var(--ap-text-h2)', cursor: 'pointer',
                }}>
                  <span style={{ display: 'inline-flex', gap: 8, alignItems: 'center' }}>
                    <IconEye size={13} /> Watch existing
                  </span>
                </button>
              </div>
              <div style={{ marginTop: 14, padding: '8px 14px', borderRadius: 'var(--ap-r-pill)',
                            background: 'var(--ap-glass-2)', border: '0.5px solid var(--ap-hairline)',
                            font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)',
                            display: 'inline-flex', alignItems: 'center', gap: 10 }}>
                <span style={{ width: 6, height: 6, borderRadius: '50%', background: 'var(--ap-idle)' }} />
                Listening on ~/.claude/projects  ·  every 2s
              </div>
            </div>
          </div>
        </WindowChrome>
      </div>
    </Desktop>
  );
}

// ====== C · Setup / permissions ==========================================

function MainSetup() {
  return (
    <Desktop mockMenuBar>
      <div style={{ position: 'absolute', inset: '52px 24px 24px' }}>
        <WindowChrome title="Agent Pulse" subtitle="Setup  ·  Step 2 of 3">
          <div style={{ flex: 1, display: 'grid', gridTemplateColumns: '220px 1fr', minHeight: 0 }}>
            {/* steps rail */}
            <aside style={{ padding: '22px 18px', borderRight: '0.5px solid var(--ap-divider)',
                            display: 'flex', flexDirection: 'column', gap: 4 }}>
              <SetupStep n={1} title="Welcome" done />
              <SetupStep n={2} title="Permissions" active />
              <SetupStep n={3} title="Shell integration" />
              <div style={{ marginTop: 'auto', font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>
                You can change these later in <br/>Settings → Permissions.
              </div>
            </aside>

            <section style={{ padding: '28px 36px', display: 'flex', flexDirection: 'column', gap: 22,
                              overflow: 'auto' }} className="ap-noscroll">
              <header>
                <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)',
                              letterSpacing: '0.12em', textTransform: 'uppercase' }}>
                  Permissions
                </div>
                <h1 style={{ font: 'var(--ap-text-display)', margin: '8px 0 4px', letterSpacing: '-0.02em' }}>
                  Let Pulse listen and respond.
                </h1>
                <p style={{ font: 'var(--ap-text-body)', color: 'var(--ap-text-2)', margin: 0, maxWidth: 540 }}>
                  Each permission is independent.  You can grant only what you need —
                  Pulse will fall back to read-only watching for anything that's missing.
                </p>
              </header>

              <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
                <PermissionRow icon={<IconFolder />} title="Read ~/.claude/projects"
                               sub="Tail Claude Code's session logs.  Required to see any agent at all."
                               state="granted" />
                <PermissionRow icon={<IconKey />} title="Accessibility"
                               sub="Send keystrokes to terminals Pulse didn't spawn.  Needed for 'watching' sessions."
                               state="requested" highlight />
                <PermissionRow icon={<IconBolt />} title="Notifications"
                               sub="Surface approval prompts when Pulse isn't focused."
                               state="optional" />
                <PermissionRow icon={<IconShield />} title="Background helper"
                               sub="Keep the floating widget responsive when the main window is closed."
                               state="optional" />
              </div>

              <div style={{ display: 'flex', gap: 10, marginTop: 'auto' }}>
                <button style={{ ...primaryBtn }}>Grant accessibility</button>
                <button style={{
                  padding: '8px 16px', borderRadius: 'var(--ap-r-sm)',
                  background: 'transparent', border: '0.5px solid var(--ap-hairline-hi)',
                  color: 'var(--ap-text-2)', font: 'var(--ap-text-h2)', cursor: 'pointer',
                }}>Skip for now</button>
                <span style={{ marginLeft: 'auto', font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)',
                               display: 'inline-flex', alignItems: 'center', gap: 6 }}>
                  Continue  <Kbd>⏎</Kbd>
                </span>
              </div>
            </section>
          </div>
        </WindowChrome>
      </div>
    </Desktop>
  );
}

function SetupStep({ n, title, done, active }) {
  return (
    <div style={{
      display: 'flex', alignItems: 'center', gap: 10,
      padding: '8px 10px', borderRadius: 'var(--ap-r-sm)',
      background: active ? 'oklch(1 0 0 / 0.06)' : 'transparent',
      color: active ? 'var(--ap-text)' : 'var(--ap-text-2)',
    }}>
      <span style={{
        width: 22, height: 22, borderRadius: '50%',
        display: 'inline-flex', alignItems: 'center', justifyContent: 'center',
        background: done ? 'var(--ap-streaming)' : active ? 'oklch(1 0 0 / 0.12)' : 'oklch(1 0 0 / 0.05)',
        color: done ? 'oklch(0.18 0 0)' : 'var(--ap-text-2)',
        font: '600 11px var(--ap-font-mono)',
      }}>
        {done ? <IconCheck size={12} color="oklch(0.18 0 0)" /> : n}
      </span>
      <span style={{ font: 'var(--ap-text-h2)' }}>{title}</span>
    </div>
  );
}

function PermissionRow({ icon, title, sub, state, highlight }) {
  const label = state === 'granted' ? 'Granted' : state === 'requested' ? 'Action needed' : 'Optional';
  const color = state === 'granted'   ? 'var(--ap-streaming)' :
                state === 'requested' ? 'var(--ap-approval)'  :
                                        'var(--ap-text-3)';
  return (
    <div style={{
      display: 'flex', alignItems: 'center', gap: 14, padding: '14px 16px',
      borderRadius: 'var(--ap-r-md)',
      background: highlight ? 'var(--ap-approval-soft)' : 'var(--ap-glass-2)',
      border: `0.5px solid ${highlight ? 'oklch(0.82 0.16 75 / 0.45)' : 'var(--ap-hairline)'}`,
    }}>
      <div style={{ width: 34, height: 34, borderRadius: 'var(--ap-r-md)',
                    background: 'oklch(1 0 0 / 0.06)', display: 'flex',
                    alignItems: 'center', justifyContent: 'center', color: 'var(--ap-text-2)' }}>
        {icon}
      </div>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ font: 'var(--ap-text-h2)' }}>{title}</div>
        <div style={{ font: 'var(--ap-text-small)', color: 'var(--ap-text-3)', marginTop: 1 }}>{sub}</div>
      </div>
      <span style={{
        display: 'inline-flex', alignItems: 'center', gap: 6, padding: '4px 10px',
        borderRadius: 'var(--ap-r-pill)', font: 'var(--ap-text-meta)',
        color, background: `oklch(from ${color} l c h / 0.16)`,
        border: `0.5px solid oklch(from ${color} l c h / 0.4)`,
      }}>
        <span style={{ width: 6, height: 6, borderRadius: '50%', background: color }} />
        {label}
      </span>
    </div>
  );
}

Object.assign(window, { MainDefault, MainEmpty, MainSetup });
