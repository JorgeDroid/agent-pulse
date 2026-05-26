// Approval card / question panel.
// Appears when an agent prompts.  Floats just under or next to the widget,
// with an arrow pointer back to the originating agent's dot.
//
// Three states:
//   Short      — 2 options on one line (e.g. permission prompt)
//   Long       — 4+ numbered options with descriptions (AskUserQuestion)
//   Ambiguous  — detection uncertain; falls back to a raw terminal echo
//                + a generic "send keys" path

// ---- A · Short prompt ----------------------------------------------------

function ApprovalShort() {
  return (
    <Desktop>
      <FloatCenter>
        <ApprovalShell agent="docs-site" dir="~/code/docs" arrow="up">
          <ApprovalQuestion
            kind="permission"
            title="Run command in terminal?"
            detail={<>
              <div style={{ font: 'var(--ap-text-code)', color: 'var(--ap-text)',
                            background: 'var(--ap-glass-2)', padding: '8px 10px',
                            borderRadius: 'var(--ap-r-sm)', border: '0.5px solid var(--ap-hairline)',
                            display: 'flex', gap: 8, alignItems: 'center' }}>
                <span style={{ color: 'var(--ap-text-3)' }}>$</span>
                <span>npm publish --access public</span>
              </div>
            </>}
          />
          <ApprovalRow>
            <OptionBtn primary keyHint="↵" label="Yes" sub="run once" />
            <OptionBtn keyHint="A" label="Always" sub="for npm publish" />
            <OptionBtn keyHint="esc" label="No" />
          </ApprovalRow>
          <FooterMeta keyboard />
        </ApprovalShell>
      </FloatCenter>
    </Desktop>
  );
}

// ---- B · Long, AskUserQuestion-style ------------------------------------

function ApprovalLong() {
  const options = [
    { n: 1, label: 'Use Postgres + Prisma',  sub: 'Most flexible; matches your existing stack in ~/code/web' },
    { n: 2, label: 'Use SQLite + Drizzle',   sub: 'Lightweight; ships in-process, no infra to manage' },
    { n: 3, label: 'Use Supabase',           sub: 'Hosted Postgres + auth + storage; small monthly cost' },
    { n: 4, label: 'Skip persistence',       sub: 'Keep results in memory; flush on restart' },
  ];
  return (
    <Desktop>
      <FloatCenter>
        <ApprovalShell agent="agent-monitor" dir="~/code/agent-monitor" arrow="up">
          <ApprovalQuestion
            kind="question"
            title="Which datastore should I use?"
            detail={<p style={{ font: 'var(--ap-text-body)', color: 'var(--ap-text-2)', margin: 0 }}>
              I'll wire it into the persistence layer in <code style={{ font: 'var(--ap-text-code)' }}>src/store/</code> and
              add migrations.  Pick one — you can change later.
            </p>}
          />
          <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
            {options.map((o, i) => (
              <OptionRow key={o.n} n={o.n} label={o.label} sub={o.sub} primary={i === 0} />
            ))}
          </div>
          <FooterMeta keyboard numbered />
        </ApprovalShell>
      </FloatCenter>
    </Desktop>
  );
}

// ---- C · Ambiguous fallback ---------------------------------------------

function ApprovalAmbiguous() {
  return (
    <Desktop>
      <FloatCenter>
        <ApprovalShell agent="ml-train" dir="~/research/train" arrow="up"
                       watching ambiguous>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8,
                          padding: '6px 10px', borderRadius: 'var(--ap-r-sm)',
                          background: 'oklch(0.78 0.10 75 / 0.16)',
                          border: '0.5px solid oklch(0.82 0.16 75 / 0.4)',
                          color: 'var(--ap-approval)', font: 'var(--ap-text-small)' }}>
              <IconAlert size={14} />
              <span>I'm not sure what the agent is asking — showing raw terminal output</span>
            </div>
            <div style={{
              padding: 12, borderRadius: 'var(--ap-r-sm)',
              background: 'oklch(0.10 0.005 260 / 0.7)',
              border: '0.5px solid var(--ap-hairline)',
              font: 'var(--ap-text-code)', color: 'var(--ap-text-2)',
            }}>
              <div><span style={{ color: 'var(--ap-streaming)' }}>›</span> Continue training? Existing checkpoint at</div>
              <div style={{ marginLeft: 14 }}>checkpoints/run_034/step_12000.pt will be overwritten.</div>
              <div style={{ marginTop: 8 }}>[y/n/d for diff]:</div>
              <span style={{ display: 'inline-block', width: 7, height: 12,
                             background: 'var(--ap-text)', marginTop: 2,
                             animation: 'ap-breathe-soft 1100ms steps(1) infinite' }} />
            </div>
            <div style={{ display: 'flex', gap: 6 }}>
              <SendKeysField placeholder="Type your reply…" />
              <button style={{ ...primaryBtn }}>Send</button>
            </div>
            <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
              <QuickKey k="y" />
              <QuickKey k="n" />
              <QuickKey k="d" />
              <QuickKey k="↵ Enter" />
              <QuickKey k="^C" warn />
              <span style={{ marginLeft: 'auto', font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>
                Watching session  ·  read-only by default
              </span>
            </div>
          </div>
          <FooterMeta watching />
        </ApprovalShell>
      </FloatCenter>
    </Desktop>
  );
}

// ===== shared bits ========================================================

function ApprovalShell({ agent, dir, arrow, children, watching, ambiguous }) {
  return (
    <div style={{ position: 'relative', width: '100%', maxWidth: 460 }}>
      {arrow === 'up' && (
        <div style={{ position: 'absolute', top: -6, left: 36, width: 12, height: 12,
                      background: 'var(--ap-glass-1)', backdropFilter: 'blur(36px) saturate(140%)',
                      transform: 'rotate(45deg)', borderTop: '0.5px solid var(--ap-hairline)',
                      borderLeft: '0.5px solid var(--ap-hairline)' }} />
      )}
      <Glass style={{ padding: 16, display: 'flex', flexDirection: 'column', gap: 14 }}>
        <header style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
          <PulseDot state={ambiguous ? 'approval' : 'approval'} size={10} />
          <div style={{ minWidth: 0, flex: 1 }}>
            <div style={{ font: 'var(--ap-text-h2)', display: 'flex', alignItems: 'center', gap: 6 }}>
              {agent}
              {watching && (
                <span style={{ display: 'inline-flex', alignItems: 'center', gap: 3,
                               padding: '1px 6px', borderRadius: 'var(--ap-r-pill)',
                               background: 'var(--ap-glass-3)', border: '0.5px solid var(--ap-hairline)',
                               font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>
                  <IconEye size={10} /> watching
                </span>
              )}
            </div>
            <div style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>{dir}</div>
          </div>
          <IconBtn><IconMore /></IconBtn>
          <IconBtn><IconX /></IconBtn>
        </header>
        {children}
      </Glass>
    </div>
  );
}

function ApprovalQuestion({ kind, title, detail }) {
  return (
    <div style={{ display: 'flex', gap: 12 }}>
      <div style={{
        width: 28, height: 28, borderRadius: 8, flex: '0 0 auto',
        background: kind === 'permission' ? 'oklch(0.82 0.16 75 / 0.2)' : 'oklch(0.80 0.16 165 / 0.2)',
        color: kind === 'permission' ? 'var(--ap-approval)' : 'var(--ap-streaming)',
        display: 'flex', alignItems: 'center', justifyContent: 'center',
      }}>
        {kind === 'permission' ? <IconShield size={15} /> : <IconQuestion size={15} />}
      </div>
      <div style={{ flex: 1, display: 'flex', flexDirection: 'column', gap: 8 }}>
        <div style={{ font: 'var(--ap-text-h1)', letterSpacing: '-0.01em' }}>{title}</div>
        {detail}
      </div>
    </div>
  );
}

function ApprovalRow({ children }) {
  return <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>{children}</div>;
}

function OptionBtn({ label, sub, keyHint, primary }) {
  return (
    <button style={{
      flex: 1, minWidth: 110,
      display: 'flex', flexDirection: 'column', alignItems: 'flex-start', gap: 1,
      padding: '8px 12px', borderRadius: 'var(--ap-r-md)',
      background: primary ? 'oklch(0.80 0.16 165 / 0.16)' : 'oklch(1 0 0 / 0.06)',
      border: `0.5px solid ${primary ? 'oklch(0.80 0.16 165 / 0.5)' : 'var(--ap-hairline-hi)'}`,
      color: 'var(--ap-text)', cursor: 'pointer', textAlign: 'left',
      position: 'relative',
    }}>
      <span style={{ display: 'flex', alignItems: 'center', gap: 8, width: '100%' }}>
        <span style={{ font: 'var(--ap-text-h2)' }}>{label}</span>
        <span style={{ marginLeft: 'auto' }}><Kbd>{keyHint}</Kbd></span>
      </span>
      {sub && <span style={{ font: 'var(--ap-text-meta)', color: 'var(--ap-text-3)' }}>{sub}</span>}
    </button>
  );
}

function OptionRow({ n, label, sub, primary }) {
  return (
    <button style={{
      display: 'grid', gridTemplateColumns: '24px 1fr auto', alignItems: 'center', gap: 12,
      padding: '10px 12px', borderRadius: 'var(--ap-r-md)',
      background: primary ? 'oklch(0.80 0.16 165 / 0.14)' : 'oklch(1 0 0 / 0.04)',
      border: `0.5px solid ${primary ? 'oklch(0.80 0.16 165 / 0.45)' : 'var(--ap-hairline)'}`,
      color: 'var(--ap-text)', cursor: 'pointer', textAlign: 'left',
    }}>
      <span style={{ width: 22, height: 22, borderRadius: 6,
                     background: primary ? 'var(--ap-streaming)' : 'oklch(1 0 0 / 0.10)',
                     color: primary ? 'oklch(0.18 0 0)' : 'var(--ap-text-2)',
                     display: 'inline-flex', alignItems: 'center', justifyContent: 'center',
                     font: '600 12px var(--ap-font-mono)' }}>{n}</span>
      <span style={{ display: 'flex', flexDirection: 'column', minWidth: 0 }}>
        <span style={{ font: 'var(--ap-text-h2)' }}>{label}</span>
        {sub && <span style={{ font: 'var(--ap-text-small)', color: 'var(--ap-text-3)', marginTop: 1 }}>{sub}</span>}
      </span>
      <Kbd>{n}</Kbd>
    </button>
  );
}

function FooterMeta({ keyboard, numbered, watching }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 12, paddingTop: 4,
                  borderTop: '0.5px solid var(--ap-divider)', font: 'var(--ap-text-meta)',
                  color: 'var(--ap-text-3)' }}>
      {keyboard && (
        <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
          {numbered
            ? <>Press <Kbd>1</Kbd>–<Kbd>4</Kbd> to choose</>
            : <>Use <Kbd>↵</Kbd> · <Kbd>esc</Kbd> · <Kbd>A</Kbd></>}
        </span>
      )}
      {watching && (
        <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
          <IconEye size={11} /> Watching · keystrokes need confirmation
        </span>
      )}
      <span style={{ marginLeft: 'auto', display: 'inline-flex', alignItems: 'center', gap: 4 }}>
        <IconTerminal size={11} /> Open terminal
      </span>
    </div>
  );
}

function SendKeysField({ placeholder }) {
  return (
    <div style={{
      flex: 1, display: 'flex', alignItems: 'center', gap: 8,
      padding: '6px 10px', borderRadius: 'var(--ap-r-sm)',
      background: 'oklch(0 0 0 / 0.3)', border: '0.5px solid var(--ap-hairline-hi)',
      font: 'var(--ap-text-code)', color: 'var(--ap-text-3)',
    }}>
      <span style={{ color: 'var(--ap-streaming)' }}>›</span>
      <span>{placeholder}</span>
    </div>
  );
}

function QuickKey({ k, warn }) {
  return (
    <button style={{
      display: 'inline-flex', alignItems: 'center', gap: 4, padding: '3px 8px',
      borderRadius: 'var(--ap-r-sm)',
      background: warn ? 'oklch(0.72 0.18 25 / 0.18)' : 'var(--ap-glass-2)',
      border: `0.5px solid ${warn ? 'oklch(0.72 0.18 25 / 0.4)' : 'var(--ap-hairline)'}`,
      color: warn ? 'oklch(0.85 0.12 25)' : 'var(--ap-text-2)',
      font: 'var(--ap-text-meta)', cursor: 'pointer',
    }}>{k}</button>
  );
}

const primaryBtn = {
  padding: '6px 14px', borderRadius: 'var(--ap-r-sm)',
  background: 'var(--ap-streaming)',
  color: 'oklch(0.18 0 0)', border: 0,
  font: 'var(--ap-text-h2)', cursor: 'pointer',
};

Object.assign(window, {
  ApprovalShort, ApprovalLong, ApprovalAmbiguous,
  OptionBtn, OptionRow, primaryBtn,
});
